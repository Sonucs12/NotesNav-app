import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/note_models.dart';
import '../../services/web_resource_search.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_segmented_tabs.dart';
import '../widgets/messages.dart';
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
  final _results = ValueNotifier<List<WebResource>>(const []);
  WebResourceIndex? _index;
  WebFilter _filter = WebFilter.all;
  Timer? _debounce;
  String _query = '';
  bool _loading = true, _failed = false;
  bool _searchingLive = false, _liveDone = false;
  int _generation = 0;
  List<WebResource> _liveRows = const [];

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
      setState(() { _index = index; _loading = false; _failed = false; });
      _apply();
      if (_query.isNotEmpty) unawaited(_findLive());
      final updated = await _service.refresh();
      if (!mounted || updated == null) return;
      _index = updated;
      _apply();
    } catch (_) {
      if (mounted) setState(() { _loading = false; _failed = true; });
    }
  }

  void _change(String value) {
    _debounce?.cancel();
    _generation++;
    _searchingLive = false;
    _liveDone = false;
    _liveRows = const [];
    _debounce = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      _query = value.trim();
      _apply();
    });
  }

  void _submit(String value) {
    _debounce?.cancel();
    final query = value.trim();
    if (query != _query) {
      _generation++;
      _liveRows = const [];
      _searchingLive = false;
      _liveDone = false;
      _query = query;
    }
    _apply();
    unawaited(_findLive());
  }

  Future<void> _findLive({bool force = false}) async {
    final index = _index;
    if (index == null || _query.isEmpty || _searchingLive || (_liveDone && !force)) return;
    if (!force && !index.needsLive(_query, _filter, preference: widget.preference)) return;
    final generation = ++_generation;
    final query = _query;
    final filter = _filter;
    setState(() => _searchingLive = true);
    try {
      final rows = await _service.liveSearch(query, filter);
      if (!mounted || generation != _generation) return;
      _liveRows = rows;
    } catch (_) {
      if (!mounted || generation != _generation) return;
    } finally {
      if (mounted && generation == _generation) {
        setState(() { _searchingLive = false; _liveDone = true; });
        _apply();
      }
    }
  }

  void _apply() {
    if (!mounted) return;
    final base = _index;
    final merged = _liveRows.isEmpty || base == null ? base : WebResourceIndex(
      {for (final row in [..._liveRows, ...base.resources]) row.url: row}.values.toList());
    _results.value = _query.isEmpty ? <WebResource>[] :
      merged?.search(_query, _filter, preference: widget.preference) ?? <WebResource>[];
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
    _generation++;
    _controller.dispose();
    _results.dispose();
    super.dispose();
  }

  Widget _row(WebResource resource) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(key: ValueKey(resource.url), child: Padding(padding: const EdgeInsets.all(12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, spacing: 8,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
          Icon(resource.isPdf ? Icons.picture_as_pdf_outlined : Icons.language,
            color: resource.isPdf ? colors.error : colors.primary, size: 30),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
            Text(resource.title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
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
    )));
  }

  Widget _intro() => ListView(padding: UiSpacing.page, children: [
    const SizedBox(height: 20),
    Icon(Icons.travel_explore, size: 76, color: Theme.of(context).colorScheme.primary),
    const SizedBox(height: 12),
    Text('Find resources from other websites', textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleLarge),
    const SizedBox(height: 8),
    const Text('Search educational resources. Submit a query to look for more results from supported websites.', textAlign: TextAlign.center),
    const SizedBox(height: 20),
    for (final query in ['GATE 2027 CSE syllabus PDF', 'BEU CSE 5th sem PYQ', 'SBTE CSE 5th sem syllabus'])
      ListTile(leading: const Icon(Icons.search), title: Text(query), onTap: () => _example(query)),
    const SizedBox(height: 8),
    Text((_index?.resources.length ?? 0).toString() + ' indexed resources • Searches run on your device.',
      textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
  ]);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Web search')),
    body: SafeArea(top: false, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: UiSpacing.page, child: _field),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: AppSegmentedTabs<WebFilter>(
        items: _tabs, selected: _filter, onChanged: (filter) {
          setState(() { _filter = filter; _generation++; _searchingLive = false; _liveDone = false; });
          _apply();
        })),
      const SizedBox(height: UiSpacing.courseResultsGap),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
        : _failed ? Center(child: TextButton(onPressed: () {
          setState(() { _loading = true; _failed = false; }); unawaited(_load());
        }, child: const Text('Could not load resources. Retry')))
        : ValueListenableBuilder<List<WebResource>>(valueListenable: _results,
          builder: (context, results, _) {
            if (_query.isEmpty) return _intro();
            if (results.isEmpty) return Center(child: Padding(padding: UiSpacing.page,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (_searchingLive) const CircularProgressIndicator()
                else ...[
                  Text(_liveDone ? 'No matching resources found on supported sites.' : 'No local results yet.', textAlign: TextAlign.center),
                  TextButton.icon(onPressed: () => _findLive(force: true), icon: const Icon(Icons.travel_explore), label: const Text('Search websites')),
                ],
              ])));
            return ListView.builder(padding: UiSpacing.page,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: results.length + 2, itemBuilder: (context, i) {
                if (i == 0) return Padding(padding: const EdgeInsets.only(bottom: 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(results.length.toString() + ' matching resources', style: Theme.of(context).textTheme.bodySmall),
                    if (_searchingLive) const LinearProgressIndicator()
                    else if (!_liveDone) TextButton.icon(onPressed: () => _findLive(force: true),
                      icon: const Icon(Icons.travel_explore), label: const Text('Search websites for more')),
                  ]));
                if (i == results.length + 1) return const Padding(padding: EdgeInsets.all(12),
                  child: Text('External resources may change or become unavailable. Third-party question papers are not independently authenticated.'));
                return _row(results[i-1]);
              });
          })),
    ])),
  );
}
