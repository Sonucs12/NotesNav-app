import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, listEquals, mapEquals;
import 'package:flutter/services.dart';

import '../../controllers/settings_controller.dart';
import '../../features/notices/beu_notices.dart';
import '../../services/study_reminders.dart';
import '../../features/focus/focus_screen.dart';
import '../../features/pdf_studio/screens/pdf_studio_screen.dart';
import '../../features/home/widgets/lazy_tab_stack.dart';
import '../../features/home/widgets/recent_notes_card.dart';
import '../../controllers/update_controller.dart';
import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import '../../services/email_auth_service.dart';
import '../../services/account_onboarding.dart';
import '../../services/offline_pdf_service.dart';
import '../../services/profile_photo_cache.dart';
import '../widgets/messages.dart';
import '../widgets/notesnav_logo.dart';
import '../widgets/library_shelf_icon.dart';
import '../widgets/premium_lock_sheet.dart';
import '../widgets/education_select_sheet.dart';
import 'onboarding/onboarding_screen.dart';
import '../widgets/profile_shortcuts.dart';
import 'auth_screen.dart';
import 'course_notes_screen.dart';
import 'dashboard_screen.dart';
import 'my_notes_screen.dart';
import 'offline_screen.dart';
import '../../features/library_space/library_screen.dart';
import '../../features/library_space/library_store.dart';
import '../../features/library_space/library_share_sheet.dart';
import '../../features/library_space/library_pdf_open.dart';
import '../../features/pdf_studio/services/studio_files.dart';
import '../../features/pdf_studio/services/studio_share.dart';
import '../../features/pdf_studio/widgets/studio_share_sheet.dart';
import '../../features/library_space/library_recent_files_card.dart';
import 'pdf_reader_screen.dart';
import 'profile_screen.dart';
import 'tools_screen.dart';
import 'purchases_screen.dart';
import 'quick_search_screen.dart';
import 'global_search_screen.dart';
import 'web_search_screen.dart';
import '../../services/global_pdf_search.dart';
import '../../services/global_search_history.dart';
import '../../services/web_pdf_recents.dart';
import '../../features/pdf_studio/services/studio_storage.dart';
import '../../features/pdf_studio/screens/generated_pdfs_screen.dart';
import '../widgets/app_bottom_sheet.dart';
import '../widgets/youtube_lecture_action.dart';
import '../../features/library_space/add_to_space.dart';
import '../../features/library_space/space_file_options.dart';
import 'quizzes_screen.dart';
import 'settings_screen.dart';

typedef _Destination = ({IconData icon, String label});

const List<_Destination> _destinations = [
  (icon: Icons.dashboard_outlined, label: 'Dashboard'),
  (icon: Icons.search, label: 'Search'),
  (icon: Icons.description_outlined, label: 'My Notes'),
  (icon: Icons.emoji_events_outlined, label: 'Quizzes'),
  (icon: Icons.workspace_premium_outlined, label: 'Purchases'),
  (icon: Icons.person_outline, label: 'Profile'),
  (icon: Icons.settings_outlined, label: 'Settings'),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.settings,
  });

  final SettingsController settings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _repo = NotesRepository();
  late GlobalPdfSearch _globalSearch;
  late GlobalSearchHistory _searchHistory;
  late GlobalSearchHistory _webSearchHistory;
  final _searchAccessRevision = ValueNotifier<int>(0);
  late OfflinePdfService _offline = OfflinePdfService(userId: _user?.uid);
  late final _updates = UpdateController(widget.settings);

  int _index = 0;
  late final _reminders = StudyReminders(_openReminder);
  final _recentFiles = ValueNotifier<List<LibraryEntry>>(const []);
  late WebPdfRecents _pdfRecents = WebPdfRecents(_offline.userId);
  int _recentLoad = 0;
  bool _openingRecentPdf = false;
  bool _receivingShare = false, _receivingJson = false;
  User? _user = verifiedAccount(FirebaseAuth.instance.currentUser);
  StreamSubscription<User?>? _authSub;
  Future<void>? _accountLoad;
  bool _authOpen = false;
  bool _profileReady = false;
  bool _setupRunning = false;
  String? _newTourUid;
  String? _completedTourUid;
  int _accountGeneration = 0;

  UserProfileData _profile = const UserProfileData();
  Set<String> _purchasedIds = const {};
  List<PdfNote> _purchasedNotes = const [];
  bool _loadingPurchases = false;

  List<UserPostSummary> _myPosts = const [];
  bool _loadingPosts = false;
  int _postsGeneration = 0;
  final _postsRevision = ValueNotifier<int>(0);

  List<OfflineNoteMeta> _offlineItems = const [];
  Set<String> _offlineIds = const {};

  @override
  void initState() {
    super.initState();
    _globalSearch = GlobalPdfSearch(userId: _user?.uid);
    _searchHistory = GlobalSearchHistory(userId: _user?.uid);
    _webSearchHistory = GlobalSearchHistory(userId: _user?.uid, web: true);
    unawaited(_repo.clearLegacyPremiumMetadata().catchError((Object _) {}));
    _pdfRecents.revision.addListener(_recentChanged);
    unawaited(_loadRecentFiles());
    unawaited(_checkStartupUpdate());
    unawaited(OfflinePdfService.clearLegacyTemporary());
    _loadOffline();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      LibraryShareReceiver.channel.setMethodCallHandler((call) async {
        if (call.method == 'available') unawaited(_receiveSharedPdfs());
      });
      StudioShareReceiver.channel.setMethodCallHandler((call) async {
        if (call.method == 'available') unawaited(_receiveSharedJson());
        if (call.method == 'failed' && mounted) {
          showMessage(context, call.arguments as String? ?? 'Could not read the shared JSON.', error: true);
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(BeuInbox.instance.start());
        unawaited(_reminders.attach());
        unawaited(_receiveSharedPdfs());
        unawaited(_receiveSharedJson());
      });
    }
    // Firebase sends the initial session and later sign-in/sign-out changes.
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      unawaited(_syncAccount(user));
    });
  }

  Future<void> _receiveSharedPdfs() async {
    if (!mounted || _receivingShare) return;
    _receivingShare = true;
    try {
      while (mounted) {
        final batch = await LibraryShareReceiver.take();
        if (batch == null) break;
        var saved = false;
        final service = _offline;
        bool active() => mounted && identical(service, _offline) && service.active.value;
        final store = LibraryStore(service.userId);
        try {
          if (!active()) continue;
          if (batch.files.isEmpty) {
            showMessage(context, 'No readable PDFs were shared.', error: true);
            continue;
          }
          final entries = await store.load();
          if (!active()) continue;
          final selection = await showLibraryShareSheet(context, batch: batch, entries: entries);
          if (selection == null || !active()) continue;
          showMessage(context, 'Adding PDFs to Space…');
          final prepared = await LibraryShareReceiver.prepare(batch.id, store.scope);
          if (!active()) continue;
          final result = await store.importShared(destination: selection.destination,
            newFolders: selection.newFolders, files: prepared.files, active: active);
          saved = true;
          if (active()) {
            unawaited(_loadRecentFiles());
            final failed = prepared.skipped;
            final message = result.added == 0 ? 'These PDFs are already in this folder.'
                : 'Added ${result.added} ${result.added == 1 ? 'PDF' : 'PDFs'} to Space.';
            showMessage(context, failed > 0 ? '$message $failed unavailable.' : message);
          }
        } catch (e) {
          if (active()) showError(context, e, fallback: 'Could not add the shared PDFs. Try again.');
        } finally {
          await LibraryShareReceiver.finish(batch.id, saved: saved);
        }
      }
    } catch (_) {
      // A missing native channel must not affect normal app startup.
    } finally {
      _receivingShare = false;
    }
  }

  Future<void> _receiveSharedJson() async {
    if (!mounted || _receivingJson) return;
    _receivingJson = true;
    try {
      while (mounted) {
        final shared = await StudioShareReceiver.take();
        if (shared == null || !mounted) break;
        if (_openingStudio) {
          showMessage(context, 'PDF Studio is already open. Close it and share the file again.', error: true);
          continue;
        }
        final mode = await detectStudioMode(shared.text);
        if (!mounted) break;
        if (mode == null) {
          showMessage(context, 'This JSON is not a NotesNav notes, PYQ or lab file.', error: true);
          continue;
        }
        final replace = await showStudioShareSheet(context, shared, mode);
        if (replace == true && mounted) unawaited(_openStudio(shared: shared));
      }
    } catch (_) {
      // A missing native channel must not affect normal app startup.
    } finally {
      _receivingJson = false;
    }
  }

  void _recentChanged() => unawaited(_loadRecentFiles());

  Future<void> _loadRecentFiles() async {
    final service = _offline;
    final generation = ++_recentLoad;
    try {
      final lists = await Future.wait([LibraryStore(service.userId).load(), _pdfRecents.loadAll()]);
      if (mounted && identical(service, _offline) && service.active.value && generation == _recentLoad) {
        _updateRecentFiles([...lists[0], ...lists[1]]);
      }
    } catch (_) { /* local library remains accessible for retry */ }
  }

  void _updateRecentFiles(List<LibraryEntry> entries) {
    final next = libraryRecentFiles(entries);
    final old = _recentFiles.value;
    // Timestamp-only changes do not change the card if the displayed order
    // and metadata stay the same.
    if (old.length == next.length && List.generate(next.length, (i) => i).every((i) {
      final a = old[i], b = next[i];
      return a.id == b.id && a.name == b.name && a.size == b.size &&
        a.uri == b.uri && a.recentPinnedAt == b.recentPinnedAt &&
        mapEquals(a.recentNote?.toJson(), b.recentNote?.toJson());
    })) return;
    _recentFiles.value = next;
  }

  Future<void> _openRecentPdf(LibraryEntry entry) async {
    if (_openingRecentPdf || entry.folder) return;
    if (entry.recentNote != null || entry.id.startsWith('web-')) {
      await _openTrackedRecent(entry);
      return;
    }
    final service = _offline;
    bool active() => mounted && identical(service, _offline) && service.active.value;
    final store = LibraryStore(service.userId);
    _openingRecentPdf = true;
    try {
      final entries = await store.load();
      if (!active()) return;
      final current = entries.where((e) => e.id == entry.id && !e.folder).firstOrNull;
      if (current == null) {
        unawaited(_loadRecentFiles());
        showMessage(context, 'This file is no longer in your library.');
        return;
      }
      Future<void> update(LibraryEntry Function(LibraryEntry) change) async {
        final latest = await store.load();
        if (!active()) return;
        final next = [for (final e in latest) e.id == current.id ? change(e) : e];
        await store.save(next, previous: latest);
        if (active()) unawaited(_loadRecentFiles());
      }
      await openLibraryPdf(context: context, service: service, entry: current,
        isActive: active,
        onOpened: (time) => update((e) => e.copy(opened: time)),
        onLocate: () async {
          final rows = await StudioFiles.channel.invokeListMethod<dynamic>('linkPdfs', {'multiple': false});
          if (!active() || rows == null || rows.isEmpty) return;
          final row = rows.first as Map;
          await update((e) => e.copy(uri: row['uri'] as String, size: (row['size'] as num?)?.toInt() ?? 0));
        });
    } catch (e) {
      if (active()) showError(context, e, fallback: 'Could not open the PDF. Try again.');
    } finally {
      _openingRecentPdf = false;
    }
  }

  Future<void> _openTrackedRecent(LibraryEntry entry) async {
    final service = _offline;
    bool active() => mounted && identical(service, _offline) && service.active.value;
    _openingRecentPdf = true;
    try {
      var note = WebPdfRecents.noteFor(entry);
      if (note.id.startsWith('studio-')) {
        final files = await StudioStorage(service.userId).list();
        if (!active()) return;
        final pdf = files.where((e) => 'studio-${e.id}' == note.id).firstOrNull;
        if (pdf == null) {
          showMessage(context, 'This generated PDF is no longer available.', error: true);
          return;
        }
        await previewStudioPdf(context, pdf, offlineService: service);
        return;
      }
      if (!note.isPremium && note.resolvedPdfUrl == null && await service.getOfflineNote(note.id) == null) {
        if (note.id.startsWith('web-')) {
          if (active()) showMessage(context, 'This offline copy is no longer available. Search for the PDF again.', error: true);
          return;
        }
        final resolved = await _repo.resolveOfflineNote(note.id);
        if (!active()) return;
        if (resolved == null) {
          showMessage(context, 'This PDF is no longer available.', error: true);
          return;
        }
        note = resolved.withoutPremiumDelivery();
      }
      if (active()) _openNote(note);
    } catch (error) {
      if (active()) showError(context, error, fallback: 'Could not open the PDF.');
    } finally {
      _openingRecentPdf = false;
    }
  }

  Future<void> _recentOptions(LibraryEntry entry) async {
    final service = _offline;
    bool active() => mounted && identical(service, _offline) && service.active.value;
    if (entry.isPdfReference || (entry.recentNote == null && !entry.id.startsWith('web-'))) {
      await showSpaceFileOptions(context: context, service: service, entry: entry,
        isActive: active, recent: true, onOpen: _openRecentPdf, onChanged: _loadRecentFiles);
      return;
    }
    final action = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
      AppSheetMenu(title: entry.name, icon: Icons.picture_as_pdf_outlined, children: [
        AppSheetActionRow(icon: Icons.open_in_new, title: 'Open PDF', onTap: () => Navigator.pop(ctx, 'open')),
        AddToSpaceMenuRow(onTap: () => Navigator.pop(ctx, 'space')),
        if (entry.recentNote != null && canShowYoutubeLectures(entry.recentNote!))
          YoutubeLectureMenuRow(onTap: () => Navigator.pop(ctx, 'youtube')),
        AppSheetActionRow(icon: Icons.push_pin_outlined, title: entry.recentPinnedAt > 0 ? 'Unpin' : 'Pin',
          onTap: () => Navigator.pop(ctx, 'pin')),
        AppSheetActionRow(icon: Icons.delete_outline, title: 'Remove from recent files', destructive: true,
          onTap: () => Navigator.pop(ctx, 'remove')),
      ]));
    if (!active()) return;
    if (action == 'open') await _openRecentPdf(entry);
    if (action == 'space') await addPdfToSpace(context, service, WebPdfRecents.noteFor(entry), size: entry.size);
    if (action == 'youtube' && active()) {
      final note = WebPdfRecents.noteFor(entry);
      await openYoutubeLectures(context, title: note.title, subject: note.subjectName, isPyq: note.isPyq);
    }
    if (action == 'pin') await _pdfRecents.togglePin(entry.id, active);
    if (action == 'remove') await _pdfRecents.remove(entry.id, active);
  }

  Future<void> _checkStartupUpdate() async {
    await widget.settings.load();
    if (mounted) await _updates.check(quiet: true);
  }

  @override
  void dispose() {
    _authSub?.cancel();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _reminders.dispose();
      LibraryShareReceiver.channel.setMethodCallHandler(null);
      StudioShareReceiver.channel.setMethodCallHandler(null);
    }
    _updates.dispose();
    _pdfRecents.revision.removeListener(_recentChanged);
    _recentFiles.dispose();
    _searchAccessRevision.dispose();
    _postsRevision.dispose();
    super.dispose();
  }

  Future<void> _loadOffline() async {
    final service = _offline;
    final items = await service.listOfflineNotes();
    if (!mounted || !identical(service, _offline)) return;
    _applyOffline(items);
  }

  void _applyOffline(List<OfflineNoteMeta> items) {
    if (identical(items, _offlineItems) || listEquals(items, _offlineItems)) return;
    setState(() {
      _offlineItems = items;
      _offlineIds = items.map((e) => e.id).toSet();
    });
    _searchAccessRevision.value++;
  }

  Future<void> _syncAccount(User? user) {
    if (!mounted) return Future<void>.value();
    user = verifiedAccount(user);
    if (_accountLoad != null && _user?.uid == user?.uid) return _accountLoad!;
    final changed = _user?.uid != user?.uid;
    if (changed) {
      _postsGeneration++;
      final oldUid = _user?.uid;
      if (oldUid != null) unawaited(_repo.clearUserPosts(oldUid).catchError((Object _) {}));
      _accountGeneration++;
      _newTourUid = null;
      _completedTourUid = null;
    }
    if (user == null || changed) {
      unawaited(ProfilePhotoCache.instance.clear());
    }
    if (changed) {
      _studioSession = null;
      final cleanup = _offline.deactivate();
      _offline = OfflinePdfService(userId: user?.uid, previousCleanup: cleanup);
    }
    setState(() {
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
      _globalSearch = GlobalPdfSearch(userId: user?.uid);
      unawaited(_searchHistory.retire());
      _searchHistory = GlobalSearchHistory(userId: user?.uid);
      unawaited(_webSearchHistory.retire());
      _webSearchHistory = GlobalSearchHistory(userId: user?.uid, web: true);
      _pdfRecents.revision.removeListener(_recentChanged);
      _pdfRecents = WebPdfRecents(user?.uid);
      _pdfRecents.revision.addListener(_recentChanged);
      _recentFiles.value = const [];
      unawaited(_loadRecentFiles());
      unawaited(_loadOffline());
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
      setState(() {
        _profile = profile;
        _profileReady = true;
        if (pendingTour && _completedTourUid != uid) _newTourUid = uid;
      });
      _scheduleAccountSetup();
    } catch (e) {
      if (mounted && _user?.uid == uid && generation == _accountGeneration) {
        showError(context, e, fallback: 'Could not load your profile. Try again.');
      }
    }
  }

  Future<void> _saveProfile(UserProfileData updated) async {
    final uid = _user?.uid;
    if (uid == null) return;
    await _repo.updateUserProfile(uid, updated);
    if (mounted && _user?.uid == uid) setState(() => _profile = updated);
  }

  Future<void> _saveEducation(UserProfileData updated) async {
    final uid = _user?.uid;
    if (uid == null) throw StateError('Sign in to save your course.');
    final next = _profile.copyWith(
      university: updated.university,
      branch: updated.branch,
      semester: updated.semester,
    );
    if (next.university == _profile.university && next.branch == _profile.branch &&
        next.semester == _profile.semester) return;
    await _repo.updateUserEducation(uid, next);
    if (mounted && _user?.uid == uid) {
      setState(() => _profile = _profile.copyWith(
        university: next.university, branch: next.branch, semester: next.semester,
      ));
    }
  }

  Future<void> _loadPurchases() async {
    final uid = _user?.uid;
    if (uid == null) {
      setState(() {
        _purchasedIds = const {};
        _purchasedNotes = const [];
      });
      return;
    }
    setState(() => _loadingPurchases = true);
    try {
      final notes = await _repo.getPurchasedNotes(uid);
      if (mounted && _user?.uid == uid) {
        _offline.setEntitlements(notes);
        setState(() {
          _purchasedNotes = notes;
          _purchasedIds = notes.map((n) => n.id).toSet();
        });
        _searchAccessRevision.value++;
        await _loadOffline();
      }
    } catch (e) {
      if (mounted && _user?.uid == uid) showError(context, e, fallback: 'Could not load purchases. Try again.');
    } finally {
      if (mounted && _user?.uid == uid) setState(() => _loadingPurchases = false);
    }
  }

  Future<void> _loadPosts() async {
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
      if (current()) showError(context, e, fallback: 'Could not load your notes. Try again.');
    } finally {
      if (current() && _loadingPosts) {
        _loadingPosts = false;
        _postsRevision.value++;
      }
    }
  }

  bool _isUnlocked(PdfNote note) {
    if (!note.isPremium) return true;
    if (_purchasedIds.contains(note.id)) return true;
    if (note.originalPdfId != null && _purchasedIds.contains(note.originalPdfId)) {
      return true;
    }
    return false;
  }

  Future<void> _openAuth({bool initialSignUp = false}) async {
    if (_authOpen || _setupRunning) return;
    _authOpen = true;
    try {
      final result = await Navigator.of(context).push<AuthResult>(
        MaterialPageRoute(builder: (_) => AuthScreen(initialSignUp: initialSignUp)),
      );
      if (!mounted) return;
      final user = verifiedAccount(FirebaseAuth.instance.currentUser);
      if (user != null) {
        if (result?.isNewUser == true) {
          // The result is authoritative even if local preferences failed.
          await _syncAccount(user);
          if (!mounted || _user?.uid != user.uid) return;
          if (_completedTourUid != user.uid) _newTourUid = user.uid;
        } else {
          await _syncAccount(user);
        }
      }
    } finally {
      _authOpen = false;
      if (mounted) {
        setState(() {});
        _scheduleAccountSetup();
      }
    }
  }

  void _scheduleAccountSetup() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_runAccountSetup());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _runAccountSetup() async {
    final uid = _user?.uid;
    if (uid == null || !_profileReady || _authOpen || _setupRunning ||
        ModalRoute.of(context)?.isCurrent != true) return;
    final generation = _accountGeneration;
    bool current() => mounted && _user?.uid == uid &&
        generation == _accountGeneration;
    final needsTour = _newTourUid == uid && _completedTourUid != uid;
    if (!needsTour && hasCompleteCourse(_profile)) return;
    _setupRunning = true;
    try {
      if (needsTour) {
        final finished = await Navigator.of(context).push<bool>(
          MaterialPageRoute(builder: (routeContext) => PopScope(
            canPop: false,
            child: OnboardingScreen(
              afterSignIn: true,
              onFinished: () => Navigator.of(routeContext).pop(true),
            ),
          )),
        );
        if (!current() || finished != true) return;
        _completedTourUid = uid;
        _newTourUid = null;
        await AccountOnboarding.complete(uid);
      }
      if (!current() || hasCompleteCourse(_profile)) return;
      await showEducationSelectSheet(
        context: context,
        initial: _profile,
        repo: _repo,
        requiredSelection: true,
        onSave: (updated) async {
          if (!current()) throw StateError('Your account changed. Sign in again.');
          await _saveEducation(updated);
        },
      );
    } finally {
      _setupRunning = false;
      if (mounted) setState(() {});
    }
  }

  void _openNote(PdfNote note, {VoidCallback? onOpened}) {
    if (!_isUnlocked(note)) {
      showPremiumLockSheet(
        context: context,
        note: note,
        repo: _repo,
        userEmail: _user?.email,
        onOpenLogin: () => _openAuth(),
      );
      return;
    }
    final service = _offline;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PdfReaderScreen(
          note: note,
          offlineService: service,
          onOpened: onOpened,
          onOfflineChanged: _loadOffline,
          onSaved: (saved) => unawaited(_offlineSaved(service, saved)),
        ),
      ),
    );
  }

  Future<void> _offlineSaved(OfflinePdfService service, OfflineNoteMeta saved) async {
    if (!mounted || !identical(service, _offline) || !service.active.value) return;
    try {
      await _loadOffline();
    } catch (_) {
      // The PDF was saved successfully; allow the library to reload on open.
    }
    if (!mounted || !identical(service, _offline) || !service.active.value) return;
    showMessage(context, 'Downloaded "${saved.title}"',
      duration: const Duration(seconds: 6),
      action: SnackBarAction(label: 'View', onPressed: () {
        if (mounted && identical(service, _offline) && service.active.value) {
          _openOfflineLibrary();
        }
      }),
    );
  }

  Future<void> _downloadWebPdf(OfflinePdfService service, PdfNote note) async {
    if (!mounted || !identical(service, _offline) || !service.active.value ||
        OfflinePdfService.isDownloading(note.id)) return;
    if (service.savedIds.value.contains(note.id)) {
      showMessage(context, 'Already saved in Offline Library.');
      return;
    }
    try {
      final saved = await service.saveNoteOffline(note);
      await _offlineSaved(service, saved);
    } catch (e) {
      if (mounted && identical(service, _offline) && service.active.value && !service.wasDownloadCancelled(note.id)) {
        showError(context, e, fallback: 'Could not save the PDF offline. Try again.');
      }
    }
  }

  Future<void> _toggleOffline(PdfNote note) async {
    final service = _offline;
    if (OfflinePdfService.isDownloading(note.id)) return;
    if (!_isUnlocked(note)) {
      _openNote(note);
      return;
    }
    if (_offlineIds.contains(note.id)) {
      try {
        await service.removeOfflineNote(note.id);
        await _loadOffline();
        if (mounted && identical(service, _offline)) showMessage(context, 'Removed "${note.title}" from offline storage.');
      } catch (e) {
        if (mounted && identical(service, _offline)) showError(context, e, fallback: 'Could not remove the offline copy. Try again.');
      }
      return;
    }
    showMessage(context, 'Saving "${note.title}" offline...');
    try {
      final saved = await service.saveNoteOffline(note);
      await _offlineSaved(service, saved);
    } catch (e) {
      if (mounted && identical(service, _offline) && !service.wasDownloadCancelled(note.id)) showError(context, e, fallback: 'Could not save the PDF offline. Try again.');
    }
  }

  void _openOfflineLibrary({String? recentId, bool recentOptions = false}) {
    final service = _offline;
    final initialItems = _offlineItems;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ValueListenableBuilder<bool>(
            valueListenable: service.active,
            builder: (context, active, child) => !active
                ? Scaffold(appBar: AppBar(title: const Text('Library')),
                    body: const Center(child: Text('Account changed. Reopen Library.')))
                : LibraryScreen(
            service: service,
            onOpenReference: _openRecentPdf,
            initialEntry: recentId, initialOptions: recentOptions,
            onEntriesChanged: (entries) {
              if (mounted && identical(service, _offline) && service.active.value) {
                unawaited(_loadRecentFiles());
              }
            },
            offline: OfflineScreen(
            items: initialItems,
            reload: () async {
              if (!service.active.value) return <OfflineNoteMeta>[];
              final items = await service.listOfflineNotes();
              final resolved = <String, PdfNote>{};
              // Best effort: older downloads never depend on the network.
              await Future.wait(items.where((item) => item.needsMetadata).map((item) async {
                try {
                  final note = await _repo.resolveOfflineNote(item.id)
                      .timeout(const Duration(seconds: 5));
                  if (note != null) resolved[item.id] = note;
                } catch (_) {}
              }));
              if (!service.active.value) return <OfflineNoteMeta>[];
              if (resolved.isNotEmpty) await service.updateOfflineMetadata(resolved);
              final current = await service.listOfflineNotes();
              if (mounted && identical(service, _offline) && service.active.value) _applyOffline(current);
              return current;
            },
            onOpenOffline: (item) async {
              final current = await service.getOfflineNote(item.id);
              if (!mounted || current == null || !service.active.value) return service.listOfflineNotes();
              await Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PdfReaderScreen(
                  note: PdfNote(
                    id: item.id, title: item.title, isPremium: item.isPremium,
                    subjectId: item.subjectId, subjectName: item.subjectName,
                    semesterId: item.semesterId, semesterName: item.semesterName,
                    isPyq: item.isPyq ?? false,
                    originalPdfId: item.originalPdfId,
                  ),
                  offlineService: service,
                  localFilePath: current.filePath,
                  onOfflineChanged: _loadOffline,
                  onSaved: (saved) => unawaited(_offlineSaved(service, saved)),
                ),
              ));
              await _loadOffline();
              return service.active.value ? _offlineItems : const <OfflineNoteMeta>[];
            },
            onRemoveOffline: (item) async {
              try {
                await service.removeOfflineNote(item.id);
                await _loadOffline();
                if (mounted) showMessage(context, 'Removed "${item.title}" from offline storage.');
              } catch (e) {
                if (mounted) showError(context, e, fallback: 'Could not remove the offline copy. Try again.');
              }
              return service.active.value ? _offlineItems : const <OfflineNoteMeta>[];
            },
          ),
          ),
        ),
      ),
    );
  }

  void _openMyNotes() {
    final account = _user?.uid;
    final generation = _accountGeneration;
    bool current() => mounted && _user?.uid == account && generation == _accountGeneration;
    unawaited(_loadPosts());
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ValueListenableBuilder<int>(valueListenable: _postsRevision,
          builder: (context, _, child) => !current()
            ? Scaffold(appBar: AppBar(title: const Text('My Notes')), body: const Center(child: Text('Account changed.')))
            : MyNotesScreen(
          userEmail: _user?.email,
          posts: _myPosts,
          loading: _loadingPosts,
          onDeletePost: (post) async {
            final uid = _user?.uid;
            if (uid == null || !current()) return;
            _postsGeneration++;
            try {
              await _repo.deleteUserPost(uid, post.id);
              if (!current()) return;
              _myPosts = _myPosts.where((p) => p.id != post.id).toList();
              _postsRevision.value++;
              await _loadPosts();
              if (mounted) showMessage(context, 'Deleted "${post.title}".');
            } catch (e) {
              if (current()) showError(context, e, fallback: 'Could not delete the note. Try again.');
            }
          },
          onOpenLogin: () {
            Navigator.pop(context);
            _openAuth();
          },
        )),
      ),
    );
  }

  // The existing course-filter Quick Search tab remains unchanged.
  bool _openingGlobalSearch = false;
  bool _openingWebSearch = false;

  Future<void> _openWebSearch({String query = ''}) async {
    if (_openingWebSearch) return;
    _openingWebSearch = true;
    final service = _offline;
    final history = _webSearchHistory;
    final preference = '${_profile.university} ${_profile.branch} ${_profile.semester}';
    bool active() => mounted && identical(service, _offline) && service.active.value;
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) =>
        ValueListenableBuilder<bool>(valueListenable: service.active,
          builder: (context, isActive, _) {
            if (!isActive || !active()) return Scaffold(
              appBar: AppBar(title: const Text('Web search')),
              body: const Center(child: Text('Account changed. Open search again.')));
            return WebSearchScreen(initialQuery: query, preference: preference,
              offlineService: service, searchHistory: history,
              onDownload: (note) { if (active()) unawaited(_downloadWebPdf(service, note)); },
              onOpenPdf: (note) { if (active()) _openNote(note); });
          },
        ),
      ));
    } finally {
      _openingWebSearch = false;
    }
  }

  Future<void> _openGlobalSearch() async {
    if (_openingGlobalSearch) return;
    _openingGlobalSearch = true;
    try {
    final service = _offline;
    final search = _globalSearch;
    final history = _searchHistory;
    bool active() => mounted && identical(service, _offline) && service.active.value;
    await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) =>
      ValueListenableBuilder<bool>(valueListenable: service.active,
        builder: (context, isActive, _) {
          if (!isActive) return Scaffold(appBar: AppBar(title: const Text('Search notes')),
            body: const Center(child: Text('Account changed. Open search again.')));
          return ValueListenableBuilder<int>(valueListenable: _searchAccessRevision,
            builder: (context, _, child) => GlobalSearchScreen(
              offlineService: service,
              history: history,
              onWebSearch: (query) { if (active()) unawaited(_openWebSearch(query: query)); },
              search: search.search,
              watchSearch: (query, onMiss) => search.watch(query, onMiss: onMiss),
              purchasedIds: _purchasedIds,
              offlineIds: _offlineIds,
              onOpenNote: (note) {
                if (active()) _openNote(note);
              },
              onToggleOffline: (note) {
                if (active()) unawaited(_toggleOffline(note));
              },
            ),
          );
        },
      )));
    } finally {
      _openingGlobalSearch = false;
    }
  }

  Widget _quickSearch({required bool active}) => QuickSearchScreen(
        offlineService: _offline,
        active: active,
        repo: _repo,
        purchasedIds: _purchasedIds,
        offlineIds: _offlineIds,
        onOpenNote: _openNote,
        onToggleOffline: _toggleOffline,
      );

  bool _showingNotices = false;

  Future<void> _openNotices() async {
    if (!mounted) return;
    if (_showingNotices) {
      await BeuInbox.instance.refresh(force: true);
      return;
    }
    _showingNotices = true;
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => BeuNoticesScreen(openPdf: (note) {
          if (mounted) _openNote(note);
        }),
      ));
    } finally {
      _showingNotices = false;
    }
  }

  void _openReminder(ReminderTarget target) {
    if (!mounted) return;
    switch (target) {
      case ReminderTarget.beu:
        unawaited(_openNotices());
      case ReminderTarget.focus:
        if (!StudyFocusScreen.visible) {
          Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const StudyFocusScreen()));
        }
      case ReminderTarget.quick:
        if (ModalRoute.of(context)?.isCurrent == true) {
          _openSearchTab();
        } else {
          // Preserve the existing route, including any unsaved editor work.
          final service = _offline;
          Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Quick Search')),
            body: SafeArea(top: false, child: ValueListenableBuilder<bool>(
              valueListenable: service.active, builder: (_, active, __) =>
                active && mounted && identical(service, _offline)
                  ? _quickSearch(active: true)
                  : const Center(child: Text('Account changed. Reopen search.')))),
          )));
        }
      case ReminderTarget.global:
        unawaited(_openGlobalSearch());
    }
  }

  void _openSearchTab() => _selectTab(1);
  void _openNotesTab() => _selectTab(2);
  void _openQuizTab() => _selectTab(3);
  void _selectTab(int index) {
    if (_index != index) setState(() => _index = index);
  }

  // Root Back should behave like Home on Android: keep the current activity
  // and Flutter tree in its task. The OS can still reclaim the process.
  Future<void> _backgroundTask() async {
    try {
      final moved = await const MethodChannel('notesnav/task').invokeMethod<bool>('background');
      if (moved != true) await SystemNavigator.pop();
    } on PlatformException {
      await SystemNavigator.pop();
    } on MissingPluginException {
      await SystemNavigator.pop();
    }
  }
  bool _openingTools = false;
  Future<void> _openTools() async {
    if (_openingTools) return;
    _openingTools = true;
    final service = _offline;
    bool active() => mounted && identical(service, _offline) && service.active.value;
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) =>
        ValueListenableBuilder<bool>(valueListenable: service.active,
          builder: (_, isActive, __) => isActive && active()
            ? ToolsScreen(onOpenPdfStudio: () { if (active()) _openStudio(); },
                onOpenWebSearch: () { if (active()) unawaited(_openWebSearch()); })
            : Scaffold(appBar: AppBar(title: const Text('Tools')),
                body: const Center(child: Text('Account changed. Open Tools again.'))))));
    } finally { _openingTools = false; }
  }

  StudioSession? _studioSession;
  bool _openingStudio = false;

  Future<void> _openStudio({SharedStudioJson? shared}) async {
    if (_openingStudio) return;
    _openingStudio = true;
    final service = _offline;
    final session = _studioSession ??= StudioSession(service.userId);
    try {
      session.prepare();
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PdfStudioScreen(userId: service.userId,
          offlineService: service, session: session, shared: shared),
      ));
    } finally {
      _openingStudio = false;
    }
  }

  String? _dashboardName, _dashboardUniversity;
  Set<String>? _dashboardPurchased, _dashboardOffline;
  OfflinePdfService? _dashboardService;
  bool? _dashboardSignedIn;
  DashboardScreen? _dashboard;
  DashboardScreen _dashboardFor(String name) {
    final university = _profile.university.trim();
    if (_dashboardName != name || _dashboardUniversity != university || _dashboard == null ||
        !identical(_dashboardPurchased, _purchasedIds) || !identical(_dashboardOffline, _offlineIds) || !identical(_dashboardService, _offline) ||
        _dashboardSignedIn != (_user != null)) {
      _dashboardName = name;
      _dashboardUniversity = university;
      _dashboardPurchased = _purchasedIds;
      _dashboardOffline = _offlineIds;
      _dashboardService = _offline;
      _dashboardSignedIn = _user != null;
      _dashboard = DashboardScreen(name: name, university: university,
        onOpenMyNotes: _openNotesTab, onOpenQuizzes: _openQuizTab,
        recentNotes: _user == null ? null : RecentNotesCard(repo: _repo, offlineService: _offline,
          isUnlocked: _isUnlocked, offlineIds: _offlineIds,
          onOpenNote: _openNote, onToggleOffline: (n) => unawaited(_toggleOffline(n))),
        recentFiles: ValueListenableBuilder<List<LibraryEntry>>(
          valueListenable: _recentFiles,
          builder: (_, entries, __) => entries.isEmpty ? const SizedBox.shrink() : LibraryRecentFilesCard(
            entries: entries, initiallyExpanded: true,
            onOpen: _openRecentPdf,
            onOptions: (entry) => unawaited(_recentOptions(entry))),
        ));
    }
    return _dashboard!;
  }

  @override
  Widget build(BuildContext context) {
    final name = _profile.displayName.trim().isNotEmpty ? _profile.displayName.trim()
        : _user?.displayName ?? _user?.email?.split('@').first ?? 'Student';
    final pages = [
      _dashboardFor(name),
      _quickSearch(active: _index == 1),
      CourseNotesScreen(
        offlineService: _offline,
        active: _index == 2,
        userEmail: _user?.email,
        profile: _profile,
        repo: _repo,
        purchasedIds: _purchasedIds,
        offlineIds: _offlineIds,
        onSaveProfile: _saveEducation,
        onOpenLogin: () => _openAuth(),
        onOpenNote: _openNote,
        onToggleOffline: _toggleOffline,
      ),
      QuizzesScreen(
        repo: _repo,
        userId: _user?.uid,
        profile: _profile,
        isSignedIn: _user != null,
        onOpenLogin: () => _openAuth(),
        onSaveProfile: _saveEducation,
      ),
      PurchasesScreen(
        offlineService: _offline,
        userEmail: _user?.email,
        notes: _purchasedNotes,
        loading: _loadingPurchases,
        offlineIds: _offlineIds,
        onOpenLogin: () => _openAuth(),
        onOpenNote: _openNote,
        onSaveOffline: _toggleOffline,
      ),
      ProfileScreen(
        user: _user,
        profile: _profile,
        repo: _repo,
        onSaveProfile: _saveProfile,
        onOpenLogin: () => _openAuth(),
        onAuthChanged: () => unawaited(_syncAccount(FirebaseAuth.instance.currentUser)),
        shortcuts: ProfileShortcuts(offlineCount: _offlineItems.length,
          notices: BeuBell(onTap: () => unawaited(_openNotices())),
          onOpenQuickSearch: _openSearchTab, onOpenQuizzes: _openQuizTab,
          onOpenOffline: _openOfflineLibrary, onOpenMyNotes: _openNotesTab,
          onOpenTools: () => unawaited(_openTools())),
      ),
      SettingsScreen(
        settings: widget.settings,
        updates: _updates,
        offlineService: _offline,
        offlineItems: _offlineItems,
        onOfflineChanged: _loadOffline,
        onExplore: () => _selectTab(1),
      ),
    ];

    final wide = MediaQuery.sizeOf(context).width >= 640;

    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return PopScope<void>(
      canPop: !android,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && android && ModalRoute.of(context)?.isCurrent == true) {
          unawaited(_backgroundTask());
        }
      },
      child: Scaffold(
      appBar: AppBar(
        titleSpacing: 10,
        actionsPadding: const EdgeInsets.only(right: 4),
        title: const FittedBox(fit: BoxFit.scaleDown, child: NotesNavBrand()),
        actions: [
          SizedBox(width: 41, child: IconButton(
            onPressed: () => _openWebSearch(),
            icon: const Icon(Icons.travel_explore),
            tooltip: 'Web search',
          )),
          SizedBox(width: 41, child: IconButton(
            onPressed: _openGlobalSearch,
            icon: const Icon(Icons.search),
            tooltip: 'Search notes',
          )),
          SizedBox(width: 41, child: IconButton(
            onPressed: () => unawaited(_openTools()),
            icon: Icon(Icons.widgets_rounded, size: 28, color: Theme.of(context).colorScheme.primary),
            tooltip: 'Tools',
          )),
          SizedBox(width: 41, child: IconButton(
            onPressed: _openOfflineLibrary,
            icon: const _LibraryActivityIcon(),
            tooltip: 'Library',
          )),
        ],
      ),
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: _selectTab,
                  labelType: NavigationRailLabelType.all,
                  destinations: _destinations
                      .map(
                        (d) => NavigationRailDestination(
                          icon: Icon(d.icon),
                          label: Text(d.label),
                        ),
                      )
                      .toList(),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: LazyTabStack(key: ValueKey(_accountGeneration), index: _index, children: pages,
                  swipe: !wide, onIndexChanged: _selectTab)),
              ],
            )
          : LazyTabStack(key: ValueKey(_accountGeneration), index: _index, children: pages,
                  swipe: !wide, onIndexChanged: _selectTab),
      bottomNavigationBar: wide
          ? null
          : _ScrollableBottomNav(
              selectedIndex: _index,
              onDestinationSelected: _selectTab,
            ),
    ));
  }
}

class _ScrollableBottomNav extends StatelessWidget {
  const _ScrollableBottomNav({
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      color: colors.surfaceContainer,
      elevation: 0,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            spacing: 8,
            children: List.generate(_destinations.length, (i) {
              final d = _destinations[i];
              final selected = i == selectedIndex;
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => onDestinationSelected(i),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 74),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? colors.secondaryContainer
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(
                            d.icon,
                            size: 22,
                            color: selected
                                ? colors.onSecondaryContainer
                                : colors.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          d.label,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: selected
                                ? colors.onSurface
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _LibraryActivityIcon extends StatelessWidget {
  const _LibraryActivityIcon();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: OfflinePdfService.downloadActivity,
    child: const LibraryShelfIcon(),
    builder: (_, downloading, icon) => Stack(clipBehavior: Clip.none, children: [
      icon!,
      if (downloading) const Positioned(right: -2, top: -2,
        child: _ActivityDot()),
    ]),
  );
}

class _ActivityDot extends StatefulWidget {
  const _ActivityDot();

  @override
  State<_ActivityDot> createState() => _ActivityDotState();
}

class _ActivityDotState extends State<_ActivityDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController pulse = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: FadeTransition(
    opacity: Tween<double>(begin: .35, end: 1).animate(pulse),
    child: Container(width: 9, height: 9, decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: const Color(0xff36c977),
      border: Border.all(color: Theme.of(context).colorScheme.surface, width: 1.4),
    )),
  ));
}
