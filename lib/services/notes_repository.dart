import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/note_models.dart';

/// Reads NotesNav's existing Firestore collections (`universities`, `branches`,
/// `semesters`, `subjects`, `pdfNotes`, `purchases`, `quizzes`, `quizQuestions`,
/// `notes-post-summaries`, `users`) with in-memory caching to minimize reads.
class NotesRepository {
  NotesRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  List<HierarchyItem>? _universitiesCache;
  final Map<String, List<HierarchyItem>> _branchesCache = {};
  final Map<String, List<HierarchyItem>> _semestersCache = {};
  final Map<String, List<HierarchyItem>> _subjectsCache = {};
  final Map<String, List<PdfNote>> _notesCache = {};
  final Map<String, SellerPaymentInfo> _sellerCache = {};
  List<QuizMetadata>? _quizzesCache;
  final Map<String, List<QuizQuestionItem>> _quizQuestionsCache = {};

  Future<List<HierarchyItem>> getUniversities({bool refresh = false}) async {
    if (!refresh && _universitiesCache != null) return _universitiesCache!;
    final snap = await _db.collection('universities').get();
    final items = snap.docs
        .map((d) => HierarchyItem.fromMap(d.id, d.data()))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    _universitiesCache = items;
    return items;
  }

  Future<List<HierarchyItem>> getBranches(
    String universityId, {
    bool refresh = false,
  }) async {
    if (!refresh && _branchesCache.containsKey(universityId)) {
      return _branchesCache[universityId]!;
    }
    final snap = await _db
        .collection('branches')
        .where('universityId', isEqualTo: universityId)
        .get();
    final items = snap.docs
        .map((d) => HierarchyItem.fromMap(d.id, d.data()))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    _branchesCache[universityId] = items;
    return items;
  }

  Future<List<HierarchyItem>> getSemesters(
    String branchId, {
    bool refresh = false,
  }) async {
    if (!refresh && _semestersCache.containsKey(branchId)) {
      return _semestersCache[branchId]!;
    }
    final snap = await _db
        .collection('semesters')
        .where('branchId', isEqualTo: branchId)
        .get();
    final items = snap.docs
        .map((d) => HierarchyItem.fromMap(d.id, d.data()))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    _semestersCache[branchId] = items;
    return items;
  }

  Future<List<HierarchyItem>> getSubjects(
    String semesterId, {
    bool refresh = false,
  }) async {
    if (!refresh && _subjectsCache.containsKey(semesterId)) {
      return _subjectsCache[semesterId]!;
    }
    final snap = await _db
        .collection('subjects')
        .where('semesterId', isEqualTo: semesterId)
        .get();
    final items = snap.docs
        .map((d) => HierarchyItem.fromMap(d.id, d.data()))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    _subjectsCache[semesterId] = items;
    return items;
  }

  Future<List<PdfNote>> getNotesBySubject(
    String subjectId, {
    bool refresh = false,
  }) async {
    if (!refresh && _notesCache.containsKey(subjectId)) {
      return _notesCache[subjectId]!;
    }
    final snap = await _db
        .collection('pdfNotes')
        .where('subjectId', isEqualTo: subjectId)
        .get();
    final notes = snap.docs
        .map((d) => PdfNote.fromMap(d.id, d.data()))
        .toList()
      ..sort((a, b) => a.title.compareTo(b.title));
    _notesCache[subjectId] = notes;
    return notes;
  }

  Future<Set<String>> getPurchasedNoteIds(String userId) async {
    final snap = await _db
        .collection('purchases')
        .where('userId', isEqualTo: userId)
        .where('status', isEqualTo: 'granted')
        .get();
    return snap.docs
        .map((d) => (d.data()['noteId'] as String?)?.trim() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  Future<List<PdfNote>> getPurchasedNotes(String userId) async {
    final ids = (await getPurchasedNoteIds(userId)).toList();
    if (ids.isEmpty) return const [];

    final notes = <PdfNote>[];
    for (var i = 0; i < ids.length; i += 30) {
      final chunk = ids.sublist(i, (i + 30).clamp(0, ids.length));
      final snap = await _db
          .collection('pdfNotes')
          .where(FieldPath.documentId, whereIn: chunk)
          .get();
      for (final doc in snap.docs) {
        notes.add(PdfNote.fromMap(doc.id, doc.data()));
      }
    }
    notes.sort((a, b) => a.title.compareTo(b.title));
    return notes;
  }

  Future<SellerPaymentInfo> getSellerPaymentInfo(String? uploaderId) async {
    if (uploaderId == null || uploaderId.isEmpty) {
      return SellerPaymentInfo.defaults;
    }
    if (_sellerCache.containsKey(uploaderId)) {
      return _sellerCache[uploaderId]!;
    }
    try {
      final doc = await _db.collection('users').doc(uploaderId).get();
      if (!doc.exists) return SellerPaymentInfo.defaults;
      final data = doc.data() ?? const {};
      final info = SellerPaymentInfo(
        upiId: (data['upiId'] as String?)?.trim().isNotEmpty == true
            ? (data['upiId'] as String).trim()
            : SellerPaymentInfo.defaults.upiId,
        whatsapp: (data['whatsapp'] as String?)?.trim() ??
            SellerPaymentInfo.defaults.whatsapp,
        email: (data['email'] as String?)?.trim() ??
            SellerPaymentInfo.defaults.email,
        supportQrUrl: (data['supportQrUrl'] as String?)?.trim(),
      );
      _sellerCache[uploaderId] = info;
      return info;
    } catch (_) {
      return SellerPaymentInfo.defaults;
    }
  }

  Future<List<QuizMetadata>> getQuizzes({bool refresh = false}) async {
    if (!refresh && _quizzesCache != null) return _quizzesCache!;
    final snap = await _db
        .collection('quizzes')
        .where('status', isEqualTo: 'published')
        .get();
    final quizzes = snap.docs
        .map((d) => QuizMetadata.fromMap(d.id, d.data()))
        .toList()
      ..sort((a, b) => a.title.compareTo(b.title));
    _quizzesCache = quizzes;
    return quizzes;
  }

  Future<List<QuizQuestionItem>> getQuizQuestions(String quizId) async {
    if (_quizQuestionsCache.containsKey(quizId)) {
      return _quizQuestionsCache[quizId]!;
    }
    final doc = await _db.collection('quizQuestions').doc(quizId).get();
    if (!doc.exists) return const [];
    final raw = doc.data()?['items'];
    if (raw is! List) return const [];
    final items = raw
        .whereType<Map<String, dynamic>>()
        .map(QuizQuestionItem.fromMap)
        .where((q) => q.question.isNotEmpty)
        .toList();
    _quizQuestionsCache[quizId] = items;
    return items;
  }

  Future<void> incrementQuizPlayCount(String quizId) async {
    try {
      await _db.collection('quizzes').doc(quizId).update({
        'playCount': FieldValue.increment(1),
      });
    } catch (_) {}
  }

  Future<List<UserPostSummary>> getUserPosts(String userId) async {
    final snap = await _db
        .collection('notes-post-summaries')
        .where('userId', isEqualTo: userId)
        .get();
    final posts = snap.docs
        .map((d) => UserPostSummary.fromMap(d.id, d.data()))
        .toList()
      ..sort((a, b) => a.title.compareTo(b.title));
    return posts;
  }

  Future<void> deleteUserPost(String postId) async {
    final batch = _db.batch();
    batch.delete(_db.collection('notes-post-summaries').doc(postId));
    batch.delete(_db.collection('notes-post').doc(postId));
    await batch.commit();
  }

  Future<UserProfileData> getUserProfile(String userId) async {
    final doc = await _db.collection('users').doc(userId).get();
    if (!doc.exists) return const UserProfileData();
    return UserProfileData.fromMap(doc.data() ?? const {});
  }

  Future<void> updateUserProfile(String userId, UserProfileData profile) async {
    await _db.collection('users').doc(userId).set({
      'displayName': profile.displayName,
      'bio': profile.bio,
      'website': profile.website,
      'location': profile.location,
      'university': profile.university,
      'branch': profile.branch,
      'semester': profile.semester,
      'socials': {'whatsapp': profile.whatsapp},
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
