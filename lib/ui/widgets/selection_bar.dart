import 'package:flutter/material.dart';

class SelectionBarAction {
  const SelectionBarAction({required this.icon, required this.title, required this.onTap, this.destructive = false});
  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  final bool destructive;
}

/// Bottom action bar shown while files are selected. Labels hide when they do not fit.
class SelectionBar extends StatelessWidget {
  const SelectionBar({super.key, required this.actions});

  final List<SelectionBarAction> actions;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    child: SafeArea(top: false, child: LayoutBuilder(builder: (context, constraints) {
      final style = Theme.of(context).textTheme.labelMedium;
      final measure = TextPainter(
        text: TextSpan(text: 'Delete', style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final labels = measure.width + 4 <= constraints.maxWidth / actions.length;
      measure.dispose();
      return Row(children: [
        for (final action in actions) _SelectionBarButton(labels: labels, action: action),
      ]);
    })),
  );
}

class _SelectionBarButton extends StatelessWidget {
  const _SelectionBarButton({required this.labels, required this.action});
  final bool labels;
  final SelectionBarAction action;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = (action.destructive ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant)
        .withValues(alpha: action.onTap == null ? .38 : 1);
    return Expanded(child: Tooltip(message: action.title, excludeFromSemantics: true,
      child: Semantics(button: true, label: action.title, enabled: action.onTap != null,
        child: InkWell(onTap: action.onTap, child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(child: Column(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
            Icon(action.icon, color: color, size: 23),
            if (labels) ExcludeSemantics(child: Text(action.title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(color: color))),
          ]))),
        )),
      ),
    ));
  }
}
