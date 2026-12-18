import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/note_models.dart';
import '../../core/utils/pdf_order.dart';
import '../../services/global_pdf_search.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_swipe_tab_pager.dart';
import '../widgets/empty_state.dart';
import '../widgets/note_options_sheet.dart';
import '../widgets/note_tile.dart';
import '../widgets/notes_pyq_tabs.dart';
import '../widgets/skeleton.dart';
import '../widgets/ui_spacing.dart';

class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key, required this.search,
    required this.purchasedIds, required this.offlineIds,
    required this.onOpenNote, required this.onToggleOffline});
  final Future<List<SearchPdfResult>> Function(String) search;
  final Set<String> purchasedIds, offlineIds;
  final ValueChanged<PdfNote> onOpenNote, onToggleOffline;
  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  Timer? _debounce;
  int _epoch = 0;
  String _query = '', _selected = 'notes';
  bool _loading = false, _failed = false;
  List<SearchPdfResult> _notes = const [], _pyqs = const [];

  void _change(String value) {
    final query = GlobalPdfSearch.normalize(value);
    if (query == _query) return;
    _debounce?.cancel();
    final epoch = ++_epoch;
    setState(() {
      _query = query; _failed = false;
      _notes = const []; _pyqs = const [];
      _loading = RegExp(r'[a-z0-9]{2}').hasMatch(query);
    });
    if (_loading) _debounce = Timer(const Duration(milliseconds: 500), () => _fetch(query, epoch));
  }

  void _submit(String value) {
    final query = GlobalPdfSearch.normalize(value);
    if (query != _query) _change(value);
    if (_debounce?.isActive != true && !_failed) return;
    _debounce?.cancel();
    final epoch = ++_epoch;
    setState(() { _loading = true; _failed = false; });
    unawaited(_fetch(_query, epoch));
  }

  Future<void> _fetch(String query, int epoch) async {
    try {
      final results = await widget.search(query);
      if (!mounted || epoch != _epoch) return;
      final ordered = orderStudyPdfs(results, keyOf: (r) => PdfOrderKey(
        title: r.note.title, subjectName: r.subject.isEmpty ? r.note.subjectName : r.subject,
        subjectId: r.note.subjectId, semester: r.semester.isEmpty ? r.note.semesterName ?? r.note.semesterId : r.semester,
        university: r.university.isEmpty ? r.note.universityId : r.university, isPyq: r.note.isPyq,
      ));
      setState(() {
        _notes = ordered.where((r) => !r.note.isPyq).toList();
        _pyqs = ordered.where((r) => r.note.isPyq).toList();
        if (_selected == 'notes' && _notes.isEmpty && _pyqs.isNotEmpty) _selected = 'pyq';
        else if (_selected == 'pyq' && _pyqs.isEmpty && _notes.isNotEmpty) _selected = 'notes';
        _loading = false; _failed = false;
      });
    } catch (_) {
      if (mounted && epoch == _epoch) setState(() { _loading = false; _failed = true; });
    }
  }

  bool _unlocked(PdfNote note) => !note.isPremium || widget.purchasedIds.contains(note.id) ||
    (note.originalPdfId != null && widget.purchasedIds.contains(note.originalPdfId));

  Widget _row(SearchPdfResult result) {
    final note = result.note;
    final unlocked = _unlocked(note);
    final saved = widget.offlineIds.contains(note.id);
    return NoteTile(key: ValueKey(note.id), note: note,
      subtitleWidget: result.subtitle.isEmpty && !result.hasStructuredMetadata ? null :
        _SearchResultMetadata(result: result),
      isUnlocked: unlocked, isSavedOffline: saved,
      onTap: () { FocusManager.instance.primaryFocus?.unfocus(); widget.onOpenNote(note); },
      onSaveOffline: () => widget.onToggleOffline(note),
      onLongPress: () => showNoteOptionsSheet(context: context, note: note,
        isUnlocked: unlocked, isSavedOffline: saved,
        details: result.details,
        pairedActions: true,
        onOpen: () => widget.onOpenNote(note),
        onToggleOffline: () => widget.onToggleOffline(note)),
    );
  }

  @override
  void dispose() { _debounce?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final hasResults = _notes.isNotEmpty || _pyqs.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Search notes')),
      body: SafeArea(top: false, child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: UiSpacing.page, child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: AppSearchField(hintText: 'Search notes, PYQs, subjects…', autofocus: true,
              onChanged: _change, onSubmitted: _submit),
          ))),
          Expanded(child: _loading
            ? const Padding(padding: UiSpacing.page, child: SingleChildScrollView(child: SkeletonSectionList()))
            : _failed
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Could not search notes.'),
                  TextButton(onPressed: () => _submit(_query), child: const Text('Retry')),
                ]))
              : _query.isEmpty
                ? const EmptyState(Icons.search, 'Search across all universities and branches.')
                : !hasResults
                  ? const EmptyState(Icons.search_off, 'No PDFs found.')
                  : _SearchResultsTabs(
                      key: ValueKey(_query),
                      initialTab: _selected,
                      notes: _notes, pyqs: _pyqs,
                      onChanged: (value) => _selected = value,
                      rowBuilder: _row,
                    )),
        ],
      )),
    );
  }
}

/// Compact metadata is specific to search; the PDF row and download state
/// remain shared with all other note lists.
class _SearchResultMetadata extends StatelessWidget {
  const _SearchResultMetadata({required this.result});
  final SearchPdfResult result;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subjectStyle = theme.textTheme.bodySmall?.copyWith(height: 1.2);
    final metaStyle = subjectStyle?.copyWith(fontSize: 11);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
      children: [
        if (result.subject.isNotEmpty)
          Text(result.subject, style: subjectStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (result.compactMetadata.isNotEmpty)
          Text(result.compactMetadata, style: metaStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (!result.hasStructuredMetadata)
          Text(result.subtitle, style: metaStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
  }
}

/// A single result set owns two independently scrolling pages. Changing tabs
/// neither re-runs the search nor changes the relevance order.
class _SearchResultsTabs extends StatefulWidget {
  const _SearchResultsTabs({super.key, required this.initialTab,
    required this.notes, required this.pyqs, required this.onChanged, required this.rowBuilder});
  final String initialTab;
  final List<SearchPdfResult> notes, pyqs;
  final ValueChanged<String> onChanged;
  final Widget Function(SearchPdfResult) rowBuilder;

  @override
  State<_SearchResultsTabs> createState() => _SearchResultsTabsState();
}

class _SearchResultsTabsState extends State<_SearchResultsTabs> {
  static const _tabs = ['notes', 'pyq'];
  late String _selected = widget.initialTab;
  late final _pages = PageController(initialPage: _tabs.indexOf(_selected));
  final _scrolls = [ScrollController(), ScrollController()];
  final _storage = PageStorageBucket();

  @override
  void dispose() {
    _pages.dispose();
    for (final controller in _scrolls) { controller.dispose(); }
    super.dispose();
  }

  Widget _list(int index) {
    final list = index == 0 ? widget.notes : widget.pyqs;
    if (list.isEmpty) return const EmptyState(Icons.search_off, 'No PDFs in this tab.');
    final controller = _scrolls[index];
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: ListView.builder(
      key: PageStorageKey('global-search-${_tabs[index]}'),
      controller: controller,
      primary: false,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      itemCount: list.length,
      itemBuilder: (_, i) => Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: widget.rowBuilder(list[i]),
      )),
    ));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: UiSpacing.cardGap,
    children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: NotesPyqTabs(selected: _selected,
            notesCount: widget.notes.length, pyqsCount: widget.pyqs.length,
            onChanged: (value) => animateAppTabPage(context, _pages, _tabs.indexOf(value))),
        ))),
      Expanded(child: PageStorage(bucket: _storage, child: AppSwipeTabPager(
        pageKey: const ValueKey('global-search-tab-pager'),
        controller: _pages, itemCount: _tabs.length,
        onPageChanged: (index) {
          final next = _tabs[index];
          if (_selected == next) return;
          setState(() => _selected = next);
          widget.onChanged(next);
        },
        itemBuilder: (_, index) => _list(index),
      ))),
    ],
  );
}
