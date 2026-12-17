import 'package:flutter/material.dart';

/// Native multiline Flutter editor. One scrollable owns both the text viewport
/// and the draggable scrollbar, without nesting an extra vertical scroll view.
class StudioCodeField extends StatefulWidget {
  const StudioCodeField({super.key, required this.controller, required this.decoration,
    this.readOnly = false, this.onChanged});
  final TextEditingController controller;
  final InputDecoration decoration;
  final bool readOnly;
  final ValueChanged<String>? onChanged;
  @override
  State<StudioCodeField> createState() => _StudioCodeFieldState();
}

class _StudioCodeFieldState extends State<StudioCodeField> {
  final _scroll = ScrollController();
  @override
  void dispose() { _scroll.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Scrollbar(
      controller: _scroll, thumbVisibility: true, interactive: true,
      thickness: 5, radius: const Radius.circular(4),
      child: TextField(
        controller: widget.controller, scrollController: _scroll,
        readOnly: widget.readOnly, onChanged: widget.onChanged,
        expands: true, maxLines: null, minLines: null,
        scrollPhysics: const ClampingScrollPhysics(),
        textAlignVertical: TextAlignVertical.top,
        keyboardType: TextInputType.multiline, autocorrect: false, enableSuggestions: false,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.4),
        decoration: widget.decoration,
      ),
    ),
  );
}
