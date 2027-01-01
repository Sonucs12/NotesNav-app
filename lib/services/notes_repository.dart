import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/note_models.dart';
import '../features/quiz/models/versioned_quiz.dart';
import 'swr_cache.dart';

/// Reads NotesNav's existing Firestore collections (`universities`, `branches`,
/// `semesters`, `subjects`, `pdfNotes`, `purchases`, `quizzes`, `quizQuestions`,
/// `notes-post-summaries`, `users`) through [SwrCache] using the same logical
/// cache keys and TTLs as the NotesNav web hooks.
class NotesRepository {
  NotesRepository({FirebaseFirestore? firestore, SwrCache? cache})
      : _db = firestore ?? FirebaseFirestore.instance,
        _cache = cache ?? SwrCache.instance;

  final FirebaseFirestore _db;
  final SwrCache _cache;
  // Only fetched catalog metadata is published, never stale display emissions.
  final refreshedPdfNotes = ValueNotifier<List<PdfNote>>(const []);

  Future<void> clearLegacyPremiumMetadata() async {
    await _cache.invalidatePrefix('notes:v2:');
    // The new purchase key is also under user-purchases:, so match only old keys.
    await _cache.invalidateMatching((key) => key.startsWith('user-purchases:') &&
      !key.startsWith('user-purchases:v2:'));
  }

  static const recentNotesKey = 'recent-notes:v1';
  static const _forever = Duration(days: 3650);
  static const _recentTtl = Duration(hours: 2);
  static const _hierarchyTtl = Duration(hours: 24);
  static const _listTtl = Duration(minutes: 5);
  static const _subjectTtl = Duration(minutes: 30);
  static const _subjectMaxStale = Duration(days: 7);
  static const _quizListTtl = Duration(minutes: 15);
  static const _profileTtl = Duration(days: 30);
  static const _sellerTtl = Duration(days: 1);
  static const _postTtl = Duration(minutes: 30);

  // Shared across catalog pages; only called by the cache for expired entries.
  /// The version endpoint is cached by the CDN for up to 5 minutes. A pull to
  /// refresh adds a throwaway query so it reads the live value instead.
  bool _bypassVersionCdn = false;

  Future<Map<String, String>?> _catalogVersions(Iterable<String> keys) async {
    try {
      final fields = await _cache.fetch<Map<String, String>>(
        key: 'catalog-versions:v1', ttl: const Duration(minutes: 30),
        fetcher: () async {
          const base = String.fromEnvironment('NOTESNAV_WEB_URL', defaultValue: 'https://notesnav.vercel.app');
          final bust = _bypassVersionCdn;
          _bypassVersionCdn = false;
          final response = await http.get(Uri.parse(base).resolve(
                  bust ? '/api/catalog-version?t=${DateTime.now().millisecondsSinceEpoch}' : '/api/catalog-version'))
              .timeout(const Duration(seconds: 5));
          if (response.statusCode != 200) throw StateError('Catalog versions unavailable');
          final body = jsonDecode(response.body);
          if (body is! Map || body['version'] != 1 || body['fields'] is! Map) {
            throw const FormatException('Invalid catalog versions');
          }
          return Map<String, String>.from(body['fields'] as Map);
        },
        encode: (value) => value,
        decode: (raw) => Map<String, String>.from(raw as Map),
      );
      String token(String key) {
        if (key.startsWith('notes:v3:')) {
          return jsonEncode([fields['pdfs'], fields['subject:${key.substring(9)}']]);
        }
        if (key == recentNotesKey || key.startsWith('offline-note:v1:')) {
          // Adding a PDF bumps only its subject's version, so any subject
          // change (or the global "pdfs" one) means the newest list may differ.
          final parts = [for (final e in fields.entries)
            if (e.key == 'pdfs' || e.key.startsWith('subject:')) '${e.key}=${e.value}']..sort();
          return jsonEncode(parts);
        }
        if (key == 'quizzes:published' || key.startsWith('quiz-questions:')) {
          return jsonEncode([fields['quizzes']]);
        }
        return jsonEncode([fields['hierarchy']]);
      }
      return {for (final key in keys) key: token(key)};
    } catch (_) {
      // Old deployments and KV outages retain the original TTL behavior.
      return null;
    }
  }

  Future<List<T>> _swrList<T>({
    required String key,
    required Duration ttl,
    required Future<List<T>> Function() fetcher,
    required Map<String, dynamic> Function(T item) toJson,
    required T Function(Map<String, dynamic> json) fromJson,
    bool refresh = false,
    Duration? staleIfError,
    bool versioned = false,
    Duration maxVersionAge = const Duration(days: 1),
  }) {
    return _cache.fetch<List<T>>(
      key: key,
      ttl: ttl,
      forceRefresh: refresh,
      staleIfError: staleIfError,
      versions: versioned ? () => _catalogVersions([key]) : null,
      maxVersionAge: maxVersionAge,
      fetcher: fetcher,
      encode: (items) => items.map(toJson).toList(),
      decode: (raw) => (raw as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(fromJson)
          .toList(),
    );
  }

  Future<List<HierarchyItem>> _fetchHierarchy(
    String collection, {
    String? whereField,
    String? whereValue,
  }) async {
    Query<Map<String, dynamic>> query = _db.collection(collection);
    if (whereField != null && whereValue != null) {
      query = query.where(whereField, isEqualTo: whereValue);
    }
    final snap = await query.get();
    return snap.docs
        .map((d) => HierarchyItem.fromMap(d.id, d.data()))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  Future<List<HierarchyItem>> getUniversities({bool refresh = false}) =>
      _swrList<HierarchyItem>(
        key: 'universities',
        ttl: _hierarchyTtl,
        versioned: true,
        maxVersionAge: const Duration(days: 7),
        staleIfError: const Duration(days: 30),
        refresh: refresh,
        fetcher: () => _fetchHierarchy('universities'),
        toJson: (i) => i.toJson(),
        fromJson: HierarchyItem.fromJson,
      );

  Future<List<HierarchyItem>> getBranches(
    String universityId, {
    bool refresh = false,
  }) =>
      _swrList<HierarchyItem>(
        key: 'branches:$universityId',
        ttl: _hierarchyTtl,
        versioned: true,
        maxVersionAge: const Duration(days: 7),
        staleIfError: const Duration(days: 30),
        refresh: refresh,
        fetcher: () => _fetchHierarchy(
          'branches',
          whereField: 'universityId',
          whereValue: universityId,
        ),
        toJson: (i) => i.toJson(),
        fromJson: HierarchyItem.fromJson,
      );

  Future<List<HierarchyItem>> getSemesters(
    String branchId, {
    bool refresh = false,
  }) =>
      _swrList<HierarchyItem>(
        key: 'semesters:$branchId',
        ttl: _hierarchyTtl,
        versioned: true,
        maxVersionAge: const Duration(days: 7),
        staleIfError: const Duration(days: 30),
        refresh: refresh,
        fetcher: () => _fetchHierarchy(
          'semesters',
          whereField: 'branchId',
          whereValue: branchId,
        ),
        toJson: (i) => i.toJson(),
        fromJson: HierarchyItem.fromJson,
      );

  Future<List<HierarchyItem>> getSubjects(
    String semesterId, {
    bool refresh = false,
  }) =>
      _swrList<HierarchyItem>(
        key: 'subjects:$semesterId',
        ttl: _hierarchyTtl,
        versioned: true,
        maxVersionAge: const Duration(days: 7),
        staleIfError: const Duration(days: 30),
        refresh: refresh,
        fetcher: () => _fetchHierarchy(
          'subjects',
          whereField: 'semesterId',
          whereValue: semesterId,
        ),
        toJson: (i) => i.toJson(),
        fromJson: HierarchyItem.fromJson,
      );

  Future<List<PdfNote>> getNotesBySubject(
    String subjectId, {bool refresh = false}
  ) async {
    final lists = await _subjectNotes([subjectId], refresh: refresh);
    return lists[subjectId] ?? const [];
  }

  /// The complete subject list is the canonical cache entry, regardless of
  /// whether it was requested from Quick Search or a semester-wide page.
  Future<Map<String, List<PdfNote>>> _subjectNotes(List<String> subjectIds, {
    bool refresh = false, bool allowStale = true,
  }) async {
    const prefix = 'notes:v3:';
    final keys = subjectIds.where((id) => id.isNotEmpty).toSet()
        .map((id) => '$prefix$id');
    final result = await _cache.fetchMany<List<PdfNote>>(
      keys: keys,
      ttl: _subjectTtl,
      versions: () => _catalogVersions(keys),
      forceRefresh: refresh,
      // Metadata can still be browsed offline. PDF access remains gated.
      staleIfError: allowStale ? const Duration(days: 7) : null,
      encode: (notes) => notes.map((n) => n.toJson()).toList(),
      decode: (raw) => (raw as List).whereType<Map<String, dynamic>>()
          .map((json) => PdfNote.fromJson(json).withoutPremiumDelivery()).toList(),
      fetcher: _fetchSubjectBatch,
    );
    return {for (final entry in result.entries)
      entry.key.substring(prefix.length): entry.value};
  }

  Future<Map<String, List<PdfNote>>> _fetchSubjectBatch(List<String> missing) async {
    const prefix = 'notes:v3:';
    final ids = missing.map((key) => key.substring(prefix.length)).toList();
    final bySubject = <String, Map<String, PdfNote>>{for (final id in ids) id: {}};
    for (var i = 0; i < ids.length; i += 10) {
      final batch = ids.sublist(i, (i + 10).clamp(0, ids.length));
      final results = [await _db.collection('pdfNotes').where(Filter.or(
        batch.length == 1
          ? Filter('subjectId', isEqualTo: batch.single)
          : Filter('subjectId', whereIn: batch),
        batch.length == 1
          ? Filter('subjectIds', arrayContains: batch.single)
          : Filter('subjectIds', arrayContainsAny: batch),
      )).get(const GetOptions(source: Source.server))];
      for (final snap in results) {
        for (final doc in snap.docs) {
          final data = doc.data();
          final rawIds = data['subjectIds'];
          final matches = <String>{
            if (data['subjectId'] is String) data['subjectId'] as String,
            if (rawIds is List) ...rawIds.whereType<String>(),
          };
          for (final id in batch.where(matches.contains)) {
            bySubject[id]![doc.id] = PdfNote.fromMap(doc.id, {...data, 'subjectId': id}).withoutPremiumDelivery();
          }
        }
      }
    }
    final fetched = <String, PdfNote>{};
    for (final group in bySubject.values) { fetched.addAll(group); }
    if (fetched.isNotEmpty) refreshedPdfNotes.value = List.unmodifiable(fetched.values);
    return {
      for (final entry in bySubject.entries)
        '$prefix${entry.key}': entry.value.values.toList()
          ..sort((a, b) => a.title.compareTo(b.title)),
    };
  }

  Stream<Map<String, List<PdfNote>>> _watchSubjectNotes(List<String> subjectIds,
      {bool Function()? isActive}) {
    const prefix = 'notes:v3:';
    return _cache.watchMany<List<PdfNote>>(
      keys: subjectIds.where((id) => id.isNotEmpty).map((id) => '$prefix$id'),
      ttl: _subjectTtl, maxStale: _subjectMaxStale,
      versions: () => _catalogVersions(subjectIds.map((id) => '$prefix$id')),
      fetcher: _fetchSubjectBatch,
      encode: (notes) => notes.map((n) => n.toJson()).toList(),
      decode: (raw) => (raw as List).whereType<Map<String, dynamic>>()
        .map((json) => PdfNote.fromJson(json).withoutPremiumDelivery()).toList(),
      isActive: isActive,
    ).map((result) => {for (final entry in result.entries)
      entry.key.substring(prefix.length): entry.value});
  }

  /// The five newest PDFs, like the web dashboard. Cached on disk and shown at
  /// once; after the TTL it checks the shared catalog version first and reads
  /// Firestore (five documents) only when a PDF was added or changed.
  DateTime? _lastCatalogPull;

  /// Bumped after every pull-to-refresh. Screens that are already open (such as
  /// the dashboard's Recently added card) listen and re-run their cached watch.
  final ValueNotifier<int> catalogRevision = ValueNotifier(0);

  /// Pull-to-refresh: ask the server for the current catalog versions (one
  /// small request) and mark the cached course structure and these subjects'
  /// note lists for a version check.
  /// Nothing is re-read from Firestore unless a version really changed, and
  /// pulls within 15 seconds of each other are ignored.
  Future<void> refreshCatalog(Iterable<String> subjectIds) async {
    final now = DateTime.now();
    final last = _lastCatalogPull;
    if (last != null && now.difference(last) < const Duration(seconds: 15)) return;
    _lastCatalogPull = now;
    _bypassVersionCdn = true;
    await _cache.invalidate('catalog-versions:v1');
    // Every cached subject list (My Notes, Quick Search), not only the open ones:
    // each does its normal version check the next time it loads.
    await _cache.markStaleMatching((key) => key.startsWith('notes:v3:') ||
        key.startsWith('offline-note:v1:'), _subjectTtl);
    await _cache.markStale([recentNotesKey], _recentTtl);
    // New subjects, semesters or branches live in the hierarchy lists.
    await _cache.markStaleMatching((key) => key == 'universities' ||
        key.startsWith('branches:') || key.startsWith('semesters:') ||
        key.startsWith('subjects:'), _hierarchyTtl);
    catalogRevision.value++;
  }

  Stream<List<PdfNote>> watchRecentNotes({bool Function()? isActive}) =>
    _cache.watch<List<PdfNote>>(
      key: recentNotesKey, ttl: _recentTtl, maxStale: _forever,
      versions: () => _catalogVersions(const [recentNotesKey]),
      // Kept until the catalog 'pdfs' version changes; no daily re-read.
      maxVersionAge: _forever,
      isActive: isActive,
      fetcher: () async {
        final snap = await _db.collection('pdfNotes')
          .orderBy('createdAt', descending: true).limit(5)
          .get(const GetOptions(source: Source.server));
        final notes = snap.docs.map((d) => PdfNote.fromMap(d.id, d.data()).withoutPremiumDelivery()).toList();
        if (notes.isNotEmpty) refreshedPdfNotes.value = List.unmodifiable(notes);
        return notes;
      },
      encode: (notes) => notes.map((n) => n.toJson()).toList(),
      decode: (raw) => (raw as List).whereType<Map<String, dynamic>>()
        .map((json) => PdfNote.fromJson(json).withoutPremiumDelivery()).toList(),
    );

  Stream<List<PdfNote>> watchNotesBySubject(String subjectId, {bool Function()? isActive}) =>
    _watchSubjectNotes([subjectId], isActive: isActive)
      .map((lists) => lists[subjectId] ?? const <PdfNote>[]);

  Stream<List<PdfNote>> watchCourseNotesAndPyqs(String semId, List<String> subjectIds,
      {bool Function()? isActive}) {
    final ids = subjectIds.toSet().toList()..sort();
    return _watchSubjectNotes(ids, isActive: isActive)
      .map((bySubject) => _combineSubjectNotes(ids, bySubject));
  }

  /// Reuse cached subjects and batch only missing/expired ones, at most ten
  /// subject IDs per Firestore query. Do not maintain a second semester cache.
  Future<List<PdfNote>> getCourseNotesAndPyqs(
    String semId,
    List<String> subjectIds, {bool refresh = false}
  ) async {
    final ids = subjectIds.toSet().toList()..sort();
    final bySubject = await _subjectNotes(ids, refresh: refresh);
    return _combineSubjectNotes(ids, bySubject);
  }

  List<PdfNote> _combineSubjectNotes(List<String> ids, Map<String, List<PdfNote>> bySubject) {
    final byId = <String, PdfNote>{};
    for (final id in ids) {
      for (final note in bySubject[id] ?? const <PdfNote>[]) {
        byId.putIfAbsent(note.id, () => PdfNote.fromJson({...note.toJson(), 'subjectId': id}));
      }
    }
    return byId.values.toList()..sort((a, b) => a.title.compareTo(b.title));
  }

  /// Reconcile saved catalog PDFs through the same versioned subject cache.
  /// Only legacy/moved documents absent from those lists need a batched
  /// ID lookup; those results share SWR TTL/version checks as well.
  Future<Map<String, PdfNote>> reconcileOfflineNotes(List<OfflineNoteMeta> items) async {
    final catalog = items.where((item) => !item.id.startsWith('web-') &&
        !item.id.startsWith('studio-')).toList();
    if (catalog.isEmpty) return {};
    final subjects = catalog.map((item) => item.subjectId ?? '')
        .where((id) => id.isNotEmpty).toSet().toList();
    final resolved = <String, PdfNote>{};
    if (subjects.isNotEmpty) {
      final lists = await _subjectNotes(subjects, allowStale: false);
      for (final notes in lists.values) {
        for (final note in notes) { resolved[note.id] = note; }
      }
    }
    const prefix = 'offline-note:v1:';
    final missing = catalog.where((item) => !resolved.containsKey(item.id))
        .map((item) => '$prefix${item.id}').toSet();
    if (missing.isNotEmpty) {
      final legacy = await _cache.fetchMany<PdfNote?>(
        keys: missing, ttl: _subjectTtl, versions: () => _catalogVersions(missing),
        encode: (note) => note?.toJson(),
        decode: (raw) => raw is Map<String, dynamic> ? PdfNote.fromJson(raw).withoutPremiumDelivery() : null,
        fetcher: (keys) async {
          final values = <String, PdfNote?>{for (final key in keys) key: null};
          final ids = keys.map((key) => key.substring(prefix.length)).toList();
          for (var i = 0; i < ids.length; i += 30) {
            final chunk = ids.sublist(i, (i + 30).clamp(0, ids.length));
            final snapshot = await _db.collection('pdfNotes')
              .where(FieldPath.documentId, whereIn: chunk)
              .get(const GetOptions(source: Source.server));
            for (final doc in snapshot.docs) {
              values['$prefix${doc.id}'] = PdfNote.fromMap(doc.id, doc.data()).withoutPremiumDelivery();
            }
          }
          return values;
        },
      );
      for (final note in legacy.values) {
        if (note != null) resolved[note.id] = note;
      }
    }
    return {for (final item in catalog)
      if (resolved[item.id] != null) item.id: resolved[item.id]!};
  }

  /// Recover metadata for a previously saved PDF without downloading its bytes.
  Future<PdfNote?> resolveOfflineNote(String id) async {
    final doc = await _db.collection('pdfNotes').doc(id).get();
    final data = doc.data();
    if (data == null) return null;
    final merged = Map<String, dynamic>.from(data);
    final ids = data['subjectIds'];
    final subjectId = data['subjectId'] as String? ??
        (ids is List && ids.length == 1 && ids.first is String ? ids.first as String : null);
    if (subjectId != null && subjectId.isNotEmpty) {
      merged['subjectId'] = subjectId;
      final subject = (await _db.collection('subjects').doc(subjectId).get()).data();
      if (subject != null) {
        merged['subjectName'] = subject['name'] ?? merged['subjectName'];
        merged['semesterId'] = subject['semesterId'] ?? merged['semesterId'];
      }
    }
    final semesterId = merged['semesterId'] as String?;
    if (semesterId != null && semesterId.isNotEmpty) {
      final semester = (await _db.collection('semesters').doc(semesterId).get()).data();
      merged['semesterName'] = semester?['name'] ?? merged['semesterName'];
    }
    return PdfNote.fromMap(id, merged);
  }

  /// Mirrors `useAllPurchases` (`["user-purchases", uid]`) and returns full
  /// note metadata in one cached pipeline so callers don't double-query.
  Future<List<PdfNote>> getPurchasedNotes(
    String userId, {
    bool refresh = false,
  }) async {
    final key = 'user-purchases:v2:$userId';
    // The server query supplies the current granted ID set. Cached PDF
    // metadata is reused only for IDs still present in that set.
    final previous = refresh ? await _cache.peekFresh<List<PdfNote>>(
      key, _listTtl, (raw) => (raw as List).whereType<Map<String, dynamic>>()
        .map((json) => PdfNote.fromJson(json).withoutPremiumDelivery()).toList(),
    ) : null;
    return _swrList<PdfNote>(
        key: key,
        ttl: _listTtl,
        refresh: refresh,
        fetcher: () async {
          final purchaseSnap = await _db
              .collection('purchases')
              .where('userId', isEqualTo: userId)
              .where('status', isEqualTo: 'granted')
              .get(const GetOptions(source: Source.server));
          final ids = purchaseSnap.docs
              .map((d) => (d.data()['noteId'] as String?)?.trim() ?? '')
              .where((id) => id.isNotEmpty)
              .toSet()
              .toList();
          if (ids.isEmpty) return const [];

          final granted = ids.toSet();
          final notes = <PdfNote>[
            for (final note in previous ?? const <PdfNote>[])
              if (granted.contains(note.id)) note,
          ];
          final known = notes.map((note) => note.id).toSet();
          final missing = ids.where((id) => !known.contains(id)).toList();
          for (var i = 0; i < missing.length; i += 30) {
            final chunk = missing.sublist(i, (i + 30).clamp(0, missing.length));
            final snap = await _db
                .collection('pdfNotes')
                .where(FieldPath.documentId, whereIn: chunk)
                .get(const GetOptions(source: Source.server));
            for (final doc in snap.docs) {
              notes.add(PdfNote.fromMap(doc.id, doc.data()).withoutPremiumDelivery());
            }
          }
          notes.sort((a, b) => a.title.compareTo(b.title));
          return notes;
        },
        toJson: (n) => n.toJson(),
        fromJson: (json) => PdfNote.fromJson(json).withoutPremiumDelivery(),
      );
  }

  /// Seller details use a one-day cache.
  Future<SellerPaymentInfo> getSellerPaymentInfo(
    String? uploaderId, {
    bool refresh = false,
  }) async {
    if (uploaderId == null || uploaderId.isEmpty) return SellerPaymentInfo.defaults;
    try {
      return await _cache.fetch<SellerPaymentInfo>(
        key: 'seller-payment:$uploaderId',
        ttl: _sellerTtl,
        forceRefresh: refresh,
        fetcher: () async {
          final doc = await _db.collection('users').doc(uploaderId).get();
          if (!doc.exists) return SellerPaymentInfo.defaults;
          final data = doc.data() ?? const {};
          final socials = data['socials'];
          final socialWa = socials is Map ? (socials['whatsapp'] as String?)?.trim() : null;
          final rawWa = (socialWa != null && socialWa.isNotEmpty)
              ? socialWa : (data['whatsapp'] as String?)?.trim();
          return SellerPaymentInfo(
            upiId: (data['upiId'] as String?)?.trim().isNotEmpty == true
                ? (data['upiId'] as String).trim() : SellerPaymentInfo.defaults.upiId,
            whatsapp: (rawWa != null && rawWa.isNotEmpty)
                ? rawWa : SellerPaymentInfo.defaults.whatsapp,
            email: (data['email'] as String?)?.trim().isNotEmpty == true
                ? (data['email'] as String).trim() : SellerPaymentInfo.defaults.email,
            supportQrUrl: (data['supportQrUrl'] as String?)?.trim(),
          );
        },
        encode: (info) => info.toJson(),
        decode: (raw) => raw is Map<String, dynamic>
            ? SellerPaymentInfo.fromJson(raw) : SellerPaymentInfo.defaults,
      );
    } catch (_) {
      return SellerPaymentInfo.defaults;
    }
  }

  Future<List<QuizMetadata>> getQuizzes({bool refresh = false}) =>
      _swrList<QuizMetadata>(
        key: 'quizzes:published',
        ttl: _quizListTtl,
        versioned: true,
        refresh: refresh,
        fetcher: () async {
          final snap = await _db
              .collection('quizzes')
              .where('status', isEqualTo: 'published')
              .get();
          return snap.docs
              .map((d) => QuizMetadata.fromMap(d.id, d.data()))
              .toList()
            ..sort((a, b) => a.title.compareTo(b.title));
        },
        toJson: (q) => q.toJson(),
        fromJson: QuizMetadata.fromJson,
      );

  Future<List<QuizQuestionItem>> getQuizQuestions(
    String quizId, {
    bool refresh = false,
  }) =>
      _swrList<QuizQuestionItem>(
        key: 'quiz-questions:$quizId',
        ttl: const Duration(minutes: 30),
        versioned: true,
        refresh: refresh,
        fetcher: () async {
          final doc = await _db.collection('quizQuestions').doc(quizId).get();
          if (!doc.exists) return const [];
          final raw = doc.data()?['items'];
          if (raw is! List) return const [];
          return raw
              .whereType<Map<String, dynamic>>()
              .map(parseQuizQuestion)
              .where((q) => q.question.isNotEmpty)
              .toList();
        },
        toJson: (q) => q.toJson(),
        fromJson: parseQuizQuestion,
      );

  Future<void> incrementQuizPlayCount(String quizId) async {
    try {
      await _db.collection('quizzes').doc(quizId).update({
        'playCount': FieldValue.increment(1),
      });
    } catch (_) {}
  }

  /// Mirrors `useUserPosts` (`["user-posts", userId]`, 5-minute TTL).
  Future<List<UserPostSummary>> getUserPosts(
    String userId, {
    bool refresh = false,
  }) =>
      _swrList<UserPostSummary>(
        key: 'user-posts:$userId',
        ttl: _postTtl,
        refresh: refresh,
        fetcher: () => _fetchUserPosts(userId),
        toJson: (p) => p.toJson(),
        fromJson: UserPostSummary.fromJson,
      );

  Future<List<UserPostSummary>> _fetchUserPosts(String userId) async {
    final snap = await _db
        .collection('notes-post-summaries')
        .where('userId', isEqualTo: userId)
        .get();
    return snap.docs
        .map((d) => UserPostSummary.fromMap(d.id, d.data()))
        .toList()
      ..sort((a, b) => a.title.compareTo(b.title));
  }

  Stream<List<UserPostSummary>> watchUserPosts(String userId, {bool Function()? isActive}) =>
    _cache.watch<List<UserPostSummary>>(
      key: 'user-posts:$userId', ttl: _postTtl, maxStale: const Duration(days: 7),
      fetcher: () => _fetchUserPosts(userId),
      encode: (posts) => posts.map((p) => p.toJson()).toList(),
      decode: (raw) => (raw as List).whereType<Map<String, dynamic>>()
        .map(UserPostSummary.fromJson).toList(),
      isActive: isActive,
    );

  Future<void> clearUserPosts(String userId) => _cache.invalidate('user-posts:$userId');

  Future<void> deleteUserPost(String userId, String postId) async {
    final batch = _db.batch();
    batch.delete(_db.collection('notes-post-summaries').doc(postId));
    batch.delete(_db.collection('notes-post').doc(postId));
    await batch.commit();

    // Discard any in-flight pre-delete refresh. The active screen reloads
    // once; do not issue a redundant read or report a successful delete as failed.
    await clearUserPosts(userId);
  }

  /// Mirrors `useUserProfile` (`["user-profile", userId]`, 30-day TTL).
  Future<UserProfileData> getUserProfile(
    String userId, {
    bool refresh = false,
  }) =>
      _cache.fetch<UserProfileData>(
        key: 'user-profile:$userId',
        ttl: _profileTtl,
        forceRefresh: refresh,
        fetcher: () async {
          final doc = await _db.collection('users').doc(userId).get();
          if (!doc.exists) return const UserProfileData();
          return UserProfileData.fromMap(doc.data() ?? const {});
        },
        encode: (p) => p.toJson(),
        decode: (raw) => raw is Map<String, dynamic>
            ? UserProfileData.fromMap(raw)
            : const UserProfileData(),
      );

  /// Onboarding changes only the course fields, never unrelated profile data.
  Future<void> updateUserEducation(String userId, UserProfileData profile) async {
    await _db.collection('users').doc(userId).set({
      'university': profile.university,
      'branch': profile.branch,
      'semester': profile.semester,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await _cache.mutate<UserProfileData>(
      key: 'user-profile:$userId',
      value: profile,
      encode: (p) => p.toJson(),
    );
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
      'supportQrUrl': profile.supportQrUrl,
      'socials': {
        'whatsapp': profile.whatsapp,
        'linkedin': profile.linkedin,
        'reddit': profile.reddit,
        'youtube': profile.youtube,
      },
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _cache.mutate<UserProfileData>(
      key: 'user-profile:$userId',
      value: profile,
      encode: (p) => p.toJson(),
    );
  }
}
