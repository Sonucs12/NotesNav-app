import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/note_models.dart';
import '../../services/web_resource_search.dart';
import '../../services/web_search_worker.dart';
import '../../services/web_pdf_recents.dart';
import '../../services/web_search_session.dart';
import '../../services/global_search_history.dart';
import '../../services/global_pdf_search.dart';
import '../widgets/search_suggestions.dart';
import '../../services/offline_pdf_service.dart';
import '../../features/library_space/library_recent_files_card.dart';
import '../../features/library_space/library_store.dart';
import '../../core/utils/file_size.dart';
import '../widgets/app_bottom_sheet.dart';
import '../widgets/note_tile.dart';
import '../widgets/note_type_icon.dart';
import '../widgets/pdf_download_actions.dart';
import '../widgets/web_pdf_options_sheet.dart';
import '../../features/library_space/add_to_space.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_segmented_tabs.dart';
import '../widgets/app_swipe_tab_pager.dart';
import '../widgets/skeleton.dart';
import '../widgets/web_search_illustration.dart';
import '../widgets/messages.dart';
import '../widgets/list_row_style.dart';
import '../widgets/ui_spacing.dart';

class WebSearchScreen extends StatefulWidget {
  const WebSearchScreen({super.key, this.initialQuery = '', required this.onOpenPdf,
    this.service, this.preference = '', this.offlineService, this.onOpenTrackedPdf, this.searchHistory, this.onDownload});
  final String initialQuery;
  final String preference;
  final ValueChanged<PdfNote> onOpenPdf;
  final ValueChanged<PdfNote>? onDownload;
  final void Function(PdfNote note, VoidCallback onOpened)? onOpenTrackedPdf;
  final OfflinePdfService? offlineService;
  final GlobalSearchHistory? searchHistory;
  final WebResourceService? service;

  @override
  State<WebSearchScreen> createState() => _WebSearchScreenState();
}

class _WebSearchScreenState extends State<WebSearchScreen> {
  late final _controller = TextEditingController(text: widget.initialQuery);
  late final _service = widget.service ?? WebResourceService.instance;
  late final _field = AppSearchField(hintText: 'Search the educational web…',
    rotatingHints: const ['Books: R.S. Khurmi', 'Notes: BEU CSE 3rd sem',
      'PYQs: BEU AI 2026', 'Syllabus: GATE 2027 CSE', 'Notes: SBTE Python'],
    controller: _controller, onChanged: _change, onSubmitted: _submit);
  final _rankWorker = WebSearchWorker();
  final _completions = ValueNotifier<List<String>>(const []);
  final _results = {for (final filter in WebFilter.values) filter: ValueNotifier<_TabSnapshot>(const _TabSnapshot())};
  final _loadState = ValueNotifier<({bool loading, bool failed})>((loading: false, failed: false));
  bool _loadingIndex = false;
  final _selectedFilter = ValueNotifier(WebFilter.all);
  final _tabCounts = ValueNotifier<Map<WebFilter, int>>(const {});
  final _showWebPages = {for (final filter in WebFilter.values) filter: ValueNotifier(false)};
  final _pages = PageController();
  final _offsets = <WebFilter, double>{};
  final _scrolls = <WebFilter, ScrollController>{};
  int _rankedAt = 0;
  bool _restored = false;
  bool _resultsDirty = true;
  Timer? _sessionSave;
  final _storage = PageStorageBucket();
  bool _animateIntro = true;
  final _suggestionQuery = ValueNotifier<String?>('');
  late final _history = WebPdfRecents(widget.offlineService?.userId);
  final _recents = ValueNotifier<List<LibraryEntry>>(const []);
  bool get _active => mounted && (widget.offlineService?.active.value ?? true) &&
      (widget.searchHistory?.active ?? true);
  WebResourceIndex? _index;
  Map<String, WebResource> _indexedRows = const {};
  WebFilter get _filter => _selectedFilter.value;
  Timer? _debounce, _mergeDebounce;
  StreamSubscription<List<WebResource>>? _liveSubscription;
  String _query = '';
  int _generation = 0, _rankRevision = 0;
  bool _liveStarted = false;
  final _liveRows = <String, WebResource>{};

  static const _tabs = [
    AppTabItem(value: WebFilter.all, label: 'All'),
    AppTabItem(value: WebFilter.notes, label: 'Notes'),
    AppTabItem(value: WebFilter.pyq, label: 'PYQs'),
    AppTabItem(value: WebFilter.syllabus, label: 'Syllabus'),
    AppTabItem(value: WebFilter.book, label: 'Books'),
    AppTabItem(value: WebFilter.official, label: 'Official'),
  ];

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery.trim();
    if (_query.isNotEmpty) {
      _animateIntro = false;
      for (final notifier in _results.values) { notifier.value = _TabSnapshot(query: _query); }
    }
    _suggestionQuery.value = _query.isEmpty ? '' : null;
    final history = widget.searchHistory;
    if (history != null) unawaited(history.load());
    if (_query.isNotEmpty) {
      _restored = true;
      _saveSession(immediate: true);
      _startSearch();
    } else if (history != null) {
      unawaited(_restoreSession());
    } else {
      _restored = true;
    }
    _history.revision.addListener(_recentChanged);
    if (widget.offlineService != null || widget.onOpenTrackedPdf != null) unawaited(_loadRecents());
    final offline = widget.offlineService;
    if (offline != null) unawaited(offline.listOfflineNotes().then<void>((_) {}).catchError((Object _) {}));
  }

  Future<void> _restoreSession() async {
    final history = widget.searchHistory;
    final generation = _generation;
    WebSearchSession? saved;
    try {
      final raw = await history?.readSession();
      final view = await history?.readView();
      saved = raw != null && raw.length > 100000
          ? await compute(_decodeSession, (raw, view))
          : WebSearchSession.decode(raw, view: view);
    } catch (_) {}
    if (!_active || generation != _generation || _query.isNotEmpty) return;
    _restored = true;
    if (saved == null || saved.query.isEmpty || saved.preference != widget.preference) return;
    _query = saved.query;
    _controller.value = TextEditingValue(text: _query,
      selection: TextSelection.collapsed(offset: _query.length));
    _animateIntro = false;
    _suggestionQuery.value = null;
    _rankedAt = saved.rankedAt;
    _resultsDirty = false;
    _offsets.addAll(saved.offsets);
    for (final filter in WebFilter.values) {
      final row = saved.tabs[filter];
      _showWebPages[filter]!.value = saved.expanded.contains(filter);
      _results[filter]!.value = _TabSnapshot(query: _query, ready: saved.ready,
        rows: row?.matches ?? const [], related: row?.related ?? const []);
    }
    if (saved.ready) {
      _tabCounts.value = {for (final e in saved.tabs.entries)
        e.key: e.value.matches.length + e.value.related.length};
    }
    final restoredFilter = saved.filter == WebFilter.pdf ? WebFilter.all : saved.filter;
    _selectedFilter.value = restoredFilter;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_active && generation == _generation && _pages.hasClients) {
        _pages.jumpToPage(_tabs.indexWhere((tab) => tab.value == restoredFilter));
      }
    });
    if (!saved.ready || !saved.fresh) _startSearch();
  }

  void _saveSession({bool immediate = false}) {
    final history = widget.searchHistory;
    if (!_active || !_restored || history == null) return;
    _sessionSave?.cancel();
    void save() {
      if (!_active) return;
      if (_query.isEmpty) {
        unawaited(history.saveSession(null));
        return;
      }
      if (_query.length > 256) {
        unawaited(history.saveSession(null));
        return;
      }
      final session = WebSearchSession(query: _query, preference: widget.preference,
        filter: _filter, rankedAt: _rankedAt,
        tabs: {for (final e in _results.entries)
          if (e.value.value.ready && e.value.value.query == _query)
            e.key: (matches: e.value.value.rows, related: e.value.value.related)},
        expanded: {for (final e in _showWebPages.entries) if (e.value.value) e.key},
        offsets: Map.of(_offsets));
      if (!_resultsDirty) {
        unawaited(history.saveView(session.encodeView()));
        return;
      }
      _resultsDirty = false;
      final size = session.tabs.values.fold<int>(0,
        (count, rows) => count + rows.matches.length + rows.related.length);
      unawaited(history.saveSessionWith(() async => size > 250
        ? await compute(_encodeSession, session) : session.encode()));
    }
    if (immediate) {
      save();
    } else {
      _sessionSave = Timer(const Duration(milliseconds: 200), save);
    }
  }

  ScrollController _scrollFor(WebFilter filter) {
    return _scrolls.putIfAbsent(filter, () => ScrollController(
      initialScrollOffset: _offsets[filter] ?? 0, keepScrollOffset: false));
  }

  Future<void> _load() async {
    if (!_active || _loadingIndex || _index != null) return;
    _loadingIndex = true;
    _loadState.value = (loading: true, failed: false);
    try {
      final index = await _service.load();
      if (!_active) return;
      _index = index;
      _indexedRows = {for (final row in index.resources) row.url: row};
      _loadState.value = (loading: false, failed: false);
      if (_debounce?.isActive != true) _startSearch();
    } catch (_) {
      if (_active) _loadState.value = (loading: false, failed: true);
      return;
    } finally {
      _loadingIndex = false;
    }
    try {
      final updated = await _service.refresh();
      if (!mounted || updated == null) return;
      _index = updated;
      _indexedRows = {for (final row in updated.resources) row.url: row};
      _liveRows.removeWhere((url, row) {
        final indexed = _indexedRows[url];
        return indexed != null && identical(WebResource.newer(row, indexed), indexed);
      });
      if (_debounce?.isActive != true && _query.isNotEmpty) _apply();
    } catch (_) {
      // Keep cached results if refreshing fails.
    }
  }

  void _invalidateLive() {
    _generation++;
    _rankRevision++;
    _completions.value = const [];
    _mergeDebounce?.cancel();
    _mergeDebounce = null;
    final subscription = _liveSubscription;
    _liveSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    // Keep discoveries available to later queries in this screen.
    _liveStarted = false;
    _rankedAt = 0;
    _resultsDirty = true;
    _offsets.clear();
    final oldScrolls = _scrolls.values.toList();
    _scrolls.clear();
    if (oldScrolls.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final controller in oldScrolls) { controller.dispose(); }
    });
    if (_tabCounts.value.isNotEmpty) _tabCounts.value = const {};
    for (final expanded in _showWebPages.values) { expanded.value = false; }
  }

  void _change(String value, {bool immediate = false}) {
    _suggestionQuery.value = immediate ? null : GlobalPdfSearch.normalize(value);
    final query = value.trim();
    if (query == _query) {
      if (immediate && _debounce?.isActive == true) {
        _debounce?.cancel();
        _startSearch();
      }
      return;
    }
    _debounce?.cancel();
    _invalidateLive();
    _query = query;
    _restored = true;
    if (query.isNotEmpty) _animateIntro = false;
    for (final notifier in _results.values) {
      final old = notifier.value;
      // A pending body has no query-specific rows; do not rebuild it per key.
      if (old.ready || old.query.isEmpty != query.isEmpty) {
        notifier.value = _TabSnapshot(query: query);
      }
    }
    _saveSession(immediate: query.isEmpty);
    if (query.isEmpty) return;
    if (immediate) {
      _startSearch();
    } else {
      _debounce = Timer(const Duration(milliseconds: 80), () => _startSearch());
    }
  }

  void _startSearch() {
    if (!_active || _query.isEmpty) return;
    if (_index == null) {
      unawaited(_load());
      return;
    }
    _apply();
  }

  void _submit(String value) {
    if (value.trim() != _query) _change(value);
    _suggestionQuery.value = value.trim().isEmpty ? '' : null;
  }

  void _changeFilter(WebFilter filter) {
    if (filter == _filter) return;
    animateAppTabPage(context, _pages, _tabs.indexWhere((tab) => tab.value == filter));
  }

  void _pageChanged(int index) {
    final next = _tabs[index].value;
    if (_filter != next) {
      _selectedFilter.value = next;
      _saveSession(immediate: true);
    }
  }

  Future<void> _findLive({required bool insufficient}) async {
    if (!_active || _index == null || _query.isEmpty || _liveStarted) return;
    final effective = WebSearchQuery.parse(_query).discoveryQuery;
    if (effective.isEmpty) return;
    _liveStarted = true;
    final generation = _generation;
    final due = await _service.liveRefreshDue(effective, WebFilter.all);
    if (!_active || generation != _generation) return;
    if (!due && !insufficient) return;
    // Good local results are already on screen, so the slow network search
    // waits until the user has stopped typing; weak results start it at once.
    if (!insufficient) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!_active || generation != _generation) return;
    }
    void finish() {
      if (!mounted || generation != _generation) return;
      _liveSubscription = null;
      if (_mergeDebounce != null) {
        _mergeDebounce?.cancel();
        _mergeDebounce = null;
        _apply();
      }
    }
    _liveSubscription = _service.liveSearchBatches(effective, WebFilter.all).listen((batch) {
      if (!_active || generation != _generation) return;
      var changed = false;
      for (final row in batch) {
        final old = _liveRows[row.url] ?? _indexedRows[row.url];
        final next = old == null ? row : WebResource.newer(old, row);
        if (old != null && old.sameMetadata(next)) continue;
        _liveRows.remove(row.url);
        _liveRows[row.url] = next;
        while (_liveRows.length > WebResourceService.liveLimit) {
          _liveRows.remove(_liveRows.keys.first);
        }
        changed = true;
      }
      if (!changed) return;
      _mergeDebounce ??= Timer(const Duration(milliseconds: 250), () {
        _mergeDebounce = null;
        _apply();
      });
    }, onError: (Object _) => finish(), onDone: finish);
  }

  Future<void> _apply() async {
    if (!_active) return;
    final revision = ++_rankRevision;
    final index = _index;
    final query = _query;
    if (index == null || query.isEmpty) return;
    WebRankResult ranked;
    try {
      final watch = Stopwatch()..start();
      ranked = await _rankWorker.rank(index, Map.of(_liveRows), query, widget.preference);
      if (kDebugMode) debugPrint('web search "$query": ranked in ${watch.elapsedMilliseconds} ms');
    } catch (_) {
      if (_active && revision == _rankRevision) {
        _loadState.value = (loading: false, failed: true);
      }
      return;
    }
    if (!_active || revision != _rankRevision) return;
    final rows = ranked.tabs;
    if (!listEquals(_completions.value, ranked.suggestions)) {
      _completions.value = ranked.suggestions;
    }
    for (final entry in rows.entries) {
      final notifier = _results[entry.key]!;
      final old = notifier.value;
      final value = entry.value;
      if (old.ready && old.query == query && _sameRows(old.rows, value.matches) &&
          _sameRows(old.related, value.related)) continue;
      notifier.value = _TabSnapshot(query: query, ready: true,
        rows: value.matches, related: value.related);
    }
    final counts = {for (final entry in rows.entries)
      entry.key: entry.value.matches.length + entry.value.related.length};
    if (!mapEquals(_tabCounts.value, counts)) _tabCounts.value = counts;
    _resultsDirty = true;
    _rankedAt = DateTime.now().millisecondsSinceEpoch;
    _saveSession();
    if (!_liveStarted && _debounce?.isActive != true) {
      unawaited(_findLive(insufficient: ranked.insufficient));
    }
  }

  bool _sameRows(List<WebResource> a, List<WebResource> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if (x.url != y.url || x.title != y.title || x.publisher != y.publisher ||
          x.type != y.type || x.format != y.format || x.official != y.official ||
          x.sourceUrl != y.sourceUrl || x.tags != y.tags) return false;
    }
    return true;
  }

  void _selectSuggestion(SearchSuggestion item, {bool fillOnly = false}) {
    if (!_active) return;
    _controller.value = TextEditingValue(text: item.title,
      selection: TextSelection.collapsed(offset: item.title.length));
    if (fillOnly) {
      _change(item.title);
    } else {
      FocusManager.instance.primaryFocus?.unfocus();
      _change(item.title, immediate: true);
      _suggestionQuery.value = null;
    }
  }

  void _example(String query) {
    _controller.value = TextEditingValue(text: query, selection: TextSelection.collapsed(offset: query.length));
    _change(query, immediate: true);
    _suggestionQuery.value = null;
  }

  Future<void> _openLink(String url) async {
    try {
      if (!WebResource.validUrl(url) || !await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
        throw StateError('Link unavailable');
      }
    } catch (_) {
      if (mounted) showMessage(context, 'Could not open the original source.', error: true);
    }
  }

  void _recentChanged() => unawaited(_loadRecents());

  Future<void> _loadRecents() async {
    final rows = await _history.load();
    if (_active) _publishRecents(rows);
  }

  void _publishRecents(List<LibraryEntry> rows) {
    final next = libraryRecentFiles(rows);
    final old = _recents.value;
    if (next.length == old.length && List.generate(next.length, (i) => i).every((i) =>
      next[i].id == old[i].id && next[i].name == old[i].name &&
      next[i].size == old[i].size && next[i].recentPinnedAt == old[i].recentPinnedAt)) return;
    _recents.value = next;
  }

  void _openPdf(PdfNote note) {
    _suggestionQuery.value = null;
    final tracked = widget.onOpenTrackedPdf;
    if (tracked == null) { widget.onOpenPdf(note); return; }
    tracked(note, () => unawaited(_rememberOpened(note)));
  }

  Future<void> _rememberOpened(PdfNote note) async {
    if (!_active) return;
    try {
      final size = await widget.offlineService?.cachedPdfSize(note) ?? 0;
      if (!_active) return;
      final rows = await _history.remember(note, size, () => _active);
      if (_active) _publishRecents(rows);
    } catch (_) { /* History must never interrupt reading. */ }
  }

  Future<void> _recentOptions(LibraryEntry entry) async {
    final note = WebPdfRecents.noteFor(entry);
    final service = widget.offlineService;
    final saved = service?.savedIds.value.contains(note.id) == true;
    final downloading = OfflinePdfService.isDownloading(note.id);
    final action = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
      AppSheetMenu(title: entry.name, icon: Icons.picture_as_pdf_outlined, children: [
          for (final (key, label, icon) in [
            ('open', 'Open PDF', Icons.open_in_new),
            if (service != null) ('space', addToSpaceLabel, addToSpaceIcon),
            ('pin', entry.recentPinnedAt > 0 ? 'Unpin' : 'Pin', Icons.push_pin_outlined),
            if (!downloading && saved) ('saved', 'Saved in Offline Library', Icons.check_circle_outline)
            else if (!downloading && widget.onDownload != null && service != null && note.resolvedPdfUrl != null)
              ('save', 'Save to library', Icons.download_outlined),
            if (WebResource.validUrl(entry.uri ?? '')) ('source', 'Open original PDF link', Icons.link),
            ('info', 'File information', Icons.info_outline),
            ('remove', 'Remove from recent files', Icons.delete_outline),
          ]) AppSheetActionRow(icon: icon, title: label, destructive: key == 'remove',
            onTap: () => Navigator.pop(ctx, key)),
          if (downloading) PdfDownloadActions(noteId: note.id, parentContext: context, service: service),
        ]));
    if (!_active) return;
    switch (action) {
      case 'open': _openPdf(note); break;
      case 'space': if (service != null) await addPdfToSpace(context, service, note, size: entry.size); break;
      case 'save': widget.onDownload?.call(note); break;
      case 'saved': break;
      case 'pin':
        final rows = await _history.togglePin(entry.id, () => _active);
        if (_active) _publishRecents(rows);
        break;
      case 'source': if (WebResource.validUrl(entry.uri ?? '')) await _openLink(entry.uri!); break;
      case 'remove':
        final rows = await _history.remove(entry.id, () => _active);
        if (_active) _publishRecents(rows);
        break;
      case 'info':
        final size = await widget.offlineService?.cachedPdfSize(WebPdfRecents.noteFor(entry)) ?? 0;
        if (!_active) return;
        if (!context.mounted) return;
        await showAppBottomSheet<void>(context: context, builder: (ctx) =>
          AppSheetMenu(title: 'File information', icon: Icons.info_outline,
            children: [
            AppSheetDetailRow(label: 'Title', value: entry.name),
            AppSheetDetailRow(label: 'Cache', value: size > 0 ? formatFileSize(size) : 'Unavailable; opens from source when online.'),
            const AppSheetDetailRow(label: 'Storage', value: 'Save in Offline Library to keep a permanent copy.'),
          ]));
        break;
    }
  }

  void _rememberResultQuery(String query) {
    final history = widget.searchHistory;
    if (_active && history != null && query.trim().isNotEmpty) {
      unawaited(history.rememberQuery(query));
    }
  }

  void _open(WebResource resource) {
    _rememberResultQuery(_query);
    _suggestionQuery.value = null;
    FocusManager.instance.primaryFocus?.unfocus();
    if (resource.isPdf) {
      _openPdf(resource.asNote());
    } else {
      unawaited(_openLink(resource.url));
    }
  }

  @override
  void dispose() {
    _sessionSave?.cancel();
    for (final entry in _scrolls.entries) {
      if (entry.value.hasClients) _offsets[entry.key] = entry.value.offset.clamp(0.0, double.infinity).toDouble();
    }
    _saveSession(immediate: true);
    _debounce?.cancel();
    _mergeDebounce?.cancel();
    _generation++;
    _rankRevision++;
    final subscription = _liveSubscription;
    if (subscription != null) unawaited(subscription.cancel());
    _controller.dispose();
    _pages.dispose();
    for (final controller in _scrolls.values) { controller.dispose(); }
    for (final notifier in _results.values) { notifier.dispose(); }
    _loadState.dispose();
    _selectedFilter.dispose();
    _tabCounts.dispose();
    for (final notifier in _showWebPages.values) { notifier.dispose(); }
    _history.revision.removeListener(_recentChanged);
    _recents.dispose();
    _rankWorker.dispose();
    _completions.dispose();
    _suggestionQuery.dispose();
    super.dispose();
  }

  Future<void> _pdfDetails(WebResource resource) async {
    final offline = widget.offlineService;
    final note = resource.asNote();
    final query = _query;
    await showWebPdfDetails(context: context, resource: resource, service: offline,
      onOpenSource: () {
        _rememberResultQuery(query);
        unawaited(_openLink(resource.sourceUrl));
      },
      onDownload: widget.onDownload == null ? null : () => widget.onDownload!(note));
  }

  Widget _row(WebResource resource) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      key: ValueKey(resource.url),
      borderRadius: BorderRadius.circular(UiSpacing.rowRadius),
      onTap: () => _open(resource),
      onLongPress: resource.isPdf ? () => unawaited(_pdfDetails(resource)) :
        resource.sourceUrl != resource.url ? () {
          _rememberResultQuery(_query);
          unawaited(_openLink(resource.sourceUrl));
        } : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
          if (resource.isPdf) const NoteTypeIcon.pdf(size: 30)
          else Icon(resource.isImage ? Icons.image_outlined : Icons.language, color: colors.primary, size: 30),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
            Text(resource.title, style: resource.isPdf ? pdfListTitleStyle(context) : materialListTitleStyle(context),
              maxLines: 2, overflow: TextOverflow.ellipsis),
            Text(resource.sourceLabel, style: theme.textTheme.bodySmall),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(resource.isPdf ? 'PDF' : resource.isImage ? 'Image' : 'Web page', style: theme.textTheme.labelSmall),
              Text(resource.tags.split(' ').contains('collegearchive') ? 'College source' : resource.official ? 'Official source' : resource.generalNotes ? 'General subject notes' : 'Third-party source',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: resource.official ? colors.primary : null)),
            ]),
          ])),
          if (resource.isPdf && widget.offlineService != null)
            ValueListenableBuilder<Set<String>>(valueListenable: widget.offlineService!.savedIds,
              builder: (_, ids, __) => PdfDownloadIconButton(noteId: resource.asNote().id,
                isSavedOffline: ids.contains(resource.asNote().id), hideWhenIdle: true, savedTapEnabled: true,
                onPressed: () => unawaited(_pdfDetails(resource)))),
        ]),
      ),
    );
  }

  Widget _suggestions() => SearchSuggestions(history: widget.searchHistory,
    query: _suggestionQuery, onSelect: _selectSuggestion, completions: _completions,
    verticalPadding: 8, compactHistory: true);

  Widget _intro(WebFilter filter) => ListView(
    key: PageStorageKey('web-search-intro-${filter.name}'),
    padding: const EdgeInsets.only(top: 4, bottom: 12),
    children: [
      _suggestions(),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    ValueListenableBuilder<List<LibraryEntry>>(valueListenable: _recents,
      builder: (_, entries, __) => entries.isEmpty ? const SizedBox.shrink() :
        LibraryRecentFilesCard(entries: entries, initiallyExpanded: true, title: 'Recent PDFs',
          downloadNoteId: (entry) => entry.id,
          onOpen: (entry) => _openPdf(WebPdfRecents.noteFor(entry)),
          onOptions: (entry) => unawaited(_recentOptions(entry)))),
    WebSearchIllustration(animate: _animateIntro),
    for (final query in ['GATE 2027 CSE syllabus PDF', 'BEU CSE 5th sem PYQ', 'SBTE CSE 5th sem syllabus'])
      ListTile(leading: const Icon(Icons.search), title: Text(query), onTap: () => _example(query)),
      ])),
  ]);

  Widget _scrollableState(Widget content, {bool fill = false}) => CustomScrollView(
    primary: false,
    slivers: [
      SliverToBoxAdapter(child: _suggestions()),
      if (fill)
        SliverFillRemaining(hasScrollBody: false, child: content)
      else
        SliverToBoxAdapter(child: content),
    ],
  );

  Widget _resultBody(WebFilter filter) => ValueListenableBuilder<_TabSnapshot>(
    valueListenable: _results[filter]!,
    builder: (context, snapshot, _) {
      if (snapshot.query.isEmpty) return _intro(filter);
      if (!snapshot.ready) return ValueListenableBuilder(
        valueListenable: _loadState,
        builder: (context, state, _) => state.failed
          ? _scrollableState(Center(child: TextButton(onPressed: _startSearch,
              child: const Text('Could not load resources. Retry'))), fill: true)
          : _scrollableState(const _SearchSkeleton()));
      final allRows = snapshot.rows;
      final related = snapshot.related;
      if (allRows.isEmpty && related.isEmpty) {
        return _scrollableState(
          Center(child: WebSearchIllustration(empty: true, filter: filter, scrollable: false)),
          fill: true);
      }
      final pdfs = allRows.where((row) => row.isPdf || row.isImage).toList(growable: false);
      final pages = allRows.where((row) => !row.isPdf && !row.isImage).toList(growable: false);
      final hasAlternatives = filter != WebFilter.book &&
        (pdfs.isNotEmpty || related.isNotEmpty) && pages.isNotEmpty;
      return ValueListenableBuilder<bool>(
        valueListenable: _showWebPages[filter]!,
        builder: (context, expanded, _) {
          final primary = hasAlternatives ? pdfs : allRows;
          final entries = <Object>[
            ...primary,
            if (related.isNotEmpty) ...['Related PDFs', ...related],
            if (hasAlternatives) ...['web-pages', if (expanded) ...pages],
          ];
          final positions = <String, int>{
            for (var i = 0; i < entries.length; i++)
              if (entries[i] is WebResource) (entries[i] as WebResource).url: i + 1,
          };
          final theme = Theme.of(context);
          return NotificationListener<ScrollEndNotification>(
            onNotification: (notification) {
              if (notification.depth == 0 && notification.metrics.axis == Axis.vertical &&
                  snapshot.query == _query) {
                _offsets[filter] = notification.metrics.pixels.clamp(0.0, double.infinity).toDouble();
                _saveSession();
              }
              return false;
            }, child: CustomScrollView(
            controller: _scrollFor(filter), primary: false,
            key: PageStorageKey('web-resource-results-${filter.name}-${snapshot.query}'),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            cacheExtent: 240,
            slivers: [
              SliverToBoxAdapter(child: _suggestions()),
              SliverPadding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                sliver: DecoratedSliver(
                  decoration: BoxDecoration(
                    color: theme.cardTheme.color ?? theme.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16)),
                  sliver: SliverList(delegate: SliverChildBuilderDelegate(
                    (context, i) {
                      if (i == 0) return Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                        child: Text('${allRows.length} matching ${allRows.length == 1 ? 'resource' : 'resources'}',
                          style: theme.textTheme.bodySmall));
                      final entry = entries[i - 1];
                      if (entry is WebResource) return Material(key: ValueKey(entry.url),
                        type: MaterialType.transparency, child: _row(entry));
                      if (entry == 'web-pages') return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: TextButton.icon(
                          onPressed: () {
                            _showWebPages[filter]!.value = !expanded;
                            _saveSession(immediate: true);
                          },
                          icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
                          label: Text(expanded ? 'Hide web pages' : 'Show ${pages.length} web pages'),
                        ));
                      return Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
                        child: Text('Related PDFs', style: theme.textTheme.titleSmall));
                    },
                    childCount: entries.length + 1,
                    addAutomaticKeepAlives: false,
                    findChildIndexCallback: (key) => key is ValueKey<String> ? positions[key.value] : null,
                  )),
                )),
            ],
          ));
        },
      );
    });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Web search')),
    body: SafeArea(top: false, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: UiSpacing.page, child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640), child: _field))),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640), child: ValueListenableBuilder(
          valueListenable: _selectedFilter,
          builder: (context, filter, _) => ValueListenableBuilder<Map<WebFilter, int>>(
            valueListenable: _tabCounts,
            builder: (context, counts, _) => AppSegmentedTabs<WebFilter>(
              items: [for (final tab in _tabs) AppTabItem(
                value: tab.value, label: tab.label, activeColor: tab.activeColor,
                count: counts[tab.value])],
              selected: filter, onChanged: _changeFilter, revealSelected: true)))))),
      const SizedBox(height: 4),
      Expanded(child: RepaintBoundary(child: PageStorage(bucket: _storage,
        child: AppSwipeTabPager(
          pageKey: const ValueKey('web-search-tab-pager'), controller: _pages,
          itemCount: _tabs.length, fadePages: false, onPageChanged: _pageChanged,
          itemBuilder: (_, index) => _resultBody(_tabs[index].value))))),
    ])),
  );
}

WebSearchSession? _decodeSession((String, String?) input) =>
    WebSearchSession.decode(input.$1, view: input.$2);

String _encodeSession(WebSearchSession session) => session.encode();

class _TabSnapshot {
  const _TabSnapshot({this.query = '', this.ready = false, this.rows = const [], this.related = const []});
  final String query;
  final bool ready;
  final List<WebResource> rows, related;
}

class _SearchSkeleton extends StatefulWidget {
  const _SearchSkeleton();
  @override
  State<_SearchSkeleton> createState() => _SearchSkeletonState();
}

class _SearchSkeletonState extends State<_SearchSkeleton> {
  static const _messages = [
    'Searching notes, PYQs and books...',
    'Checking trusted sources...',
    'Almost there, finding the best files...',
  ];
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 1600), (_) {
      if (mounted) setState(() => _index = (_index + 1) % _messages.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: UiSpacing.page, child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640), child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(_messages[_index], key: ValueKey(_index),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
          ),
          const SkeletonSectionList(),
        ],
      ))));
}
