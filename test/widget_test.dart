import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medhavi_mobile/core/components/google_sign_in_button.dart';
import 'package:medhavi_mobile/core/controllers/scroll_visibility_controller.dart';
import 'package:medhavi_mobile/core/utils/bengali_numeral_converter.dart';
import 'package:medhavi_mobile/core/localization/app_strings.dart';
import 'package:medhavi_mobile/features/auth/presentation/controllers/auth_controller.dart';
import 'package:medhavi_mobile/features/live_quiz/presentation/controllers/live_quiz_controller.dart';
import 'package:medhavi_mobile/features/question_bank/data/datasources/question_remote_datasource.dart';
import 'package:medhavi_mobile/features/question_bank/domain/entities/question_entity.dart';
import 'package:medhavi_mobile/features/practice/presentation/controllers/practice_session_controller.dart';
import 'package:medhavi_mobile/core/components/katex_math_text.dart';
import 'package:medhavi_mobile/core/services/preferences_service.dart';
import 'package:medhavi_mobile/features/daily_challenge/presentation/controllers/daily_challenge_controller.dart';
import 'package:medhavi_mobile/features/daily_challenge/data/datasources/daily_challenge_remote_datasource.dart';

void main() {
  group('BengaliNumeralConverter Tests', () {
    test('converts English digits to Bengali digits', () {
      expect(BengaliNumeralConverter.toBengaliNumber(0), '০');
      expect(BengaliNumeralConverter.toBengaliNumber(46), '৪৬');
      expect(BengaliNumeralConverter.toBengaliNumber(50), '৫০');
      expect(BengaliNumeralConverter.toBengaliNumber(5423), '৫,৪২৩');
    });

    test('converts BCS source tags to clean Bengali titles', () {
      expect(
        BengaliNumeralConverter.toBengaliBcsTitle('50th-bcs'),
        '৫০তম বিসিএস',
      );
      expect(
        BengaliNumeralConverter.toBengaliBcsTitle('46th-bcs'),
        '৪৬তম বিসিএস',
      );
      expect(
        BengaliNumeralConverter.toBengaliBcsTitle('42nd-bcs'),
        '৪২তম বিসিএস',
      );
      expect(
        BengaliNumeralConverter.toBengaliBcsTitle('39th-bcs-special'),
        '৩৯তম বিসিএস',
      );
    });
  });

  group('QuestionRemoteDataSource normalizeTag Tests', () {
    test('normalizes hyphenated batch tags to Firestore array-contains tags', () {
      expect(QuestionRemoteDataSourceImpl.normalizeTag('50th-bcs'), '50thbcs-bcs');
      expect(QuestionRemoteDataSourceImpl.normalizeTag('49th-bcs'), '49thbcs-bcs');
      expect(QuestionRemoteDataSourceImpl.normalizeTag('42nd-bcs'), '42ndbcs-bcs');
      expect(QuestionRemoteDataSourceImpl.normalizeTag('21st-bcs'), '21stbcs-bcs');
      expect(QuestionRemoteDataSourceImpl.normalizeTag('23rd-bcs'), '23rdbcs-bcs');
      expect(QuestionRemoteDataSourceImpl.normalizeTag('10th-bcs'), '10thbcs-bcs');
    });

    test('preserves already normalized or non-batch tags', () {
      expect(QuestionRemoteDataSourceImpl.normalizeTag('50thbcs-bcs'), '50thbcs-bcs');
      expect(QuestionRemoteDataSourceImpl.normalizeTag('bangla'), 'bangla');
      expect(QuestionRemoteDataSourceImpl.normalizeTag('bcs'), 'bcs');
      expect(QuestionRemoteDataSourceImpl.normalizeTag(null), isNull);
      expect(QuestionRemoteDataSourceImpl.normalizeTag(''), isNull);
    });
  });

  group('QuestionEntity Deserialization Tests', () {
    test('correctly deserializes Firestore document map', () {
      final mockData = {
        'text': r'যদি $a + b = 5$ এবং $a - b = 3$ হয়, তবে $a^2 - b^2$ এর মান কত?',
        'examId': 'exam_bcs',
        'subjectId': 'bcs_math',
        'difficulty': 'medium',
        'correctOptionId': 'opt_2',
        'explanation': r'আমরা জানি, $a^2 - b^2 = (a+b)(a-b) = 5 \times 3 = 15$',
        'source': '46th-bcs',
        'options': [
          {'id': 'opt_1', 'text': '10'},
          {'id': 'opt_2', 'text': '15'},
          {'id': 'opt_3', 'text': '20'},
          {'id': 'opt_4', 'text': '25'},
        ],
        'tags': ['46th-bcs', 'algebra'],
        'adminVerified': true,
      };

      final q = QuestionEntity.fromFirestore('q_test_1', mockData);

      expect(q.id, 'q_test_1');
      expect(q.text, contains(r'$a + b = 5$'));
      expect(q.correctOptionId, 'opt_2');
      expect(q.options.length, 4);
      expect(q.options[1].id, 'opt_2');
      expect(q.source, '46th-bcs');
      expect(q.adminVerified, isTrue);
    });
  });

  group('AuthResult Tests', () {
    test('creates successful and failed AuthResult instances', () {
      const successResult = AuthResult(success: true);
      expect(successResult.success, isTrue);
      expect(successResult.error, isNull);

      const errorResult = AuthResult(
        success: false,
        error: 'ইমেইল বা পাসওয়ার্ড সঠিক নয়।',
      );
      expect(errorResult.success, isFalse);
      expect(errorResult.error, 'ইমেইল বা পাসওয়ার্ড সঠিক নয়।');
    });
  });

  group('AppStrings Localization Tests', () {
    test('correctly looks up Bengali and English strings', () {
      expect(AppStrings.get('bn', 'app_name'), 'মেধাবী');
      expect(AppStrings.get('en', 'app_name'), 'Medhavi');
      expect(AppStrings.get('bn', 'nav_leaderboard'), 'লিডারবোর্ড');
      expect(AppStrings.get('en', 'nav_leaderboard'), 'Leaderboard');
      expect(AppStrings.get('bn', 'nav_analytics'), 'অ্যানালিটিক্স');
      expect(AppStrings.get('en', 'nav_analytics'), 'Analytics');
      expect(AppStrings.get('bn', 'nav_live_quiz'), 'লাইভ কুইজ');
      expect(AppStrings.get('en', 'nav_live_quiz'), 'Live Quiz');
      expect(AppStrings.get('bn', 'continue_with_google'), 'Google দিয়ে চালিয়ে যান');
      expect(AppStrings.get('en', 'continue_with_google'), 'Continue with Google');
      expect(AppStrings.get('bn', 'sign_up_google'), 'Google দিয়ে সাইন-আপ করুন');
      expect(AppStrings.get('en', 'sign_up_google'), 'Sign up with Google');
    });
  });

  group('LiveQuiz Scoring Tests', () {
    test('calculates score with -0.50 negative marking', () {
      const q1 = QuestionEntity(
        id: 'q1',
        examId: 'exam_bcs',
        subjectId: 'sub_bcs_bangla',
        question: 'প্রশ্ন ১',
        options: [
          QuestionOption(id: 'a', text: 'অপশন ক'),
          QuestionOption(id: 'b', text: 'অপশন খ'),
        ],
        correctOptionId: 'a',
        explanation: 'ব্যাখ্যা',
      );
      const q2 = QuestionEntity(
        id: 'q2',
        examId: 'exam_bcs',
        subjectId: 'sub_bcs_bangla',
        question: 'প্রশ্ন ২',
        options: [
          QuestionOption(id: 'a', text: 'অপশন ক'),
          QuestionOption(id: 'b', text: 'অপশন খ'),
        ],
        correctOptionId: 'a',
        explanation: 'ব্যাখ্যা',
      );

      // User answered q1 correctly ('a') and q2 wrongly ('b')
      const state = LiveQuizState(
        questions: [q1, q2],
        selectedAnswers: {'q1': 'a', 'q2': 'b'},
        timeRemainingSeconds: 200,
        totalTimeSeconds: 300,
      );

      expect(state.correctCount, 1);
      expect(state.incorrectCount, 1);
      expect(state.unattemptedCount, 0);
      // 1 correct (+1) - 1 wrong (-0.50) = 0.50 marks
      expect(state.totalScore, 0.50);
    });
  });

  group('GoogleSignInButton Widget Tests', () {
    testWidgets('renders button with localized text and triggers callback',
        (tester) async {
      bool tapped = false;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: GoogleSignInButton(
                onPressed: () => tapped = true,
                customText: 'Google দিয়ে চালিয়ে যান',
              ),
            ),
          ),
        ),
      );

      expect(find.text('Google দিয়ে চালিয়ে যান'), findsOneWidget);
      await tester.tap(find.byType(GoogleSignInButton));
      expect(tapped, isTrue);
    });

    testWidgets('displays CircularProgressIndicator when isLoading is true',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: GoogleSignInButton(
                onPressed: () {},
                isLoading: true,
              ),
            ),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });

  group('Auth Guard Redirect Logic Tests', () {
    String? checkRedirect({
      required bool isLoggedIn,
      required String location,
    }) {
      final isSplash = location == '/splash';
      final isOnboarding = location == '/onboarding';
      final isAuthRoute = location == '/login' || location == '/register';

      if (isSplash || isOnboarding) {
        return null;
      }

      if (!isLoggedIn) {
        return isAuthRoute ? null : '/login';
      }

      if (isAuthRoute) {
        return '/';
      }

      return null;
    }

    test('unauthenticated user is blocked and redirected to /login for all protected screens', () {
      expect(checkRedirect(isLoggedIn: false, location: '/'), '/login');
      expect(checkRedirect(isLoggedIn: false, location: '/question-bank'), '/login');
      expect(checkRedirect(isLoggedIn: false, location: '/practice'), '/login');
      expect(checkRedirect(isLoggedIn: false, location: '/mistakes'), '/login');
      expect(checkRedirect(isLoggedIn: false, location: '/bookmarks'), '/login');
      expect(checkRedirect(isLoggedIn: false, location: '/leaderboard'), '/login');
      expect(checkRedirect(isLoggedIn: false, location: '/analytics'), '/login');
      expect(checkRedirect(isLoggedIn: false, location: '/live-quiz'), '/login');
      expect(checkRedirect(isLoggedIn: false, location: '/profile'), '/login');
      expect(checkRedirect(isLoggedIn: false, location: '/settings'), '/login');
    });

    test('unauthenticated user can access login, register, splash and onboarding', () {
      expect(checkRedirect(isLoggedIn: false, location: '/splash'), isNull);
      expect(checkRedirect(isLoggedIn: false, location: '/onboarding'), isNull);
      expect(checkRedirect(isLoggedIn: false, location: '/login'), isNull);
      expect(checkRedirect(isLoggedIn: false, location: '/register'), isNull);
    });

    test('authenticated user can access protected screens and is redirected away from login/register', () {
      expect(checkRedirect(isLoggedIn: true, location: '/'), isNull);
      expect(checkRedirect(isLoggedIn: true, location: '/question-bank'), isNull);
      expect(checkRedirect(isLoggedIn: true, location: '/login'), '/');
      expect(checkRedirect(isLoggedIn: true, location: '/register'), '/');
    });
  });

  group('ScrollVisibilityController Tests', () {
    test('defaults to visible (true) and toggles state correctly', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(scrollVisibilityProvider), isTrue);

      container.read(scrollVisibilityProvider.notifier).hide();
      expect(container.read(scrollVisibilityProvider), isFalse);

      container.read(scrollVisibilityProvider.notifier).show();
      expect(container.read(scrollVisibilityProvider), isTrue);
    });
  });

  group('PracticeSessionState Tests', () {
    test('calculates correct, incorrect, and net score with -0.50 negative marking', () {
      const q1 = QuestionEntity(
        id: 'pq1',
        examId: 'exam_bcs',
        subjectId: 'sub_bcs_bangla',
        question: 'চর্্যাপদ কে আবিষ্কার করেন?',
        options: [
          QuestionOption(id: 'opt_1', text: 'হরপ্রসাদ শাস্ত্রী'),
          QuestionOption(id: 'opt_2', text: 'সুনীতিকুমার চট্টোপাধ্যায়'),
        ],
        correctOptionId: 'opt_1',
        explanation: 'হরপ্রসাদ শাস্ত্রী ১৯০৭ সালে নেপালের রাজদরবারের রয়েল লাইব্রেরি থেকে চর্যাপদ আবিষ্কার করেন।',
      );

      const q2 = QuestionEntity(
        id: 'pq2',
        examId: 'exam_bcs',
        subjectId: 'sub_bcs_bangla',
        question: 'বাংলা সাহিত্যের আদি নিদর্শন কোনটি?',
        options: [
          QuestionOption(id: 'opt_a', text: 'চর্যাপদ'),
          QuestionOption(id: 'opt_b', text: 'শ্রীকৃষ্ণকীর্তন'),
        ],
        correctOptionId: 'opt_a',
        explanation: 'চর্যাপদ বাংলা ভাষার প্রাচীনতম কাব্য তথা গান সংকলন।',
      );

      const q3 = QuestionEntity(
        id: 'pq3',
        examId: 'exam_bcs',
        subjectId: 'sub_bcs_bangla',
        question: 'চর্যাপদের পদকর্তা কতজন?',
        options: [
          QuestionOption(id: 'opt_x', text: '২৪ জন'),
          QuestionOption(id: 'opt_y', text: '২৩ জন'),
        ],
        correctOptionId: 'opt_y',
        explanation: 'চর্যাপদের মোট পদকর্তা ২৪ জন মতান্তরে ২৩ জন।',
      );

      // User answered pq1 correctly, pq2 wrongly, and left pq3 unattempted
      const session = PracticeSessionState(
        title: 'বাংলা অনুশীলন',
        questions: [q1, q2, q3],
        selectedAnswers: {'pq1': 'opt_1', 'pq2': 'opt_b'},
        mode: PracticeMode.exam,
      );

      expect(session.correctCount, 1);
      expect(session.incorrectCount, 1);
      expect(session.unattemptedCount, 1);
      // 1 correct (+1.0) - 1 wrong (-0.5) = 0.50 marks
      expect(session.totalScore, 0.50);
      expect(session.accuracyPercentage, 50);
    });
  });

  group('PreferencesService, KaTexMathText & DailyChallenge Parity Tests', () {
    test('formats target BCS batch labels consistently in Bangla and English', () {
      expect(PreferencesService.formatTargetBatchBn('47th-bcs'), '৪৭তম বিসিএস ক্যাডার');
      expect(PreferencesService.formatTargetBatchBn('50th-bcs'), '৫০তম বিসিএস ক্যাডার');
      expect(PreferencesService.formatTargetBatchEn('48th-bcs'), '48th BCS Cadre Aspirant');
    });

    test('normalizes LaTeX math inputs without breaking commands like neq or double escapes', () {
      expect(
        KaTexMathText.normalizeMathInput(r'যদি $x \neq y$ হয়\nতাহলে \sin{gular}'),
        "যদি \$x \\neq y\$ হয়\nতাহলে singular",
      );
      expect(
        KaTexMathText.normalizeMathInput(r'90^\circ C তাপমাত্রা'),
        '90°C তাপমাত্রা',
      );
    });

    test('preserves saved official Daily Challenge score when savedScore is present', () {
      const state = DailyChallengeState(
        isLoading: false,
        alreadyCompletedToday: true,
        isCompleted: true,
        savedScore: 4,
        questions: [],
        selectedAnswers: {},
      );
      expect(state.score, 4);
    });

    test('rejects scraped Live MCQ placeholder explanations and unverified daily questions', () {
      const placeholderQ = QuestionEntity(
        id: 'bcs_10thbcs_017',
        examId: 'exam_bcs',
        subjectId: 'sub_bcs_bangla',
        question: '‘আনারস’ এবং ‘চাবি’ শব্দ দুটি বাংলা ভাষা গ্রহণ করেছে -',
        options: [
          QuestionOption(id: 'a', text: 'দেশী ভাষা থেকে'),
          QuestionOption(id: 'c', text: 'পর্তুগিজ ভাষা থেকে'),
        ],
        correctOptionId: 'c',
        explanation:
            'এই প্রশ্ন সহ কয়েক লাখ প্রশ্নের অথেনটিক ব্যাখ্যা দেখতে Live MCQ অ্যাপ ইন্সটল করুন।',
        adminVerified: true,
      );
      const validQ = QuestionEntity(
        id: 'bcs_46thbcs_4601',
        examId: 'exam_bcs',
        subjectId: 'sub_bcs_bangla',
        question: 'চর্যাপদ কত সালে আবিষ্কৃত হয়?',
        options: [
          QuestionOption(id: 'a', text: '১৯০৭ সালে'),
          QuestionOption(id: 'b', text: '১৯০৯ সালে'),
        ],
        correctOptionId: 'a',
        explanation:
            'মহামহোপাধ্যায় হরপ্রসাদ শাস্ত্রী ১৯০৭ সালে নেপালের রাজদরবারের রয়েল লাইব্রেরি থেকে চর্যাপদের মূল পুঁথি আবিষ্কার করেন।',
        adminVerified: true,
      );

      expect(
        DailyChallengeRemoteDataSourceImpl.isEligibleDailyQuestion(placeholderQ),
        isFalse,
      );
      expect(
        DailyChallengeRemoteDataSourceImpl.isEligibleDailyQuestion(validQ),
        isTrue,
      );
      expect(
        DailyChallengeRemoteDataSourceImpl.getDateSeed('2026-12-09'),
        1162619050,
      );
      final batches = {
        for (int i = 0; i < 5; i++)
          DailyChallengeRemoteDataSourceImpl.getDailyBatchTagForPillar('2026-12-09', i),
      };
      expect(batches.length, 5);
    });
  });
}
