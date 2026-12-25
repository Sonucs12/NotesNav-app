import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../pdf_studio/models/studio_models.dart';
import '../pdf_studio/screens/generated_pdfs_screen.dart';
import '../pdf_studio/services/pdf_engine_bridge.dart';
import '../pdf_studio/services/studio_storage.dart';

const chatCaptureDefaults = <String, bool>{
  'hideInChat': false, 'labels': true, 'actions': true,
  'users': false, 'removeActivity': true,
};

const _labels = <String, String>{
  'hideInChat': 'Also hide from the chat page',
  'labels': 'Hide chat labels & thinking status',
  'actions': 'Hide feedback, copy & share icons',
  'users': 'Hide my messages & boxes',
  'removeActivity': 'Remove useless content',
};

Uri? chatShareLink(String text) {
  final match = RegExp(r'https://chatgpt\.com/share/[A-Za-z0-9-]{8,128}(?![A-Za-z0-9-])/?').firstMatch(text.trim());
  if (match == null) return null;
  final uri = Uri.tryParse(match.group(0)!);
  return uri;
}

/// Convert the extension's ordered blocks into the existing notes schema.
Map<String, dynamic> chatDocument(List<dynamic> blocks, String title) {
  final sections = <Map<String, dynamic>>[];
  var current = <String, dynamic>{'blocks': <Map<String, dynamic>>[]};
  void flush() {
    if ((current['blocks'] as List).isNotEmpty || current.containsKey('heading')) {
      sections.add(current);
    }
  }
  for (final raw in blocks) {
    if (raw is! Map) continue;
    final block = Map<String, dynamic>.from(raw);
    block.remove('chatStyle');
    block.remove('sourceLabel');
    block.remove('figureCaption');
    if (block['type'] == 'heading') {
      flush();
      current = {'heading': block['text']?.toString() ?? 'Topic',
        'level': block['level'] ?? 2, 'blocks': <Map<String, dynamic>>[]};
    } else {
      (current['blocks'] as List).add(block);
    }
  }
  flush();
  return {'meta': {'subject': title, 'title': title, 'code': '', 'unit': '', 'semester': ''},
    'sections': sections};
}

class ChatToPdfScreen extends StatefulWidget {
  const ChatToPdfScreen({super.key, this.initialLink});
  final String? initialLink;
  @override
  State<ChatToPdfScreen> createState() => _ChatToPdfScreenState();
}

class _ChatToPdfScreenState extends State<ChatToPdfScreen> {
  static const _channel = MethodChannel('notesnav/chat_capture');
  late final _link = TextEditingController(text: widget.initialLink);
  final _title = TextEditingController(text: 'Study notes');
  final _settings = Map<String, bool>.of(chatCaptureDefaults);
  late final _storage = StudioStorage(FirebaseAuth.instance.currentUser?.uid);
  final _engine = PdfEngineBridge();
  List<dynamic> _blocks = [];
  List<String> _warnings = [];
  bool _loading = true, _busy = false, _simple = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        for (final key in _settings.keys.toList()) {
          _settings[key] = prefs.getBool('chat_capture.$key') ?? chatCaptureDefaults[key]!;
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _message(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _change(String key, bool value) async {
    setState(() { _settings[key] = value; _blocks = []; _warnings = []; });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('chat_capture.$key', value);
    } catch (_) { _message('Could not save this preference.'); }
  }

  Future<void> _import() async {
    final url = chatShareLink(_link.text);
    if (url == null) { _message('Paste a public ChatGPT shared conversation link.'); return; }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() { _busy = true; _blocks = []; _warnings = []; });
    try {
      final raw = await _channel.invokeMethod<String>('preview', {'url': url.toString(), 'settings': _settings});
      if (!mounted || raw == null) return;
      final result = jsonDecode(raw) as Map<String, dynamic>;
      final blocks = result['blocks'] as List? ?? [];
      if (blocks.isEmpty) throw const FormatException('No supported chat content found.');
      setState(() {
        _blocks = blocks;
        _warnings = (result['warnings'] as List? ?? []).map((e) => e.toString()).toList();
      });
    } catch (e) {
      _message(e is PlatformException ? e.message ?? 'Chat import failed.' : e.toString());
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _generate() async {
    if (_blocks.isEmpty || _busy) return;
    if (_warnings.isNotEmpty) {
      final proceed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Some content may be missing'),
        content: const Text('Review the capture warnings before continuing. Generate the PDF with the available content?'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Generate'))],
      ));
      if (proceed != true || !mounted) return;
    }
    final title = _title.text.trim().isEmpty ? 'Study notes' : _title.text.trim();
    final draft = StudioDraft(json: jsonEncode(chatDocument(_blocks, title)),
      form: {'subject': title}, options: {
        'simpleLayout': _simple, 'autoPlaceImages': false,
        'fontFamily': _simple ? 'Carlito' : 'Patrick Hand',
        'boxDefinition': !_simple, 'boxExample': !_simple, 'boxFormula': false,
      });
    setState(() => _busy = true);
    try {
      final result = await _engine.run(StudioMode.notes, draft, 'generate', maxJsonLength: 8500000);
      try {
        final data = result.data;
        if (data['ok'] != true) throw FormatException((data['errors'] as List? ?? ['Could not generate PDF.']).join('\n'));
        final file = await _engine.verifiedOutput(result.directory, data['size']);
        final pdf = await _storage.savePdf(source: file, mode: StudioMode.notes, draft: draft,
          fileName: data['fileName']?.toString() ?? 'Chat notes.pdf',
          pages: (data['pages'] as num?)?.toInt() ?? 0);
        final warnings = (data['warnings'] as List? ?? []).map((e) => e.toString()).toList();
        if (mounted) {
          setState(() => _warnings = {..._warnings, ...warnings}.toList());
          _message(warnings.isEmpty ? 'Saved to Generated PDFs.' : 'Saved with rendering warnings. Review the PDF.');
          await previewStudioPdf(context, pdf);
        }
      } finally { await result.directory.delete(recursive: true); }
    } catch (e) { _message(e is PlatformException ? e.message ?? 'PDF generation failed.' : e.toString()); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  void dispose() {
    _engine.dispose();
    _link.dispose();
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chat to PDF')),
    body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: _link, enabled: !_busy, keyboardType: TextInputType.url,
        decoration: InputDecoration(labelText: 'ChatGPT shared link', hintText: 'https://chatgpt.com/share/…',
          suffixIcon: IconButton(tooltip: 'Paste link', icon: const Icon(Icons.content_paste),
            onPressed: _busy ? null : () async {
              final value = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
              if (mounted && value != null) _link.text = value;
            }))),
      const SizedBox(height: 16),
      Text('Chat capture', style: Theme.of(context).textTheme.titleMedium),
      for (final key in _settings.keys)
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(_labels[key]!),
          value: _settings[key]!, onChanged: _busy || _loading ? null : (value) => _change(key, value)),
      FilledButton.icon(onPressed: _busy || _loading ? null : _import,
        icon: const Icon(Icons.open_in_browser), label: const Text('Preview & import chat')),
      if (_busy) const LinearProgressIndicator(),
      if (_blocks.isNotEmpty) ...[
        const SizedBox(height: 20),
        Text('${_blocks.length} content blocks imported'),
        if (_warnings.isNotEmpty) ...[
          Text('Capture / rendering warnings', style: Theme.of(context).textTheme.titleSmall),
          for (final warning in _warnings) Text(warning),
        ],
        TextField(controller: _title, enabled: !_busy, decoration: const InputDecoration(labelText: 'Notes title')),
        const SizedBox(height: 12),
        SegmentedButton<bool>(segments: const [
          ButtonSegment(value: false, label: Text('NotesNav')),
          ButtonSegment(value: true, label: Text('Simple')),
        ], selected: {_simple}, onSelectionChanged: _busy ? null : (value) => setState(() => _simple = value.first)),
        const SizedBox(height: 12),
        ValueListenableBuilder(valueListenable: _engine.progress, builder: (context, progress, _) =>
          _busy && progress != null ? Text(progress.step) : const SizedBox.shrink()),
        FilledButton.icon(onPressed: _busy ? null : _generate,
          icon: const Icon(Icons.picture_as_pdf), label: const Text('Generate PDF')),
      ],
      TextButton(onPressed: _busy ? null : () => showModalBottomSheet<void>(context: context,
        isScrollControlled: true, builder: (_) => GeneratedPdfsScreen(storage: _storage)),
        child: const Text('Generated PDFs')),
    ])),
  );
}
