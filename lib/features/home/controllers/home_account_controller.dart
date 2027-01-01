import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../../models/note_models.dart';
import '../../../services/account_onboarding.dart';
import '../../../services/email_auth_service.dart';
import '../../../services/global_pdf_search.dart';
import '../../../services/global_search_history.dart';
import '../../../services/notes_repository.dart';
import '../../../services/offline_pdf_service.dart';
import '../../../services/profile_photo_cache.dart';

/// Owns account-scoped data and rejects asynchronous results for retired sessions.
/// Route presentation (sign-in, onboarding and sheets) remains in HomeScreen.
class HomeAccountController {
  HomeAccountController({
    required NotesRepository repository, required User? initialUser,
    required this.onChanged, required this.onScopeChanged,
    required this.onProfileReady, required this.onError,
  }) : _repo = repository, _user = verifiedAccount(initialUser) {
    _offline = OfflinePdfService(userId: _user?.uid);
    _globalSearch = GlobalPdfSearch(userId: _user?.uid, onRefreshed: _applyCatalogNotes);
    _searchHistory = GlobalSearchHistory(userId: _user?.uid);
    _webSearchHistory = GlobalSearchHistory(userId: _user?.uid, web: true);
  }

  final NotesRepository _repo;
  final VoidCallback onChanged, onScopeChanged;
  final void Function(String uid, bool pendingTour) onProfileReady;
  final void Function(Object error, String fallback) onError;
  bool _disposed = false;
  bool get mounted => !_disposed;

  User? _user;
  User? get user => _user;
  StreamSubscription<User?>? _authSub;
  Future<void>? _accountLoad;
  int _accountGeneration = 0;
  int get generation => _accountGeneration;
  bool _profileReady = false;
  bool get profileReady => _profileReady;
  UserProfileData _profile = const UserProfileData();
  UserProfileData get profile => _profile;
  Set<String> _purchasedIds = const {};
  Set<String> get purchasedIds => _purchasedIds;
  List<PdfNote> _purchasedNotes = const [];
  List<PdfNote> get purchasedNotes => _purchasedNotes;
  bool _loadingPurchases = false;
  bool get loadingPurchases => _loadingPurchases;
  List<UserPostSummary> _myPosts = const [];
  List<UserPostSummary> get myPosts => _myPosts;
  bool _loadingPosts = false;
  bool get loadingPosts => _loadingPosts;
  int _postsGeneration = 0;
  final _postsRevision = ValueNotifier<int>(0);
  ValueListenable<int> get postsRevision => _postsRevision;
  List<OfflineNoteMeta> _offlineItems = const [];
  List<OfflineNoteMeta> get offlineItems => _offlineItems;
  Set<String> _offlineIds = const {};
  Set<String> get offlineIds => _offlineIds;
  late OfflinePdfService _offline;
  OfflinePdfService get offline => _offline;
  late GlobalPdfSearch _globalSearch;
  GlobalPdfSearch get globalSearch => _globalSearch;
  late GlobalSearchHistory _searchHistory;
  GlobalSearchHistory get searchHistory => _searchHistory;
  late GlobalSearchHistory _webSearchHistory;
  GlobalSearchHistory get webSearchHistory => _webSearchHistory;
  final _searchAccessRevision = ValueNotifier<int>(0);
  ValueListenable<int> get searchAccessRevision => _searchAccessRevision;

  void _update(VoidCallback change) {
    if (!mounted) return;
    change();
    onChanged();
  }

  void start(Stream<User?> authChanges) {
    _repo.refreshedPdfNotes.addListener(_catalogChanged);
    _repo.catalogRevision.addListener(_catalogRefreshRequested);
    _offline.savedRevision.addListener(_savedChanged);
    _authSub ??= authChanges.listen((user) => unawaited(syncAccount(user)));
    unawaited(reconcileOfflineCatalog());
  }

  void dispose() {
    _disposed = true;
    _authSub?.cancel();
    _repo.refreshedPdfNotes.removeListener(_catalogChanged);
    _repo.catalogRevision.removeListener(_catalogRefreshRequested);
    _offline.savedRevision.removeListener(_savedChanged);
    _searchAccessRevision.dispose();
    _postsRevision.dispose();
  }

  Future<void> deletePost(UserPostSummary post) async {
    final uid = _user?.uid;
    final generation = _accountGeneration;
    bool current() => mounted && _user?.uid == uid && generation == _accountGeneration;
    if (uid == null) return;
    _postsGeneration++;
    await _repo.deleteUserPost(uid, post.id);
    if (!current()) return;
    _myPosts = _myPosts.where((p) => p.id != post.id).toList();
    _postsRevision.value++;
    await loadPosts();
  }

  Future<void>? _catalogSync;
  void _savedChanged() {
    if (mounted) unawaited(loadOffline().catchError((Object _) {}));
  }

  void _catalogChanged() => _applyCatalogNotes(_repo.refreshedPdfNotes.value);
  void _catalogRefreshRequested() {
    if (mounted) unawaited(reconcileOfflineCatalog());
  }

  void _applyCatalogNotes(List<PdfNote> notes) {
    if (!mounted || notes.isEmpty) return;
    final service = _offline;
    unawaited(service.updateOfflineMetadata({for (final note in notes) note.id: note})
      .catchError((Object _) {}));
  }

  /// Runs only at startup/account change, existing catalog refresh, and
  /// library entry. Concurrent calls share the same operation; the repository
  /// reuses the normal subject/version cache, not per-file network checks.
  Future<void> reconcileOfflineCatalog() {
    if (!mounted) return Future.value();
    final pending = _catalogSync;
    if (pending != null) return pending;
    final service = _offline;
    late final Future<void> task;
    task = () async {
      try {
        final items = await service.listOfflineNotes();
        if (!mounted || !identical(service, _offline) || !service.active.value) return;
        final notes = await _repo.reconcileOfflineNotes(items);
        if (!mounted || !identical(service, _offline) || !service.active.value) return;
        await service.updateOfflineMetadata(notes);
        await loadOffline();
      } catch (_) {
        // Offline/failed refresh: preserve previously saved files.
      } finally {
        if (identical(_catalogSync, task)) _catalogSync = null;
      }
    }();
    return _catalogSync = task;
  }

  Future<void> loadOffline() async {
    final service = _offline;
    final items = await service.listOfflineNotes();
    if (!mounted || !identical(service, _offline)) return;
    applyOffline(items);
  }

  void applyOffline(List<OfflineNoteMeta> items) {
    if (!mounted || identical(items, _offlineItems) || listEquals(items, _offlineItems)) return;
    _update(() {
      _offlineItems = items;
      _offlineIds = items.map((e) => e.id).toSet();
    });
    _searchAccessRevision.value++;
  }

  Future<void> syncAccount(User? user) {
    if (!mounted) return Future<void>.value();
    user = verifiedAccount(user);
    if (_accountLoad != null && _user?.uid == user?.uid) return _accountLoad!;
    final changed = _user?.uid != user?.uid;
    if (changed) {
      _postsGeneration++;
      final oldUid = _user?.uid;
      if (oldUid != null) unawaited(_repo.clearUserPosts(oldUid).catchError((Object _) {}));
      _accountGeneration++;
    }
    if (user == null || changed) {
      unawaited(ProfilePhotoCache.instance.clear());
    }
    if (changed) {
      _offline.savedRevision.removeListener(_savedChanged);
      final cleanup = _offline.deactivate();
      _offline = OfflinePdfService(userId: user?.uid, previousCleanup: cleanup);
      _offline.savedRevision.addListener(_savedChanged);
      _catalogSync = null;
      _lastPurchasePull = null;
    }
    _update(() {
      if (changed) {
        _offlineItems = const [];
        _offlineIds = const {};
      }
      _user = user;
      _profile = const UserProfileData();
      _profileReady = false;
      _purchasedIds = const {};
      _purchasedNotes = const [];
      _myPosts = const [];
      _loadingPurchases = false;
      _loadingPosts = false;
    });
    _searchAccessRevision.value++;
    _postsRevision.value++;
    if (changed) {
      unawaited(_globalSearch.clear().catchError((Object _) {}));
      _globalSearch = GlobalPdfSearch(userId: user?.uid, onRefreshed: _applyCatalogNotes);
      unawaited(_searchHistory.retire());
      _searchHistory = GlobalSearchHistory(userId: user?.uid);
      unawaited(_webSearchHistory.retire());
      _webSearchHistory = GlobalSearchHistory(userId: user?.uid, web: true);
      onScopeChanged();
      unawaited(loadOffline());
      unawaited(reconcileOfflineCatalog());
    }
    return _accountLoad = _loadUserData();
  }

  Future<void> _loadUserData() async {
    await Future.wait([
      _loadProfile(),
      _loadPurchases(),
    ]);
  }

  Future<void> _loadProfile() async {
    final uid = _user?.uid;
    if (uid == null) return;
    final generation = _accountGeneration;
    try {
      final profile = await _repo.getUserProfile(uid);
      final pendingTour = await AccountOnboarding.isPending(uid);
      if (!mounted || _user?.uid != uid || generation != _accountGeneration) return;
      _update(() {
        _profile = profile;
        _profileReady = true;
      });
      onProfileReady(uid, pendingTour);
    } catch (e) {
      if (mounted && _user?.uid == uid && generation == _accountGeneration) {
        onError(e, 'Could not load your profile. Try again.');
      }
    }
  }

  Future<void> saveProfile(UserProfileData updated) async {
    final uid = _user?.uid;
    if (uid == null) return;
    final generation = _accountGeneration;
    await _repo.updateUserProfile(uid, updated);
    if (mounted && _user?.uid == uid && generation == _accountGeneration) _update(() => _profile = updated);
  }

  Future<void> saveEducation(UserProfileData updated) async {
    final uid = _user?.uid;
    if (uid == null) throw StateError('Sign in to save your course.');
    final next = _profile.copyWith(
      university: updated.university,
      branch: updated.branch,
      semester: updated.semester,
    );
    if (next.university == _profile.university && next.branch == _profile.branch &&
        next.semester == _profile.semester) return;
    final generation = _accountGeneration;
    await _repo.updateUserEducation(uid, next);
    if (mounted && _user?.uid == uid && generation == _accountGeneration) {
      _update(() => _profile = _profile.copyWith(
        university: next.university, branch: next.branch, semester: next.semester,
      ));
    }
  }

  Future<void>? _purchaseSync;
  String? _purchaseSyncUid;
  DateTime? _lastPurchasePull;

  Future<void> refreshPurchases({bool force = true}) => _loadPurchases(refresh: force);

  Future<void> _loadPurchases({bool refresh = false}) {
    final uid = _user?.uid;
    if (_purchaseSync != null && _purchaseSyncUid == uid) return _purchaseSync!;
    final now = DateTime.now();
    if (refresh && _lastPurchasePull != null &&
        now.difference(_lastPurchasePull!) < const Duration(seconds: 15)) {
      return Future.value();
    }
    if (refresh) _lastPurchasePull = now;
    _purchaseSyncUid = uid;
    late final Future<void> task;
    task = _fetchPurchases(refresh: refresh).whenComplete(() {
      if (identical(_purchaseSync, task)) _purchaseSync = null;
    });
    return _purchaseSync = task;
  }

  Future<void> _fetchPurchases({required bool refresh}) async {
    final uid = _user?.uid;
    if (uid == null) {
      _update(() {
        _purchasedIds = const {};
        _purchasedNotes = const [];
      });
      return;
    }
    final generation = _accountGeneration;
    bool current() => mounted && _user?.uid == uid && generation == _accountGeneration;
    if (_purchasedNotes.isEmpty) _update(() => _loadingPurchases = true);
    try {
      final notes = await _repo.getPurchasedNotes(uid, refresh: refresh);
      if (current()) {
        _offline.setEntitlements(notes);
        _update(() {
          _purchasedNotes = notes;
          _purchasedIds = notes.map((n) => n.id).toSet();
        });
        _searchAccessRevision.value++;
        await loadOffline();
      }
    } catch (e) {
      if (current()) {
        if (refresh) _lastPurchasePull = null;
        onError(e, 'Could not load purchases. Try again.');
      }
    } finally {
      if (current()) _update(() => _loadingPurchases = false);
    }
  }

  Future<void> loadPosts() async {
    if (!mounted) return;
    final uid = _user?.uid;
    final generation = ++_postsGeneration;
    bool current() => mounted && _user?.uid == uid && generation == _postsGeneration;
    if (uid == null) {
      _myPosts = const [];
      _loadingPosts = false;
      _postsRevision.value++;
      return;
    }
    _loadingPosts = _myPosts.isEmpty;
    _postsRevision.value++;
    try {
      await for (final posts in _repo.watchUserPosts(uid, isActive: current)) {
        if (!current()) return;
        _myPosts = posts;
        _loadingPosts = false;
        _postsRevision.value++;
      }
    } catch (e) {
      if (current()) onError(e, 'Could not load your notes. Try again.');
    } finally {
      if (current() && _loadingPosts) {
        _loadingPosts = false;
        _postsRevision.value++;
      }
    }
  }

  bool isUnlocked(PdfNote note) {
    note = _offline.currentNote(note);
    if (!note.isPremium) return true;
    if (_purchasedIds.contains(note.id)) return true;
    if (note.originalPdfId != null && _purchasedIds.contains(note.originalPdfId)) {
      return true;
    }
    return false;
  }

}
