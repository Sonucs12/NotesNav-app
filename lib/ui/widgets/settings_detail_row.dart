import 'package:flutter/material.dart';

TextStyle? settingsDetailTitleStyle(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.bodyLarge?.copyWith(
    color: Color.lerp(theme.colorScheme.onSurface,
      theme.colorScheme.onSurfaceVariant, .65),
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    height: 1.1,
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
    final titleStyle = settingsDetailTitleStyle(context);
    final describedSwitch = trailing is Switch && subtitle.isNotEmpty;

    return Row(
      crossAxisAlignment: describedSwitch ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      spacing: 8,
      children: [
        Expanded(
          child: Padding(
            // Optical top alignment: the visible M3 track starts about 9dp
            // inside its 48dp target; text has its own font ascent inset.
            padding: EdgeInsets.only(top: describedSwitch ? 6 : 0),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Text(title, style: titleStyle),
              if (subtitle.isNotEmpty)
                Text(subtitle, style: theme.textTheme.bodyMedium?.copyWith(height: 1.25)),
            ],
            ),
          ),
        ),
        // Match Device Stream's compact switch without changing its hit area.
        if (trailing is Switch)
          SizedBox(
            height: describedSwitch ? kMinInteractiveDimension : null,
            child: Transform.scale(
              scaleY: 0.92,
              transformHitTests: false,
              child: trailing,
            ),
          )
        else
          trailing,
      ],
    );
  }
}
