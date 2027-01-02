import 'package:flutter/material.dart';

import 'ui_spacing.dart';

class AppMenuOption<T> {
  const AppMenuOption({required this.value, required this.label, this.description});
  final T value;
  final String label;
  final String? description;
}

/// Small pill that opens a rounded popup menu (like the ChatGPT model picker).
/// No underline. The menu has no outer padding, so each row's highlight touches
/// the menu edges and follows its rounded corners.
class AppMenuPicker<T> extends StatelessWidget {
  const AppMenuPicker({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.tooltip,
  });

  final List<AppMenuOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool enabled;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final current = options.where((o) => o.value == value).firstOrNull ?? options.first;
    return Material(
      color: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: StadiumBorder(side: UiSpacing.controlBorder(colors)),
      child: PopupMenuButton<T>(
        enabled: enabled,
        tooltip: tooltip ?? current.label,
        position: PopupMenuPosition.under,
        offset: const Offset(0, 6),
        padding: EdgeInsets.zero,
        menuPadding: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        constraints: const BoxConstraints(minWidth: 220, maxWidth: 320),
        onSelected: (next) { if (next != value) onChanged(next); },
        itemBuilder: (_) => [
          for (final option in options)
            PopupMenuItem<T>(
              value: option.value,
              padding: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(option.label, style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 15, fontWeight: FontWeight.w600,
                        color: option.value == value ? colors.primary : colors.onSurface)),
                      if (option.description != null)
                        Text(option.description!, style: theme.textTheme.bodySmall
                          ?.copyWith(color: colors.onSurfaceVariant)),
                    ],
                  )),
                  const SizedBox(width: 16),
                  SizedBox(width: 20, child: option.value == value
                    ? Icon(Icons.check, size: 20, color: colors.primary) : null),
                ]),
              ),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(current.label, style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: enabled ? colors.onSurface : colors.onSurface.withValues(alpha: .45))),
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down, size: 20, color: colors.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}
