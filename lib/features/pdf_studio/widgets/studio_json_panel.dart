import '../services/studio_share.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show compute;
import '../../../ui/widgets/messages.dart';
import '../../../ui/widgets/ui_spacing.dart';
import 'studio_code_field.dart';
import 'studio_json_preview.dart';
import '../screens/json_editor_screen.dart' show prettyJson;

/// Inline counterpart of the website's paste area and JSON toolbar. Controller
/// changes stay local; the parent owns debounced validation and persistence.
class StudioJsonPanel extends StatefulWidget {
  const StudioJsonPanel({super.key, required this.value, required this.busy,
    required this.onChanged, required this.onPaste, required this.onImport,
    required this.onSample, required this.onPrompt, required this.onBlocks,
    required this.onExpand, this.allowMarkdown = false, this.markdownMode = false});
  final bool allowMarkdown;
  /// The JSON / Markdown choice above. It decides the wording while the panel is empty.
  final bool markdownMode;
  final String value;
  final bool busy;
  final ValueChanged<String> onChanged;
  final VoidCallback onPaste, onImport, onSample, onPrompt, onBlocks, onExpand;

  @override
  State<StudioJsonPanel> createState() => _StudioJsonPanelState();
}

class _StudioJsonPanelState extends State<StudioJsonPanel> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  late final _controller = TextEditingController(text: widget.value);
  String? _undo;
  late bool _empty = widget.value.trim().isEmpty;
  late bool _markdown = widget.allowMarkdown && isStudioMarkdown(widget.value);
  late bool _large = widget.value.length > 24000;

  @override
  void didUpdateWidget(covariant StudioJsonPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length));
      _empty = widget.value.trim().isEmpty;
      _markdown = widget.allowMarkdown && isStudioMarkdown(widget.value);
      _large = widget.value.length > 24000;
      _undo = null;
    }
  }

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  void _typed(String value) {
    final empty = value.trim().isEmpty;
    final large = value.length > 24000;
    final markdown = widget.allowMarkdown && isStudioMarkdown(value);
    if (empty != _empty || large != _large || markdown != _markdown) {
      setState(() { _empty = empty; _large = large; _markdown = markdown; });
    }
    widget.onChanged(value);
  }

  void _replace(String value, {bool keepUndo = true}) {
    if (value == _controller.text) return;
    setState(() {
      _undo = keepUndo ? _controller.text : null;
      _controller.value = TextEditingValue(text: value,
        selection: TextSelection.collapsed(offset: value.length));
      _empty = value.trim().isEmpty;
      _markdown = widget.allowMarkdown && isStudioMarkdown(value);
      _large = value.length > 24000;
    });
    widget.onChanged(value);
  }

  Future<void> _format() async {
    final current = _controller.text;
    try {
      final formatted = current.length > 24000 ? await compute(prettyJson, current) : prettyJson(current);
      if (mounted && current == _controller.text) _replace(formatted);
    }
    on FormatException {
      if (mounted) showMessage(context, 'Cannot format: the JSON is not valid yet.', error: true);
    }
  }

  Widget _tool(String title, IconData icon, VoidCallback action) => IconButton(
    tooltip: title, onPressed: widget.busy ? null : action,
    constraints: const BoxConstraints.tightFor(width: 38, height: 44),
    padding: EdgeInsets.zero, visualDensity: VisualDensity.compact,
    icon: Icon(icon, size: 20),
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final asMarkdown = widget.allowMarkdown && widget.markdownMode;
    return RepaintBoundary(child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.fromBorderSide(UiSpacing.controlBorder(colors)),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_empty) ...[
            Material(color: colors.surfaceContainerLow, child: InkWell(
              onTap: widget.busy ? null : widget.onPaste,
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
                child: Column(spacing: 8, children: [
                  Icon(Icons.add_circle_outline, color: colors.primary, size: 42),
                  Text(asMarkdown ? 'Tap to paste Markdown' : 'Tap to paste JSON', style: text.titleSmall, textAlign: TextAlign.center),
                  Text(asMarkdown ? 'Upload a .md or .markdown file.' : widget.allowMarkdown ? 'Upload a .json file or load an example.' : 'Upload a JSON file or load an example.',
                    textAlign: TextAlign.center, style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                ])),
            )),
            const Divider(height: 1),
            Wrap(alignment: WrapAlignment.center, spacing: 2, children: [
              _tool(widget.allowMarkdown ? 'Upload file' : 'Upload JSON', Icons.upload_file_outlined, widget.onImport),
              _tool('See example', Icons.description_outlined, widget.onSample),
              _tool('Copy AI prompt', Icons.auto_awesome, widget.onPrompt),
              _tool(asMarkdown ? 'Type Markdown' : widget.allowMarkdown ? 'Open editor' : 'Type JSON', Icons.edit_outlined, widget.onExpand),
              if (_undo != null) _tool('Undo clear', Icons.undo, () => _replace(_undo!, keepUndo: false)),
            ]),
          ] else ...[
            ColoredBox(color: colors.surfaceContainerHighest, child: Padding(
              padding: const EdgeInsets.only(left: 10, right: 4),
              child: Row(children: [
                Icon(Icons.data_object, color: colors.primary, size: 18),
                const SizedBox(width: 6),
                Text(_markdown ? 'Markdown' : 'JSON', style: text.titleSmall),
                Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    _tool(_markdown ? 'Paste Markdown' : 'Paste JSON', Icons.content_paste, widget.onPaste),
                    _tool(widget.allowMarkdown ? 'Upload file' : 'Upload JSON', Icons.upload_file_outlined, widget.onImport),
                    if (!_markdown) _tool('Format JSON', Icons.format_align_left, _format),
                    if (!_markdown) _tool('Edit blocks', Icons.edit_outlined, widget.onBlocks),
                    _tool(_markdown ? 'Edit Markdown' : 'Edit raw JSON', Icons.open_in_full, widget.onExpand),
                    _tool(_markdown ? 'Clear Markdown' : 'Clear JSON', Icons.delete_outline, () => _replace('')),
                    if (_undo != null) _tool('Undo', Icons.undo, () => _replace(_undo!, keepUndo: false)),
                  ]))),
              ]),
            )),
            const Divider(height: 1),
            SizedBox(height: 300, child: _large
              ? StudioJsonPreview(value: _controller.text)
              : StudioCodeField(
              controller: _controller, readOnly: widget.busy, onChanged: _typed,
              decoration: InputDecoration(
                hintText: _markdown ? 'Paste NotesNav Markdown' : 'Paste NotesNav JSON',
                border: InputBorder.none, enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.fromLTRB(8, 6, 14, 6),
              ),
            )),
          ],
        ],
      )),
    ));
  }
}
