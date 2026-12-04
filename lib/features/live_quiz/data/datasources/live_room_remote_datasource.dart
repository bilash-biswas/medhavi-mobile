import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:medhavi_mobile/features/question_bank/data/datasources/question_remote_datasource.dart';
import 'package:medhavi_mobile/features/question_bank/domain/entities/question_entity.dart';

final liveRoomRemoteDataSourceProvider =
    Provider<LiveRoomRemoteDataSource>((ref) {
  return LiveRoomRemoteDataSource(
    firestore: FirebaseFirestore.instance,
    questionDataSource: QuestionRemoteDataSourceImpl(),
  );
});

class LiveRoomPlayer {
  final String uid;
  final String displayName;
  final int score;

  const LiveRoomPlayer({
    required this.uid,
    required this.displayName,
    required this.score,
  });

  factory LiveRoomPlayer.fromMap(String id, Map<String, dynamic> map) {
    return LiveRoomPlayer(
      uid: id,
      displayName: map['displayName']?.toString() ?? 'প্রার্থী',
      score: (map['score'] as num?)?.toInt() ?? 0,
    );
  }
}

class LiveRoomData {
  final String id;
  final String code;
  final String hostId;
  final String hostName;
  final String examId;
  final String? subjectId;
  final List<String> questionIds;
  final int currentQuestionIndex;
  final String status; // 'waiting' | 'in_progress' | 'completed'
  final int timePerQuestion;
  final int playerCount;
  final int maxPlayers;
  final DateTime? questionStartedAt;

  const LiveRoomData({
    required this.id,
    required this.code,
    required this.hostId,
    required this.hostName,
    required this.examId,
    this.subjectId,
    required this.questionIds,
    required this.currentQuestionIndex,
    required this.status,
    required this.timePerQuestion,
    required this.playerCount,
    required this.maxPlayers,
    this.questionStartedAt,
  });

  factory LiveRoomData.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    final ts = d['questionStartedAt'];
    DateTime? startedAt;
    if (ts is Timestamp) startedAt = ts.toDate();

    return LiveRoomData(
      id: doc.id,
      code: d['code']?.toString() ?? '',
      hostId: d['hostId']?.toString() ?? '',
      hostName: d['hostName']?.toString() ?? 'Host',
      examId: d['examId']?.toString() ?? 'exam_bcs',
      subjectId: d['subjectId']?.toString(),
      questionIds: (d['questionIds'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      currentQuestionIndex: (d['currentQuestionIndex'] as num?)?.toInt() ?? 0,
      status: d['status']?.toString() ?? 'waiting',
      timePerQuestion: (d['timePerQuestion'] as num?)?.toInt() ?? 20,
      playerCount: (d['playerCount'] as num?)?.toInt() ?? 1,
      maxPlayers: (d['maxPlayers'] as num?)?.toInt() ?? 20,
      questionStartedAt: startedAt,
    );
  }
}

class LiveRoomRemoteDataSource {
  static const _codeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final FirebaseFirestore _firestore;
  final QuestionRemoteDataSource _questionDataSource;

  LiveRoomRemoteDataSource({
    required FirebaseFirestore firestore,
    required QuestionRemoteDataSource questionDataSource,
  })  : _firestore = firestore,
        _questionDataSource = questionDataSource;

  String _generateCode() {
    final rng = Random.secure();
    return List.generate(
      6,
      (_) => _codeChars[rng.nextInt(_codeChars.length)],
    ).join();
  }

  Future<String> createRoom({
    required String hostId,
    required String hostName,
    String examId = 'exam_bcs',
    String? subjectId,
    int count = 10,
    int timePerQuestion = 20,
  }) async {
    final res = await _questionDataSource.getQuestions(
      filters: QuestionFilterParams(
        examId: examId,
        subjectId: (subjectId != null && subjectId.isNotEmpty) ? subjectId : null,
      ),
      pageSize: 40,
    );

    final pool = List<QuestionEntity>.from(res.questions)
      ..retainWhere((q) => q.adminVerified)
      ..shuffle();
    final picked = pool.take(count).toList();

    if (picked.isEmpty) {
      throw StateError('রুম তৈরির জন্য পর্যাপ্ত ভেরিফাইড প্রশ্ন পাওয়া যায়নি।');
    }

    final roomRef = _firestore.collection('liveRooms').doc();
    final code = _generateCode();
    final nowTs = FieldValue.serverTimestamp();

    await roomRef.set({
      'code': code,
      'hostId': hostId,
      'hostName': hostName,
      'examId': examId,
      if (subjectId != null && subjectId.isNotEmpty) 'subjectId': subjectId,
      'questionIds': picked.map((q) => q.id).toList(),
      'currentQuestionIndex': 0,
      'status': 'waiting',
      'timePerQuestion': timePerQuestion,
      'playerCount': 1,
      'maxPlayers': 20,
      'createdAt': nowTs,
      'updatedAt': nowTs,
    });

    await roomRef.collection('players').doc(hostId).set({
      'uid': hostId,
      'displayName': hostName.isNotEmpty ? hostName : 'Host Candidate',
      'photoURL': null,
      'score': 0,
      'joinedAt': nowTs,
    });

    return roomRef.id;
  }

  Future<String> joinRoomByCode({
    required String code,
    required String uid,
    required String displayName,
  }) async {
    final cleanCode = code.trim().toUpperCase();
    final snap = await _firestore
        .collection('liveRooms')
        .where('code', isEqualTo: cleanCode)
        .where('status', whereIn: ['waiting', 'in_progress'])
        .limit(1)
        .get();

    if (snap.docs.isEmpty) {
      throw StateError('সক্রিয় লাইভ রুম খুঁজে পাওয়া যায়নি (পিন: $cleanCode)।');
    }

    final roomRef = snap.docs.first.reference;
    await _firestore.runTransaction((tx) async {
      final roomSnap = await tx.get(roomRef);
      if (!roomSnap.exists) {
        throw StateError('রুমটি আর সক্রিয় নেই।');
      }
      final roomData = roomSnap.data() ?? {};
      final status = roomData['status']?.toString() ?? 'waiting';
      if (status == 'completed') {
        throw StateError('এই রুমের কুইজ ইতিমধ্যে শেষ হয়েছে।');
      }

      final playerRef = roomRef.collection('players').doc(uid);
      final playerSnap = await tx.get(playerRef);
      if (!playerSnap.exists) {
        final currentCount = (roomData['playerCount'] as num?)?.toInt() ?? 0;
        final maxPlayers = (roomData['maxPlayers'] as num?)?.toInt() ?? 20;
        if (currentCount >= maxPlayers) {
          throw StateError('এই রুমটি পূর্ণ হয়ে গেছে।');
        }
        tx.set(playerRef, {
          'uid': uid,
          'displayName': displayName.isNotEmpty ? displayName : 'Candidate',
          'photoURL': null,
          'score': 0,
          'joinedAt': FieldValue.serverTimestamp(),
        });
        tx.update(roomRef, {
          'playerCount': currentCount + 1,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });

    return roomRef.id;
  }

  Stream<LiveRoomData?> streamRoom(String roomId) {
    return _firestore
        .collection('liveRooms')
        .doc(roomId)
        .snapshots()
        .map((snap) => snap.exists ? LiveRoomData.fromDoc(snap) : null);
  }

  Stream<List<LiveRoomPlayer>> streamPlayers(String roomId) {
    return _firestore
        .collection('liveRooms')
        .doc(roomId)
        .collection('players')
        .orderBy('score', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => LiveRoomPlayer.fromMap(d.id, d.data()))
              .toList(),
        );
  }

  Future<void> startRoom(String roomId) async {
    await _firestore.collection('liveRooms').doc(roomId).update({
      'status': 'in_progress',
      'currentQuestionIndex': 0,
      'questionStartedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> submitAnswer({
    required String roomId,
    required String uid,
    required int questionIndex,
    required String optionId,
    required bool isCorrect,
    required int pointsToAdd,
  }) async {
    final boundedPoints = isCorrect ? pointsToAdd.clamp(0, 1000) : 0;
    final roomRef = _firestore.collection('liveRooms').doc(roomId);
    final playerRef = roomRef.collection('players').doc(uid);

    await _firestore.runTransaction((tx) async {
      final playerSnap = await tx.get(playerRef);
      if (!playerSnap.exists) return;
      final data = playerSnap.data() ?? {};
      final prevIndex = (data['lastAnsweredQuestionIndex'] as num?)?.toInt();
      if (prevIndex == questionIndex) return;

      final currentScore = (data['score'] as num?)?.toInt() ?? 0;
      tx.update(playerRef, {
        'score': currentScore + boundedPoints,
        'lastAnsweredOptionId': optionId,
        'lastAnsweredQuestionIndex': questionIndex,
        'lastAnsweredCorrect': isCorrect,
        'lastAnsweredAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> advanceQuestion({
    required String roomId,
    required int nextIndex,
    required int totalQuestions,
  }) async {
    final roomRef = _firestore.collection('liveRooms').doc(roomId);
    if (nextIndex >= totalQuestions) {
      await roomRef.update({
        'status': 'completed',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      await roomRef.update({
        'currentQuestionIndex': nextIndex,
        'questionStartedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }
}
