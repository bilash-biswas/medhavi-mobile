import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/services/preferences_service.dart';
import '../controllers/live_quiz_controller.dart';
import '../../data/datasources/live_room_remote_datasource.dart';
import 'package:medhavi_mobile/features/auth/presentation/controllers/auth_controller.dart';
import 'package:medhavi_mobile/features/notifications/presentation/controllers/notifications_controller.dart';
import 'package:medhavi_mobile/features/analytics/presentation/controllers/analytics_controller.dart';

class LiveQuizHubScreen extends ConsumerStatefulWidget {
  const LiveQuizHubScreen({super.key});

  @override
  ConsumerState<LiveQuizHubScreen> createState() => _LiveQuizHubScreenState();
}

class _LiveQuizHubScreenState extends ConsumerState<LiveQuizHubScreen> {
  final TextEditingController _pinController = TextEditingController();
  bool _isBusy = false;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _handleHostRoom() async {
    var user = ref.read(currentUserProvider);
    user ??=
        await ref.read(authControllerProvider.notifier).ensureAuthenticated();
    if (user == null || user.isAnonymous) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('লাইভ রুম হোস্ট করতে অনুগ্রহ করে সাইন ইন করুন।'),
          ),
        );
      }
      return;
    }

    setState(() => _isBusy = true);
    try {
      final roomId =
          await ref.read(liveRoomRemoteDataSourceProvider).createRoom(
                hostId: user.uid,
                hostName: user.displayName ?? 'বিসিএস প্রার্থী',
              );
      if (mounted) {
        context.push('/live-quiz/room/$roomId');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('রুম তৈরি ব্যর্থ হয়েছে: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleJoinRoom() async {
    final code = _pinController.text.trim();
    if (code.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('সঠিক ৬-অক্ষরের রুম পিন লিখুন।')),
      );
      return;
    }

    var user = ref.read(currentUserProvider);
    user ??=
        await ref.read(authControllerProvider.notifier).ensureAuthenticated();
    if (user == null || user.isAnonymous) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('লাইভ রুমে যোগ দিতে অনুগ্রহ করে সাইন ইন করুন।'),
          ),
        );
      }
      return;
    }

    setState(() => _isBusy = true);
    try {
      final roomId =
          await ref.read(liveRoomRemoteDataSourceProvider).joinRoomByCode(
                code: code,
                uid: user.uid,
                displayName: user.displayName ?? 'বিসিএস প্রার্থী',
              );
      if (mounted) {
        context.push('/live-quiz/room/$roomId');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
          isDark ? AppColors.backgroundDark : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          AppStrings.tr(ref, 'live_quiz_title'),
          style: GoogleFonts.hindSiliguri(fontWeight: FontWeight.bold),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          PreferencesService.mediumHaptic();
          await Future.wait([
            ref.read(analyticsControllerProvider.notifier).refreshStats(),
            ref.read(notificationsControllerProvider.notifier).refresh(),
          ]);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Real-Time Multiplayer Quiz Room (Synced with Web liveRooms)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF4F46E5), Color(0xFF312E81)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.25),
                      blurRadius: 16,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.users,
                              size: 12, color: Colors.white),
                          SizedBox(width: 5),
                          Text(
                            'MULTIPLAYER ARENA • WEB SYNC',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'লাইভ কুইজ রুম (বন্ধুদের সাথে ব্যাটল)',
                      style: GoogleFonts.hindSiliguri(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'নতুন রুম তৈরি করে ৬-অক্ষরের পিন শেয়ার করুন অথবা পিন দিয়ে ওয়েব/মোবাইল রুমে সরাসরি যোগ দিন।',
                      style: GoogleFonts.hindSiliguri(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _pinController,
                            textCapitalization: TextCapitalization.characters,
                            maxLength: 8,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2,
                            ),
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: 'রুম পিন (যেমন: BCS892)',
                              hintStyle: TextStyle(
                                color: Colors.white.withValues(alpha: 0.65),
                                fontSize: 13,
                                letterSpacing: 0,
                              ),
                              filled: true,
                              fillColor: Colors.black.withValues(alpha: 0.25),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _isBusy ? null : _handleJoinRoom,
                          child: Text(
                            'যোগ দিন',
                            style: GoogleFonts.hindSiliguri(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(LucideIcons.plusCircle, size: 18),
                        label: Text(
                          _isBusy
                              ? 'রুম প্রস্তুত হচ্ছে...'
                              : 'নতুন লাইভ রুম হোস্ট করুন (১০ প্রশ্ন)',
                          style: GoogleFonts.hindSiliguri(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onPressed: _isBusy ? null : _handleHostRoom,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // 2. Solo Speed Drills & Model Tests
              Text(
                'দ্রুত কুইজ ও স্পিড ড্রিল (সোলো মডেল টেস্ট)',
                style: GoogleFonts.hindSiliguri(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),

              _QuizFormatCard(
                title: AppStrings.tr(ref, 'speed_drill'),
                subtitle:
                    '৫টি ভেরিফাইড বিসিএস প্রশ্ন • ৫ মিনিট • তাৎক্ষণিক সমাধান ও KaTeX ব্যাখ্যা',
                icon: LucideIcons.zap,
                badge: 'দ্রুত অনুশীলন',
                gradientColors: const [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                isDark: isDark,
                onTap: () {
                  ref
                      .read(liveQuizControllerProvider.notifier)
                      .startQuiz(durationSeconds: 300);
                  context.push('/live-quiz/exam');
                },
              ),
              const SizedBox(height: 12),

              _QuizFormatCard(
                title: 'গাণিতিক যুক্তি স্পিড চ্যালেঞ্জ',
                subtitle: '১০টি ভেরিফাইড গণিত ও বীজগণিত প্রশ্ন • ১০ মিনিট • KaTeX ক্যানভাস',
                icon: LucideIcons.binary,
                badge: 'গণিত স্পেশাল',
                gradientColors: const [Color(0xFF4F46E5), Color(0xFF3730A3)],
                isDark: isDark,
                onTap: () {
                  ref
                      .read(liveQuizControllerProvider.notifier)
                      .startQuiz(durationSeconds: 600, subjectId: 'sub_bcs_math');
                  context.push('/live-quiz/exam');
                },
              ),
              const SizedBox(height: 12),

              _QuizFormatCard(
                title: 'বাংলা সাহিত্য ও ব্যাকরণ চ্যালেঞ্জ',
                subtitle: '১০টি ভেরিফাইড বাংলা প্রশ্ন • ১২ মিনিট • নেগেটিভ মার্কিং সহ',
                icon: LucideIcons.bookMarked,
                badge: 'বাংলা স্পেশাল',
                gradientColors: const [Color(0xFF10B981), Color(0xFF047857)],
                isDark: isDark,
                onTap: () {
                  ref
                      .read(liveQuizControllerProvider.notifier)
                      .startQuiz(durationSeconds: 720, subjectId: 'sub_bcs_bangla');
                  context.push('/live-quiz/exam');
                },
              ),
              const SizedBox(height: 24),

              // 3. Quiz Rules Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.cardDark : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark ? AppColors.borderDark : AppColors.borderLight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(LucideIcons.shieldAlert,
                            color: Colors.amber, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          'বিসিএস লাইভ কুইজ নির্দেশিকা',
                          style: GoogleFonts.hindSiliguri(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '• সোলো স্পিড ড্রিলে প্রতিটি সঠিক উত্তরের জন্য +১ এবং ভুল উত্তরের জন্য -০.৫০ কাটা যাবে।\n'
                      '• মাল্টিপ্লেয়ার লাইভ রুমে সঠিক উত্তর ও গতির ভিত্তিতে প্রতি প্রশ্নে সর্বোচ্চ ১০০০ পয়েন্ট অর্জিত হয়।\n'
                      '• সময় শেষ হলে স্বয়ংক্রিয়ভাবে খাতা সাবমিট ও ফলাফল প্রদর্শিত হবে।',
                      style: GoogleFonts.hindSiliguri(
                        fontSize: 12,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuizFormatCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final String badge;
  final List<Color> gradientColors;
  final bool isDark;
  final VoidCallback onTap;

  const _QuizFormatCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.badge,
    required this.gradientColors,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: gradientColors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.hindSiliguri(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: gradientColors.first.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        badge,
                        style: GoogleFonts.hindSiliguri(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: gradientColors.first,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: GoogleFonts.hindSiliguri(
                    fontSize: 11,
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: gradientColors.first,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: onTap,
                    child: Text(
                      'শুরু করুন',
                      style: GoogleFonts.hindSiliguri(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
