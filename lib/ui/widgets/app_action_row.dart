import 'package:flutter/material.dart';

import 'settings_detail_row.dart';

/// Compact action row for grouped cards and sheets.
class AppActionRow extends StatelessWidget {
  const AppActionRow({super.key, required this.icon, required this.title, required this.onTap});

  final IconData icon;
  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      enabled: onTap != null,
      shape: const RoundedRectangleBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: Icon(icon, color: onTap == null ? colors.onSurface.withValues(alpha: .38) : colors.primary),
      title: Text(title, style: onTap == null
        ? settingsDetailTitleStyle(context)?.copyWith(color: colors.onSurface.withValues(alpha: .38))
        : settingsDetailTitleStyle(context)),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
