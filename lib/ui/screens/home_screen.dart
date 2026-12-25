import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/platform/platform_capabilities.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';

import '../../controllers/settings_controller.dart';
import '../../features/home/controllers/home_account_controller.dart';
import '../../features/home/controllers/home_file_controller.dart';
import '../../features/home/controllers/home_dashboard_controller.dart';
import '../../features/notices/beu_notices.dart';
import '../../services/study_reminders.dart';
import '../../features/focus/focus_screen.dart';
import '../../features/chat_capture/chat_to_pdf_screen.dart';
import '../../features/pdf_studio/screens/pdf_studio_screen.dart';
import '../../features/home/widgets/lazy_tab_stack.dart';
import '../../features/home/widgets/home_navigation.dart';
import '../../features/home/controllers/home_navigation_controller.dart';
import '../../controllers/update_controller.dart';
import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import '../../services/email_auth_service.dart';
import '../../services/account_onboarding.dart';
import '../../services/offline_pdf_service.dart';
import '../widgets/messages.dart';
import '../widgets/notesnav_logo.dart';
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
import '../../features/pdf_studio/services/studio_share.dart';
import 'pdf_reader_screen.dart';
import 'profile_screen.dart';
import 'tools_screen.dart';
import 'purchases_screen.dart';
import 'quick_search_screen.dart';
import 'global_search_screen.dart';
import 'web_search_screen.dart';
import 'quizzes_screen.dart';
import 'settings_screen.dart';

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
  late final _account = HomeAccountController(
    repository: _repo, initialUser: FirebaseAuth.instance.currentUser,
    onChanged: () { if (mounted) setState(() {}); },
    onScopeChanged: _accountScopeChanged,
    onProfileReady: (uid, pendingTour) {
      if (pendingTour && _completedTourUid != uid) _newTourUid = uid;
      _scheduleAccountSetup();
    },
    onError: (error, fallback) {
      if (mounted) showError(context, error, fallback: fallback);
    },
  );
  User? get _user => _account.user;
  int get _accountGeneration => _account.generation;
  UserProfileData get _profile => _account.profile;
  bool get _profileReady => _account.profileReady;
  Set<String> get _purchasedIds => _account.purchasedIds;
  List<PdfNote> get _purchasedNotes => _account.purchasedNotes;
  bool get _loadingPurchases => _account.loadingPurchases;
  List<UserPostSummary> get _myPosts => _account.myPosts;
  bool get _loadingPosts => _account.loadingPosts;
  List<OfflineNoteMeta> get _offlineItems => _account.offlineItems;
  Set<String> get _offlineIds => _account.offlineIds;
  OfflinePdfService get _offline => _account.offline;
  ValueListenable<int> get _searchAccessRevision => _account.searchAccessRevision;
  ValueListenable<int> get _postsRevision => _account.postsRevision;
  Future<void> _loadOffline() => _account.loadOffline();
  void _applyOffline(List<OfflineNoteMeta> items) => _account.applyOffline(items);
  Future<void> _syncAccount(User? user) => _account.syncAccount(user);
  Future<void> _saveProfile(UserProfileData profile) => _account.saveProfile(profile);
  Future<void> _saveEducation(UserProfileData profile) => _account.saveEducation(profile);
  Future<void> _loadPosts() => _account.loadPosts();
  bool _isUnlocked(PdfNote note) => _account.isUnlocked(note);

  late final _updates = UpdateController(widget.settings);
  final _navigation = HomeNavigationController();
  int get _index => _navigation.index;
  late final _reminders = StudyReminders(_openReminder);
  late final _files = HomeFileController(
    repository: _repo, currentService: () => _offline,
    currentContext: () => context, isMounted: () => mounted,
    onOpenNote: _openNote, isStudioOpen: () => _navigation.isOpen(HomeRoute.studio),
    onOpenStudio: (shared) => _openStudio(shared: shared),
  );
  ValueListenable<List<LibraryEntry>> get _recentFiles => _files.recentFiles;
  bool _authOpen = false;
  bool _setupRunning = false;
  String? _newTourUid;
  String? _completedTourUid;

  void _accountScopeChanged() {
    _newTourUid = null;
    _completedTourUid = null;
    _studioSession = null;
    _files.changeAccount();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_repo.clearLegacyPremiumMetadata().catchError((Object _) {}));
    _files.start();
    unawaited(_checkStartupUpdate());
    unawaited(OfflinePdfService.clearLegacyTemporary());
    _loadOffline();
    if (PlatformCapabilities.current.android) {
      _chatShareChannel.setMethodCallHandler((call) async {
        if (call.method == 'linkAvailable') unawaited(_receiveSharedChat());
        if (call.method == 'invalidLink' && mounted) {
          showMessage(context, 'Share a public ChatGPT conversation link.', error: true);
        }
      });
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
        unawaited(_receiveSharedChat());
      });
    }
    // Firebase sends the initial session and later sign-in/sign-out changes.
    _account.start(FirebaseAuth.instance.authStateChanges());
  }

  static const _chatShareChannel = MethodChannel('notesnav/chat_capture');
  bool _chatShareOpen = false;
  Future<void> _receiveSharedChat() async {
    if (!mounted || _chatShareOpen) return;
    _chatShareOpen = true;
    try {
      final link = await _chatShareChannel.invokeMethod<String>('takeLink');
      if (!mounted || link == null) return;
      if (_navigation.isOpen(HomeRoute.studio) || _navigation.isOpen(HomeRoute.tools)) {
        await Clipboard.setData(ClipboardData(text: link));
        if (mounted) showMessage(context, 'Chat link copied. Paste it in Chat to PDF.');
        return;
      }
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => ChatToPdfScreen(initialLink: link)));
    } on PlatformException catch (_) {
      if (mounted) showMessage(context, 'Could not import the shared link.', error: true);
    } on MissingPluginException catch (_) {
      // Older Android builds may not have the share receiver.
    } finally { _chatShareOpen = false; }
  }

  Future<void> _receiveSharedPdfs() => _files.receiveSharedPdfs();
  Future<void> _receiveSharedJson() => _files.receiveSharedJson();
  Future<void> _loadRecentFiles() => _files.loadRecentFiles();
  Future<void> _openRecentPdf(LibraryEntry entry) => _files.openRecentPdf(entry);
  Future<void> _recentOptions(LibraryEntry entry) => _files.recentOptions(entry);

  Future<void> _checkStartupUpdate() async {
    await widget.settings.load();
    if (mounted && PlatformCapabilities.current.apkUpdates) await _updates.check(quiet: true);
  }

  @override
  void dispose() {
    _account.dispose();
    if (PlatformCapabilities.current.android) {
      _reminders.dispose();
      _chatShareChannel.setMethodCallHandler(null);
      LibraryShareReceiver.channel.setMethodCallHandler(null);
      StudioShareReceiver.channel.setMethodCallHandler(null);
    }
    _updates.dispose();
    _files.dispose();
    super.dispose();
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
            try {
              await _account.deletePost(post);
              if (!current()) return;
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

  Future<void> _openWebSearch({String query = ''}) async {
    if (!_navigation.tryOpen(HomeRoute.webSearch)) return;
    final service = _offline;
    final history = _account.webSearchHistory;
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
      _navigation.close(HomeRoute.webSearch);
    }
  }

  Future<void> _openGlobalSearch() async {
    if (!_navigation.tryOpen(HomeRoute.globalSearch)) return;
    try {
    final service = _offline;
    final search = _account.globalSearch;
    final history = _account.searchHistory;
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
      _navigation.close(HomeRoute.globalSearch);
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


  Future<void> _openNotices() async {
    if (!mounted) return;
    if (!_navigation.tryOpen(HomeRoute.notices)) {
      await BeuInbox.instance.refresh(force: true);
      return;
    }
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => BeuNoticesScreen(openPdf: (note) {
          if (mounted) _openNote(note);
        }),
      ));
    } finally {
      _navigation.close(HomeRoute.notices);
    }
  }

  void _openReminder(ReminderTarget target) {
    if (!mounted) return;
    switch (target) {
      case ReminderTarget.resources:
        unawaited(_openWebSearch());
      case ReminderTarget.beu:
        unawaited(_openNotices());
      case ReminderTarget.focus:
        unawaited(_openFocus());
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
    if (_navigation.select(index)) setState(() {});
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
  Future<void> _openTools() async {
    if (!_navigation.tryOpen(HomeRoute.tools)) return;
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
    } finally { _navigation.close(HomeRoute.tools); }
  }

  Future<void> _openFocus() async {
    if (!mounted) return;
    if (!PlatformCapabilities.current.focusMode) {
      showMessage(context, PlatformCapabilities.focusUnavailable);
      return;
    }
    if (StudyFocusScreen.visible || !_navigation.tryOpen(HomeRoute.focus)) return;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const StudyFocusScreen()));
    } finally {
      _navigation.close(HomeRoute.focus);
    }
  }

  StudioSession? _studioSession;

  Future<void> _openStudio({SharedStudioJson? shared}) async {
    if (!PlatformCapabilities.current.pdfStudio) {
      if (mounted) showMessage(context, PlatformCapabilities.studioUnavailable);
      return;
    }
    if (!_navigation.tryOpen(HomeRoute.studio)) return;
    final service = _offline;
    final session = _studioSession ??= StudioSession(service.userId);
    try {
      session.prepare();
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PdfStudioScreen(userId: service.userId,
          offlineService: service, session: session, shared: shared),
      ));
    } finally {
      _navigation.close(HomeRoute.studio);
    }
  }

  final _dashboard = HomeDashboardController();
  DashboardScreen _dashboardFor(String name) => _dashboard.build(
    name: name, university: _profile.university.trim(), signedIn: _user != null,
    purchasedIds: _purchasedIds, offlineIds: _offlineIds, service: _offline,
    repo: _repo, onOpenNotes: _openNotesTab, onOpenQuizzes: _openQuizTab,
    onOpenFocus: () => unawaited(_openFocus()), onOpenStudio: () => unawaited(_openStudio()),
    isUnlocked: _isUnlocked, onOpenNote: _openNote, onToggleOffline: _toggleOffline,
    recentFiles: _recentFiles, onOpenRecent: _openRecentPdf, onRecentOptions: _recentOptions,
  );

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

    final android = PlatformCapabilities.current.android;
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
            icon: const HomeLibraryActivityIcon(),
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
                  destinations: homeDestinations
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
          : HomeBottomNavigation(
              selectedIndex: _index,
              onDestinationSelected: _selectTab,
            ),
    ));
  }
}
