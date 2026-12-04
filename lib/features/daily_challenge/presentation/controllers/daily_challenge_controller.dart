import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:medhavi_mobile/core/services/preferences_service.dart';
import 'package:medhavi_mobile/features/auth/presentation/controllers/auth_controller.dart';
import 'package:medhavi_mobile/features/question_bank/domain/entities/question_entity.dart';
import 'package:medhavi_mobile/features/daily_challenge/data/datasources/daily_challenge_remote_datasource.dart';

class DailyChallengeState {
  final bool isLoading;
  final String? errorMessage;
  final List<QuestionEntity> questions;
  final int currentIndex;
  final Map<String, String> selectedAnswers; // questionId -> optionId
  final bool isCompleted;
  final bool alreadyCompletedToday;
  final int durationSeconds;
  final int currentStreak;
  final int longestStreak;
  final String dateStr;
  final int? savedScore;

  const DailyChallengeState({
    this.isLoading = true,
    this.errorMessage,
    this.questions = const [],
    this.currentIndex = 0,
    this.selectedAnswers = const {},
    this.isCompleted = false,
    this.alreadyCompletedToday = false,
    this.durationSeconds = 0,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.dateStr = '',
    this.savedScore,
  });

  QuestionEntity? get currentQuestion =>
      questions.isNotEmpty && currentIndex < questions.length
          ? questions[currentIndex]
          : null;

  int get score {
    if (savedScore != null) return savedScore!;
    int total = 0;
    for (final q in questions) {
      if (selectedAnswers[q.id] == q.correctOptionId) {
        total++;
      }
    }
    return total;
  }

  DailyChallengeState copyWith({
    bool? isLoading,
    String? errorMessage,
    List<QuestionEntity>? questions,
    int? currentIndex,
    Map<String, String>? selectedAnswers,
    bool? isCompleted,
    bool? alreadyCompletedToday,
    int? durationSeconds,
    int? currentStreak,
    int? longestStreak,
    String? dateStr,
    int? savedScore,
  }) {
    return DailyChallengeState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      questions: questions ?? this.questions,
      currentIndex: currentIndex ?? this.currentIndex,
      selectedAnswers: selectedAnswers ?? this.selectedAnswers,
      isCompleted: isCompleted ?? this.isCompleted,
      alreadyCompletedToday:
          alreadyCompletedToday ?? this.alreadyCompletedToday,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      currentStreak: currentStreak ?? this.currentStreak,
      longestStreak: longestStreak ?? this.longestStreak,
      dateStr: dateStr ?? this.dateStr,
      savedScore: savedScore ?? this.savedScore,
    );
  }
}

final dailyChallengeControllerProvider =
    NotifierProvider<DailyChallengeController, DailyChallengeState>(
        DailyChallengeController.new);

class DailyChallengeController extends Notifier<DailyChallengeState> {
  Timer? _timer;

  DailyChallengeRemoteDataSource get _dataSource =>
      ref.read(dailyChallengeRemoteDataSourceProvider);

  String? get _userId => ref.read(currentUserProvider)?.uid;

  @override
  DailyChallengeState build() {
    ref.onDispose(() {
      _timer?.cancel();
    });
    Future.microtask(() => init());
    return const DailyChallengeState();
  }

  String _getTodayDateStr() {
    final bstNow = DateTime.now().toUtc().add(const Duration(hours: 6));
    return '${bstNow.year.toString().padLeft(4, '0')}-${bstNow.month.toString().padLeft(2, '0')}-${bstNow.day.toString().padLeft(2, '0')}';
  }

  Future<void> init() async {
    final dateStr = _getTodayDateStr();
    state = state.copyWith(isLoading: true, dateStr: dateStr);

    try {
      DailyAttemptData? attemptData;
      final uid = _userId;
      if (uid != null) {
        try {
          attemptData = await _dataSource.getTodayDailyAttempt(uid, dateStr);
        } catch (_) {}
      }

      final qs = await _dataSource.getTodayDailyQuestions(dateStr);
      final verifiedOnly = qs.where((q) => q.adminVerified).toList();
      final isDone = attemptData?.hasCompleted == true;

      state = state.copyWith(
        isLoading: false,
        questions: verifiedOnly,
        errorMessage: verifiedOnly.isEmpty
            ? 'আজকের দৈনিক চ্যালেঞ্জ লোড করা সম্ভব হয়নি। আবার চেষ্টা করুন।'
            : null,
        alreadyCompletedToday: isDone,
        isCompleted: isDone,
        savedScore: isDone ? attemptData?.score : null,
        durationSeconds: isDone ? (attemptData?.durationSeconds ?? 0) : 0,
        currentStreak: isDone ? (attemptData?.streakDays ?? 1) : 0,
        selectedAnswers: isDone ? (attemptData?.selectedAnswers ?? const {}) : const {},
      );

      if (!isDone && verifiedOnly.isNotEmpty) {
        _startTimer();
      }
    } catch (err) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'আজকের দৈনিক চ্যালেঞ্জ লোড করা সম্ভব হয়নি। আবার চেষ্টা করুন।',
      );
    }
  }

  void restartAsPractice() {
    _timer?.cancel();
    state = state.copyWith(
      isCompleted: false,
      currentIndex: 0,
      selectedAnswers: {},
      durationSeconds: 0,
      savedScore: null,
    );
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!state.isCompleted) {
        state = state.copyWith(durationSeconds: state.durationSeconds + 1);
      }
    });
  }

  void selectAnswer(String questionId, String optionId) {
    if (state.selectedAnswers.containsKey(questionId)) return; // already answered
    PreferencesService.lightHaptic();

    final nextAnswers = Map<String, String>.from(state.selectedAnswers);
    nextAnswers[questionId] = optionId;
    state = state.copyWith(selectedAnswers: nextAnswers);
  }

  void nextQuestion() {
    if (state.currentIndex < state.questions.length - 1) {
      PreferencesService.selectionHaptic();
      state = state.copyWith(currentIndex: state.currentIndex + 1);
    }
  }

  void previousQuestion() {
    if (state.currentIndex > 0) {
      PreferencesService.selectionHaptic();
      state = state.copyWith(currentIndex: state.currentIndex - 1);
    }
  }

  Future<void> finishChallenge() async {
    _timer?.cancel();
    state = state.copyWith(isCompleted: true);
    PreferencesService.mediumHaptic();

    // Prevent score/streak resubmission when reviewing via 'Practice Again'
    if (state.alreadyCompletedToday) {
      return;
    }

    final uid = _userId;
    if (uid == null) {
      return;
    }

    final answersList = state.questions.map((q) {
      final selected = state.selectedAnswers[q.id];
      final isCorrect = selected == q.correctOptionId;
      return {
        'questionId': q.id,
        'subjectId': q.subjectId,
        'selectedOptionId': selected,
        'correctOptionId': q.correctOptionId,
        'isCorrect': isCorrect,
      };
    }).toList();

    try {
      final res = await _dataSource.recordDailyAttempt(
        userId: uid,
        dateStr: state.dateStr,
        score: state.score,
        totalQuestions: state.questions.length,
        durationSeconds: state.durationSeconds,
        answers: answersList,
      );

      state = state.copyWith(
        alreadyCompletedToday: true,
        savedScore: state.score,
        currentStreak: (res['currentStreak'] as num?)?.toInt() ?? 1,
        longestStreak: (res['longestStreak'] as num?)?.toInt() ?? 1,
      );
    } catch (_) {
      // non-blocking
    }
  }
}
