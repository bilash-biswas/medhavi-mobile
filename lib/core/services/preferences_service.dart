import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

final preferencesServiceProvider = Provider<PreferencesService>((ref) {
  return PreferencesService();
});

class PreferencesService {
  static const String _boxName = 'app_preferences';
  static const String _hasSeenOnboardingKey = 'has_seen_onboarding';
  static const String _themeModeKey = 'theme_mode';
  static const String _localeKey = 'app_locale';
  static const String _targetBatchKey = 'target_batch';
  static const String _hapticEnabledKey = 'haptic_enabled';
  static const String _katexEnabledKey = 'katex_enabled';

  /// Reactive mirrors so any widget tree (including KaTeX & Haptics)
  /// respects settings immediately without extra Firestore/Hive polling.
  static final ValueNotifier<bool> katexNotifier = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> hapticNotifier = ValueNotifier<bool>(true);
  static final ValueNotifier<String> targetBatchNotifier =
      ValueNotifier<String>('47th-bcs');

  static void lightHaptic() {
    if (hapticNotifier.value) {
      HapticFeedback.lightImpact();
    }
  }

  static void selectionHaptic() {
    if (hapticNotifier.value) {
      HapticFeedback.selectionClick();
    }
  }

  static void mediumHaptic() {
    if (hapticNotifier.value) {
      HapticFeedback.mediumImpact();
    }
  }

  static String formatTargetBatchBn(String slug) {
    const map = {
      '47th-bcs': '৪৭তম বিসিএস ক্যাডার',
      '48th-bcs': '৪৮তম বিসিএস ক্যাডার',
      '49th-bcs': '৪৯তম বিসিএস ক্যাডার',
      '50th-bcs': '৫০তম বিসিএস ক্যাডার',
    };
    return map[slug] ?? '৪৭তম বিসিএস ক্যাডার';
  }

  static String formatTargetBatchEn(String slug) {
    const map = {
      '47th-bcs': '47th BCS Cadre Aspirant',
      '48th-bcs': '48th BCS Cadre Aspirant',
      '49th-bcs': '49th BCS Cadre Aspirant',
      '50th-bcs': '50th BCS Cadre Aspirant',
    };
    return map[slug] ?? '47th BCS Cadre Aspirant';
  }

  Box? _box;

  Future<void> init() async {
    _box ??= await Hive.openBox(_boxName);
    katexNotifier.value =
        _box!.get(_katexEnabledKey, defaultValue: true) as bool;
    hapticNotifier.value =
        _box!.get(_hapticEnabledKey, defaultValue: true) as bool;
    targetBatchNotifier.value =
        _box!.get(_targetBatchKey, defaultValue: '47th-bcs') as String;
  }

  Box get box {
    if (_box == null) {
      throw StateError('PreferencesService must be initialized before use.');
    }
    return _box!;
  }

  // Onboarding
  bool get hasSeenOnboarding {
    if (_box == null || !_box!.isOpen) return false;
    return _box!.get(_hasSeenOnboardingKey, defaultValue: false) as bool;
  }

  Future<void> setHasSeenOnboarding(bool value) async {
    await _ensureBox();
    await _box!.put(_hasSeenOnboardingKey, value);
  }

  // Theme Mode ('system', 'light', 'dark')
  ThemeMode get themeMode {
    if (_box == null || !_box!.isOpen) return ThemeMode.system;
    final val = _box!.get(_themeModeKey, defaultValue: 'system') as String;
    switch (val) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _ensureBox();
    String val = 'system';
    if (mode == ThemeMode.light) val = 'light';
    if (mode == ThemeMode.dark) val = 'dark';
    await _box!.put(_themeModeKey, val);
  }

  // Locale ('bn' or 'en')
  Locale get locale {
    if (_box == null || !_box!.isOpen) return const Locale('bn');
    final val = _box!.get(_localeKey, defaultValue: 'bn') as String;
    return Locale(val);
  }

  Future<void> setLocale(String langCode) async {
    await _ensureBox();
    await _box!.put(_localeKey, langCode);
  }

  // Target BCS Batch
  String get targetBatch {
    if (_box == null || !_box!.isOpen) return targetBatchNotifier.value;
    return _box!.get(_targetBatchKey, defaultValue: '47th-bcs') as String;
  }

  Future<void> setTargetBatch(String batch, {String? uid}) async {
    await _ensureBox();
    await _box!.put(_targetBatchKey, batch);
    targetBatchNotifier.value = batch;
    if (uid != null && uid.isNotEmpty) {
      try {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'targetExam': formatTargetBatchBn(batch),
          'targetBatchId': batch,
        }, SetOptions(merge: true));
      } catch (_) {}
    }
  }

  // Haptic feedback
  bool get hapticEnabled {
    if (_box == null || !_box!.isOpen) return hapticNotifier.value;
    return _box!.get(_hapticEnabledKey, defaultValue: true) as bool;
  }

  Future<void> setHapticEnabled(bool enabled) async {
    await _ensureBox();
    await _box!.put(_hapticEnabledKey, enabled);
    hapticNotifier.value = enabled;
  }

  // KaTeX Math Rendering
  bool get katexEnabled {
    if (_box == null || !_box!.isOpen) return katexNotifier.value;
    return _box!.get(_katexEnabledKey, defaultValue: true) as bool;
  }

  Future<void> setKatexEnabled(bool enabled) async {
    await _ensureBox();
    await _box!.put(_katexEnabledKey, enabled);
    katexNotifier.value = enabled;
  }

  // Clear Cache (preferences remain intact; clears Hive offline boxes)
  Future<void> clearAll() async {
    await _ensureBox();
    await _box!.clear();
    katexNotifier.value = true;
    hapticNotifier.value = true;
    targetBatchNotifier.value = '47th-bcs';
  }

  Future<void> _ensureBox() async {
    if (_box == null || !_box!.isOpen) {
      _box = await Hive.openBox(_boxName);
    }
  }
}
