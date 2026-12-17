import 'package:flutter/material.dart';

TextStyle? settingsDetailTitleStyle(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.bodyLarge?.copyWith(
    color: Color.lerp(theme.colorScheme.onSurface,
      theme.colorScheme.onSurfaceVariant, .65),
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
  );
}

/// Consistent title, description and trailing control for settings cards.
class SettingsDetailRow extends StatelessWidget {
  const SettingsDetailRow({
    super.key,
    required this.title,
    this.subtitle = '',
    required this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      // Align switches with the first title line, not the description block.
      // Non-switch controls retain their original centered alignment.
      crossAxisAlignment: trailing is Switch && subtitle.isNotEmpty
          ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      spacing: 8,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Text(title, style: settingsDetailTitleStyle(context)),
              if (subtitle.isNotEmpty)
                Text(subtitle, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
        // Match Device Stream's compact switch without changing its hit area.
        if (trailing is Switch)
          Transform.scale(
            scaleY: 0.92,
            transformHitTests: false,
            child: trailing,
          )
        else
          trailing,
      ],
    );
  }
}
