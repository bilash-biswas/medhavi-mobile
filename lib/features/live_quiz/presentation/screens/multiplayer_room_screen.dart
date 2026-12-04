import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:medhavi_mobile/core/components/katex_math_text.dart';
import 'package:medhavi_mobile/core/constants/app_colors.dart';
import 'package:medhavi_mobile/core/services/preferences_service.dart';
import 'package:medhavi_mobile/features/auth/presentation/controllers/auth_controller.dart';
import 'package:medhavi_mobile/features/live_quiz/data/datasources/live_room_remote_datasource.dart';
import 'package:medhavi_mobile/features/question_bank/domain/entities/question_entity.dart';
import 'package:medhavi_mobile/features/question_bank/presentation/controllers/question_bank_controller.dart';

class MultiplayerRoomScreen extends ConsumerStatefulWidget {
  final String roomId;

  const MultiplayerRoomScreen({super.key, required this.roomId});

  @override
  ConsumerState<MultiplayerRoomScreen> createState() =>
      _MultiplayerRoomScreenState();
}

class _MultiplayerRoomScreenState extends ConsumerState<MultiplayerRoomScreen> {
  List<QuestionEntity> _questions = [];
  bool _loadingQuestions = false;
  final Map<int, String> _answeredByIndex = {};
  int _remainingSeconds = 20;
  Timer? _tickTimer;
  int _trackedIndex = -1;

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  Future<void> _ensureQuestionsLoaded(List<String> ids) async {
    if (_questions.isNotEmpty || _loadingQuestions || ids.isEmpty) return;
    _loadingQuestions = true;
    try {
      final qDataSource = ref.read(questionRemoteDataSourceProvider);
      final loaded = await qDataSource.getQuestionsByIds(ids);
      if (mounted) {
        setState(() {
          _questions = loaded;
        });
      }
    } finally {
      _loadingQuestions = false;
    }
  }

  void _syncQuestionCountdown(LiveRoomData room) {
    if (room.status != 'in_progress') {
      _tickTimer?.cancel();
      return;
    }
    if (_trackedIndex != room.currentQuestionIndex) {
      _trackedIndex = room.currentQuestionIndex;
      _tickTimer?.cancel();
      final total = room.timePerQuestion;
      final startedAt = room.questionStartedAt ?? DateTime.now();
      int computeRemaining() {
        final elapsed = DateTime.now().difference(startedAt).inSeconds;
        return (total - elapsed).clamp(0, total);
      }

      _remainingSeconds = computeRemaining();
      _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {
          _remainingSeconds = computeRemaining();
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = ref.watch(currentUserProvider);
    final ds = ref.read(liveRoomRemoteDataSourceProvider);

    return Scaffold(
      backgroundColor:
          isDark ? AppColors.backgroundDark : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          'মাল্টিপ্লেয়ার লাইভ রুম',
          style: GoogleFonts.hindSiliguri(fontWeight: FontWeight.bold),
        ),
      ),
      body: StreamBuilder<LiveRoomData?>(
        stream: ds.streamRoom(widget.roomId),
        builder: (context, roomSnap) {
          if (roomSnap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final room = roomSnap.data;
          if (room == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.radio, size: 42, color: Colors.grey),
                    const SizedBox(height: 12),
                    Text(
                      'রুমটি পাওয়া যায়নি বা শেষ হয়ে গেছে।',
                      style: GoogleFonts.hindSiliguri(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => context.pop(),
                      child: const Text('ফিরে যান'),
                    ),
                  ],
                ),
              ),
            );
          }

          if (room.questionIds.isNotEmpty) {
            _ensureQuestionsLoaded(room.questionIds);
          }
          _syncQuestionCountdown(room);

          return StreamBuilder<List<LiveRoomPlayer>>(
            stream: ds.streamPlayers(widget.roomId),
            builder: (context, playersSnap) {
              final players = playersSnap.data ?? [];
              final isHost = user != null && user.uid == room.hostId;

              if (room.status == 'waiting') {
                return _buildWaitingLobby(context, room, players, isHost, isDark, ds);
              }
              if (room.status == 'completed' ||
                  room.currentQuestionIndex >= _questions.length && _questions.isNotEmpty) {
                return _buildCompletedPodium(context, players, isDark);
              }

              return _buildActiveQuestionView(
                context,
                room,
                players,
                user?.uid,
                isHost,
                isDark,
                ds,
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildWaitingLobby(
    BuildContext context,
    LiveRoomData room,
    List<LiveRoomPlayer> players,
    bool isHost,
    bool isDark,
    LiveRoomRemoteDataSource ds,
  ) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF4F46E5), Color(0xFF312E81)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: [
              Text(
                'রুম পিন (বন্ধুদের শেয়ার করুন)',
                style: GoogleFonts.hindSiliguri(
                  color: Colors.white70,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    room.code,
                    style: GoogleFonts.inter(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 4,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(LucideIcons.copy, color: Colors.white),
                    onPressed: () {
                      PreferencesService.selectionHaptic();
                      Clipboard.setData(ClipboardData(text: room.code));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('রুম পিন কপি করা হয়েছে')),
                      );
                    },
                  ),
                ],
              ),
              Text(
                'হোস্ট: ${room.hostName} • ${room.questionIds.length}টি প্রশ্ন',
                style: GoogleFonts.hindSiliguri(
                  color: Colors.white70,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'অংশগ্রহণকারী (${players.length}/${room.maxPlayers})',
          style: GoogleFonts.hindSiliguri(
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        for (final p in players)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.cardDark : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                  child: Text(
                    p.displayName.isNotEmpty ? p.displayName[0].toUpperCase() : 'C',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    p.displayName,
                    style: GoogleFonts.hindSiliguri(fontWeight: FontWeight.w600),
                  ),
                ),
                if (p.uid == room.hostId)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Host',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.amber,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 24),
        if (isHost)
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(LucideIcons.play),
              label: Text(
                'লাইভ কুইজ শুরু করুন',
                style: GoogleFonts.hindSiliguri(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () => ds.startRoom(room.id),
            ),
          )
        else
          Center(
            child: Text(
              'হোস্ট কুইজ শুরু করার জন্য অপেক্ষা করা হচ্ছে...',
              style: GoogleFonts.hindSiliguri(color: Colors.grey),
            ),
          ),
      ],
    );
  }

  Widget _buildActiveQuestionView(
    BuildContext context,
    LiveRoomData room,
    List<LiveRoomPlayer> players,
    String? uid,
    bool isHost,
    bool isDark,
    LiveRoomRemoteDataSource ds,
  ) {
    if (_questions.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final idx = room.currentQuestionIndex.clamp(0, _questions.length - 1);
    final q = _questions[idx];
    final selectedOpt = _answeredByIndex[idx];
    const bnLetters = ['ক', 'খ', 'গ', 'ঘ', 'ঙ'];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'প্রশ্ন ${idx + 1} / ${_questions.length}',
              style: GoogleFonts.hindSiliguri(
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: (_remainingSeconds <= 5 ? Colors.red : AppColors.primary)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$_remainingSeconds সেকেন্ড',
                style: GoogleFonts.hindSiliguri(
                  fontWeight: FontWeight.bold,
                  color: _remainingSeconds <= 5 ? Colors.red : AppColors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? AppColors.cardDark : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark ? AppColors.borderDark : AppColors.borderLight,
            ),
          ),
          child: KaTexMathText(
            text: q.question,
            style: GoogleFonts.hindSiliguri(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (int i = 0; i < q.options.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: selectedOpt != null || uid == null
                  ? null
                  : () async {
                      PreferencesService.lightHaptic();
                      setState(() {
                        _answeredByIndex[idx] = q.options[i].id;
                      });
                      final isCorrect = q.options[i].id == q.correctOptionId;
                      final ratio = room.timePerQuestion > 0
                          ? _remainingSeconds / room.timePerQuestion
                          : 0.5;
                      final pts = (500 + 500 * ratio).round().clamp(0, 1000);
                      await ds.submitAnswer(
                        roomId: room.id,
                        uid: uid,
                        questionIndex: idx,
                        optionId: q.options[i].id,
                        isCorrect: isCorrect,
                        pointsToAdd: pts,
                      );
                    },
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: selectedOpt == null
                      ? (isDark ? AppColors.cardDark : Colors.white)
                      : q.options[i].id == q.correctOptionId
                          ? AppColors.success.withValues(alpha: 0.14)
                          : (selectedOpt == q.options[i].id
                              ? Colors.red.withValues(alpha: 0.14)
                              : (isDark ? AppColors.cardDark : Colors.white)),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selectedOpt == q.options[i].id
                        ? AppColors.primary
                        : (isDark ? AppColors.borderDark : AppColors.borderLight),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      '${bnLetters[i % bnLetters.length]}. ',
                      style: GoogleFonts.hindSiliguri(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Expanded(
                      child: KaTexMathText(
                        text: q.options[i].text,
                        style: GoogleFonts.hindSiliguri(fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (isHost) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(LucideIcons.arrowRight, size: 18),
              label: Text(
                idx + 1 >= _questions.length
                    ? 'কুইজ শেষ করুন'
                    : 'পরবর্তী প্রশ্ন',
                style: GoogleFonts.hindSiliguri(fontWeight: FontWeight.bold),
              ),
              onPressed: () => ds.advanceQuestion(
                roomId: room.id,
                nextIndex: idx + 1,
                totalQuestions: _questions.length,
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Text(
          'লাইভ স্কোরবোর্ড',
          style: GoogleFonts.hindSiliguri(
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        for (int i = 0; i < players.length; i++)
          ListTile(
            dense: true,
            leading: Text('#${i + 1}', style: const TextStyle(fontWeight: FontWeight.bold)),
            title: Text(players[i].displayName),
            trailing: Text(
              '${players[i].score} pts',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCompletedPodium(
    BuildContext context,
    List<LiveRoomPlayer> players,
    bool isDark,
  ) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Icon(LucideIcons.trophy, size: 52, color: Colors.amber),
        const SizedBox(height: 10),
        Text(
          'লাইভ কুইজ সমাপ্ত!',
          textAlign: TextAlign.center,
          style: GoogleFonts.hindSiliguri(
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 20),
        for (int i = 0; i < players.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: isDark ? AppColors.cardDark : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
              ),
            ),
            child: Row(
              children: [
                Text(
                  '${i + 1}.',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    players[i].displayName,
                    style: GoogleFonts.hindSiliguri(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${players[i].score} pts',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 18),
        ElevatedButton(
          onPressed: () => context.pop(),
          child: const Text('কুইজ হাবে ফিরে যান'),
        ),
      ],
    );
  }
}
