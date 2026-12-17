import 'package:flutter/material.dart';
import '../../../ui/widgets/messages.dart';
import '../screens/json_editor_screen.dart' show prettyJson;

/// Inline counterpart of the website's paste area and JSON toolbar. Controller
/// changes stay local; the parent owns debounced validation and persistence.
class StudioJsonPanel extends StatefulWidget {
  const StudioJsonPanel({super.key, required this.value, required this.busy,
    required this.onChanged, required this.onPaste, required this.onImport,
    required this.onSample, required this.onPrompt, required this.onBlocks,
    required this.onExpand});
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

  @override
  void didUpdateWidget(covariant StudioJsonPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && widget.value != _controller.text) {
      _controller.value = TextEditingValue(text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length));
      _empty = widget.value.trim().isEmpty;
      _undo = null;
    }
  }

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  void _typed(String value) {
    final empty = value.trim().isEmpty;
    if (empty != _empty) setState(() => _empty = empty);
    widget.onChanged(value);
  }

  void _replace(String value, {bool keepUndo = true}) {
    if (value == _controller.text) return;
    setState(() {
      _undo = keepUndo ? _controller.text : null;
      _controller.value = TextEditingValue(text: value,
        selection: TextSelection.collapsed(offset: value.length));
      _empty = value.trim().isEmpty;
    });
    widget.onChanged(value);
  }

  void _format() {
    try { _replace(prettyJson(_controller.text)); }
    on FormatException {
      showMessage(context, 'Cannot format: the JSON is not valid yet.', error: true);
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
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_empty) ...[
            Material(color: colors.surfaceContainerLow, child: InkWell(
              onTap: widget.busy ? null : widget.onPaste,
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
                child: Column(spacing: 8, children: [
                  Icon(Icons.add_circle_outline, color: colors.primary, size: 42),
                  Text('Tap to paste JSON', style: text.titleSmall, textAlign: TextAlign.center),
                  Text('Upload a JSON file or load an example.',
                    textAlign: TextAlign.center, style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                ])),
            )),
            const Divider(height: 1),
            Wrap(alignment: WrapAlignment.center, spacing: 2, children: [
              _tool('Upload JSON', Icons.upload_file_outlined, widget.onImport),
              _tool('See example', Icons.description_outlined, widget.onSample),
              _tool('Copy AI prompt', Icons.auto_awesome, widget.onPrompt),
              _tool('Type JSON', Icons.edit_outlined, widget.onExpand),
              if (_undo != null) _tool('Undo clear', Icons.undo, () => _replace(_undo!, keepUndo: false)),
            ]),
          ] else ...[
            ColoredBox(color: colors.surfaceContainerHighest, child: Padding(
              padding: const EdgeInsets.only(left: 10, right: 4),
              child: Row(children: [
                Icon(Icons.data_object, color: colors.primary, size: 18),
                const SizedBox(width: 6),
                Text('JSON', style: text.titleSmall),
                Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    _tool('Paste JSON', Icons.content_paste, widget.onPaste),
                    _tool('Upload JSON', Icons.upload_file_outlined, widget.onImport),
                    _tool('Format JSON', Icons.format_align_left, _format),
                    _tool('Edit blocks', Icons.edit_outlined, widget.onBlocks),
                    _tool('Clear JSON', Icons.delete_outline, () => _replace('')),
                    if (_undo != null) _tool('Undo', Icons.undo, () => _replace(_undo!, keepUndo: false)),
                    _tool('Full-screen editor', Icons.open_in_full, widget.onExpand),
                  ]))),
              ]),
            )),
            const Divider(height: 1),
            SizedBox(height: 250, child: TextField(
              controller: _controller, enabled: !widget.busy, onChanged: _typed,
              expands: true, maxLines: null, minLines: null,
              textAlignVertical: TextAlignVertical.top,
              keyboardType: TextInputType.multiline, autocorrect: false, enableSuggestions: false,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.4),
              decoration: const InputDecoration(
                hintText: 'Paste NotesNav JSON',
                border: InputBorder.none, enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              ),
            )),
          ],
        ],
      )),
    );
  }
}
