import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/note_models.dart';
import '../../core/utils/pdf_order.dart';
import '../../services/global_pdf_search.dart';
import '../../services/global_search_history.dart';
import '../widgets/note_type_icon.dart';
import '../widgets/list_row_style.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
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
    required this.onOpenNote, required this.onToggleOffline, this.watchSearch, this.history, this.onWebSearch});
  final GlobalSearchHistory? history;
  final ValueChanged<String>? onWebSearch;
  final Future<List<SearchPdfResult>> Function(String) search;
  final Stream<List<SearchPdfResult>> Function(String, VoidCallback onMiss)? watchSearch;
  final Set<String> purchasedIds, offlineIds;
  final ValueChanged<PdfNote> onOpenNote, onToggleOffline;
  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  Timer? _debounce;
  StreamSubscription<List<SearchPdfResult>>? _subscription;
  bool _pending = false;
  final _fieldController = TextEditingController();
  final _suggestionQuery = ValueNotifier<String?>('');
  late final _field = AppSearchField(hintText: 'Search notes, PYQs, subjects…',
    autofocus: false, controller: _fieldController,
    onChanged: _change, onSubmitted: _submit);

  @override
  void initState() {
    super.initState();
    final history = widget.history;
    if (history != null) unawaited(history.load());
  }

  void _selectSuggestion(SearchSuggestion suggestion, {bool fillOnly = false}) {
    final history = widget.history;
    if (!fillOnly && history != null) unawaited(history.remember(suggestion.title, suggestion.kind));
    _fieldController.value = TextEditingValue(text: suggestion.title,
      selection: TextSelection.collapsed(offset: suggestion.title.length));
    if (!fillOnly) FocusManager.instance.primaryFocus?.unfocus();
    _change(suggestion.title, immediate: !fillOnly);
  }

  void _cancelSubscription() {
    final previous = _subscription;
    _subscription = null;
    if (previous != null) unawaited(previous.cancel());
  }
  int _epoch = 0;
  String _query = '', _selected = 'notes';
  bool _loading = false, _failed = false;
  bool _animateIntroduction = true;
  List<SearchPdfResult> _notes = const [], _pyqs = const [];

  void _change(String value, {bool immediate = false}) {
    final query = GlobalPdfSearch.normalize(value);
    _suggestionQuery.value = immediate ? null : query;
    if (query == _query && _debounce?.isActive != true && !(immediate && _failed)) return;
    _debounce?.cancel();
    _cancelSubscription();
    final epoch = ++_epoch;
    final pending = RegExp(r'[a-z0-9]{2}').hasMatch(query);
    final needsBuild = _query.isEmpty != query.isEmpty || _pending != pending ||
        _loading || _failed || _notes.isNotEmpty || _pyqs.isNotEmpty;
    _query = query;
    _failed = false;
    if (query.isNotEmpty) _animateIntroduction = false;
    _notes = const []; _pyqs = const [];
    _pending = pending;
    _loading = false;
    // Typing while the same empty/pending body is visible only updates
    // local suggestions, not the whole search page.
    if (needsBuild) setState(() {});
    if (pending) {
      if (immediate) {
        unawaited(_fetch(query, epoch));
      } else {
        _debounce = Timer(const Duration(milliseconds: 500), () => _fetch(query, epoch));
      }
    }
  }

  void _submit(String value) {
    final query = GlobalPdfSearch.normalize(value);
    if (query != _query) _change(value);
    // Submitting does not bypass the typing debounce. Only an explicit
    // retry of a failed request starts immediately.
    if (!_failed || _debounce?.isActive == true) return;
    _debounce?.cancel();
    final epoch = ++_epoch;
    setState(() { _pending = true; _loading = false; _failed = false; });
    unawaited(_fetch(_query, epoch));
  }

  Future<void> _fetch(String query, int epoch) async {
    if (!mounted || epoch != _epoch) return;
    void onMiss() {
      if (mounted && epoch == _epoch) setState(() => _loading = true);
    }
    void onError(Object error) {
      if (mounted && epoch == _epoch) {
        setState(() { _pending = false; _loading = false; _failed = true; });
      }
    }
    void apply(List<SearchPdfResult> results) {
      if (!mounted || epoch != _epoch) return;
      final history = widget.history;
      if (history != null) unawaited(history.rememberExactMatch(query, results));
      final ordered = orderStudyPdfs(results, keyOf: (r) => PdfOrderKey(
        title: r.note.title, subjectName: r.subject.isEmpty ? r.note.subjectName : r.subject,
        subjectId: r.note.subjectId, semester: r.semester.isEmpty ? r.note.semesterName ?? r.note.semesterId : r.semester,
        university: r.university.isEmpty ? r.note.universityId : r.university, isPyq: r.note.isPyq,
      ));
      final first = _pending;
      setState(() {
        _notes = ordered.where((r) => !r.note.isPyq).toList();
        _pyqs = ordered.where((r) => r.note.isPyq).toList();
        if (first) {
          if (_selected == 'notes' && _notes.isEmpty && _pyqs.isNotEmpty) _selected = 'pyq';
          else if (_selected == 'pyq' && _pyqs.isEmpty && _notes.isNotEmpty) _selected = 'notes';
        }
        _pending = false; _loading = false; _failed = false;
      });
    }
    final watch = widget.watchSearch;
    if (watch != null) {
      _subscription = watch(query, onMiss).listen(apply, onError: onError);
      return;
    }
    onMiss();
    try {
      apply(await widget.search(query));
    } catch (error) { onError(error); }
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
      onTap: () {
        _suggestionQuery.value = null;
        FocusManager.instance.primaryFocus?.unfocus();
        widget.onOpenNote(note);
      },
      onSaveOffline: () => widget.onToggleOffline(note),
      onLongPress: () {
        FocusManager.instance.primaryFocus?.unfocus();
        showNoteDetailsSheet(context: context, note: note,
          isUnlocked: unlocked, details: result.details);
      },
    );
  }

  @override
  void dispose() {
    _debounce?.cancel(); _cancelSubscription();
    _fieldController.dispose(); _suggestionQuery.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasResults = _notes.isNotEmpty || _pyqs.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Search notes'), actions: [
        if (widget.onWebSearch != null) TextButton.icon(
          onPressed: () => widget.onWebSearch!(_fieldController.text),
          icon: const Icon(Icons.travel_explore, size: 20), label: const Text('Web search')),
      ]),
      body: SafeArea(top: false, child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: UiSpacing.page, child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _field,
          ))),
          if (widget.history != null)
            _SearchSuggestions(history: widget.history!, query: _suggestionQuery,
              onSelect: _selectSuggestion),
          Expanded(child: _loading
            ? const Padding(padding: UiSpacing.page, child: SingleChildScrollView(child: SkeletonSectionList()))
            : _pending
              ? const SizedBox.shrink()
              : _failed
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Could not search notes.'),
                  TextButton(onPressed: () => _submit(_query), child: const Text('Retry')),
                ]))
              : _query.isEmpty
                ? _GlobalSearchIntroduction(animate: _animateIntroduction)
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


/// Only this small panel listens to local history changes.
class _SearchSuggestions extends StatelessWidget {
  const _SearchSuggestions({required this.history, required this.query, required this.onSelect});
  final GlobalSearchHistory history;
  final ValueListenable<String?> query;
  final void Function(SearchSuggestion, {bool fillOnly}) onSelect;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
    valueListenable: query,
    builder: (_, text, __) => text == null ? const SizedBox.shrink() :
      ValueListenableBuilder<List<SearchSuggestion>>(
        valueListenable: history.entries,
        builder: (context, entries, _) {
          final matches = entries.where((e) => text.isEmpty ||
            (e.key != text && e.key.contains(text))).take(5).toList();
          if (matches.isEmpty) return const SizedBox.shrink();
          return RepaintBoundary(child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Expanded(child: Text(text.isEmpty ? 'Recent searches' : 'Suggestions',
                    style: Theme.of(context).textTheme.titleSmall)),
                  if (text.isEmpty) TextButton(onPressed: () => unawaited(history.clear()),
                    child: const Text('Clear all')),
                ]),
                ConstrainedBox(constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height < 600 ? 112 : 184),
                  child: ListView.builder(
                    shrinkWrap: true, primary: false, padding: EdgeInsets.zero,
                    itemCount: matches.length,
                    itemBuilder: (context, index) {
                      final item = matches[index];
                      return ListTile(
                        key: ValueKey('search-suggestion-${item.key}'),
                        dense: true, minTileHeight: 44, minVerticalPadding: 0,
                        contentPadding: const EdgeInsets.only(left: 4),
                        horizontalTitleGap: 10,
                        leading: switch (item.kind) {
                          SearchSuggestionKind.subject => const Icon(Icons.history, size: 22),
                          SearchSuggestionKind.notes => const NoteTypeIcon.notes(size: 28),
                          SearchSuggestionKind.pyq => const NoteTypeIcon.pyq(size: 28),
                        },
                        title: Text(item.title, style: materialListTitleStyle(context),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => onSelect(item),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(tooltip: 'Use search text', icon: const Icon(Icons.north_west, size: 18),
                            onPressed: () => onSelect(item, fillOnly: true)),
                          IconButton(tooltip: 'Remove suggestion', icon: const Icon(Icons.close, size: 18),
                            onPressed: () => unawaited(history.remove(item))),
                        ]),
                      );
                    },
                  ),
                ),
              ]),
            ),
          )));
        },
      ),
  );
}

/// Animate once on each opening, after the route entrance has settled.
class _GlobalSearchIntroduction extends StatefulWidget {
  const _GlobalSearchIntroduction({required this.animate});
  final bool animate;

  @override
  State<_GlobalSearchIntroduction> createState() => _GlobalSearchIntroductionState();
}

class _GlobalSearchIntroductionState extends State<_GlobalSearchIntroduction>
    with SingleTickerProviderStateMixin {
  late final _entrance = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 720));
  // About 120 ms of breathing room after navigation, then a 600 ms entrance.
  late final _fade = _entrance.drive(CurveTween(
    curve: const Interval(.17, 1, curve: Curves.easeOutCubic)));
  late final _slide = _fade.drive(Tween<Offset>(
    begin: const Offset(0, .065), end: Offset.zero));
  Animation<double>? _routeAnimation;
  bool _started = false;

  void _detachRoute() {
    _routeAnimation?.removeStatusListener(_routeStatus);
    _routeAnimation = null;
  }

  void _routeStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      _detachRoute();
      _entrance.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.animate || MediaQuery.disableAnimationsOf(context)) {
      _detachRoute();
      _entrance.value = 1;
      _started = true;
    } else if (!_started) {
      _started = true;
      final route = ModalRoute.of(context)?.animation;
      if (route != null && route.status != AnimationStatus.completed) {
        _routeAnimation = route;
        route.addStatusListener(_routeStatus);
      } else {
        _entrance.forward();
      }
    }
  }

  @override
  void dispose() {
    _detachRoute();
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final content = Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 208, height: 146, child: Stack(
            alignment: Alignment.center,
            children: [
              Container(width: 140, height: 140, decoration: BoxDecoration(
                shape: BoxShape.circle, color: colors.primaryContainer.withValues(alpha: .48),
              )),
              Positioned(left: 18, top: 24, child: Transform.rotate(
                angle: -.13,
                child: _document(colors, 'Notes', Icons.description_outlined, colors.error),
              )),
              Positioned(right: 18, top: 12, child: Transform.rotate(
                angle: .13,
                child: _document(colors, 'PYQs', Icons.quiz_outlined, colors.tertiary),
              )),
              Positioned(bottom: 5, child: Container(
                width: 68, height: 68,
                decoration: BoxDecoration(
                  color: colors.primaryContainer, shape: BoxShape.circle,
                  border: Border.all(color: colors.surface, width: 3),
                  boxShadow: [BoxShadow(color: colors.shadow.withValues(alpha: .18),
                    blurRadius: 12, offset: const Offset(0, 5))],
                ),
                child: Icon(Icons.search_rounded, size: 35, color: colors.onPrimaryContainer),
              )),
            ],
          )),
          const SizedBox(height: 20),
          Text('Search beyond your semester', textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text('Find available PDF notes and previous-year questions across all semesters and branches, including CSE and AI/ML.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
          const SizedBox(height: 16),
          Text('Type a subject name or PDF title.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: colors.primary)),
        ]),
      ),
    ));
    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 12, bottom: 12),
      child: RepaintBoundary(child: FadeTransition(
        key: const ValueKey('global-search-intro-fade'),
        opacity: _fade,
        child: SlideTransition(
          position: _slide,
          transformHitTests: false,
          // Retain the static illustration, shadows and text in their own layer.
          child: RepaintBoundary(
            key: const ValueKey('global-search-intro-content'), child: content),
        ),
      )),
    );
  }

  Widget _document(ColorScheme colors, String title, IconData icon, Color accent) {
    return Container(
      width: 82, height: 108,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
        boxShadow: [BoxShadow(color: colors.shadow.withValues(alpha: .15),
          blurRadius: 12, offset: const Offset(0, 5))],
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: accent, size: 28),
        const SizedBox(height: 6),
        Text(title, style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w600, fontSize: 12)),
        const SizedBox(height: 8),
        Container(width: 42, height: 3, decoration: BoxDecoration(
          color: colors.outlineVariant, borderRadius: BorderRadius.circular(4))),
        const SizedBox(height: 4),
        Container(width: 28, height: 3, decoration: BoxDecoration(
          color: colors.outlineVariant, borderRadius: BorderRadius.circular(4))),
      ]),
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
        controller: _pages, itemCount: _tabs.length, fadePages: false,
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
