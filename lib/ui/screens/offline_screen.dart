import '../widgets/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/utils/file_size.dart';

import '../../models/note_models.dart';
import '../../core/utils/pdf_order.dart';
import '../widgets/empty_state.dart';
import '../widgets/skeleton.dart';
import '../widgets/app_file_search_page.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import '../widgets/page_body.dart';
import '../widgets/note_tile.dart';
import '../widgets/note_options_sheet.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/note_type_icon.dart';
import '../widgets/notes_pyq_tabs.dart';
import '../widgets/section_card.dart';
import '../widgets/ui_spacing.dart';
import '../widgets/active_pdf_downloads.dart';
import '../widgets/web_pdf_options_sheet.dart';
import '../../services/offline_pdf_service.dart';
import '../../core/platform/platform_capabilities.dart';
import '../../features/pdf_studio/services/studio_files.dart';
import '../widgets/messages.dart';
import '../widgets/select_circle.dart';
import '../widgets/selection_bar.dart';

String shortSemester(String? value) {
  final text = value?.trim() ?? '';
  final match = RegExp(r'^\s*(?:semester\s*)?(\d+)(?:st|nd|rd|th)?\s*(?:semester|sem)?\s*$', caseSensitive: false).firstMatch(text);
  if (match == null) return text.replaceAll(RegExp('semester', caseSensitive: false), 'sem');
  final n = int.parse(match.group(1)!);
  final suffix = n % 100 >= 11 && n % 100 <= 13 ? 'th' :
      switch (n % 10) {1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th'};
  return '$n$suffix sem';
}

/// Group by academic identity, independent of whether a PDF is free or paid.
List<({String subject, String semester, List<OfflineNoteMeta> items})> groupOfflineSubjects(
    Iterable<OfflineNoteMeta> source) {
  final items = source.where((item) => !item.id.startsWith('web-')).toList();
  String norm(String? value) => (value ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  final names = <(String, String), String>{};
  final ids = <String, Set<(String, String)>>{};
  final groups = <(String, String), List<OfflineNoteMeta>>{};
  const unknown = ('', '');
  // Build the known identities first, so download order has no effect.
  for (final item in items) {
    final name = norm(item.subjectName);
    final sem = norm(shortSemester(item.semesterName));
    if (name.isEmpty || sem.isEmpty) continue;
    final key = (name, sem);
    names[key] = item.subjectName!.trim();
    final id = item.subjectId?.trim() ?? '';
    if (id.isNotEmpty) (ids[id] ??= {}).add(key);
  }
  for (final item in items) {
    final name = norm(item.subjectName);
    final sem = norm(shortSemester(item.semesterName));
    if (name.isEmpty) continue;
    final candidates = names.keys.where((key) => key.$1 == name &&
        (sem.isEmpty || key.$2 == sem)).toList();
    if (candidates.isEmpty) names[(name, sem)] = item.subjectName!.trim();
    final key = candidates.length == 1 ? candidates.single : (name, sem);
    final id = item.subjectId?.trim() ?? '';
    if (id.isNotEmpty && (candidates.length <= 1 || sem.isNotEmpty)) {
      (ids[id] ??= {}).add(key);
    }
  }
  for (final item in items) {
    final name = norm(item.subjectName);
    final sem = norm(shortSemester(item.semesterName));
    final id = item.subjectId?.trim() ?? '';
    final compatible = names.keys.where((key) => sem.isEmpty || key.$2.isEmpty || key.$2 == sem).toList();
    final byId = (ids[id] ?? const <(String, String)>{}).where(compatible.contains).toList();
    final byName = compatible.where((key) => name.isNotEmpty && key.$1 == name).toList();
    var key = unknown;
    if (name.isNotEmpty && sem.isNotEmpty) {
      key = (name, sem);
    } else if (byId.length == 1 && (name.isEmpty || byId.single.$1 == name)) {
      key = byId.single;
    } else if (byName.length == 1) {
      key = byName.single;
    } else if (name.isEmpty && byId.isEmpty) {
      // Older purchased records may have no subject name. Only use a known
      // subject's exact title prefix with a study-file suffix; ambiguous
      // matches stay in the one fallback card.
      final title = norm(item.title);
      final candidates = compatible.where((k) {
        if (!title.startsWith('${k.$1} ')) return false;
        final suffix = title.substring(k.$1.length).trim();
        return RegExp(r'^(unit\s*\d|short notes\b|pyq\b|previous year\b|notes\b)').hasMatch(suffix);
      }).toList();
      if (candidates.length == 1) key = candidates.single;
    }
    (groups[key] ??= []).add(item);
  }
  return [
    for (final entry in groups.entries.where((entry) => entry.key != unknown))
      (subject: names[entry.key] ?? entry.key.$1,
       semester: shortSemester(entry.key.$2), items: entry.value),
    if (groups.containsKey(unknown))
      (subject: 'Other saved PDFs', semester: '', items: groups[unknown]!),
  ];
}

class OfflineScreen extends StatefulWidget {
  const OfflineScreen({
    super.key,
    required this.items,
    required this.onOpenOffline,
    required this.onRemoveOffline,
    required this.reload,
    this.active, this.service, this.onSelectionChanged,
  });

  final List<OfflineNoteMeta> items;
  final ValueListenable<bool>? active;
  final OfflinePdfService? service;
  final void Function(int selected, int total)? onSelectionChanged;
  final Future<List<OfflineNoteMeta>> Function(OfflineNoteMeta) onOpenOffline;
  final Future<List<OfflineNoteMeta>> Function(OfflineNoteMeta) onRemoveOffline;
  final Future<List<OfflineNoteMeta>> Function() reload;

  @override
  State<OfflineScreen> createState() => OfflineScreenState();
}

class OfflineScreenState extends State<OfflineScreen> {
  late List<OfflineNoteMeta> _items = widget.items;
  bool _working = false;
  bool _refreshPending = false;
  bool _initialLoading = true;
  bool _initialFailed = false;
  int _refreshId = 0;

  @override
  void initState() {
    super.initState();
    widget.service?.savedRevision.addListener(_savedChanged);
    widget.service?.activeDownloads.addListener(_downloadsChanged);
    _refresh(recoverMetadata: true);
  }

  @override
  void dispose() {
    widget.service?.savedRevision.removeListener(_savedChanged);
    widget.service?.activeDownloads.removeListener(_downloadsChanged);
    super.dispose();
  }

  void _downloadsChanged() {
    if (mounted) setState(() {});
  }

  void _savedChanged() {
    if (_working) { _refreshPending = true; return; }
    _refresh();
  }

  Future<void> _refresh({bool recoverMetadata = false}) async {
    final id = ++_refreshId;
    try {
      final items = await (recoverMetadata ? widget.reload() : widget.service?.listOfflineNotes() ?? widget.reload());
      if (!mounted || id != _refreshId) return;
      if (!_initialLoading && !_initialFailed && identical(_items, items)) return;
      if (_working) _refreshPending = true;
      setState(() {
        if (!_working) _items = items;
        _initialLoading = false;
        _initialFailed = false;
      });
    } catch (_) {
      if (mounted && id == _refreshId && _items.isEmpty) {
        setState(() { _initialLoading = false; _initialFailed = true; });
      }
    }
  }

  Future<void> _run(Future<List<OfflineNoteMeta>> Function() action) async {
    if (_working) return;
    _working = true;
    try {
      final items = await action();
      if (mounted && !identical(items, _items)) setState(() => _items = items);
    } catch (_) {
      // Keep the existing offline list if metadata recovery fails.
    } finally {
      _working = false;
      if (_refreshPending && mounted) { _refreshPending = false; _refresh(); }
    }
  }

  Future<void> _confirmRemove(OfflineNoteMeta item, {ValueListenable<bool>? active}) async {
    final account = active ?? widget.active;
    if (_working || account?.value == false) return;
    await _run(() async {
      final yes = await showConfirmDialog(context: context,
        title: 'Delete offline file?',
        message: 'Remove the downloaded copy of "${item.title}" from this device? You can download it again later.',
        confirmLabel: 'Delete', destructive: true);
      if (!yes || !mounted || account?.value == false) return _items;
      return widget.onRemoveOffline(item);
    });
  }


  // ---- Selection (press and hold a file) ----
  final _selected = <String>{};
  int _selectionRevision = 0;
  bool get selecting => _selected.isNotEmpty;

  void _selectionChanged() {
    _selectionRevision++;
    widget.onSelectionChanged?.call(_selected.length, _items.length);
  }

  void _toggle(OfflineNoteMeta item) {
    if (_working) return;
    setState(() { if (!_selected.add(item.id)) _selected.remove(item.id); });
    _selectionChanged();
  }

  void toggleAll() {
    setState(() {
      if (_selected.length == _items.length) { _selected.clear(); }
      else { _selected..clear()..addAll(_items.map((e) => e.id)); }
    });
    _selectionChanged();
  }

  void clearSelection() {
    if (_selected.isEmpty) return;
    setState(_selected.clear);
    _selectionChanged();
  }

  List<OfflineNoteMeta> get _chosen => [for (final e in _items) if (_selected.contains(e.id)) e];

  Future<void> _removeSelected() async {
    final chosen = _chosen;
    if (_working || chosen.isEmpty || widget.active?.value == false) return;
    await _run(() async {
      final yes = await showConfirmDialog(context: context,
        title: chosen.length == 1 ? 'Delete offline file?' : 'Delete ${chosen.length} offline files?',
        message: 'Remove the downloaded copies from this device? You can download them again later.',
        confirmLabel: 'Delete', destructive: true);
      if (!yes || !mounted || widget.active?.value == false) return _items;
      var items = _items;
      for (final item in chosen) { items = await widget.onRemoveOffline(item); }
      if (mounted) { setState(_selected.clear); _selectionChanged(); }
      return items;
    });
  }

  /// Share and save-to-device send the plain PDF files; premium copies stay inside the app.
  Future<List<OfflineNoteMeta>?> _plainFiles() async {
    final service = widget.service;
    if (service == null || widget.active?.value == false) return null;
    if (!PlatformCapabilities.current.deviceFiles) {
      showMessage(context, PlatformCapabilities.filesUnavailable);
      return null;
    }
    final chosen = _chosen;
    final plain = chosen.where((e) => !e.isPremium).toList();
    if (plain.isEmpty) {
      showMessage(context, 'Premium files can only be opened inside NotesNav.');
      return null;
    }
    if (plain.length < chosen.length && mounted) {
      showMessage(context, 'Premium files were skipped.');
    }
    return plain;
  }

  Future<void> _shareSelected() async {
    if (_working) return;
    final files = await _plainFiles();
    if (files == null) return;
    try {
      await StudioFiles.channel.invokeMethod<void>('shareOfflinePdfs',
        {'scope': widget.service!.scope, 'paths': [for (final f in files) f.filePath]});
    } catch (_) {
      if (mounted) showMessage(context, 'Could not share these PDFs.', error: true);
    }
  }

  Future<void> _saveSelected() async {
    if (_working) return;
    final files = await _plainFiles();
    if (files == null) return;
    try {
      final saved = await StudioFiles.channel.invokeMethod<Object?>('saveOfflinePdfs',
        {'scope': widget.service!.scope, 'paths': [for (final f in files) f.filePath]});
      if (mounted && saved is int) {
        showMessage(context, saved == 1 ? 'Saved 1 PDF to your device.' : 'Saved $saved PDFs to your device.');
        clearSelection();
      }
    } catch (_) {
      if (mounted) showMessage(context, 'Could not save these PDFs.', error: true);
    }
  }

  Future<void> openSearch({ValueListenable<bool>? active}) async {
    if (_working || active?.value == false) return;
    final result = await Navigator.of(context).push<({OfflineNoteMeta item, bool options})>(
      MaterialPageRoute(builder: (_) => AppFileSearchPage<OfflineNoteMeta>(
        items: List.unmodifiable(_items), active: active,
        matches: (item, query) => '${item.title} ${item.subjectName ?? ''}'.toLowerCase().contains(query),
        rowBuilder: (ctx, item) => _offlineRow(ctx, item,
          onOpen: () => Navigator.pop(ctx, (item: item, options: false)),
          onOptions: () => Navigator.pop(ctx, (item: item, options: true))),
      )));
    if (!mounted || active?.value == false || result == null) return;
    final item = _items.where((e) => e.id == result.item.id).firstOrNull;
    if (item == null) return;
    if (result.options) {
      _offlineOptions(context, item, () => _run(() => widget.onOpenOffline(item)),
        () => _confirmRemove(item, active: active), service: widget.service);
    } else {
      await _run(() => widget.onOpenOffline(item));
    }
  }

  List<OfflineNoteMeta>? _groupedItems;
  List<({String subject, String semester, List<OfflineNoteMeta> items})> _groups = const [];
  List<OfflineNoteMeta> _web = const [];
  int _cardsRevision = -1;
  List<Widget> _cards = const [];

  List<Widget> _savedCards() {
    if (identical(_groupedItems, _items) && _cardsRevision == _selectionRevision) return _cards;
    if (!identical(_groupedItems, _items)) {
      _groupedItems = _items;
      _groups = groupOfflineSubjects(_items);
      _web = _items.where((item) => item.id.startsWith('web-')).toList();
    }
    _cardsRevision = _selectionRevision;
    // Files deleted elsewhere leave the selection.
    final ids = {for (final e in _items) e.id};
    if (_selected.any((id) => !ids.contains(id))) {
      _selected.retainAll(ids);
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) widget.onSelectionChanged?.call(_selected.length, _items.length); });
    }
    final groups = _groups;
    final web = _web;
    return _cards = [
      for (var i = 0; i < groups.length; i++)
        SliverPadding(
          key: ValueKey((groups[i].subject, groups[i].semester)),
          padding: EdgeInsets.only(bottom: i + 1 == groups.length ? (web.isNotEmpty ? UiSpacing.pageGap : 0) : UiSpacing.pageGap / 2),
          sliver: _OfflineSubjectCard(
            subject: groups[i].subject, semester: groups[i].semester, items: groups[i].items,
            onOpen: (item) => _run(() => widget.onOpenOffline(item)),
            onRemove: _confirmRemove, service: widget.service,
            selected: _selected, onToggle: _toggle,
          ),
        ),
      if (web.isNotEmpty)
        SliverPadding(key: const ValueKey('external-web'),
          padding: EdgeInsets.zero,
          sliver: _OfflineSubjectCard(subject: 'Web resource downloads', semester: '',
            icon: Icons.language, items: web,
            onOpen: (item) => _run(() => widget.onOpenOffline(item)), onRemove: _confirmRemove,
            service: widget.service, selected: _selected, onToggle: _toggle)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final downloads = widget.service?.active.value == true
      ? widget.service!.activeDownloads.value : const <PdfNote>[];
    final chosen = _chosen;
    final body = SliverPageBody(
      title: 'Offline Library',
      showTitle: false,
      slivers: [
        if (downloads.isNotEmpty)
          SliverToBoxAdapter(child: Padding(
            padding: const EdgeInsets.only(bottom: UiSpacing.pageGap),
            child: ActivePdfDownloads(service: widget.service!, notes: downloads))),
        if (_items.isEmpty && downloads.isEmpty && _initialLoading)
          const SliverToBoxAdapter(child: SkeletonOfflineLibrary())
        else if (_items.isEmpty && downloads.isEmpty && _initialFailed)
          SliverToBoxAdapter(child: TextButton(onPressed: () {
            setState(() => _initialLoading = true);
            _refresh(recoverMetadata: true);
          }, child: const Text('Could not load saved PDFs. Retry'))),
        else if (_items.isEmpty && downloads.isEmpty)
          const SliverToBoxAdapter(child: SectionCard(
            icon: Icons.offline_pin_outlined,
            title: 'Saved in App',
            children: [
              EmptyState(AppIcons.download,
                'No offline notes yet. Tap the save icon on any unlocked note to read it without internet.'),
            ],
          )),
        ..._savedCards(),
      ],
    );
    return Column(children: [
      Expanded(child: body),
      if (chosen.isNotEmpty)
        SelectionBar(actions: [
          SelectionBarAction(icon: Icons.share_outlined, title: 'Share', onTap: _working ? null : _shareSelected),
          SelectionBarAction(icon: Icons.save_alt, title: 'Save to device', onTap: _working ? null : _saveSelected),
          SelectionBarAction(icon: Icons.delete_outline, title: 'Delete', destructive: true,
            onTap: _working ? null : _removeSelected),
        ]),
    ]);
  }
}

class _OfflineSubjectCard extends StatefulWidget {
  const _OfflineSubjectCard({
    super.key, required this.subject, required this.semester,
    required this.items, required this.onOpen, required this.onRemove, this.service,
    this.icon = Icons.book_outlined,
    this.selected = const {}, this.onToggle,
  });
  final Set<String> selected;
  final ValueChanged<OfflineNoteMeta>? onToggle;
  final String subject;
  final String semester;
  final IconData icon;
  final OfflinePdfService? service;
  final List<OfflineNoteMeta> items;
  final ValueChanged<OfflineNoteMeta> onOpen;
  final ValueChanged<OfflineNoteMeta> onRemove;

  @override
  State<_OfflineSubjectCard> createState() => _OfflineSubjectCardState();
}

class _OfflineSubjectCardState extends State<_OfflineSubjectCard> {
  String _tab = 'notes';

  List<OfflineNoteMeta>? _source;
  late List<OfflineNoteMeta> ordered, notes, pyqs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!identical(_source, widget.items)) {
      _source = widget.items;
      ordered = orderStudyPdfs(widget.items, keyOf: PdfOrderKey.fromOffline);
      notes = ordered.where((item) => item.isPyq != true).toList();
      pyqs = ordered.where((item) => item.isPyq == true).toList();
    }
    final both = notes.isNotEmpty && pyqs.isNotEmpty;
    final visible = both ? (_tab == 'notes' ? notes : pyqs) : ordered;
    return SliverSectionRows(
      header: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: UiSpacing.cardGap,
          children: [
            Row(spacing: 8, children: [
              Icon(widget.icon, color: theme.colorScheme.primary),
              Expanded(child: Text(widget.subject,
                maxLines: widget.semester.isEmpty ? null : 1, overflow: widget.semester.isEmpty ? null : TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.3))),
              if (widget.semester.isNotEmpty) Text(widget.semester, maxLines: 1, style: theme.textTheme.bodyMedium),
            ]),
            if (both) NotesPyqTabs(
              selected: _tab, notesCount: notes.length, pyqsCount: pyqs.length,
              onChanged: (value) => setState(() => _tab = value)),
          ]),
      ),
      itemCount: visible.length,
      itemBuilder: (context, index) {
        final item = visible[index];
        return KeyedSubtree(key: ValueKey(item.id), child: _offlineRow(context, item,
          onOpen: () => widget.selected.isNotEmpty ? widget.onToggle?.call(item) : widget.onOpen(item),
          onOptions: () => _offlineOptions(context, item,
            () => widget.onOpen(item), () => widget.onRemove(item), service: widget.service),
          selecting: widget.selected.isNotEmpty, checked: widget.selected.contains(item.id),
          onSelect: () => widget.onToggle?.call(item)));
      },
    );
  }
}

Widget _offlineRow(BuildContext context, OfflineNoteMeta item, {
  required VoidCallback onOpen, required VoidCallback onOptions,
  bool selecting = false, bool checked = false, VoidCallback? onSelect,
}) => CompactNoteRow(
  leading: item.isPyq == null ? const NoteTypeIcon.pdf()
      : item.isPyq! ? const NoteTypeIcon.pyq() : const NoteTypeIcon.notes(),
  title: item.title,
  subtitle: '${item.isPremium ? "Premium" : "Free"} • ${formatFileSize(item.sizeBytes)}',
  trailing: selecting
    ? SelectCircle(value: checked, onChanged: (_) => onSelect?.call(), semanticLabel: 'Select ${item.title}')
    : IconButton(onPressed: onOptions, icon: const Icon(Icons.more_vert),
        iconSize: 22, padding: EdgeInsets.zero, tooltip: 'File options'),
  onTap: onOpen,
  onLongPress: onSelect,
);

void _offlineOptions(BuildContext context, OfflineNoteMeta item, VoidCallback open, VoidCallback remove,
    {OfflinePdfService? service}) {
  if (item.id.startsWith('web-') && service != null && !item.isPremium) {
    showSavedWebPdfOptions(context: context, item: item, service: service, onOpen: open, onDelete: remove);
    return;
  }
  showNoteOptionsSheet(context: context,
    service: service,
    note: PdfNote(id: item.id, title: item.title, subjectName: item.subjectName,
      subjectId: item.subjectId, semesterId: item.semesterId, semesterName: item.semesterName,
      originalPdfId: item.originalPdfId,
      isPremium: item.isPremium, isPyq: item.isPyq ?? false),
    isUnlocked: true, isSavedOffline: true, removeLabel: 'Delete offline file',
    onOpen: open, onToggleOffline: remove);
}
