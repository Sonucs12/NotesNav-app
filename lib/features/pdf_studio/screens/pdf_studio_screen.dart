import 'dart:async';

import 'package:flutter/material.dart';
import '../../../ui/widgets/skeleton.dart';
import 'package:flutter/foundation.dart' show compute, mapEquals;

import '../../../ui/widgets/app_bottom_sheet.dart';
import '../widgets/studio_prompt_sheet.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../ui/widgets/messages.dart';
import '../../../services/offline_pdf_service.dart';
import '../services/studio_sample.dart';
import '../../../ui/widgets/app_menu_picker.dart';
import '../services/studio_markdown_prompt.dart';
import '../../../ui/widgets/app_action_row.dart';
import '../../../ui/widgets/app_select.dart';
import '../../../ui/widgets/app_form_field.dart';
import '../../../ui/widgets/section_card.dart';
import '../../../ui/widgets/app_segmented_tabs.dart';
import '../widgets/studio_generation_card.dart';
import '../widgets/studio_json_panel.dart';
import '../widgets/studio_issue_card.dart';
import '../models/studio_models.dart';
import '../services/pdf_engine_bridge.dart';
import '../services/studio_share.dart';
import '../services/studio_storage.dart';
import '../widgets/studio_settings.dart';
import 'generated_pdfs_screen.dart';
import 'json_editor_screen.dart';
import 'studio_images_screen.dart';

typedef _Validation = ({String json, Map<String, dynamic> result});

/// Owned by the dashboard for the current account. No PDF bytes or viewer state.
class StudioSession {
  StudioSession(this.userId);
  final String? userId;
  Future<Map<StudioMode, StudioDraft>>? _loading;
  Map<StudioMode, StudioDraft>? _drafts;
  final _validated = <StudioMode, _Validation>{};

  final _incoming = <SharedStudioJson>[];
  VoidCallback? _notifyStudio;

  void insertShare(SharedStudioJson file) {
    _incoming.add(file);
    _notifyStudio?.call();
  }

  void prepare() {
    if (_drafts == null) _loading ??= StudioStorage(userId).loadDrafts();
  }
}

class PdfStudioScreen extends StatefulWidget {
  const PdfStudioScreen({super.key, this.userId, this.session, this.storage, this.engine, this.offlineService, this.shared});
  /// JSON shared from another app; it replaces the editor text once the drafts are loaded.
  final SharedStudioJson? shared;
  final String? userId;
  final StudioSession? session;
  final StudioStorage? storage;
  final PdfEngineBridge? engine;
  final OfflinePdfService? offlineService;
  @override
  State<PdfStudioScreen> createState() => _PdfStudioScreenState();
}

class _PdfStudioScreenState extends State<PdfStudioScreen> {
  late final _storage = widget.storage ?? StudioStorage(widget.userId);
  late final _engine = widget.engine ?? PdfEngineBridge();
  late final _readerService = widget.offlineService ?? OfflinePdfService(userId: widget.userId);
  final _sampleModes = <StudioMode>{};
  final _modeOutputs = <StudioMode, StudioPdf>{};
  final _drafts = {for (final mode in StudioMode.values) mode: StudioDraft()};
  StudioMode _mode = StudioMode.notes;
  bool _markdownPrompt = false;
  StudioDraft get _draft => _drafts[_mode]!;
  bool _loading = true, _busy = false, _generating = false;
  Timer? _saveTimer, _validationTimer, _jsonRefreshTimer;
  Map<String, dynamic>? _validation;
  final _statusRevision = ValueNotifier<int>(0);
  final _jsonRevision = ValueNotifier<int>(0);
  final _visualBusy = ValueNotifier<bool>(false);
  final _operationLock = ValueNotifier<bool>(false);
  final _issuesState = ValueNotifier<(Map<String, dynamic>?, String?)>((null, null));
  void _publishStatus() {
    if (!mounted) return;
    _issuesState.value = (_validation, _error);
    if (!_generating) _statusRevision.value++;
  }
  final _validationCache = <StudioMode, _Validation>{};
  Future<void>? _generationTask;
  Future<void>? _validationTask;
  final _pageScroll = ScrollController();
  bool _scrolling = false;
  bool _draftDirty = false;
  StudioPdf? get _output => _modeOutputs[_mode];
  String? _error;
  int _formRevision = 0;
  int _validationEpoch = 0;
  bool _childOpen = false;
  bool _applyingShare = false;
  bool _editingSource = false;

  void _resumeShares() {
    if (mounted && widget.session?._incoming.isNotEmpty == true) {
      scheduleMicrotask(_applyShared);
    }
  }

  /// PDFs opened from Saved PDFs, per mode; they show a Regenerate button even when unchanged.
  final Map<StudioMode, StudioPdf> _loadedFromSaved = {};
  bool get _stale => _output?.draft.matches(_draft) == false;
  bool get _editingBlocked => _childOpen || (_busy && !_generating);

  @override
  void initState() {
    super.initState();
    final session = widget.session;
    session?._notifyStudio = _resumeShares;
    if (widget.shared != null) _initialShare = widget.shared;
    if (session != null && session._drafts != null) {
      _drafts.addAll(session._drafts!);
      _validationCache.addAll(session._validated);
      _validation = _cachedValidation;
      _issuesState.value = (_validation, null);
      _loading = false;
      _scheduleValidation();
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_applyShared()));
    } else {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final session = widget.session;
    final drafts = await (session?._loading ?? _storage.loadDrafts());
    if (!mounted) return;
    session?._loading = null;
    setState(() { _drafts.addAll(drafts); _loading = false; });
    _scheduleValidation(delay: const Duration(milliseconds: 850));
    unawaited(_applyShared());
  }

  SharedStudioJson? _initialShare;

  Future<void> _applyShared() async {
    if (!mounted || _loading || _busy || _applyingShare) return;
    _applyingShare = true;
    try {
      final queue = widget.session?._incoming;
      while (mounted && !_busy) {
        final file = _initialShare ?? (queue != null && queue.isNotEmpty ? queue.first : null);
        if (file == null) return;
        final mode = await file.detectMode();
        if (!mounted || _busy) return;
        if (_childOpen) {
          // A confirmed replacement can close the matching raw editor. Let other
          // editors finish saving their own changes before switching modes.
          final route = ModalRoute.of(context);
          if (_editingSource && mode == _mode && route != null && route.isActive) {
            Navigator.of(context).popUntil((current) => current == route);
          } else {
            showMessage(context, 'The shared file will load when you return to PDF Studio.');
          }
          return;
        }
        if (_initialShare != null) {
          _initialShare = null;
        } else {
          queue!.removeAt(0);
        }
        if (mode == null) continue;
        _jsonRefreshTimer?.cancel();
        _validationTimer?.cancel();
        setState(() {
          _mode = mode;
          _formRevision++;
          _sampleModes.remove(mode);
          _loadedFromSaved.remove(mode);
          _draft.json = file.text;
        });
        _jsonRevision.value++;
        _changed();
        showMessage(context, 'Loaded ${file.name} into ${mode.label}.');
      }
    } finally {
      _applyingShare = false;
    }
  }

  void _persist() {
    _draftDirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 450), () {
      _draftDirty = false;
      unawaited(_storage.saveDrafts(_drafts).catchError((Object _) {}));
    });
  }

  Map<String, dynamic>? get _cachedValidation {
    final entry = _validationCache[_mode];
    return entry?.json == _draft.json ? entry?.result : null;
  }

  void _scheduleValidation({Duration delay = const Duration(milliseconds: 500)}) {
    _validationTimer?.cancel();
    if (_busy || _childOpen || _scrolling || _validationTask != null ||
        _cachedValidation != null || _draft.json.trim().isEmpty) return;
    final epoch = _validationEpoch;
    _validationTimer = Timer(delay, () {
      if (!mounted || _busy || _childOpen || _scrolling || epoch != _validationEpoch ||
          _cachedValidation != null || _validationTask != null) return;
      final task = _validate(epoch);
      _validationTask = task;
      unawaited(task.whenComplete(() {
        _validationTask = null;
        if (mounted && epoch != _validationEpoch) _scheduleValidation();
      }));
    });
  }

  void _changed({bool validate = true}) {
    _persist();
    if (validate) _validationEpoch++;
    _validation = _cachedValidation;
    _error = null;
    _publishStatus();
    if (validate) _scheduleValidation();
  }

  @override
  void dispose() {
    _saveTimer?.cancel(); _validationTimer?.cancel(); _jsonRefreshTimer?.cancel();
    if (!_loading && _draftDirty) unawaited(_storage.saveDrafts(_drafts).catchError((Object _) {}));
    final session = widget.session;
    session?._notifyStudio = null;
    if (!_loading && session != null) {
      session._drafts = _drafts;
      session._validated
        ..clear()
        ..addEntries(_validationCache.entries.where((e) => e.value.json == _drafts[e.key]!.json));
    }
    _pageScroll.dispose();
    _issuesState.dispose();
    _statusRevision.dispose();
    _jsonRevision.dispose();
    _visualBusy.dispose();
    _operationLock.dispose();
    _engine.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task, {bool generate = false, bool quiet = false}) async {
    if (_busy || _childOpen || !mounted) return;
    _validationTimer?.cancel();
    if (generate) _engine.progress.value = (step: 'Preparing document...', fraction: 0);
    final hadError = _error != null;
    _busy = true;
    _generating = generate;
    _error = null;
    _operationLock.value = true;
    if (!quiet && !generate) _visualBusy.value = true;
    if (generate) _statusRevision.value++;
    if (!quiet || hadError) _publishStatus();
    try {
      await _validationTask;
      if (mounted) await task();
    } catch (e) {
      if (mounted) {
        _error = e is PlatformException ? e.message ?? 'PDF engine unavailable.'
          : e is FormatException ? e.message : 'Could not complete this operation. Try again.';
        _publishStatus();
      }
    } finally {
      if (mounted) {
        _busy = false;
        _resumeShares();
        _generating = false;
        _operationLock.value = false;
        if (!quiet) {
          if (!generate) _visualBusy.value = false;
          _publishStatus();
        }
        if (generate) _engine.progress.value = null;
        if (_error == null || generate) _scheduleValidation();
      }
    }
  }

  Future<Map<String, dynamic>> _engineData(String op, {bool mcp = false, StudioDraft? draft}) async {
    final response = await _engine.run(_mode, draft ?? _draft, op, mcp: mcp);
    try { return response.data; }
    finally { await response.directory.delete(recursive: true); }
  }

  Future<void> _validate(int epoch) async {
    final mode = _mode;
    final json = _draft.json;
    try {
      final result = await _engineData('validate');
      if (!mounted || epoch != _validationEpoch || mode != _mode || json != _draft.json) return;
      final label = result['ok'] == true
          ? (json.length > 24000 ? await compute(studioReadyLabel, json) : studioReadyLabel(json))
          : 'Ready: JSON validated';
      if (!mounted || epoch != _validationEpoch || mode != _mode || json != _draft.json) return;
      _validationCache[mode] = (json: json, result: {...result, 'readyLabel': label});
      _validation = _cachedValidation;
      _publishStatus();
    } catch (e) {
      if (!mounted || epoch != _validationEpoch || mode != _mode || json != _draft.json) return;
      _error = e is PlatformException ? e.message ?? 'PDF engine unavailable.'
        : e is FormatException ? e.message : 'Could not validate JSON. Edit the content to retry.';
      _publishStatus();
    }
  }

  void _replaceJson(String json) {
    if (_draft.json == json) return;
    _jsonRefreshTimer?.cancel();
    _draft.json = json;
    _jsonRevision.value++;
    _changed();
  }

  // Raw editor updates the draft immediately; expensive figure/validation
  // refreshes wait until typing pauses, not every controller notification.
  void _jsonTyped(String json) {
    if (_draft.json == json) return;
    final emptyChanged = _draft.json.trim().isEmpty != json.trim().isEmpty;
    final wasStale = !_generating && _stale;
    _draft.json = json;
    _persist();
    _validationTimer?.cancel();
    _validationEpoch++;
    _jsonRefreshTimer?.cancel();
    if (mounted && (emptyChanged || (!_generating && wasStale != _stale) || _validation != null || _cachedValidation != null || _error != null)) {
      _validation = _cachedValidation;
      _error = null;
      _publishStatus();
    }
    _jsonRefreshTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _scheduleValidation();
    });
  }

  Future<void> _paste() async {
    if (_editingBlocked) return;
    final mode = _mode;
    final draft = _draft;
    final before = draft.json;
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (mounted && !_editingBlocked && draft.json == before && mode == _mode && identical(draft, _draft) && text != null) {
      _replaceJson(text);
    }
  }

  Future<void> _import() async {
    if (_editingBlocked) return;
    _childOpen = true;
    _validationTimer?.cancel();
    final before = _draft.json;
    try {
      final text = await importStudioJson();
      if (mounted && text != null && before == _draft.json) _replaceJson(text);
    } catch (error) {
      if (mounted) showError(context, error, fallback: 'Could not import document.');
    } finally {
      _childOpen = false;
      _resumeShares();
      if (mounted) _scheduleValidation();
    }
  }

  Future<void> _sample() => _run(() async {
    final mode = _mode;
    if (_sampleModes.contains(mode)) {
      setState(() {
        _sampleModes.remove(mode);
        _draft.form.clear();
        _draft.json = '';
        _draft.images.clear();
        _draft.supportPath = null;
        _formRevision++;
        _modeOutputs.remove(mode);
      });
      _changed();
      return;
    }
    final result = await _engineData('sample');
    if (!mounted) return;
    final json = result['json'] as String? ?? '';
    final form = await compute(studioSampleForm, (mode: mode, json: json));
    if (!mounted) return;
    setState(() {
      _draft.form..clear()..addAll(form);
      _draft.json = json;
      _draft.images.clear();
      _draft.supportPath = null;
      _sampleModes.add(mode);
      _formRevision++;
      _modeOutputs.remove(mode);
    });
    _changed();
  });

  Future<void> _prompt({bool mcp = false, String? launch, bool show = false}) async {
    if (_busy || _childOpen || !mounted) return;
    // Prompt builders only read the form; do not serialize the pasted JSON or figures.
    final draft = StudioDraft(form: Map.of(_draft.form));
    if (draft.form['subject']?.trim().isNotEmpty != true ||
        draft.form[_mode.detailKey]?.trim().isNotEmpty != true) {
      showMessage(context, 'Enter subject and ${_mode.detailLabel.toLowerCase()}.', error: true);
      return;
    }
    await _run(() async {
    final text = _mode == StudioMode.notes && _markdownPrompt
        ? studioMarkdownPrompt(draft.form, mcp: mcp, session: _draft.options['session']?.toString() ?? '')
        : (await _engineData('prompt', mcp: mcp, draft: draft))['text'] as String;
    if (!mounted) return;
    if (show) {
      await showAppBottomSheet<void>(context: context,
        builder: (_) => StudioPromptSheet(
          title: mcp ? 'NotesNav MCP prompt' : 'AI prompt', text: text));
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) showMessage(context, 'Prompt copied. Paste it in your AI chat.');
    if (launch != null && mounted) await launchUrl(Uri.parse(launch), mode: LaunchMode.externalApplication);
    }, quiet: true);
  }

  Future<void> _editor({bool blocks = false}) async {
    if (_editingBlocked) return;
    final initial = _draft.json;
    final resumeValidation = _validationTimer?.isActive == true || _jsonRefreshTimer?.isActive == true;
    _validationTimer?.cancel();
    _jsonRefreshTimer?.cancel();
    _childOpen = true;
    String? text;
    try {
      if (blocks) {
        text = await showJsonBlocksSheet(context, initial);
      } else {
        _editingSource = true;
        final editor = JsonEditorScreen(initial: initial);
        text = await Navigator.push<String>(context, MaterialPageRoute<String>(
          builder: (_) => editor));
      }
    } finally {
      _childOpen = false;
      _resumeShares();
      _editingSource = false;
      final result = text;
      if (mounted && _draft.json == initial && result != null && result != initial) {
        _replaceJson(result);
      } else if (mounted && _error == null && resumeValidation) {
        _scheduleValidation();
      }
    }
  }

  Future<void> _images() async {
    if (_editingBlocked || !mounted) return;
    _validationTimer?.cancel();
    FocusManager.instance.primaryFocus?.unfocus();
    _childOpen = true;
    final draft = _draft;
    final beforeJson = draft.json;
    final beforeImages = Map<String, String>.of(draft.images);
    final beforeSupport = draft.supportPath;
    try {
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => StudioImagesScreen(
          draft: draft, mode: _mode, storage: _storage, engine: _engine,
          beforeAutoPlace: () async {
            await _validationTask;
            await _generationTask;
          },
          onChanged: _persist,
        ),
      ));
      if (!mounted) return;
      final jsonChanged = beforeJson != draft.json;
      final assetsChanged = !mapEquals(beforeImages, draft.images) ||
          beforeSupport != draft.supportPath;
      if (jsonChanged || assetsChanged) {
        if (jsonChanged) _jsonRevision.value++;
        _changed(validate: jsonChanged);
      }
    } finally {
      _childOpen = false;
      _resumeShares();
      _scrolling = false;
      if (mounted && _error == null) _scheduleValidation();
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) return false;
    if (notification is ScrollStartNotification || notification is ScrollUpdateNotification) {
      _scrolling = true;
      _validationTimer?.cancel();
    } else if (notification is ScrollEndNotification) {
      _scrolling = false;
      if (_error == null) _scheduleValidation();
    }
    return false;
  }

  Future<void> _saved() async {
    if (_busy || _childOpen) return;
    _validationTimer?.cancel();
    _childOpen = true;
    try {
      final item = await showAppBottomSheet<StudioPdf>(context: context,
        builder: (_) => GeneratedPdfsScreen(storage: _storage, offlineService: _readerService));
      if (mounted && item != null) {
        // Loading a saved PDF brings back its JSON and form, but the PDF settings
        // (font, page color, boxes, header name) stay as the user has them now.
        final keepOptions = Map<String, dynamic>.of((_drafts[item.mode] ?? _draft).options);
        final loaded = item.draft.snapshot();
        loaded.options..clear()..addAll(keepOptions);
        setState(() { _mode = item.mode; _drafts[_mode] = loaded;
          _formRevision++;
          _sampleModes.remove(_mode); _modeOutputs[_mode] = item; _loadedFromSaved[_mode] = item; });
        _changed();
      }
      if (mounted && _modeOutputs.isNotEmpty) {
        final ids = (await _storage.list()).map((e) => e.id).toSet();
        if (!mounted) return;
        final removed = _modeOutputs.keys.where((m) => !ids.contains(_modeOutputs[m]!.id)).toList();
        for (final mode in removed) { _modeOutputs.remove(mode); }
        if (removed.contains(_mode)) _publishStatus();
      }
    } finally { _childOpen = false; _resumeShares(); if (mounted && _error == null) _scheduleValidation(); }
  }

  Future<void> _generate() async {
    if (_busy || _childOpen || _cachedValidation?['ok'] != true) return;
    final mode = _mode;
    final draft = _draft.snapshot();
    StudioPdf? completed;
    final task = _run(() async {
      final result = await _engine.run(mode, draft, 'generate');
      try {
        final data = result.data;
        if (!mounted) return;
        if (data['ok'] != true) {
          if (draft.matches(_draft)) {
            _validation = data;
          } else {
            _error = 'The previous draft could not be generated.';
          }
          return;
        }
        final file = await _engine.verifiedOutput(result.directory, data['size']);
        if (!mounted) return;
        _engine.progress.value = (step: 'Saving PDF...', fraction: .99);
        final pdf = await _storage.savePdf(source: file, mode: mode, draft: draft,
          fileName: data['fileName']?.toString() ?? 'NotesNav.pdf',
          pages: (data['pages'] as num?)?.toInt() ?? 0);
        if (!mounted) return;
        _engine.progress.value = (step: 'PDF ready', fraction: 1);
        completed = pdf;
        _modeOutputs[mode] = pdf;
        if (draft.matches(_draft) && (data['warnings'] as List?)?.isNotEmpty == true) {
          _validation = {...?_cachedValidation, 'warnings': data['warnings']};
        }
      } finally { await result.directory.delete(recursive: true); }
    }, generate: true);
    _generationTask = task;
    try { await task; } finally { _generationTask = null; }
    final pdf = completed;
    if (mounted && pdf != null && !_childOpen && !_stale && _readerService.active.value) {
      _childOpen = true;
      try { await previewStudioPdf(context, pdf, offlineService: _readerService); }
      finally {
        _childOpen = false;
        _resumeShares();
        if (mounted && _error == null) _scheduleValidation();
      }
    }
  }

  Future<void> _openSettings() async {
    if (_editingBlocked) return;
    _validationTimer?.cancel();
    _childOpen = true;
    final before = Map<String, dynamic>.of(_draft.options);
    try {
      await showStudioSettings(context, _mode, _draft, () {});
      if (mounted && !mapEquals(before, _draft.options)) _changed(validate: false);
    } finally {
      _childOpen = false;
      _resumeShares();
      if (mounted && _error == null) _scheduleValidation();
    }
  }

  Widget _field(String key, String label, {int lines = 1}) => AppFormField(
    key: ValueKey('${_mode.name}-$_formRevision-$key'),
    initialValue: _draft.form[key] ?? '',
    enabled: !_visualBusy.value,
    maxLines: lines,
    decoration: InputDecoration(labelText: label, alignLabelWithHint: lines > 1),
    onChanged: (value) {
      final wasStale = !_generating && _stale;
      _draft.form[key] = value;
      _persist();
      if (!_generating && wasStale != _stale) _publishStatus();
    },
  );

  Widget _section(String title, List<Widget> children, {Widget? trailing,
      IconData icon = Icons.description_outlined}) => SectionCard(
    title: title, icon: icon, trailing: trailing, children: children,
  );

  String get _readyLabel => _validation?['readyLabel']?.toString() ?? 'Ready: JSON validated';

  Widget _issues() {
    final data = _validation;
    final errors = <String>{
      if (_error != null) _error!,
      for (final error in (data?['errors'] as List? ?? [])) error.toString(),
      if (data?['ok'] == false && (data?['errors'] as List? ?? []).isEmpty)
        'Fix the document errors before generating.',
    }.toList();
    final warnings = (data?['warnings'] as List? ?? []).map((e) => e.toString()).toList();
    if (data == null && errors.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
      if (errors.isNotEmpty)
        StudioIssueCard(key: ValueKey((_mode, false)), messages: errors),
      if (errors.isEmpty && data?['ok'] == true)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
            color: const Color(0xFF10B981).withValues(alpha: .09),
            border: Border.all(color: const Color(0xFF10B981).withValues(alpha: .4))),
          child: Row(spacing: 8, children: [
            const Icon(Icons.check_circle_outline, size: 20, color: Color(0xFF10B981)),
            Expanded(child: Text(_readyLabel, style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.brightness == Brightness.dark ? const Color(0xFF6EE7B7) : const Color(0xFF047857)))),
          ]),
        ),
      if (warnings.isNotEmpty)
        StudioIssueCard(key: ValueKey((_mode, true)), messages: warnings, warning: true),
    ]);
  }

  // Keep the editor's keyboard and route transitions out of the form tree.
  Widget? _formBody;
  int _builtRevision = -1;

  @override
  Widget build(BuildContext context) {
    if (!_loading && _builtRevision != _formRevision) {
      _builtRevision = _formRevision;
      _formBody = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: _swipeMode,
        child: RepaintBoundary(child: _buildForm()),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('PDF Studio'), actions: [
        IconButton(tooltip: 'Saved PDFs', onPressed: _loading ? null : _saved, icon: const Icon(Icons.folder_open_outlined)),
        IconButton(tooltip: 'PDF Settings', onPressed: _loading ? null :
          _openSettings, icon: const Icon(Icons.settings_outlined)),
      ]),
      body: _loading ? const SkeletonPdfStudio() : _formBody,
      bottomNavigationBar: _loading ? null : SafeArea(
        child: Padding(padding: const EdgeInsets.all(12),
          child: RepaintBoundary(child: ValueListenableBuilder<bool>(
            valueListenable: _operationLock,
            builder: (_, locked, child) => AbsorbPointer(absorbing: locked, child: child),
            child: ValueListenableBuilder<int>(
            valueListenable: _statusRevision,
            builder: (_, __, ___) => StudioGenerationCard(
              output: _output, stale: _stale, busy: _visualBusy.value || _generating, generating: _generating,
              progress: _engine.progress,
              hasJson: _draft.json.trim().isNotEmpty, valid: _cachedValidation?['ok'] == true,
              invalid: _cachedValidation?['ok'] == false,
              onGenerate: _generate,
              canRegenerate: _output != null && identical(_loadedFromSaved[_mode], _output),
              onPreview: (pdf) => previewStudioPdf(context, pdf, offlineService: _readerService),
            ),
          )))),
      ),
    );
  }

  void _changeMode(StudioMode value) {
    _jsonRefreshTimer?.cancel();
    if (_busy || _childOpen || _mode == value) return;
    _validationTimer?.cancel();
    _validationEpoch++;
    setState(() { _mode = value; _formRevision++; _validation = _cachedValidation; _error = null; });
    _issuesState.value = (_validation, _error);
    _scheduleValidation();
  }

  /// Swipe left or right to move between Notes, PYQ and Lab. It only reacts when the finger lifts,
  /// so nothing rebuilds while dragging.
  void _swipeMode(DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    if (speed.abs() < 350) return;
    final next = _mode.index + (speed < 0 ? 1 : -1);
    if (next < 0 || next >= StudioMode.values.length) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _changeMode(StudioMode.values[next]);
  }

  Widget _buildForm() => NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ListView(
        controller: _pageScroll, primary: false,
        padding: const EdgeInsets.all(12), children: [
          RepaintBoundary(child: ValueListenableBuilder<bool>(
            valueListenable: _operationLock,
            builder: (_, locked, child) => IgnorePointer(ignoring: locked, child: child),
            child: AppSegmentedTabs<StudioMode>(
            items: [for (final mode in StudioMode.values) AppTabItem(value: mode, label: mode.label)],
            selected: _mode, onChanged: _changeMode))),
          const SizedBox(height: 12),
          RepaintBoundary(child: ValueListenableBuilder<bool>(
            valueListenable: _visualBusy,
            builder: (_, busy, __) => _section('Document details', [
            _field('subject', 'Subject *'),
            _field(_mode.detailKey, '${_mode.detailLabel} *'),
            Row(spacing: 8, children: [Expanded(child: _field('branch', 'Branch')), Expanded(child: _field('semester', 'Semester'))]),
            _field(_mode.areaKey, _mode.areaLabel, lines: 4),
          ], trailing: TextButton(
            style: TextButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
            onPressed: busy ? null : _sample, child: Text(_sampleModes.contains(_mode) ? 'Clear sample' : 'Sample'))))),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
            child: Row(children: [
              Expanded(child: Text('AI Prompt', style: Theme.of(context).textTheme.titleMedium)),
              if (_mode == StudioMode.notes)
                AppMenuPicker<bool>(
                  value: _markdownPrompt,
                  enabled: !_busy && !_childOpen,
                  tooltip: 'Prompt format',
                  options: const [
                    AppMenuOption(value: false, label: 'JSON', description: 'Prompt for NotesNav JSON'),
                    AppMenuOption(value: true, label: 'Markdown', description: 'Prompt for a raw .md file'),
                  ],
                  onChanged: (value) {
                    if (!_busy && !_childOpen) setState(() => _markdownPrompt = value);
                  },
                ),
            ]),
          ),
          RepaintBoundary(child: ValueListenableBuilder<bool>(
            valueListenable: _operationLock,
            builder: (_, locked, child) => AbsorbPointer(absorbing: locked, child: child),
            child: AppSelectGroup(children: [
              AppActionRow(icon: Icons.copy_outlined, title: 'Copy prompt',
                onTap: () => _prompt()),
              AppActionRow(icon: Icons.visibility_outlined, title: 'Show prompt',
                onTap: () => _prompt(show: true)),
              AppActionRow(icon: Icons.auto_awesome_outlined, title: 'NotesNav MCP',
                onTap: () => _prompt(mcp: true)),
              AppActionRow(icon: Icons.chat_bubble_outline, title: 'Copy & open ChatGPT',
                onTap: () => _prompt(launch: 'https://chatgpt.com')),
              AppActionRow(icon: Icons.wb_sunny_outlined, title: 'Copy & open Claude',
                onTap: () => _prompt(launch: 'https://claude.ai')),
            ]))),
          const SizedBox(height: 12),
          ListenableBuilder(
            listenable: Listenable.merge([_jsonRevision, _visualBusy]),
            builder: (_, __) => StudioJsonPanel(
            key: ValueKey(_mode),
            value: _draft.json,
            allowMarkdown: _mode == StudioMode.notes,
            markdownMode: _markdownPrompt,
            busy: _visualBusy.value,
            onChanged: _jsonTyped,
            onPaste: _paste,
            onImport: _import,
            onSample: _sample,
            onPrompt: () => _prompt(),
            onBlocks: () => _editor(blocks: true),
            onExpand: _editor,
          )),
          const SizedBox(height: 8),
          RepaintBoundary(child: ListenableBuilder(
            listenable: _issuesState, builder: (_, __) => _issues())),
          const SizedBox(height: 12),
          RepaintBoundary(child: AppSelectGroup(children: [
            AppActionRow(icon: Icons.image_outlined, title: 'Figures & Diagrams',
              onTap: _images),
          ])),
          const SizedBox(height: 16),
        ]));
}
