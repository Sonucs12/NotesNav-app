import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../ui/widgets/messages.dart';
import '../../../ui/widgets/list_row_style.dart';

/// Web-style validation card. The header itself is deliberately not tappable:
/// only the chevron toggles visibility and the copy icon copies messages.
class StudioIssueCard extends StatefulWidget {
  const StudioIssueCard({super.key, required this.messages, this.warning = false});
  final List<String> messages;
  final bool warning;

  @override
  State<StudioIssueCard> createState() => _StudioIssueCardState();
}

class _StudioIssueCardState extends State<StudioIssueCard> {
  late bool _expanded = !widget.warning;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.messages.join('\n')));
    if (mounted) showMessage(context, widget.warning ? 'Warnings copied.' : 'Errors copied.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = widget.warning
        ? (dark ? const Color(0xFFFCD34D) : const Color(0xFF92400E))
        : (dark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C));
    final tint = widget.warning ? const Color(0xFFF59E0B) : const Color(0xFFEF4444);
    final kind = widget.warning ? 'warnings' : 'errors';
    final messages = widget.messages;
    return Material(
      color: Color.alphaBlend(tint.withValues(alpha: dark ? .09 : .06), theme.colorScheme.surface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: tint.withValues(alpha: .4))),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
          child: Row(spacing: 6, children: [
            Icon(widget.warning ? Icons.warning_amber_rounded : Icons.error_outline,
              color: accent, size: 20),
            Expanded(child: Text(widget.warning ? 'Warnings (${messages.length})'
              : messages.length == 1 ? 'Fix this first' : 'Fix this first (${messages.length})',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: materialListTitleStyle(context)?.copyWith(color: accent))),
            IconButton(
              tooltip: _expanded ? 'Collapse $kind' : 'Expand $kind',
              onPressed: () => setState(() => _expanded = !_expanded),
              icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more, color: accent, size: 20),
              padding: EdgeInsets.zero, constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            ),
            IconButton(tooltip: 'Copy $kind', onPressed: _copy,
              icon: Icon(Icons.copy_outlined, color: accent, size: 19),
              padding: EdgeInsets.zero, constraints: const BoxConstraints.tightFor(width: 44, height: 44)),
          ])),
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_expanded ? const SizedBox(width: double.infinity) : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Divider(height: 1, color: tint.withValues(alpha: .2)),
              Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(spacing: 6, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final message in messages.take(100))
                    Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [
                      Text('•', style: TextStyle(color: accent.withValues(alpha: .8))),
                      Expanded(child: Text(message, style: theme.textTheme.bodyMedium?.copyWith(color: accent))),
                    ]),
                  if (messages.length > 100)
                    Text('Showing 100 of ${messages.length}. Copy to view all.',
                      style: theme.textTheme.bodySmall?.copyWith(color: accent)),
                ])),
            ]),
        ),
      ]),
    );
  }
}
