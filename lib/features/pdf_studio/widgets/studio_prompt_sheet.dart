import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import '../../../ui/widgets/app_scrollbar.dart';
import '../../../ui/widgets/messages.dart';

class StudioPromptSheet extends StatefulWidget {
  const StudioPromptSheet({super.key, required this.title, required this.text});
  final String title, text;
  @override
  State<StudioPromptSheet> createState() => _StudioPromptSheetState();
}

class _StudioPromptSheetState extends State<StudioPromptSheet> {
  final _scroll = ScrollController();
  @override
  void dispose() { _scroll.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SheetHeading(title: widget.title, trailing: IconButton(
            tooltip: 'Copy prompt', icon: const Icon(Icons.copy_outlined),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: widget.text));
              if (context.mounted) showMessage(context, 'Prompt copied.');
            },
          )),
        ),
        // Keep the viewport flush with the sheet. Only the text is inset.
        Flexible(child: AppScrollbar(controller: _scroll, child: SingleChildScrollView(
          controller: _scroll, primary: false,
          physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(16, 0, 26, 20),
          child: SelectionArea(child: Text(widget.text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4))),
        ))),
      ],
    ),
  );
}
