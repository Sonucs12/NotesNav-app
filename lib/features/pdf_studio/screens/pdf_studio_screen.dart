import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../ui/widgets/app_bottom_sheet.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/utils/file_size.dart';
import '../../../ui/widgets/messages.dart';
import '../../../ui/widgets/app_action_row.dart';
import '../../../ui/widgets/app_select.dart';
import '../../../ui/widgets/app_form_field.dart';
import '../../../ui/widgets/section_card.dart';
import '../../../ui/widgets/app_segmented_tabs.dart';
import '../widgets/studio_figure_assets.dart';
import '../widgets/studio_json_panel.dart';
import '../models/studio_models.dart';
import '../services/pdf_engine_bridge.dart';
import '../services/studio_storage.dart';
import '../widgets/studio_settings.dart';
import 'generated_pdfs_screen.dart';
import 'json_editor_screen.dart';
import 'studio_images_screen.dart';

class PdfStudioScreen extends StatefulWidget {
  const PdfStudioScreen({super.key, this.userId});
  final String? userId;
  @override
  State<PdfStudioScreen> createState() => _PdfStudioScreenState();
}

class _PdfStudioScreenState extends State<PdfStudioScreen> {
  late final _storage = StudioStorage(widget.userId);
  final _engine = PdfEngineBridge();
  final _drafts = {for (final mode in StudioMode.values) mode: StudioDraft()};
  StudioMode _mode = StudioMode.notes;
  StudioDraft get _draft => _drafts[_mode]!;
  bool _loading = true, _busy = false, _generating = false;
  Timer? _saveTimer, _validationTimer, _jsonRefreshTimer;
  Map<String, dynamic>? _validation;
  StudioPdf? _output;
  String? _outputSnapshot;
  String? _error;
  int _formRevision = 0;
  int _validationEpoch = 0;
  bool _childOpen = false;

  String get _snapshot => jsonEncode(_draft.toJson());
  bool get _stale => _output != null && (_outputSnapshot == null || _outputSnapshot != _snapshot);

  @override
  void initState() { super.initState(); unawaited(_load()); }

  Future<void> _load() async {
    final drafts = await _storage.loadDrafts();
    if (!mounted) return;
    setState(() { _drafts.addAll(drafts); _loading = false; });
    _scheduleValidation();
  }

  void _persist() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 450), () {
      unawaited(_storage.saveDrafts(_drafts).catchError((Object _) {}));
    });
  }

  void _scheduleValidation() {
    _validationTimer?.cancel();
    final epoch = ++_validationEpoch;
    if (_draft.json.trim().isEmpty) return;
    _validationTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted || _busy || _childOpen || epoch != _validationEpoch) return;
      unawaited(_validate(epoch));
    });
  }

  void _changed({bool validate = true}) {
    _persist();
    if (validate) _scheduleValidation();
    if (mounted) setState(() { if (validate) _validation = null; _error = null; });
  }

  @override
  void dispose() {
    _saveTimer?.cancel(); _validationTimer?.cancel(); _jsonRefreshTimer?.cancel();
    if (!_loading) unawaited(_storage.saveDrafts(_drafts).catchError((Object _) {}));
    _engine.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task, {bool generate = false}) async {
    if (_busy || !mounted) return;
    _validationTimer?.cancel();
    setState(() { _busy = true; _generating = generate; _error = null; });
    try { await task(); }
    catch (e) {
      if (mounted) setState(() {
        _error = e is PlatformException ? e.message ?? 'PDF engine unavailable.'
          : e is FormatException ? e.message : 'Could not complete this operation. Try again.';
      });
    } finally {
      if (mounted) setState(() { _busy = false; _generating = false; });
    }
  }

  Future<Map<String, dynamic>> _engineData(String op, {bool mcp = false}) async {
    final response = await _engine.run(_mode, _draft, op, mcp: mcp);
    try { return response.data; }
    finally { await response.directory.delete(recursive: true); }
  }

  Future<void> _validate(int epoch) => _run(() async {
    final result = await _engineData('validate');
    if (mounted && epoch == _validationEpoch) setState(() => _validation = result);
  });

  void _replaceJson(String json) {
    _jsonRefreshTimer?.cancel();
    _draft.json = json;
    _changed();
  }

  // Raw editor updates the draft immediately; expensive figure/validation
  // refreshes wait until typing pauses, not every controller notification.
  void _jsonTyped(String json) {
    if (_draft.json == json) return;
    final emptyChanged = _draft.json.trim().isEmpty != json.trim().isEmpty;
    final wasCurrent = _output != null && _outputSnapshot != null;
    _draft.json = json;
    if (wasCurrent) _outputSnapshot = null;
    _persist();
    _validationTimer?.cancel();
    _validationEpoch++;
    _jsonRefreshTimer?.cancel();
    if (mounted && (emptyChanged || wasCurrent || _validation != null || _error != null)) {
      setState(() { _validation = null; _error = null; });
    }
    _jsonRefreshTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        setState(() {});
        _scheduleValidation();
      }
    });
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (mounted && text != null) _replaceJson(text);
  }

  Future<void> _import() => _run(() async {
    final text = await importStudioJson();
    if (mounted && text != null) _replaceJson(text);
  });

  Future<void> _sample() => _run(() async {
    final result = await _engineData('sample');
    if (!mounted) return;
    final json = result['json'] as String? ?? '';
    _replaceJson(json);
    try {
      final meta = (jsonDecode(json) as Map)['meta'] as Map;
      final form = _draft.form;
      form['subject'] = (meta['subject'] ?? '').toString();
      form['branch'] = (meta['branch'] ?? '').toString();
      form['semester'] = (meta['semester'] ?? '').toString();
      form[_mode.detailKey] = (meta[_mode.detailKey] ?? meta['title'] ?? '').toString();
      setState(() => _formRevision++);
      _persist();
    } catch (_) {}
  });

  Future<void> _prompt({bool mcp = false, String? launch, bool show = false}) => _run(() async {
    if (_draft.form['subject']?.trim().isNotEmpty != true ||
        _draft.form[_mode.detailKey]?.trim().isNotEmpty != true) {
      if (mounted) showMessage(context, 'Enter subject and ${_mode.detailLabel.toLowerCase()}.', error: true);
      return;
    }
    final data = await _engineData('prompt', mcp: mcp);
    final text = data['text'] as String;
    if (!mounted) return;
    if (show) {
      await showAppBottomSheet<void>(context: context,
        builder: (ctx) => SafeArea(child: Padding(
          padding: const EdgeInsets.all(16), child: Column(mainAxisSize: MainAxisSize.min, children: [
            SheetHeading(title: mcp ? 'NotesNav MCP prompt' : 'AI prompt'),
            const SizedBox(height: 10),
            Flexible(child: SingleChildScrollView(primary: true, child: SelectableText(text, style: const TextStyle(fontSize: 13)))),
            FilledButton.icon(onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (ctx.mounted) Navigator.pop(ctx);
            }, icon: const Icon(Icons.copy), label: const Text('Copy prompt')),
          ]))));
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showMessage(context, 'Prompt copied. Paste it in your AI chat.');
    if (launch != null) await launchUrl(Uri.parse(launch), mode: LaunchMode.externalApplication);
  });

  Future<void> _editor({bool blocks = false}) async {
    _validationTimer?.cancel();
    _childOpen = true;
    try {
      final text = blocks
          ? await showJsonBlocksSheet(context, _draft.json)
          : await Navigator.push<String>(context, MaterialPageRoute(
              builder: (_) => JsonEditorScreen(initial: _draft.json)));
      if (mounted && text != null) _replaceJson(text);
    } finally { _childOpen = false; if (mounted) _scheduleValidation(); }
  }

  Future<void> _images() async {
    _validationTimer?.cancel();
    _childOpen = true;
    try {
      await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => StudioImagesScreen(
        draft: _draft, mode: _mode, storage: _storage, engine: _engine, onChanged: _persist)));
    } finally { _childOpen = false; if (mounted) _changed(); }
  }

  Future<void> _saved() async {
    _validationTimer?.cancel();
    _childOpen = true;
    try {
      final item = await Navigator.push<StudioPdf>(context, MaterialPageRoute(
        builder: (_) => GeneratedPdfsScreen(storage: _storage)));
      if (mounted && item != null) {
        setState(() { _mode = item.mode; _drafts[_mode] = StudioDraft.fromJson(item.draft.toJson());
          _formRevision++; _output = item; _outputSnapshot = _snapshot; });
        _changed();
      }
    } finally { _childOpen = false; if (mounted) _scheduleValidation(); }
  }

  Future<void> _generate() => _run(() async {
    final mode = _mode;
    final draft = StudioDraft.fromJson(_draft.toJson());
    final snapshot = jsonEncode(draft.toJson());
    final result = await _engine.run(mode, draft, 'generate');
    try {
      final data = result.data;
      if (!mounted) return;
      setState(() => _validation = data);
      if (data['ok'] != true) return;
      final file = File('${result.directory.path}/output.pdf');
      if (!await file.exists() || await file.length() != data['size']) {
        throw const FormatException('PDF output is incomplete.');
      }
      final header = await file.openRead(0, 4).first;
      if (String.fromCharCodes(header) != '%PDF') throw const FormatException('Invalid PDF output.');
      final pdf = await _storage.savePdf(source: file, mode: mode, draft: draft,
        fileName: data['fileName']?.toString() ?? 'NotesNav.pdf',
        pages: (data['pages'] as num?)?.toInt() ?? 0);
      if (!mounted) return;
      setState(() { _output = pdf; _outputSnapshot = snapshot; });
      await previewStudioPdf(context, pdf);
    } finally { await result.directory.delete(recursive: true); }
  }, generate: true);

  Widget _field(String key, String label, {int lines = 1}) => AppFormField(
    key: ValueKey('${_mode.name}-$_formRevision-$key'),
    initialValue: _draft.form[key] ?? '',
    enabled: !_busy,
    maxLines: lines,
    decoration: InputDecoration(labelText: label, alignLabelWithHint: lines > 1),
    onChanged: (value) {
      final wasCurrent = _output != null && _outputSnapshot != null;
      _draft.form[key] = value;
      if (wasCurrent) _outputSnapshot = null;
      _persist();
      if (wasCurrent && mounted) setState(() {});
    },
  );

  Widget _section(String title, List<Widget> children, {Widget? trailing,
      IconData icon = Icons.description_outlined}) => SectionCard(
    title: title, icon: icon, trailing: trailing, children: children,
  );

  String? _figureJson;
  StudioMode? _figureMode;
  List<StudioFigure> _cachedFigures = const [];
  List<StudioFigure> get _figures {
    if (_figureJson != _draft.json || _figureMode != _mode) {
      _figureJson = _draft.json;
      _figureMode = _mode;
      _cachedFigures = detectStudioFigures(_draft.json, _mode);
    }
    return _cachedFigures;
  }

  Widget _issues() {
    final data = _validation;
    final errors = (data?['errors'] as List? ?? []).map((e) => e.toString()).toList();
    final warnings = (data?['warnings'] as List? ?? []).map((e) => e.toString()).toList();
    final colors = Theme.of(context).colorScheme;
    if (data == null && _error == null) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_error != null) ListTile(leading: Icon(Icons.error_outline, color: colors.error), title: Text(_error!)),
      if (data != null) ListTile(contentPadding: EdgeInsets.zero,
        leading: Icon(data['ok'] == true ? Icons.check_circle_outline : Icons.error_outline,
          color: data['ok'] == true ? Colors.green : colors.error),
        title: Text(data['ok'] == true ? 'JSON validated' : 'Fix JSON errors')),
      if (errors.isNotEmpty) ExpansionTile(initiallyExpanded: true,
        title: Text('${errors.length} errors'), children: [
          for (final error in errors.take(100)) ListTile(dense: true, title: Text(error)),
        ]),
      if (warnings.isNotEmpty) ExpansionTile(title: Text('${warnings.length} warnings'), children: [
        for (final warning in warnings.take(100)) ListTile(dense: true, title: Text(warning)),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final output = _output;
    return Scaffold(
      appBar: AppBar(title: const Text('PDF Studio'), actions: [
        IconButton(tooltip: 'Saved PDFs', onPressed: _busy || _loading ? null : _saved, icon: const Icon(Icons.folder_open_outlined)),
        IconButton(tooltip: 'PDF Settings', onPressed: _busy || _loading ? null :
          () => showStudioSettings(context, _mode, _draft, () => _changed(validate: false)), icon: const Icon(Icons.settings_outlined)),
      ]),
      body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(
        padding: const EdgeInsets.all(12), children: [
          IgnorePointer(ignoring: _busy, child: AppSegmentedTabs<StudioMode>(
            items: [for (final mode in StudioMode.values) AppTabItem(value: mode, label: mode.label)],
            selected: _mode, onChanged: (value) {
              _jsonRefreshTimer?.cancel();
              setState(() { _mode = value; _output = null; _outputSnapshot = null; _formRevision++; });
              _changed();
            })),
          const SizedBox(height: 12),
          _section('Document details', [
            _field('subject', 'Subject *'),
            _field(_mode.detailKey, '${_mode.detailLabel} *'),
            Row(spacing: 8, children: [Expanded(child: _field('branch', 'Branch')), Expanded(child: _field('semester', 'Semester'))]),
            _field(_mode.areaKey, _mode.areaLabel, lines: 4),
          ], trailing: TextButton(
            style: TextButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
            onPressed: _busy ? null : _sample, child: const Text('Sample'))),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
            child: Text('AI Prompt', style: Theme.of(context).textTheme.titleMedium),
          ),
          AppSelectGroup(children: [
            AppActionRow(icon: Icons.copy_outlined, title: 'Copy prompt',
              onTap: _busy ? null : () => _prompt()),
            AppActionRow(icon: Icons.visibility_outlined, title: 'Show prompt',
              onTap: _busy ? null : () => _prompt(show: true)),
            AppActionRow(icon: Icons.auto_awesome_outlined, title: 'NotesNav MCP',
              onTap: _busy ? null : () => _prompt(mcp: true)),
            AppActionRow(icon: Icons.chat_bubble_outline, title: 'Copy & open ChatGPT',
              onTap: _busy ? null : () => _prompt(launch: 'https://chatgpt.com')),
            AppActionRow(icon: Icons.wb_sunny_outlined, title: 'Copy & open Claude',
              onTap: _busy ? null : () => _prompt(launch: 'https://claude.ai')),
          ]),
          const SizedBox(height: 12),
          _section('JSON editor', [
            StudioJsonPanel(
              key: ValueKey(_mode),
              value: _draft.json,
              busy: _busy,
              onChanged: _jsonTyped,
              onPaste: _paste,
              onImport: _import,
              onSample: _sample,
              onPrompt: () => _prompt(),
              onBlocks: () => _editor(blocks: true),
              onExpand: _editor,
            ),
            Align(alignment: Alignment.centerRight, child: TextButton.icon(
              onPressed: _busy || _draft.json.trim().isEmpty ? null : () => _validate(++_validationEpoch),
              icon: const Icon(Icons.fact_check_outlined), label: const Text('Validate'),
            )),
            _issues(),
          ], icon: Icons.data_object),
          const SizedBox(height: 12),
          SectionCard(icon: Icons.image_outlined, title: 'Figures & diagrams',
            trailing: IconButton(tooltip: 'Manage images', onPressed: _busy ? null : _images,
              icon: const Icon(Icons.chevron_right)),
            children: [
              Text(_figures.isEmpty ? '${_draft.images.length} uploaded images'
                : '${_figures.where((f) => resolveStudioFigure(f.source, _draft.images) != null).length}/${_figures.length} attached',
                style: Theme.of(context).textTheme.bodySmall),
              if (_figures.isNotEmpty) Wrap(spacing: 6, runSpacing: 6, children: [
                for (final f in _figures.take(6))
                  StudioFigureThumbnail(source: resolveStudioFigure(f.source, _draft.images),
                    title: f.caption, size: 40),
              ]),
              OutlinedButton.icon(onPressed: _busy ? null : _images,
                icon: const Icon(Icons.image_search_outlined), label: const Text('Manage figures')),
            ],
          ),
          if (output != null) ...[
            const SizedBox(height: 12),
            Card(margin: EdgeInsets.zero, child: ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined), title: Text(output.fileName),
              subtitle: Text(_stale ? 'Content changed · Regenerate' : '${output.pages} pages · ${formatFileSize(output.size)}'),
              onTap: _busy ? null : () => previewStudioPdf(context, output),
              trailing: IconButton(tooltip: 'Share', icon: const Icon(Icons.share_outlined),
                onPressed: _busy ? null : () => shareStudioPdf(context, output)))),
          ],
          const SizedBox(height: 16),
        ]),
      bottomNavigationBar: _loading ? null : SafeArea(child: Padding(padding: const EdgeInsets.all(12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_generating) ValueListenableBuilder<EngineProgress?>(valueListenable: _engine.progress,
            builder: (context, progress, _) => Padding(padding: const EdgeInsets.only(bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(progress == null ? 'Preparing PDF…' : '${progress.step} · ${(progress.fraction * 100).round()}%'),
                const SizedBox(height: 6), LinearProgressIndicator(value: progress?.fraction),
              ]))),
          if (_busy && !_generating) const LinearProgressIndicator(),
          Row(children: [
            if (output != null && !_stale) ...[
              Expanded(child: OutlinedButton(onPressed: _busy ? null : () => previewStudioPdf(context, output), child: const Text('Preview'))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton.icon(onPressed: _busy ? null : () => exportStudioPdf(context, output),
                icon: const Icon(Icons.download), label: const Text('Download'))),
            ] else Expanded(child: FilledButton.icon(onPressed: _busy || _draft.json.trim().isEmpty ? null : _generate,
              icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(output == null ? 'Generate PDF' : 'Regenerate PDF'))),
          ]),
        ]))),
    );
  }
}
