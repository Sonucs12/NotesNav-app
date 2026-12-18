import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/note_models.dart';
import '../../services/web_resource_search.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_segmented_tabs.dart';
import '../widgets/messages.dart';
import '../widgets/list_row_style.dart';
import '../widgets/ui_spacing.dart';

class WebSearchScreen extends StatefulWidget {
  const WebSearchScreen({super.key, this.initialQuery = '', required this.onOpenPdf,
    this.service, this.preference = ''});
  final String initialQuery;
  final String preference;
  final ValueChanged<PdfNote> onOpenPdf;
  final WebResourceService? service;

  @override
  State<WebSearchScreen> createState() => _WebSearchScreenState();
}

class _WebSearchScreenState extends State<WebSearchScreen> {
  late final _controller = TextEditingController(text: widget.initialQuery);
  late final _service = widget.service ?? WebResourceService.instance;
  late final _field = AppSearchField(hintText: 'Search the educational web…',
    controller: _controller, onChanged: _change, onSubmitted: _submit);
  final _results = ValueNotifier<({String query, List<WebResource> rows})>(
    (query: '', rows: const []));
  final _loadState = ValueNotifier<({bool loading, bool failed})>((loading: true, failed: false));
  final _liveState = ValueNotifier<({bool busy, bool done})>((busy: false, done: false));
  final _selectedFilter = ValueNotifier(WebFilter.all);
  final _showWebPages = ValueNotifier(false);
  WebResourceIndex? _index, _merged;
  WebFilter get _filter => _selectedFilter.value;
  Timer? _debounce, _liveDebounce, _mergeDebounce;
  StreamSubscription<List<WebResource>>? _liveSubscription;
  String _query = '';
  int _generation = 0, _rankRevision = 0, _mergeRevision = 0;
  final _liveRows = <String, WebResource>{};

  static const _tabs = [
    AppTabItem(value: WebFilter.all, label: 'All'),
    AppTabItem(value: WebFilter.pdf, label: 'PDFs'),
    AppTabItem(value: WebFilter.pyq, label: 'PYQs'),
    AppTabItem(value: WebFilter.syllabus, label: 'Syllabus'),
    AppTabItem(value: WebFilter.notes, label: 'Notes'),
    AppTabItem(value: WebFilter.official, label: 'Official'),
  ];

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery.trim();
    unawaited(_load());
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
      _rebuildMerged();
    } catch (_) {
      // Keep cached results if refreshing fails.
    }
  }

  void _invalidateLive() {
    _generation++;
    _rankRevision++;
    _mergeRevision++;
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
    _debounce?.cancel();
    _invalidateLive();
    _query = value.trim();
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
    _debounce?.cancel();
    _liveDebounce?.cancel();
    final query = value.trim();
    if (query != _query) {
      _invalidateLive();
      _query = query;
    }
    _apply();
    _findLive(force: true);
  }

  void _changeFilter(WebFilter filter) {
    if (_filter == filter) return;
    _invalidateLive();
    _selectedFilter.value = filter;
    _apply();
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
    _liveSubscription = _service.liveSearchBatches(_query, _filter).listen((batch) {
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
    if (_liveRows.isEmpty) {
      _merged = null;
      _apply();
      return;
    }
    final rows = {for (final row in _liveRows.values) row.url: row,
      for (final row in base.resources) row.url: row}.values.toList();
    final next = rows.length > 250 ? await compute(_makeIndex, rows) : _makeIndex(rows);
    if (!mounted || revision != _mergeRevision) return;
    _merged = next;
    _apply();
  }

  Future<void> _apply() async {
    if (!mounted) return;
    final revision = ++_rankRevision;
    final index = _merged ?? _index;
    final query = _query;
    if (index == null || query.isEmpty) { _publish(const []); return; }
    final request = (index: index, query: query, filter: _filter, preference: widget.preference);
    final rows = index.resources.length > 250 ? await compute(_rank, request) : _rank(request);
    if (!mounted || revision != _rankRevision) return;
    _publish(rows);
  }

  void _publish(List<WebResource> rows) {
    final previous = _results.value;
    if (previous.query == _query && listEquals(previous.rows, rows)) return;
    _results.value = (query: _query, rows: rows);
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

  void _open(WebResource resource) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (resource.isPdf) {
      widget.onOpenPdf(resource.asNote());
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
    super.dispose();
  }

  Widget _row(WebResource resource) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(key: ValueKey(resource.url), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, spacing: 8,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
          Icon(resource.isPdf ? Icons.picture_as_pdf_outlined : Icons.language,
            color: resource.isPdf ? colors.error : colors.primary, size: 30),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
            Text(resource.title, style: materialListTitleStyle(context)),
            Text(resource.publisher, style: theme.textTheme.bodySmall),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(resource.isPdf ? 'PDF' : 'Web page', style: theme.textTheme.labelSmall),
              if (resource.official)
                Text('Official source', style: theme.textTheme.labelSmall?.copyWith(color: colors.primary))
              else
                Text('Third-party source', style: theme.textTheme.labelSmall),
            ]),
          ])),
        ]),
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilledButton.tonalIcon(onPressed: () => _open(resource),
            icon: Icon(resource.isPdf ? Icons.picture_as_pdf_outlined : Icons.open_in_new, size: 18),
            label: Text(resource.isPdf ? 'View PDF' : 'Open page')),
          TextButton(onPressed: () => _openLink(resource.sourceUrl), child: const Text('Original source')),
        ]),
      ],
    ));
  }

  Widget _intro() => ListView(padding: UiSpacing.page, children: [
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
      if (allRows.isEmpty) return Center(child: Padding(padding: UiSpacing.page,
        child: _status(empty: true)));
      return ValueListenableBuilder<bool>(
        valueListenable: _showWebPages,
        builder: (context, expanded, _) {
      final pdfs = allRows.where((row) => row.isPdf).toList();
      final pages = allRows.length - pdfs.length;
      final hasAlternatives = pdfs.isNotEmpty && pages > 0;
      final rows = hasAlternatives && !expanded ? pdfs : allRows;
      final positions = <String, int>{for (var i = 0; i < rows.length; i++) rows[i].url: i+1};
      return Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: ListView.builder(
            key: const PageStorageKey('web-resource-results'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            itemCount: rows.length + 2 + (hasAlternatives ? 1 : 0),
            findChildIndexCallback: (key) => key is ValueKey<String> ? positions[key.value] : null,
            itemBuilder: (context, i) {
              if (i == 0) return Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(allRows.length.toString() + ' matching resources',
                    style: Theme.of(context).textTheme.bodySmall),
                  _status(empty: false),
                ]));
              if (hasAlternatives && i == rows.length + 1) return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: TextButton.icon(
                  onPressed: () => _showWebPages.value = !expanded,
                  icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
                  label: Text(expanded ? 'Hide web pages' : 'Show $pages web pages'),
                ));
              if (i == rows.length + 1 + (hasAlternatives ? 1 : 0)) return const Padding(padding: EdgeInsets.all(12),
                child: Text('External resources may change or become unavailable. Third-party question papers are not independently authenticated.'));
              return _row(rows[i-1]);
            },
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

List<WebResource> _rank(({WebResourceIndex index, String query, WebFilter filter, String preference}) request) =>
    request.index.search(request.query, request.filter, preference: request.preference);
