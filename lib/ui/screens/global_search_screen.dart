import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/note_models.dart';
import '../../services/global_pdf_search.dart';
import '../widgets/app_search_field.dart';
import '../widgets/app_scrollbar.dart';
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
  final _scroll = ScrollController();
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
      setState(() {
        _notes = results.where((r) => !r.note.isPyq).toList();
        _pyqs = results.where((r) => r.note.isPyq).toList();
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
      subtitle: result.subtitle.isEmpty ? null : result.subtitle,
      isUnlocked: unlocked, isSavedOffline: saved,
      onTap: () { FocusManager.instance.primaryFocus?.unfocus(); widget.onOpenNote(note); },
      onSaveOffline: () => widget.onToggleOffline(note),
      onLongPress: () => showNoteOptionsSheet(context: context, note: note,
        isUnlocked: unlocked, isSavedOffline: saved,
        onOpen: () => widget.onOpenNote(note),
        onToggleOffline: () => widget.onToggleOffline(note)),
    );
  }

  @override
  void dispose() { _debounce?.cancel(); _scroll.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final list = _selected == 'pyq' ? _pyqs : _notes;
    final hasResults = _notes.isNotEmpty || _pyqs.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Search notes')),
      body: SafeArea(top: false, child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(padding: UiSpacing.page, child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: UiSpacing.cardGap,
          children: [
            AppSearchField(hintText: 'Search notes, PYQs, subjects…', autofocus: true,
              onChanged: _change, onSubmitted: _submit),
            if (hasResults) NotesPyqTabs(selected: _selected,
              notesCount: _notes.length, pyqsCount: _pyqs.length,
              onChanged: (value) {
                setState(() => _selected = value);
                if (_scroll.hasClients) _scroll.jumpTo(0);
              }),
            Expanded(child: _loading
              ? const SingleChildScrollView(child: SkeletonSectionList())
              : _failed
                ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Could not search notes.'),
                    TextButton(onPressed: () => _submit(_query), child: const Text('Retry')),
                  ]))
                : _query.isEmpty
                  ? const EmptyState(Icons.search, 'Search across all universities and branches.')
                  : list.isEmpty
                    ? EmptyState(Icons.search_off, hasResults ? 'No PDFs in this tab.' : 'No PDFs found.')
                    : AppScrollbar(controller: _scroll, child: ListView.builder(
                        controller: _scroll, keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: list.length, itemBuilder: (_, i) => _row(list[i]),
                      ))),
          ],
        )),
      ))),
    );
  }
}
