import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/note_models.dart';
import '../../services/web_resource_search.dart';
import '../../services/web_pdf_recents.dart';
import '../../services/global_search_history.dart';
import '../../services/global_pdf_search.dart';
import '../widgets/search_suggestions.dart';
import '../../services/offline_pdf_service.dart';
import '../../features/library_space/library_recent_files_card.dart';
import '../../features/library_space/library_store.dart';
import '../../core/utils/file_size.dart';
import '../widgets/app_bottom_sheet.dart';
import '../widgets/note_tile.dart';
import '../widgets/web_pdf_options_sheet.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_segmented_tabs.dart';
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
    controller: _controller, onChanged: _change, onSubmitted: _submit);
  final _results = ValueNotifier<({String query, WebFilter filter, bool ready, List<WebResource> rows, List<WebResource> related})>(
    (query: '', filter: WebFilter.all, ready: false, rows: const [], related: const []));
  final _loadState = ValueNotifier<({bool loading, bool failed})>((loading: true, failed: false));
  final _selectedFilter = ValueNotifier(WebFilter.all);
  final _showWebPages = ValueNotifier(false);
  final _suggestionQuery = ValueNotifier<String?>('');
  late final _history = WebPdfRecents(widget.offlineService?.userId);
  final _recents = ValueNotifier<List<LibraryEntry>>(const []);
  bool get _active => mounted && (widget.offlineService?.active.value ?? true);
  WebResourceIndex? _index;
  Set<String> _indexedUrls = const {};
  WebFilter get _filter => _selectedFilter.value;
  Timer? _debounce, _liveDebounce, _mergeDebounce;
  StreamSubscription<List<WebResource>>? _liveSubscription;
  String _query = '';
  int _generation = 0, _rankRevision = 0;
  bool _liveStarted = false;
  final _liveRows = <String, WebResource>{};
  Map<WebFilter, _RankedTab> _tabCache = const {};

  static const _tabs = [
    AppTabItem(value: WebFilter.all, label: 'All'),
    AppTabItem(value: WebFilter.pdf, label: 'PDFs'),
    AppTabItem(value: WebFilter.pyq, label: 'PYQs'),
    AppTabItem(value: WebFilter.syllabus, label: 'Syllabus'),
    AppTabItem(value: WebFilter.notes, label: 'Notes'),
    AppTabItem(value: WebFilter.book, label: 'Books'),
    AppTabItem(value: WebFilter.official, label: 'Official'),
  ];

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery.trim();
    _suggestionQuery.value = _query.isEmpty ? '' : null;
    final history = widget.searchHistory;
    if (history != null) unawaited(history.load());
    unawaited(_load());
    if (widget.onOpenTrackedPdf != null) unawaited(_loadRecents());
    final offline = widget.offlineService;
    if (offline != null) unawaited(offline.listOfflineNotes().then<void>((_) {}).catchError((Object _) {}));
  }

  Future<void> _load() async {
    try {
      final index = await _service.load();
      if (!mounted) return;
      _index = index;
      _indexedUrls = index.resources.map((row) => row.url).toSet();
      _loadState.value = (loading: false, failed: false);
      _apply();
      _scheduleLive();
    } catch (_) {
      if (mounted) _loadState.value = (loading: false, failed: true);
      return;
    }
    try {
      final updated = await _service.refresh();
      if (!mounted || updated == null) return;
      _index = updated;
      _indexedUrls = updated.resources.map((row) => row.url).toSet();
      _liveRows.removeWhere((url, _) => _indexedUrls.contains(url));
      _apply();
    } catch (_) {
      // Keep cached results if refreshing fails.
    }
  }

  void _invalidateLive() {
    _generation++;
    _rankRevision++;
    _liveDebounce?.cancel();
    _mergeDebounce?.cancel();
    _mergeDebounce = null;
    final subscription = _liveSubscription;
    _liveSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    _liveRows.clear();
    _tabCache = const {};
    _liveStarted = false;
    _showWebPages.value = false;
  }

  void _change(String value) {
    _suggestionQuery.value = GlobalPdfSearch.normalize(value);
    final query = value.trim();
    if (query == _query) return;
    _debounce?.cancel();
    _invalidateLive();
    _query = query;
    _publish(const [], ready: false);
    if (_query.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 220), _apply);
    _scheduleLive();
  }

  void _scheduleLive() {
    _liveDebounce?.cancel();
    if (_query.isEmpty || _liveStarted) return;
    _liveDebounce = Timer(const Duration(milliseconds: 800), _findLive);
  }

  void _submit(String value) {
    _suggestionQuery.value = value.trim().isEmpty ? '' : null;
    final history = widget.searchHistory;
    if (_active && history != null) unawaited(history.remember(value, SearchSuggestionKind.subject));
    _debounce?.cancel();
    _liveDebounce?.cancel();
    final query = value.trim();
    if (query != _query) {
      _invalidateLive();
      _query = query;
      _publish(const [], ready: false);
    }
    if (_tabCache.isEmpty) _apply();
    _findLive();
  }

  void _changeFilter(WebFilter filter) {
    if (_filter == filter) return;
    _selectedFilter.value = filter;
    _showWebPages.value = false;
    final cached = _tabCache[filter];
    _publish(cached?.matches ?? const [], related: cached?.related ?? const [],
      ready: cached != null);
    // The current query owns the discovery stream. Tabs only read cached ranks.
  }

  void _findLive() {
    if (!_active || _index == null || _query.isEmpty || _liveStarted) return;
    final effective = WebSearchQuery.parse(_query).discoveryQuery;
    if (effective.isEmpty) return;
    _liveStarted = true;
    final generation = _generation;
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
        if (_indexedUrls.contains(row.url) || _liveRows.containsKey(row.url)) continue;
        if (_liveRows.length >= 1500) break;
        _liveRows[row.url] = row;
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
    if (index == null || query.isEmpty) { _publish(const [], ready: false); return; }
    final request = (index: index, extra: _liveRows.values.toList(growable: false),
      query: query, preference: widget.preference);
    final rows = index.resources.length + request.extra.length > 250
      ? await compute(_rankAll, request) : _rankAll(request);
    if (!_active || revision != _rankRevision) return;
    _tabCache = rows;
    final selected = rows[_filter]!;
    final history = widget.searchHistory;
    if (history != null) {
      final key = GlobalPdfSearch.normalize(query);
      for (final row in selected.matches) {
        if (GlobalPdfSearch.normalize(row.title) != key) continue;
        unawaited(history.remember(row.title, _suggestionKind(row)));
        break;
      }
    }
    _publish(selected.matches, related: selected.related);
  }

  void _publish(List<WebResource> rows, {List<WebResource> related = const [], bool ready = true}) {
    final previous = _results.value;
    if (previous.query == _query && previous.filter == _filter && previous.ready == ready &&
        _sameRows(previous.rows, rows) && _sameRows(previous.related, related)) return;
    _results.value = (query: _query, filter: _filter, ready: ready, rows: rows, related: related);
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

  SearchSuggestionKind _suggestionKind(WebResource row) => row.type == 'pyq'
    ? SearchSuggestionKind.pyq : row.type == 'notes' ? SearchSuggestionKind.notes : SearchSuggestionKind.subject;

  void _selectSuggestion(SearchSuggestion item, {bool fillOnly = false}) {
    if (!_active) return;
    _controller.value = TextEditingValue(text: item.title,
      selection: TextSelection.collapsed(offset: item.title.length));
    if (fillOnly) {
      _change(item.title);
    } else {
      final history = widget.searchHistory;
      if (history != null) unawaited(history.remember(item.title, item.kind));
      FocusManager.instance.primaryFocus?.unfocus();
      _submit(item.title);
    }
  }

  void _example(String query) {
    _controller.value = TextEditingValue(text: query, selection: TextSelection.collapsed(offset: query.length));
    _submit(query);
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
    final searchHistory = widget.searchHistory;
    if (searchHistory != null) unawaited(searchHistory.rememberOpened(note));
    try {
      final size = await widget.offlineService?.cachedPdfSize(note) ?? 0;
      if (!_active) return;
      final rows = await _history.remember(note, size, () => _active);
      if (_active) _publishRecents(rows);
    } catch (_) { /* History must never interrupt reading. */ }
  }

  Future<void> _recentOptions(LibraryEntry entry) async {
    final action = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
      ListView(shrinkWrap: true, primary: true, padding: const EdgeInsets.fromLTRB(12,0,12,16),
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(8,0,8,10),
            child: SheetHeading(title: entry.name, icon: Icons.picture_as_pdf_outlined, maxLines: 2)),
          for (final (key, label, icon) in [
            ('open', 'Open PDF', Icons.open_in_new),
            ('pin', entry.recentPinnedAt > 0 ? 'Unpin' : 'Pin', Icons.push_pin_outlined),
            ('source', 'Open original PDF link', Icons.link),
            ('info', 'File information', Icons.info_outline),
            ('remove', 'Remove from recent files', Icons.delete_outline),
          ]) AppSheetActionRow(icon: icon, title: label, destructive: key == 'remove',
            onTap: () => Navigator.pop(ctx, key)),
        ]));
    if (!_active) return;
    switch (action) {
      case 'open': _openPdf(WebPdfRecents.noteFor(entry)); break;
      case 'pin':
        final rows = await _history.togglePin(entry.id, () => _active);
        if (_active) _publishRecents(rows);
        break;
      case 'source': await _openLink(entry.uri!); break;
      case 'remove':
        final rows = await _history.remove(entry.id, () => _active);
        if (_active) _publishRecents(rows);
        break;
      case 'info':
        final size = await widget.offlineService?.cachedPdfSize(WebPdfRecents.noteFor(entry)) ?? 0;
        if (!_active) return;
        if (!context.mounted) return;
        await showAppBottomSheet<void>(context: context, builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(16,0,16,20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8, children: [
              const SheetHeading(title: 'File information', icon: Icons.info_outline),
              Text(entry.name, style: materialListTitleStyle(ctx)),
              Text(size > 0 ? 'Cached on device · ${formatFileSize(size)}' : 'Cache unavailable; opens from source when online.'),
              const Text('Save in Offline Library to keep a permanent copy.'),
            ])));
        break;
    }
  }

  void _open(WebResource resource) {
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
    _debounce?.cancel();
    _liveDebounce?.cancel();
    _mergeDebounce?.cancel();
    _generation++;
    _rankRevision++;
    final subscription = _liveSubscription;
    if (subscription != null) unawaited(subscription.cancel());
    _controller.dispose();
    _results.dispose();
    _loadState.dispose();
    _selectedFilter.dispose();
    _showWebPages.dispose();
    _recents.dispose();
    _suggestionQuery.dispose();
    super.dispose();
  }

  Future<void> _pdfDetails(WebResource resource) async {
    final offline = widget.offlineService;
    final note = resource.asNote();
    await showWebPdfDetails(context: context, resource: resource, service: offline,
      onOpenSource: () => unawaited(_openLink(resource.sourceUrl)),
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
        resource.sourceUrl != resource.url ? () => unawaited(_openLink(resource.sourceUrl)) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
          Icon(resource.isPdf ? Icons.picture_as_pdf_outlined : Icons.language,
            color: resource.isPdf ? colors.error : colors.primary, size: 30),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
            Text(resource.title, style: materialListTitleStyle(context)),
            Text(resource.publisher, style: theme.textTheme.bodySmall),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(resource.isPdf ? 'PDF' : 'Web page', style: theme.textTheme.labelSmall),
              Text(resource.official ? 'Official source' : 'Third-party source',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: resource.official ? colors.primary : null)),
            ]),
            if (resource.isPdf) PdfDownloadStatus(noteId: resource.asNote().id),
          ])),
          if (resource.isPdf && widget.offlineService != null)
            ValueListenableBuilder<Set<String>>(valueListenable: widget.offlineService!.savedIds,
              builder: (_, ids, __) => PdfDownloadIconButton(noteId: resource.asNote().id,
                isSavedOffline: ids.contains(resource.asNote().id), hideWhenIdle: true,
                onPressed: () => unawaited(_pdfDetails(resource)))),
        ]),
      ),
    );
  }

  Widget _intro() => ListView(padding: UiSpacing.page, children: [
    ValueListenableBuilder<List<LibraryEntry>>(valueListenable: _recents,
      builder: (_, entries, __) => entries.isEmpty ? const SizedBox.shrink() :
        LibraryRecentFilesCard(entries: entries, initiallyExpanded: true, title: 'Recent PDFs',
          onOpen: (entry) => _openPdf(WebPdfRecents.noteFor(entry)),
          onOptions: (entry) => unawaited(_recentOptions(entry)))),
    const SizedBox(height: 20),
    Icon(Icons.travel_explore, size: 76, color: Theme.of(context).colorScheme.primary),
    const SizedBox(height: 12),
    Text('Find resources from other websites', textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleLarge),
    const SizedBox(height: 8),
    const Text('Search educational resources. Live results appear automatically from supported websites.', textAlign: TextAlign.center),
    const SizedBox(height: 20),
    for (final query in ['GATE 2027 CSE syllabus PDF', 'BEU CSE 5th sem PYQ', 'SBTE CSE 5th sem syllabus'])
      ListTile(leading: const Icon(Icons.search), title: Text(query), onTap: () => _example(query)),
    const SizedBox(height: 8),
    Text((_index?.resources.length ?? 0).toString() + ' indexed resources • Searches run on your device.',
      textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
  ]);

  Widget _resultBody() => ValueListenableBuilder(
    valueListenable: _results,
    builder: (context, snapshot, _) {
      if (snapshot.query.isEmpty) return _intro();
      if (!snapshot.ready) return const SizedBox.shrink();
      final allRows = snapshot.rows;
      final related = snapshot.related;
      if (allRows.isEmpty && related.isEmpty) return const Center(child: Padding(
        padding: UiSpacing.page, child: Text('No matching resources found.', textAlign: TextAlign.center)));
      final pdfs = allRows.where((row) => row.isPdf).toList(growable: false);
      final pages = allRows.where((row) => !row.isPdf).toList(growable: false);
      final hasAlternatives = (pdfs.isNotEmpty || related.isNotEmpty) && pages.isNotEmpty;
      return ValueListenableBuilder<bool>(
        valueListenable: _showWebPages,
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
          return CustomScrollView(
            key: PageStorageKey('web-resource-results-${snapshot.filter.name}'),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            cacheExtent: 240,
            slivers: [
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
                      if (i == entries.length + 1) return Padding(padding: const EdgeInsets.all(12),
                        child: Text('External resources may change or become unavailable. Third-party question papers are not independently authenticated.',
                          style: theme.textTheme.bodySmall));
                      final entry = entries[i - 1];
                      if (entry is WebResource) return Material(key: ValueKey(entry.url),
                        type: MaterialType.transparency, child: _row(entry));
                      if (entry == 'web-pages') return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: TextButton.icon(
                          onPressed: () => _showWebPages.value = !expanded,
                          icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
                          label: Text(expanded ? 'Hide web pages' : 'Show ${pages.length} web pages'),
                        ));
                      return Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
                        child: Text('Related PDFs', style: theme.textTheme.titleSmall));
                    },
                    childCount: entries.length + 2,
                    addAutomaticKeepAlives: false,
                    findChildIndexCallback: (key) => key is ValueKey<String> ? positions[key.value] : null,
                  )),
                )),
            ],
          );
        },
      );
    });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Web search')),
    body: SafeArea(top: false, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: UiSpacing.page, child: _field),
      if (widget.searchHistory != null) SearchSuggestions(history: widget.searchHistory!,
        query: _suggestionQuery, onSelect: _selectSuggestion),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: ValueListenableBuilder(
        valueListenable: _selectedFilter,
        builder: (context, filter, _) => AppSegmentedTabs<WebFilter>(
          items: _tabs, selected: filter, onChanged: _changeFilter))),
      const SizedBox(height: 4),
      Expanded(child: RepaintBoundary(child: ValueListenableBuilder(
        valueListenable: _loadState,
        builder: (context, state, _) => state.loading ? const Center(child: CircularProgressIndicator())
          : state.failed ? Center(child: TextButton(onPressed: () {
            _loadState.value = (loading: true, failed: false);
            unawaited(_load());
          }, child: const Text('Could not load resources. Retry')))
          : _resultBody()))),
    ])),
  );
}

typedef _RankedTab = ({List<WebResource> matches, List<WebResource> related});

Map<WebFilter, _RankedTab> _rankAll(
    ({WebResourceIndex index, List<WebResource> extra, String query, String preference}) request) {
  final index = request.extra.isEmpty ? request.index :
    WebResourceIndex([...request.index.resources, ...request.extra]);
  return {
    for (final filter in WebFilter.values)
      filter: _rankTab(index, request.query, filter, request.preference),
  };
}

_RankedTab _rankTab(WebResourceIndex index, String query, WebFilter filter, String preference) {
  final matches = index.search(query, filter, preference: preference);
  final related = index.relatedPdfs(query, filter, preference: preference, matches: matches);
  return (matches: matches, related: related);
}
