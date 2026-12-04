import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../domain/entities/question_entity.dart';

class PaginatedQuestionsResult {
  final List<QuestionEntity> questions;
  final DocumentSnapshot? lastDoc;
  final bool hasMore;

  const PaginatedQuestionsResult({
    required this.questions,
    this.lastDoc,
    required this.hasMore,
  });
}

class QuestionFilterParams {
  final String? examId;
  final String? subjectId;
  final String? difficulty;
  final String? tag;
  final String? searchQuery;

  const QuestionFilterParams({
    this.examId = 'exam_bcs',
    this.subjectId,
    this.difficulty,
    this.tag,
    this.searchQuery,
  });
}

abstract class QuestionRemoteDataSource {
  Future<PaginatedQuestionsResult> getQuestions({
    QuestionFilterParams filters = const QuestionFilterParams(),
    int pageSize = 20,
    DocumentSnapshot? lastDocSnap,
  });

  Future<List<QuestionEntity>> getQuestionsByIds(List<String> ids);
  Future<List<Map<String, dynamic>>> getSubjects({String examId = 'exam_bcs'});
  Future<int> getQuestionCount(QuestionFilterParams filters);
  Future<int> getTotalVerifiedQuestionCount({String examId = 'exam_bcs'});
  Future<Map<String, int>> getSubjectQuestionCounts({
    String examId = 'exam_bcs',
    String? batchTag,
  });
  Future<Map<String, int>> getBatchQuestionCounts({
    String examId = 'exam_bcs',
    required List<String> batchTags,
    bool allowQueryFallback = false,
  });
}

class QuestionRemoteDataSourceImpl implements QuestionRemoteDataSource {
  static const String offlineBoxName = 'medhavi_offline_qbank';
  static const String _counterCacheKey = 'sys_counters_q_stats';
  static const int _counterTtlMs = 10 * 60 * 1000;

  final FirebaseFirestore _firestore;

  QuestionRemoteDataSourceImpl({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _questionsCol =>
      _firestore.collection('questions');

  static Box? _getOfflineBoxIfOpen() {
    if (Hive.isBoxOpen(offlineBoxName)) {
      return Hive.box(offlineBoxName);
    }
    return null;
  }

  static Future<void> clearOfflineCache() async {
    try {
      final box = Hive.isBoxOpen(offlineBoxName)
          ? Hive.box(offlineBoxName)
          : await Hive.openBox(offlineBoxName);
      await box.clear();
    } catch (e) {
      debugPrint('Notice: Failed clearing offline cache: $e');
    }
  }

  static const List<Map<String, dynamic>> _defaultBcsSubjects = [
    {
      'id': 'sub_bcs_bangla',
      'name': 'বাংলা ভাষা ও সাহিত্য',
      'nameEn': 'Bengali Language & Literature',
      'slug': 'bangla',
      'order': 1,
    },
    {
      'id': 'sub_bcs_english',
      'name': 'English Language & Literature',
      'nameEn': 'English Language & Literature',
      'slug': 'english',
      'order': 2,
    },
    {
      'id': 'sub_bcs_math',
      'name': 'গাণিতিক যুক্তি (Mathematics)',
      'nameEn': 'Mathematical Reasoning',
      'slug': 'math',
      'order': 3,
    },
    {
      'id': 'sub_bcs_bd_affairs',
      'name': 'বাংলাদেশ বিষয়াবলি',
      'nameEn': 'Bangladesh Affairs',
      'slug': 'bangladesh-affairs',
      'order': 4,
    },
    {
      'id': 'sub_bcs_intl_affairs',
      'name': 'আন্তর্জাতিক বিষয়াবলি',
      'nameEn': 'International Affairs',
      'slug': 'international-affairs',
      'order': 5,
    },
    {
      'id': 'sub_bcs_science',
      'name': 'সাধারণ বিজ্ঞান',
      'nameEn': 'General Science',
      'slug': 'general-science',
      'order': 6,
    },
    {
      'id': 'sub_bcs_ict',
      'name': 'তথ্য ও যোগাযোগ প্রযুক্তি (ICT)',
      'nameEn': 'Computer & ICT',
      'slug': 'ict',
      'order': 7,
    },
    {
      'id': 'sub_bcs_mental_ability',
      'name': 'মানসিক দক্ষতা',
      'nameEn': 'Mental Ability',
      'slug': 'mental-ability',
      'order': 8,
    },
    {
      'id': 'sub_bcs_geography',
      'name': 'ভূগোল, পরিবেশ ও দুর্যোগ ব্যবস্থাপনা',
      'nameEn': 'Geography & Environment',
      'slug': 'geography',
      'order': 9,
    },
    {
      'id': 'sub_bcs_ethics',
      'name': 'নৈতিকতা, মূল্যবোধ ও সুশাসন',
      'nameEn': 'Ethics, Values & Governance',
      'slug': 'ethics',
      'order': 10,
    },
  ];

  /// Normalizes batch and subject tags to match all Firestore tag variations
  static List<String> getTagVariants(String rawTag) {
    final tag = rawTag.toLowerCase().trim();
    final match = RegExp(r'^#?(\d+(?:st|nd|rd|th))-?bcs$').firstMatch(tag);
    if (match != null) {
      final prefix = match.group(1)!;
      return [
        '$prefix-bcs',
        '${prefix}bcs',
        '${prefix}bcs-bcs',
        '#$prefix-bcs',
        '#${prefix}bcs',
        '#${prefix}bcs-bcs',
      ];
    }
    return [tag, '#$tag'];
  }

  /// Legacy helper for unit tests and backwards compatibility
  static String? normalizeTag(String? rawTag) {
    if (rawTag == null || rawTag.trim().isEmpty) return null;
    final tag = rawTag.toLowerCase().trim();
    final match = RegExp(r'^(\d+(?:st|nd|rd|th))-bcs$').firstMatch(tag);
    if (match != null) {
      return '${match.group(1)}bcs-bcs';
    }
    return tag;
  }

  Future<Map<String, dynamic>?> _getSystemQuestionStatsCounter({
    bool forceRefresh = false,
  }) async {
    final box = _getOfflineBoxIfOpen();
    if (!forceRefresh && box != null) {
      try {
        final raw = box.get(_counterCacheKey);
        if (raw is String && raw.isNotEmpty) {
          final wrapper = jsonDecode(raw) as Map<String, dynamic>;
          final ts = (wrapper['ts'] as num?)?.toInt() ?? 0;
          if (DateTime.now().millisecondsSinceEpoch - ts < _counterTtlMs) {
            return wrapper['data'] as Map<String, dynamic>?;
          }
        }
      } catch (_) {}
    }

    try {
      final snap = await _firestore
          .collection('system_counters')
          .doc('question_stats')
          .get();
      if (snap.exists && snap.data() != null) {
        final data = snap.data()!;
        if (box != null) {
          final safeData = Map<String, dynamic>.from(data)
            ..remove('updatedAt');
          box
              .put(
                _counterCacheKey,
                jsonEncode({
                  'ts': DateTime.now().millisecondsSinceEpoch,
                  'data': safeData,
                }),
              )
              .catchError((_) {});
        }
        return data;
      }
    } catch (e) {
      debugPrint('Notice: Could not read system_counters/question_stats: $e');
      if (box != null) {
        try {
          final raw = box.get(_counterCacheKey);
          if (raw is String && raw.isNotEmpty) {
            final wrapper = jsonDecode(raw) as Map<String, dynamic>;
            return wrapper['data'] as Map<String, dynamic>?;
          }
        } catch (_) {}
      }
    }
    return null;
  }

  @override
  Future<PaginatedQuestionsResult> getQuestions({
    QuestionFilterParams filters = const QuestionFilterParams(),
    int pageSize = 20,
    DocumentSnapshot? lastDocSnap,
  }) async {
    final cacheKey =
        'qpage_${filters.examId ?? ''}_${filters.subjectId ?? ''}_${filters.difficulty ?? ''}_${filters.tag ?? ''}_$pageSize';
    final box = _getOfflineBoxIfOpen();

    Query<Map<String, dynamic>> buildBaseQuery({required bool includeOrderBy}) {
      Query<Map<String, dynamic>> q = _questionsCol;

      if (filters.examId != null && filters.examId!.isNotEmpty) {
        q = q.where('examId', isEqualTo: filters.examId);
      }

      if (filters.subjectId != null &&
          filters.subjectId!.isNotEmpty &&
          filters.subjectId != 'all') {
        if (filters.subjectId!.startsWith('sub_bcs_') ||
            filters.subjectId!.startsWith('subj_bcs_')) {
          final coreSlug =
              filters.subjectId!.replaceFirst(RegExp(r'^subj?_bcs_'), '');
          q = q.where('subjectId',
              whereIn: ['sub_bcs_$coreSlug', 'subj_bcs_$coreSlug']);
        } else {
          q = q.where('subjectId', isEqualTo: filters.subjectId);
        }
      }

      if (filters.difficulty != null &&
          filters.difficulty!.isNotEmpty &&
          filters.difficulty != 'all') {
        q = q.where('difficulty', isEqualTo: filters.difficulty);
      }

      if (filters.tag != null && filters.tag!.isNotEmpty) {
        final variants = getTagVariants(filters.tag!);
        q = q.where('tags', arrayContainsAny: variants);
      }

      q = q.where('status', isEqualTo: 'published');
      q = q.where('adminVerified', isEqualTo: true);

      if (includeOrderBy) {
        q = q.orderBy('createdAt', descending: true);
      }

      if (lastDocSnap != null) {
        q = q.startAfterDocument(lastDocSnap);
      }

      q = q.limit(pageSize + 1);
      return q;
    }

    try {
      QuerySnapshot<Map<String, dynamic>> snapshot;
      try {
        snapshot = await buildBaseQuery(includeOrderBy: true).get();
      } catch (e) {
        debugPrint(
            'Notice: Composite index fallback in getQuestions ($e)');
        snapshot = await buildBaseQuery(includeOrderBy: false).get();
      }

      final docs = snapshot.docs;
      final hasMore = docs.length > pageSize;
      final contentDocs = hasMore ? docs.sublist(0, pageSize) : docs;
      final lastDoc = contentDocs.isNotEmpty ? contentDocs.last : null;

      final questions = contentDocs
          .map((docSnap) =>
              QuestionEntity.fromFirestore(docSnap.id, docSnap.data()))
          .where((q) => q.adminVerified)
          .toList();

      // Cache page 1 offline in Hive for zero-latency / offline study
      if (lastDocSnap == null && box != null && questions.isNotEmpty) {
        final serialized = jsonEncode(
          questions.map((q) => {'id': q.id, ...q.toMap()}).toList(),
        );
        box.put(cacheKey, serialized).catchError((_) {});
        for (final q in questions) {
          box
              .put('q_${q.id}', jsonEncode({'id': q.id, ...q.toMap()}))
              .catchError((_) {});
        }
      }

      return PaginatedQuestionsResult(
        questions: questions,
        lastDoc: lastDoc,
        hasMore: hasMore,
      );
    } catch (e) {
      if (lastDocSnap == null && box != null) {
        final cachedRaw = box.get(cacheKey);
        if (cachedRaw is String && cachedRaw.isNotEmpty) {
          try {
            final list = jsonDecode(cachedRaw) as List<dynamic>;
            final offlineQuestions = list
                .map((m) {
                  final map = Map<String, dynamic>.from(m as Map);
                  final id = map['id']?.toString() ?? '';
                  return QuestionEntity.fromFirestore(id, map);
                })
                .where((q) => q.adminVerified)
                .toList();
            return PaginatedQuestionsResult(
              questions: offlineQuestions,
              lastDoc: null,
              hasMore: false,
            );
          } catch (_) {}
        }
      }
      rethrow;
    }
  }

  @override
  Future<List<QuestionEntity>> getQuestionsByIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    final box = _getOfflineBoxIfOpen();
    final Map<String, QuestionEntity> idMap = {};
    final List<String> missingIds = [];

    for (final id in ids.toSet()) {
      if (box != null) {
        final raw = box.get('q_$id');
        if (raw is String && raw.isNotEmpty) {
          try {
            final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
            idMap[id] = QuestionEntity.fromFirestore(id, map);
            continue;
          } catch (_) {}
        }
      }
      missingIds.add(id);
    }

    const int batchSize = 30;
    for (int i = 0; i < missingIds.length; i += batchSize) {
      final end =
          (i + batchSize < missingIds.length) ? i + batchSize : missingIds.length;
      final chunk = missingIds.sublist(i, end);

      try {
        final snapshot = await _questionsCol
            .where(FieldPath.documentId, whereIn: chunk)
            .get();

        for (final doc in snapshot.docs) {
          final q = QuestionEntity.fromFirestore(doc.id, doc.data());
          idMap[doc.id] = q;
          if (box != null) {
            box
                .put('q_${q.id}', jsonEncode({'id': q.id, ...q.toMap()}))
                .catchError((_) {});
          }
        }
      } catch (_) {
        // Resilient per-doc fallback so one restricted doc never breaks a full batch
        await Future.wait(chunk.map((singleId) async {
          try {
            final snap = await _questionsCol.doc(singleId).get();
            if (snap.exists && snap.data() != null) {
              final q = QuestionEntity.fromFirestore(snap.id, snap.data()!);
              idMap[snap.id] = q;
              if (box != null) {
                box
                    .put('q_${q.id}', jsonEncode({'id': q.id, ...q.toMap()}))
                    .catchError((_) {});
              }
            }
          } catch (_) {}
        }));
      }
    }

    return ids
        .where((id) => idMap.containsKey(id) && idMap[id]!.adminVerified)
        .map((id) => idMap[id]!)
        .toList();
  }

  @override
  Future<List<Map<String, dynamic>>> getSubjects({
    String examId = 'exam_bcs',
  }) async {
    final box = _getOfflineBoxIfOpen();
    final cacheKey = 'subjects_$examId';

    try {
      final snapshot = await _firestore
          .collection('subjects')
          .where('examId', isEqualTo: examId)
          .get();

      final list = snapshot.docs.map((d) {
        final data = d.data();
        return {
          'id': d.id,
          'name': data['name'] ?? '',
          'nameEn': data['nameEn'] ?? '',
          'slug': data['slug'] ?? '',
          'order': data['order'] ?? 0,
        };
      }).toList()
        ..sort((a, b) => (a['order'] as int).compareTo(b['order'] as int));

      if (list.isNotEmpty) {
        box?.put(cacheKey, jsonEncode(list)).catchError((_) {});
        return list;
      }
    } catch (e) {
      debugPrint('Notice: Error loading subjects from Firestore: $e');
      if (box != null) {
        final raw = box.get(cacheKey);
        if (raw is String && raw.isNotEmpty) {
          try {
            return (jsonDecode(raw) as List<dynamic>)
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          } catch (_) {}
        }
      }
    }

    return _defaultBcsSubjects;
  }

  Query<Map<String, dynamic>> _buildCountQuery(QuestionFilterParams filters) {
    Query<Map<String, dynamic>> q = _questionsCol;

    if (filters.examId != null && filters.examId!.isNotEmpty) {
      q = q.where('examId', isEqualTo: filters.examId);
    }

    if (filters.subjectId != null &&
        filters.subjectId!.isNotEmpty &&
        filters.subjectId != 'all') {
      if (filters.subjectId!.startsWith('sub_bcs_') ||
          filters.subjectId!.startsWith('subj_bcs_')) {
        final coreSlug =
            filters.subjectId!.replaceFirst(RegExp(r'^subj?_bcs_'), '');
        q = q.where('subjectId',
            whereIn: ['sub_bcs_$coreSlug', 'subj_bcs_$coreSlug']);
      } else {
        q = q.where('subjectId', isEqualTo: filters.subjectId);
      }
    }

    if (filters.difficulty != null &&
        filters.difficulty!.isNotEmpty &&
        filters.difficulty != 'all') {
      q = q.where('difficulty', isEqualTo: filters.difficulty);
    }

    if (filters.tag != null && filters.tag!.isNotEmpty) {
      final variants = getTagVariants(filters.tag!);
      q = q.where('tags', arrayContainsAny: variants);
    }

    q = q.where('status', isEqualTo: 'published');
    q = q.where('adminVerified', isEqualTo: true);
    return q;
  }

  @override
  Future<int> getQuestionCount(QuestionFilterParams filters) async {
    try {
      final agg = await _buildCountQuery(filters).count().get();
      return agg.count ?? 0;
    } catch (e) {
      debugPrint('Notice: Error counting questions: $e');
      return 0;
    }
  }

  @override
  Future<int> getTotalVerifiedQuestionCount({
    String examId = 'exam_bcs',
  }) async {
    final counter = await _getSystemQuestionStatsCounter();
    if (counter != null) {
      final byExam = counter['byExamVerified'] as Map<String, dynamic>?;
      final examCount = (byExam?[examId] as num?)?.toInt();
      if (examCount != null && examCount > 0) return examCount;
      final totalVerified = (counter['totalVerified'] as num?)?.toInt();
      if (totalVerified != null && totalVerified > 0) return totalVerified;
    }
    return getQuestionCount(QuestionFilterParams(examId: examId));
  }

  @override
  Future<Map<String, int>> getSubjectQuestionCounts({
    String examId = 'exam_bcs',
    String? batchTag,
  }) async {
    final Map<String, int> counts = {};
    final box = _getOfflineBoxIfOpen();
    final cacheKey = 'sub_counts_${examId}_${batchTag ?? 'all'}';

    // Fast 1-read path via system_counters/question_stats
    final counter = await _getSystemQuestionStatsCounter();
    if (counter != null) {
      if (batchTag == null || batchTag.isEmpty) {
        final byExam = counter['byExamVerified'] as Map<String, dynamic>?;
        final bySub = counter['bySubjectVerified'] as Map<String, dynamic>?;
        final total = (byExam?[examId] as num?)?.toInt() ??
            (counter['totalVerified'] as num?)?.toInt() ??
            0;
        if (total > 0 && bySub != null) {
          counts['all'] = total;
          for (final entry in bySub.entries) {
            final v = (entry.value as num?)?.toInt() ?? 0;
            if (v > 0) counts[entry.key] = v;
          }
          box?.put(cacheKey, jsonEncode(counts)).catchError((_) {});
          return counts;
        }
      } else {
        final byBatchTotal =
            (counter['byBatchVerified'] as Map<String, dynamic>?)?[batchTag];
        final byBatchSub = (counter['byBatchSubjectVerified']
            as Map<String, dynamic>?)?[batchTag] as Map<String, dynamic>?;
        if (byBatchTotal != null && byBatchSub != null) {
          counts['all'] = (byBatchTotal as num).toInt();
          for (final entry in byBatchSub.entries) {
            counts[entry.key] = (entry.value as num?)?.toInt() ?? 0;
          }
          box?.put(cacheKey, jsonEncode(counts)).catchError((_) {});
          return counts;
        }
      }
    }

    try {
      final subjects = await getSubjects(examId: examId);
      final futures = <Future<void>>[];

      futures.add(() async {
        final total = await getQuestionCount(
          QuestionFilterParams(examId: examId, tag: batchTag),
        );
        counts['all'] = total;
      }());

      for (final sub in subjects) {
        final subId = sub['id'] as String? ?? '';
        if (subId.isEmpty) continue;
        futures.add(() async {
          final c = await getQuestionCount(
            QuestionFilterParams(
              examId: examId,
              subjectId: subId,
              tag: batchTag,
            ),
          );
          counts[subId] = c;
        }());
      }

      await Future.wait(futures);
      if (counts.values.any((v) => v > 0)) {
        box?.put(cacheKey, jsonEncode(counts)).catchError((_) {});
      }
    } catch (e) {
      debugPrint('Notice: Error loading subject counts: $e');
      if (box != null) {
        final raw = box.get(cacheKey);
        if (raw is String && raw.isNotEmpty) {
          try {
            return (jsonDecode(raw) as Map<String, dynamic>)
                .map((k, v) => MapEntry(k, (v as num).toInt()));
          } catch (_) {}
        }
      }
    }
    return counts;
  }

  @override
  Future<Map<String, int>> getBatchQuestionCounts({
    String examId = 'exam_bcs',
    required List<String> batchTags,
    bool allowQueryFallback = false,
  }) async {
    final Map<String, int> counts = {};
    final counter = await _getSystemQuestionStatsCounter();
    if (counter != null) {
      final byBatch = counter['byBatchVerified'] as Map<String, dynamic>?;
      if (byBatch != null && byBatch.isNotEmpty) {
        for (final tag in batchTags) {
          final val = (byBatch[tag] as num?)?.toInt() ?? 0;
          if (val > 0) counts[tag] = val;
        }
        return counts;
      }
    }

    if (!allowQueryFallback) {
      return counts;
    }

    try {
      final futures = batchTags.map((tag) async {
        final c = await getQuestionCount(
          QuestionFilterParams(examId: examId, tag: tag),
        );
        if (c > 0) {
          counts[tag] = c;
        }
      });
      await Future.wait(futures);
    } catch (e) {
      debugPrint('Notice: Error loading batch counts: $e');
    }
    return counts;
  }
}
