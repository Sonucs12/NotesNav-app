import 'package:flutter/material.dart';

import 'app_bottom_sheet.dart';
import 'ui_spacing.dart';

class SelectOption<T> {
  const SelectOption({required this.value, required this.label, this.swatch});

  final T value;
  final String label;
  final Color? swatch;
}

class SelectColorSwatch extends StatelessWidget {
  const SelectColorSwatch({super.key, required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: Container(
    width: 24, height: 24,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6),
      border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: .55))),
  ));
}

/// Resolve the icon centrally so existing selectors need no caller changes.
IconData? _selectionIcon(String title) {
  return switch (title.trim().toLowerCase()) {
    'university' => Icons.account_balance_outlined,
    'branch' => Icons.account_tree_outlined,
    'semester' => Icons.calendar_today_outlined,
    'subject' => Icons.menu_book_outlined,
    _ => null,
  };
}

/// Opens a swipe-to-close bottom sheet picker matching NotesNav's clean select UI.
Future<T?> showAppSelectSheet<T>({
  required BuildContext context,
  required String title,
  required List<SelectOption<T>> options,
  required T? selected,
}) {
  return showAppBottomSheet<T>(
    context: context,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final colors = theme.colorScheme;
      final icon = _selectionIcon(title);

      // Include the header in the same content-sized scrollable.
      return ListView.separated(
        primary: true,
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: options.length + 1,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: SheetHeading(title: title, compact: true),
            );
          }
          final opt = options[i - 1];
          final isSelected = opt.value == selected;
          return ListTile(
            shape: const RoundedRectangleBorder(),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            minLeadingWidth: 24,
            horizontalTitleGap: 12,
            leading: opt.swatch != null ? SelectColorSwatch(color: opt.swatch!) : icon == null ? null : Icon(
              icon, size: 22,
              color: colors.primary,
            ),
            title: Text(
              opt.label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                fontSize: 15,
                color: isSelected ? colors.primary : colors.onSurface,
              ),
            ),
            trailing: isSelected
                ? Icon(Icons.check, color: colors.primary, size: 20)
                : null,
            onTap: () => Navigator.pop(ctx, opt.value),
          );
        },
      );
    },
  );
}

/// Single stacked row inside [AppSelectGroup] (label above bold value + chevron).
class AppSelectRow<T> extends StatelessWidget {
  const AppSelectRow({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder = 'Select...',
  });

  final String label;
  final T? value;
  final List<SelectOption<T>> options;
  final ValueChanged<T> onChanged;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final current = options.where((o) => o.value == value).firstOrNull;

    return InkWell(
      borderRadius: BorderRadius.zero,
      mouseCursor: options.isEmpty ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onTap: options.isEmpty
          ? null
          : () async {
              final picked = await showAppSelectSheet<T>(
                context: context,
                title: label,
                options: options,
                selected: value,
              );
              if (picked != null && context.mounted) onChanged(picked);
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: UiSpacing.rowOuter + UiSpacing.rowInner, vertical: 10,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: options.isEmpty
                          ? colors.onSurfaceVariant.withValues(alpha: 0.45)
                          : colors.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    current?.label ?? placeholder,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: options.isEmpty
                          ? colors.onSurfaceVariant.withValues(alpha: 0.45)
                          : colors.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            if (current?.swatch != null) ...[
              SelectColorSwatch(color: current!.swatch!),
              const SizedBox(width: 8),
            ],
            Icon(
              Icons.keyboard_arrow_down,
              color: options.isEmpty
                  ? colors.onSurfaceVariant.withValues(alpha: 0.45)
                  : colors.onSurfaceVariant,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

/// Bordered card container with thin dividers between [AppSelectRow] items,
/// matching the website's Quick Search selector group.
class AppSelectGroup extends StatelessWidget {
  const AppSelectGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
        side: UiSpacing.controlBorder(colors)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: UiSpacing.controlBorderWidth, thickness: UiSpacing.controlBorderWidth,
              color: UiSpacing.controlBorder(colors).color),
            children[i],
          ],
        ],
      ),
    );
  }
}
