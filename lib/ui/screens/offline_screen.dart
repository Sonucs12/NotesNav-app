import '../widgets/app_icons.dart';
import 'package:flutter/material.dart';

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
  List<Widget> _cards = const [];

  List<Widget> _savedCards() {
    if (identical(_groupedItems, _items)) return _cards;
    _groupedItems = _items;
    final groups = <(String, String), List<OfflineNoteMeta>>{};
    for (final item in _items) {
      if (item.id.startsWith('web-')) continue;
      final name = item.subjectName?.trim() ?? '';
      final semester = shortSemester(item.semesterName);
      // Different course branches can have separate IDs for the same subject.
      // Group by the visible subject and semester, not by database document ID.
      final key = (name.isEmpty ? 'unknown:${item.subjectId ?? ''}'
          : name.toLowerCase().replaceAll(RegExp(r'\s+'), ' '), semester.toLowerCase());
      (groups[key] ??= []).add(item);
    }
    return _cards = [
        if (groups.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: UiSpacing.pageGap / 2,
            children: [
              for (final group in groups.entries)
                _OfflineSubjectCard(
                  key: ValueKey(group.key),
                  subject: (group.value.first.subjectName?.trim().isNotEmpty ?? false)
                      ? group.value.first.subjectName!.trim() : 'Other saved PDFs',
                  semester: shortSemester(group.value.first.semesterName),
                  items: group.value,
                  onOpen: (item) => _run(() => widget.onOpenOffline(item)),
                  onRemove: _confirmRemove, service: widget.service,
                ),
            ],
          ),
        if (_items.any((item) => item.id.startsWith('web-')))
          _OfflineSubjectCard(key: const ValueKey('external-web'), subject: 'Web resource downloads', semester: '',
            icon: Icons.language,
            items: _items.where((item) => item.id.startsWith('web-')).toList(),
            onOpen: (item) => _run(() => widget.onOpenOffline(item)), onRemove: _confirmRemove,
            service: widget.service),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final downloads = widget.service?.active.value == true
      ? widget.service!.activeDownloads.value : const <PdfNote>[];
    return PageBody(
      title: 'Offline Library',
      showTitle: false,
      children: [
        if (downloads.isNotEmpty)
          ActivePdfDownloads(service: widget.service!, notes: downloads),
        if (_items.isEmpty && downloads.isEmpty && _initialLoading)
          const SkeletonOfflineLibrary()
        else if (_items.isEmpty && downloads.isEmpty && _initialFailed)
          TextButton(onPressed: () {
            setState(() => _initialLoading = true);
            _refresh(recoverMetadata: true);
          }, child: const Text('Could not load saved PDFs. Retry'))
        else if (_items.isEmpty && downloads.isEmpty)
          const SectionCard(
            icon: Icons.offline_pin_outlined,
            title: 'Saved in App',
            children: [
              EmptyState(AppIcons.download,
                'No offline notes yet. Tap the save icon on any unlocked note to read it without internet.'),
            ],
          ),
        ..._savedCards(),
      ],
    );
  }
}

class _OfflineSubjectCard extends StatefulWidget {
  const _OfflineSubjectCard({
    super.key, required this.subject, required this.semester,
    required this.items, required this.onOpen, required this.onRemove, this.service,
    this.icon = Icons.book_outlined,
  });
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
    return SectionCard(
      icon: widget.icon,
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
            _offlineRow(context, item,
              onOpen: () => widget.onOpen(item),
              onOptions: () => _offlineOptions(context, item,
                () => widget.onOpen(item), () => widget.onRemove(item), service: widget.service)),
        ]),
      ],
    );
  }
}

Widget _offlineRow(BuildContext context, OfflineNoteMeta item, {
  required VoidCallback onOpen, required VoidCallback onOptions,
}) => CompactNoteRow(
  leading: item.isPyq == null ? const NoteTypeIcon.pdf()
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
    service: service,
    note: PdfNote(id: item.id, title: item.title, subjectName: item.subjectName,
      subjectId: item.subjectId, semesterId: item.semesterId, semesterName: item.semesterName,
      originalPdfId: item.originalPdfId,
      isPremium: item.isPremium, isPyq: item.isPyq ?? false),
    isUnlocked: true, isSavedOffline: true, removeLabel: 'Delete offline file',
    onOpen: open, onToggleOffline: remove);
}
