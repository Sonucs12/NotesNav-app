import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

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
    final isSwitch = trailing is Switch || trailing is SettingsSwitch;
    final describedSwitch = isSwitch && subtitle.isNotEmpty;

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
        if (isSwitch)
          SizedBox(
            height: describedSwitch ? kMinInteractiveDimension : null,
            child: Transform.scale(
              scaleY: 0.92,
              transformHitTests: false,
              child: RepaintBoundary(child: trailing),
            ),
          )
        else
          trailing,
      ],
    );
  }
}

/// Listens only to its own boolean; keeps the surrounding row and card stable.
/// Native Switch owns the animation, hit target, keyboard and accessibility.
class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({super.key, required this.valueListenable, required this.onChanged});
  final ValueListenable<bool> valueListenable;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: valueListenable,
    builder: (context, value, _) => Switch(value: value, onChanged: onChanged),
  );
}
