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
  final _results = ValueNotifier<({String query, List<WebResource> rows, List<WebResource> related})>(
    (query: '', rows: const [], related: const []));
  final _loadState = ValueNotifier<({bool loading, bool failed})>((loading: true, failed: false));
  final _liveState = ValueNotifier<({bool busy, bool done})>((busy: false, done: false));
  final _selectedFilter = ValueNotifier(WebFilter.all);
  final _showWebPages = ValueNotifier(false);
  final _suggestionQuery = ValueNotifier<String?>('');
  late final _history = WebPdfRecents(widget.offlineService?.userId);
  final _recents = ValueNotifier<List<LibraryEntry>>(const []);
  bool get _active => mounted && (widget.offlineService?.active.value ?? true);
  WebResourceIndex? _index, _merged;
  WebFilter get _filter => _selectedFilter.value;
  Timer? _debounce, _liveDebounce, _mergeDebounce;
  StreamSubscription<List<WebResource>>? _liveSubscription;
  String _query = '';
  int _generation = 0, _rankRevision = 0, _mergeRevision = 0;
  bool _rankPending = false, _mergePending = false;
  final _liveRows = <String, WebResource>{};
  final _tabCache = <WebFilter, _CachedWebTab>{};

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
      _tabCache.clear();
      _rebuildMerged();
    } catch (_) {
      // Keep cached results if refreshing fails.
    }
  }

  void _invalidateLive() {
    _generation++;
    _rankRevision++;
    _mergeRevision++;
    _rankPending = false;
    _mergePending = false;
    _liveDebounce?.cancel();
    _mergeDebounce?.cancel();
    _mergeDebounce = null;
    final subscription = _liveSubscription;
    _liveSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    _liveRows.clear();
    _merged = null;
    _showWebPages.value = false;
    _liveState.value = (busy: false, done: false);
  }

  void _change(String value) {
    _suggestionQuery.value = GlobalPdfSearch.normalize(value);
    _debounce?.cancel();
    _invalidateLive();
    _tabCache.clear();
    _query = value.trim();
    _publish(const []);
    if (_query.isEmpty) {
      _publish(const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 220), _apply);
    _scheduleLive();
  }

  void _scheduleLive() {
    _liveDebounce?.cancel();
    if (_query.isEmpty) return;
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
      _tabCache.clear();
      _query = query;
      _publish(const []);
    }
    _apply();
    _findLive(force: true);
  }

  void _changeFilter(WebFilter filter) {
    if (_filter == filter) return;
    _debounce?.cancel();
    final snapshot = _results.value;
    if (_query.isNotEmpty && snapshot.query == _query) {
      _tabCache[_filter] = _CachedWebTab(
        rows: snapshot.rows, related: snapshot.related,
        liveRows: Map.of(_liveRows), merged: _merged,
        done: _liveState.value.done && _mergeDebounce == null && !_rankPending && !_mergePending,
        at: DateTime.now());
    }
    _invalidateLive();
    _selectedFilter.value = filter;
    if (_query.isEmpty) return;
    final cached = _tabCache[filter];
    if (cached != null && DateTime.now().difference(cached.at) < const Duration(minutes: 5)) {
      _liveRows.addAll(cached.liveRows);
      _merged = cached.merged;
      _publish(cached.rows, related: cached.related);
      _liveState.value = (busy: false, done: cached.done);
      if (cached.done) return;
      _rebuildMerged();
    } else {
      _tabCache.remove(filter);
      _publish(const []);
      _apply();
    }
    _scheduleLive();
  }

  void _findLive({bool force = false}) {
    if (!mounted || _index == null || _query.isEmpty ||
        _liveState.value.busy || (_liveState.value.done && !force)) return;
    final generation = _generation;
    _liveState.value = (busy: true, done: false);
    void finish() {
      if (!mounted || generation != _generation) return;
      _liveSubscription = null;
      _liveState.value = (busy: false, done: true);
    }
    final effective = WebSearchQuery.parse(_query).queryFor(_filter);
    _liveSubscription = _service.liveSearchBatches(effective, _filter).listen((batch) {
      if (!mounted || generation != _generation) return;
      var changed = false;
      for (final row in batch) {
        if (_liveRows.containsKey(row.url)) continue;
        _liveRows[row.url] = row;
        changed = true;
      }
      if (!changed) return;
      _mergeDebounce ??= Timer(const Duration(milliseconds: 70), () {
        _mergeDebounce = null;
        _rebuildMerged();
      });
    }, onError: (Object _) => finish(), onDone: finish);
  }

  Future<void> _rebuildMerged() async {
    if (!mounted) return;
    final base = _index;
    if (base == null) return;
    final revision = ++_mergeRevision;
    _mergePending = true;
    if (_liveRows.isEmpty) {
      _merged = null;
      _mergePending = false;
      _apply();
      return;
    }
    final rows = {for (final row in _liveRows.values) row.url: row,
      for (final row in base.resources) row.url: row}.values.toList();
    final next = rows.length > 250 ? await compute(_makeIndex, rows) : _makeIndex(rows);
    if (!mounted || revision != _mergeRevision) return;
    _merged = next;
    _mergePending = false;
    _apply();
  }

  Future<void> _apply() async {
    if (!mounted) return;
    final revision = ++_rankRevision;
    final index = _merged ?? _index;
    final query = _query;
    if (index == null || query.isEmpty) { _rankPending = false; _publish(const []); return; }
    _rankPending = true;
    final request = (index: index, query: query, filter: _filter, preference: widget.preference);
    final rows = index.resources.length > 250 ? await compute(_rank, request) : _rank(request);
    if (!mounted || revision != _rankRevision) return;
    _rankPending = false;
    final history = widget.searchHistory;
    if (_active && history != null) {
      final key = GlobalPdfSearch.normalize(query);
      for (final row in rows.matches) {
        if (GlobalPdfSearch.normalize(row.title) != key) continue;
        unawaited(history.remember(row.title, _suggestionKind(row)));
        break;
      }
    }
    _publish(rows.matches, related: rows.related);
  }

  void _publish(List<WebResource> rows, {List<WebResource> related = const []}) {
    final previous = _results.value;
    if (previous.query == _query && listEquals(previous.rows, rows) &&
        listEquals(previous.related, related)) return;
    _results.value = (query: _query, rows: rows, related: related);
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
    _mergeRevision++;
    final subscription = _liveSubscription;
    if (subscription != null) unawaited(subscription.cancel());
    _controller.dispose();
    _results.dispose();
    _loadState.dispose();
    _liveState.dispose();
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

  Widget _status({required bool empty}) => ValueListenableBuilder(
    valueListenable: _liveState,
    builder: (context, state, _) {
      if (empty) {
        return Column(mainAxisSize: MainAxisSize.min, children: [
          if (state.busy) const CircularProgressIndicator()
          else ...[
            Text(state.done ? 'No matching resources found on supported sites.' : 'No local results yet.',
              textAlign: TextAlign.center),
            TextButton.icon(onPressed: () => _findLive(force: true),
              icon: const Icon(Icons.travel_explore), label: const Text('Search websites')),
          ],
        ]);
      }
      if (state.busy) return const Padding(
        padding: EdgeInsets.only(top: 6), child: LinearProgressIndicator(minHeight: 2));
      if (state.done) return const SizedBox.shrink();
      return Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: () => _findLive(force: true),
        icon: const Icon(Icons.travel_explore, size: 18),
        label: const Text('Search websites for more'),
        style: TextButton.styleFrom(visualDensity: VisualDensity.compact)));
    });

  Widget _resultBody() => ValueListenableBuilder(
    valueListenable: _results,
    builder: (context, snapshot, _) {
      if (snapshot.query.isEmpty) return _intro();
      final allRows = snapshot.rows;
      final related = snapshot.related;
      if (allRows.isEmpty && related.isEmpty) return Center(child: Padding(
        padding: UiSpacing.page, child: _status(empty: true)));
      return ValueListenableBuilder<bool>(
        valueListenable: _showWebPages,
        builder: (context, expanded, _) {
          final pdfs = allRows.where((row) => row.isPdf).toList();
          final pages = allRows.where((row) => !row.isPdf).toList();
          final hasAlternatives = (pdfs.isNotEmpty || related.isNotEmpty) && pages.isNotEmpty;
          final primary = hasAlternatives ? pdfs : allRows;
          final entries = <Object>[
            ...primary,
            if (related.isNotEmpty) ...['Related PDFs', ...related],
            if (hasAlternatives) ...['web-pages', if (expanded) ...pages],
          ];
          final positions = <String, int>{
            for (var i = 0; i < entries.length; i++)
              if (entries[i] is WebResource) (entries[i] as WebResource).url: i+1,
          };
          return Align(alignment: Alignment.topCenter,
            child: Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: ListView.builder(
                  shrinkWrap: true,
                  key: const PageStorageKey('web-resource-results'),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: entries.length + 2,
                  findChildIndexCallback: (key) => key is ValueKey<String> ? positions[key.value] : null,
                  itemBuilder: (context, i) {
                    if (i == 0) return Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${allRows.length} matching ${allRows.length == 1 ? 'resource' : 'resources'}',
                          style: Theme.of(context).textTheme.bodySmall),
                        _status(empty: false),
                      ]));
                    if (i == entries.length + 1) return Padding(padding: const EdgeInsets.all(12),
                      child: Text('External resources may change or become unavailable. Third-party question papers are not independently authenticated.',
                        style: Theme.of(context).textTheme.bodySmall));
                    final entry = entries[i-1];
                    if (entry is WebResource) return _row(entry);
                    if (entry == 'web-pages') return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: TextButton.icon(
                        onPressed: () => _showWebPages.value = !expanded,
                        icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
                        label: Text(expanded ? 'Hide web pages' : 'Show ${pages.length} web pages'),
                      ));
                    return Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
                      child: Text('Related PDFs', style: Theme.of(context).textTheme.titleSmall));
                  },
                ),
              ),
            ),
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

WebResourceIndex _makeIndex(List<WebResource> rows) => WebResourceIndex(rows);

({List<WebResource> matches, List<WebResource> related}) _rank(
    ({WebResourceIndex index, String query, WebFilter filter, String preference}) request) {
  final matches = request.index.search(request.query, request.filter, preference: request.preference);
  final related = request.index.relatedPdfs(request.query, request.filter,
    preference: request.preference, matches: matches);
  return (matches: matches, related: related);
}

class _CachedWebTab {
  const _CachedWebTab({required this.rows, required this.related, required this.liveRows,
    required this.merged, required this.done, required this.at});
  final List<WebResource> rows, related;
  final Map<String, WebResource> liveRows;
  final WebResourceIndex? merged;
  final bool done;
  final DateTime at;
}
