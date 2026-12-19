import '../widgets/app_icons.dart';
import 'package:flutter/material.dart';

import '../../core/utils/file_size.dart';

import '../../models/note_models.dart';
import '../../core/utils/pdf_order.dart';
import '../widgets/empty_state.dart';
import '../widgets/app_file_search_page.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import '../widgets/page_body.dart';
import '../widgets/note_tile.dart';
import '../widgets/note_options_sheet.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/note_type_icon.dart';
import '../widgets/notes_pyq_tabs.dart';
import '../widgets/section_card.dart';
import '../widgets/active_pdf_downloads.dart';
import '../widgets/web_pdf_options_sheet.dart';
import '../../services/offline_pdf_service.dart';

String shortSemester(String? value) {
  final text = value?.trim() ?? '';
  final match = RegExp(r'^\s*(?:semester\s*)?(\d+)(?:st|nd|rd|th)?\s*(?:semester|sem)?\s*$', caseSensitive: false).firstMatch(text);
  if (match == null) return text.replaceAll(RegExp('semester', caseSensitive: false), 'sem');
  final n = int.parse(match.group(1)!);
  final suffix = n % 100 >= 11 && n % 100 <= 13 ? 'th' :
      switch (n % 10) {1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th'};
  return '$n$suffix sem';
}

class OfflineScreen extends StatefulWidget {
  const OfflineScreen({
    super.key,
    required this.items,
    required this.onOpenOffline,
    required this.onRemoveOffline,
    required this.reload,
    this.active, this.service,
  });

  final List<OfflineNoteMeta> items;
  final ValueListenable<bool>? active;
  final OfflinePdfService? service;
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
  late List<PdfNote> _downloads = widget.service?.activeDownloads.value ?? const [];
  final _finishing = <String, PdfNote>{};

  @override
  void initState() {
    super.initState();
    widget.service?.savedRevision.addListener(_savedChanged);
    _downloads = widget.service?.activeDownloads.value ?? const [];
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
    final service = widget.service;
    if (!mounted || service == null) return;
    final next = service.activeDownloads.value;
    final activeIds = next.map((note) => note.id).toSet();
    final saved = _items.map((item) => item.id).toSet();
    // Keep a successfully completed row in place while its saved metadata loads.
    for (final note in _downloads) {
      if (!activeIds.contains(note.id) && !saved.contains(note.id) &&
          service.savedIds.value.contains(note.id)) {
        _finishing[note.id] = note;
      }
    }
    _finishing.removeWhere((id, _) => saved.contains(id) ||
      activeIds.contains(id) || !service.savedIds.value.contains(id) || !service.active.value);
    setState(() => _downloads = next);
  }

  void _replaceItems(List<OfflineNoteMeta> items) {
    _items = items;
    for (final item in items) {
      _finishing.remove(item.id);
    }
  }

  void _savedChanged() {
    if (_working) { _refreshPending = true; return; }
    _refresh();
  }

  Future<void> _refresh({bool recoverMetadata = false}) async {
    try {
      final items = await (recoverMetadata ? widget.reload() : widget.service?.listOfflineNotes() ?? widget.reload());
      if (mounted && !_working) setState(() => _replaceItems(items));
    } catch (_) {}
  }

  Future<void> _run(Future<List<OfflineNoteMeta>> Function() action) async {
    if (_working) return;
    _working = true;
    try {
      final items = await action();
      if (mounted && !identical(items, _items)) setState(() => _replaceItems(items));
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

  @override
  Widget build(BuildContext context) {
    final groups = <(String, String), List<_OfflineLibraryEntry>>{};
    final saved = _items.map((item) => item.id).toSet();
    final entries = [
      for (final item in _items) _OfflineLibraryEntry(saved: item),
      if (widget.service?.active.value == true)
        for (final note in [..._downloads, ..._finishing.values])
          if (!saved.contains(note.id)) _OfflineLibraryEntry(downloading: note),
    ];
    for (final item in entries) {
      final name = item.subjectName?.trim() ?? '';
      final semester = shortSemester(item.semesterName);
      final key = item.id.startsWith('web-') ? ('external-web', '') :
        (name.isEmpty ? 'unknown:${item.subjectId ?? ''}'
          : name.toLowerCase().replaceAll(RegExp(r'\s+'), ' '), semester.toLowerCase());
      (groups[key] ??= []).add(item);
    }
    final web = groups.remove(('external-web', ''));
    if (web != null) groups[('external-web', '')] = web;
    return PageBody(
      title: 'Offline Library',
      showTitle: false,
      children: [
        if (entries.isEmpty)
          const SectionCard(
            icon: Icons.offline_pin_outlined,
            title: 'Saved in App',
            children: [
              EmptyState(AppIcons.download,
                'No offline notes yet. Tap the save icon on any unlocked note to read it without internet.'),
            ],
          ),
        for (final group in groups.entries)
          _OfflineSubjectCard(
            key: ValueKey(group.key),
            subject: group.key.$1 == 'external-web' ? 'Web resources' :
              (group.value.first.subjectName?.trim().isNotEmpty ?? false)
                ? group.value.first.subjectName!.trim() : 'Other saved PDFs',
            semester: group.key.$1 == 'external-web' ? '' : shortSemester(group.value.first.semesterName),
            items: group.value,
            onOpen: (item) => _run(() => widget.onOpenOffline(item)),
            onRemove: _confirmRemove, service: widget.service,
          ),
      ],
    );
  }
}

class _OfflineLibraryEntry {
  const _OfflineLibraryEntry({this.saved, this.downloading});
  final OfflineNoteMeta? saved;
  final PdfNote? downloading;
  String get id => saved?.id ?? downloading!.id;
  String? get subjectName => saved?.subjectName ?? downloading?.subjectName;
  String? get subjectId => saved?.subjectId ?? downloading?.subjectId;
  String? get semesterName => saved?.semesterName ?? downloading?.semesterName;
  bool get isPyq => saved?.isPyq ?? downloading?.isPyq ?? false;
  PdfOrderKey get order => saved != null ? PdfOrderKey.fromOffline(saved!) : PdfOrderKey.fromNote(downloading!);
}

class _OfflineSubjectCard extends StatefulWidget {
  const _OfflineSubjectCard({
    super.key, required this.subject, required this.semester,
    required this.items, required this.onOpen, required this.onRemove, this.service,
  });
  final String subject;
  final String semester;
  final OfflinePdfService? service;
  final List<_OfflineLibraryEntry> items;
  final ValueChanged<OfflineNoteMeta> onOpen;
  final ValueChanged<OfflineNoteMeta> onRemove;

  @override
  State<_OfflineSubjectCard> createState() => _OfflineSubjectCardState();
}

class _OfflineSubjectCardState extends State<_OfflineSubjectCard> {
  String _tab = 'notes';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ordered = orderStudyPdfs(widget.items, keyOf: (item) => item.order);
    final notes = ordered.where((item) => !item.isPyq).toList();
    final pyqs = ordered.where((item) => item.isPyq).toList();
    final both = notes.isNotEmpty && pyqs.isNotEmpty;
    final visible = both ? (_tab == 'notes' ? notes : pyqs) : ordered;
    return SectionCard(
      icon: Icons.book_outlined,
      title: widget.subject,
      trailing: widget.semester.isEmpty ? null : Text(
        widget.semester, maxLines: 1, style: theme.textTheme.bodyMedium,
      ),
      children: [
        if (both)
          NotesPyqTabs(
            selected: _tab, notesCount: notes.length, pyqsCount: pyqs.length,
            onChanged: (value) => setState(() => _tab = value),
          ),
        SectionCardRows(topPadding: 4, children: [
          for (final item in visible)
            if (item.saved case final saved?)
              KeyedSubtree(key: ValueKey(item.id), child: _offlineRow(context, saved,
                onOpen: () => widget.onOpen(saved),
                onOptions: () => _offlineOptions(context, saved,
                  () => widget.onOpen(saved), () => widget.onRemove(saved), service: widget.service)))
            else if (widget.service != null)
              ActivePdfDownloadRow(key: ValueKey(item.id), service: widget.service!, note: item.downloading!),
        ]),
      ],
    );
  }
}

Widget _offlineRow(BuildContext context, OfflineNoteMeta item, {
  required VoidCallback onOpen, required VoidCallback onOptions,
}) => CompactNoteRow(
  leading: item.isPyq == null ? const Icon(Icons.picture_as_pdf_outlined)
      : item.isPyq! ? const NoteTypeIcon.pyq() : const NoteTypeIcon.notes(),
  title: item.title,
  subtitle: '${item.isPremium ? "Premium" : "Free"} • ${formatFileSize(item.sizeBytes)}',
  trailing: IconButton(onPressed: onOptions, icon: const Icon(Icons.more_vert),
    iconSize: 22, padding: EdgeInsets.zero, tooltip: 'File options'),
  onTap: onOpen,
);

void _offlineOptions(BuildContext context, OfflineNoteMeta item, VoidCallback open, VoidCallback remove,
    {OfflinePdfService? service}) {
  if (item.id.startsWith('web-') && service != null && !item.isPremium) {
    showSavedWebPdfOptions(context: context, item: item, service: service, onOpen: open, onDelete: remove);
    return;
  }
  showNoteOptionsSheet(context: context,
    note: PdfNote(id: item.id, title: item.title, isPremium: item.isPremium, isPyq: item.isPyq ?? false),
    isUnlocked: true, isSavedOffline: true, removeLabel: 'Delete offline file',
    onOpen: open, onToggleOffline: remove);
}
