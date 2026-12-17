import 'package:flutter/material.dart';

/// Scrollable clickable folder path, reusable by local file browsers.
class AppBreadcrumbs extends StatefulWidget {
  const AppBreadcrumbs({super.key, required this.items, required this.onSelected});
  final List<({String id, String label})> items;
  final ValueChanged<String> onSelected;

  @override
  State<AppBreadcrumbs> createState() => _AppBreadcrumbsState();
}
class _AppBreadcrumbsState extends State<AppBreadcrumbs> {
  final _scroll = ScrollController();
  void _revealEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }
  @override
  void initState() { super.initState(); _revealEnd(); }
  @override
  void didUpdateWidget(covariant AppBreadcrumbs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.lastOrNull?.id != widget.items.lastOrNull?.id) _revealEnd();
  }
  @override
  void dispose() { _scroll.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SingleChildScrollView(controller: _scroll, scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (var i = 0; i < widget.items.length; i++) ...[
            if (i > 0) Icon(Icons.chevron_right, size: 18, color: theme.colorScheme.onSurfaceVariant),
            TextButton(
              onPressed: i == widget.items.length - 1 ? null : () => widget.onSelected(widget.items[i].id),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.onSurfaceVariant,
                disabledForegroundColor: theme.colorScheme.onSurface,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 44),
              ),
              child: Text(widget.items[i].label, style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: i == widget.items.length - 1 ? FontWeight.w500 : null,
                color: i == widget.items.length - 1 ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant)),
            ),
          ],
        ])),
    ]);
  }
}
