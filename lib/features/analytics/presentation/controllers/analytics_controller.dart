import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:medhavi_mobile/features/auth/presentation/controllers/auth_controller.dart';

class SubjectPerformance {
  final String subjectId;
  final String name;
  final String nameEn;
  final int solved;
  final int correct;
  final double accuracy; // 0.0 to 1.0

  const SubjectPerformance({
    required this.subjectId,
    required this.name,
    required this.nameEn,
    required this.solved,
    required this.correct,
    required this.accuracy,
  });
}

class AnalyticsState {
  final int totalSolved;
  final int totalCorrect;
  final int totalIncorrect;
  final int mistakesRectified;
  final int streakDays;
  final int longestStreak;
  final bool practicedToday;
  final double overallAccuracy;
  final List<int> weeklyTrend; // Mon - Sun
  final List<SubjectPerformance> subjects;
  final bool isLoading;

  const AnalyticsState({
    required this.totalSolved,
    required this.totalCorrect,
    required this.totalIncorrect,
    required this.mistakesRectified,
    required this.streakDays,
    this.longestStreak = 0,
    this.practicedToday = false,
    required this.overallAccuracy,
    required this.weeklyTrend,
    required this.subjects,
    this.isLoading = false,
  });

  AnalyticsState copyWith({
    int? totalSolved,
    int? totalCorrect,
    int? totalIncorrect,
    int? mistakesRectified,
    int? streakDays,
    int? longestStreak,
    bool? practicedToday,
    double? overallAccuracy,
    List<int>? weeklyTrend,
    List<SubjectPerformance>? subjects,
    bool? isLoading,
  }) {
    return AnalyticsState(
      totalSolved: totalSolved ?? this.totalSolved,
      totalCorrect: totalCorrect ?? this.totalCorrect,
      totalIncorrect: totalIncorrect ?? this.totalIncorrect,
      mistakesRectified: mistakesRectified ?? this.mistakesRectified,
      streakDays: streakDays ?? this.streakDays,
      longestStreak: longestStreak ?? this.longestStreak,
      practicedToday: practicedToday ?? this.practicedToday,
      overallAccuracy: overallAccuracy ?? this.overallAccuracy,
      weeklyTrend: weeklyTrend ?? this.weeklyTrend,
      subjects: subjects ?? this.subjects,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class AnalyticsController extends Notifier<AnalyticsState> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static const List<Map<String, String>> _bcsSubjectMeta = [
    {
      'id': 'sub_bcs_bangla',
      'name': 'বাংলা ভাষা ও সাহিত্য',
      'nameEn': 'Bengali Language & Literature',
    },
    {
      'id': 'sub_bcs_english',
      'name': 'ইংরেজি ভাষা ও সাহিত্য',
      'nameEn': 'English Language & Literature',
    },
    {
      'id': 'sub_bcs_math',
      'name': 'গাণিতিক যুক্তি',
      'nameEn': 'Mathematical Reasoning',
    },
    {
      'id': 'sub_bcs_bd_affairs',
      'name': 'বাংলাদেশ বিষয়াবলি',
      'nameEn': 'Bangladesh Affairs',
    },
    {
      'id': 'sub_bcs_intl_affairs',
      'name': 'আন্তর্জাতিক বিষয়াবলি',
      'nameEn': 'International Affairs',
    },
    {
      'id': 'sub_bcs_science',
      'name': 'সাধারণ বিজ্ঞান',
      'nameEn': 'General Science',
    },
    {
      'id': 'sub_bcs_ict',
      'name': 'কম্পিউটার ও তথ্যপ্রযুক্তি',
      'nameEn': 'Computer & ICT',
    },
    {
      'id': 'sub_bcs_mental_ability',
      'name': 'মানসিক দক্ষতা',
      'nameEn': 'Mental Ability',
    },
    {
      'id': 'sub_bcs_geography',
      'name': 'ভূগোল, পরিবেশ ও দুর্যোগ',
      'nameEn': 'Geography & Environment',
    },
    {
      'id': 'sub_bcs_ethics',
      'name': 'নৈতিকতা, মূল্যবোধ ও সুশাসন',
      'nameEn': 'Ethics, Values & Governance',
    },
  ];

  static String _normalizeSubjectId(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    return raw.startsWith('subj_bcs_')
        ? raw.replaceFirst('subj_bcs_', 'sub_bcs_')
        : raw;
  }

  @override
  AnalyticsState build() {
    ref.watch(currentUserProvider);
    Future.microtask(() => refreshStats());
    return AnalyticsState(
      totalSolved: 0,
      totalCorrect: 0,
      totalIncorrect: 0,
      mistakesRectified: 0,
      streakDays: 0,
      longestStreak: 0,
      practicedToday: false,
      overallAccuracy: 0.0,
      weeklyTrend: const [0, 0, 0, 0, 0, 0, 0],
      subjects: _bcsSubjectMeta
          .map(
            (m) => SubjectPerformance(
              subjectId: m['id']!,
              name: m['name']!,
              nameEn: m['nameEn']!,
              solved: 0,
              correct: 0,
              accuracy: 0.0,
            ),
          )
          .toList(),
      isLoading: true,
    );
  }

  Future<void> refreshStats() async {
    final user = ref.read(currentUserProvider);
    if (user == null) {
      state = state.copyWith(isLoading: false);
      return;
    }

    try {
      final userDocFuture = _firestore.collection('users').doc(user.uid).get();
      final statsSnapFuture = _firestore
          .collection('users')
          .doc(user.uid)
          .collection('questionStats')
          .get();

      final userDoc = await userDocFuture;
      final statsSnap = await statsSnapFuture;

      final uData = userDoc.data() ?? {};
      final int storedStreak = (uData['currentStreak'] as num?)?.toInt() ?? 0;
      int longestStreak = (uData['longestStreak'] as num?)?.toInt() ?? 0;
      final lastPracticeRaw = uData['lastPracticeDate'];

      DateTime? lastDate;
      if (lastPracticeRaw is Timestamp) {
        lastDate = lastPracticeRaw.toDate().toUtc().add(const Duration(hours: 6));
      } else if (lastPracticeRaw is String) {
        lastDate = DateTime.tryParse(lastPracticeRaw);
      }

      // Canonical Bangladesh Standard Time (UTC+6)
      final bstNow = DateTime.now().toUtc().add(const Duration(hours: 6));
      final todayBst = DateTime.utc(bstNow.year, bstNow.month, bstNow.day);
      int effectiveStreak = 0;
      bool practicedToday = false;

      if (lastDate != null) {
        final lastDay = DateTime.utc(lastDate.year, lastDate.month, lastDate.day);
        final diffDays = todayBst.difference(lastDay).inDays;
        if (diffDays <= 0) {
          effectiveStreak = storedStreak;
          practicedToday = storedStreak > 0;
        } else if (diffDays == 1) {
          effectiveStreak = storedStreak;
          practicedToday = false;
        } else {
          effectiveStreak = 0;
          practicedToday = false;
        }
      }

      if (effectiveStreak > longestStreak) {
        longestStreak = effectiveStreak;
      }

      final int docTotalSolved =
          (uData['totalQuestionsAnswered'] as num?)?.toInt() ?? 0;
      final int docTotalCorrect = (uData['totalCorrect'] as num?)?.toInt() ?? 0;

      // Collect any legacy stats docs missing `subjectId` so we can resolve them in chunks
      final missingSubQIds = <String>[];
      for (final d in statsSnap.docs) {
        final data = d.data();
        final rawSub = data['subjectId'] as String?;
        if (rawSub == null || rawSub.isEmpty) {
          missingSubQIds.add(d.id);
        }
      }

      final Map<String, String> resolvedSubjectsByQId = {};
      for (int i = 0; i < missingSubQIds.length; i += 30) {
        final end = (i + 30 < missingSubQIds.length)
            ? i + 30
            : missingSubQIds.length;
        final chunk = missingSubQIds.sublist(i, end);
        try {
          final qSnap = await _firestore
              .collection('questions')
              .where(FieldPath.documentId, whereIn: chunk)
              .get();
          for (final qDoc in qSnap.docs) {
            final sub = _normalizeSubjectId(qDoc.data()['subjectId'] as String?);
            if (sub.isNotEmpty) {
              resolvedSubjectsByQId[qDoc.id] = sub;
            }
          }
        } catch (_) {}
      }

      int statSolved = 0;
      int statCorrect = 0;
      int rectifiedCount = 0;
      final List<int> weeklyCounts = [0, 0, 0, 0, 0, 0, 0]; // Mon..Sun
      final Map<String, ({int solved, int correct})> bySubject = {};

      for (final d in statsSnap.docs) {
        final data = d.data();
        final int rawCorrect = (data['correctCount'] as num?)?.toInt() ??
            (data['isCorrect'] == true ? 1 : 0);
        final int rawWrong = (data['wrongCount'] as num?)?.toInt() ??
            (data['incorrectCount'] as num?)?.toInt() ??
            (data['isCorrect'] == false ? 1 : 0);
        final int rawAttempts = (data['attempts'] as num?)?.toInt() ?? 0;
        final int attempts =
            rawAttempts > 0 ? rawAttempts : (rawCorrect + rawWrong);

        final wrongCount = rawWrong;
        final lastOutcome = data['lastOutcome'] as String? ?? '';

        statSolved += attempts;
        statCorrect += rawCorrect;
        if (wrongCount > 0 &&
            (lastOutcome == 'correct' || data['isCorrect'] == true)) {
          rectifiedCount++;
        }

        final subId = _normalizeSubjectId(
          (data['subjectId'] as String?) ?? resolvedSubjectsByQId[d.id],
        );
        if (subId.isNotEmpty && attempts > 0) {
          final prev = bySubject[subId] ?? (solved: 0, correct: 0);
          bySubject[subId] = (
            solved: prev.solved + attempts,
            correct: prev.correct + rawCorrect,
          );
        }

        final lastAttemptRaw = data['lastAttemptedAt'];
        DateTime? attemptDate;
        if (lastAttemptRaw is Timestamp) {
          attemptDate =
              lastAttemptRaw.toDate().toUtc().add(const Duration(hours: 6));
        } else if (lastAttemptRaw is String) {
          attemptDate = DateTime.tryParse(lastAttemptRaw);
        }
        if (attemptDate != null) {
          final attemptDay =
              DateTime.utc(attemptDate.year, attemptDate.month, attemptDate.day);
          final ageDays = todayBst.difference(attemptDay).inDays;
          if (ageDays >= 0 && ageDays < 7) {
            final weekdayIdx = (attemptDate.weekday - 1).clamp(0, 6);
            weeklyCounts[weekdayIdx] += 1;
          }
        }
      }

      final totalSolved =
          docTotalSolved >= statSolved ? docTotalSolved : statSolved;
      final totalCorrect =
          docTotalCorrect >= statCorrect ? docTotalCorrect : statCorrect;
      final totalIncorrect =
          (totalSolved - totalCorrect).clamp(0, totalSolved);
      final overallAccuracy =
          totalSolved > 0 ? (totalCorrect / totalSolved).clamp(0.0, 1.0) : 0.0;

      // Authentic per-subject performance computed solely from real attempts
      final List<SubjectPerformance> subjects = [];
      for (final meta in _bcsSubjectMeta) {
        final subId = meta['id']!;
        final bucket = bySubject[subId] ?? (solved: 0, correct: 0);
        final subSolved = bucket.solved;
        final subCorrect = bucket.correct.clamp(0, subSolved);
        final subAcc =
            subSolved > 0 ? (subCorrect / subSolved).clamp(0.0, 1.0) : 0.0;
        subjects.add(
          SubjectPerformance(
            subjectId: subId,
            name: meta['name']!,
            nameEn: meta['nameEn']!,
            solved: subSolved,
            correct: subCorrect,
            accuracy: subAcc,
          ),
        );
      }

      state = state.copyWith(
        totalSolved: totalSolved,
        totalCorrect: totalCorrect,
        totalIncorrect: totalIncorrect,
        mistakesRectified: rectifiedCount,
        streakDays: effectiveStreak,
        longestStreak: longestStreak,
        practicedToday: practicedToday,
        overallAccuracy: overallAccuracy,
        weeklyTrend: weeklyCounts,
        subjects: subjects,
        isLoading: false,
      );
    } catch (e) {
      debugPrint('Notice: Error loading analytics stats: $e');
      state = state.copyWith(isLoading: false);
    }
  }
}

final analyticsControllerProvider =
    NotifierProvider<AnalyticsController, AnalyticsState>(
        AnalyticsController.new);
