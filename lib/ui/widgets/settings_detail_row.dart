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
    final titleStyle = settingsDetailTitleStyle(context);
    final describedSwitch = trailing is Switch && subtitle.isNotEmpty;
    final alignment = describedSwitch ? _titleSwitchInsets(context, title, titleStyle) : (title: 0.0, toggle: 0.0);
    return Row(
      crossAxisAlignment: describedSwitch ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      spacing: 8,
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: alignment.title),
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
          Padding(
            padding: EdgeInsets.only(top: alignment.toggle),
            child: SizedBox(
              height: describedSwitch ? kMinInteractiveDimension : null,
              child: Transform.scale(
                scaleY: 0.92,
                transformHitTests: false,
                child: trailing,
              ),
            ),
          )
        else
          trailing,
      ],
    );
  }
}

/// Align the painted track (centered inside Flutter's 48dp target) to the
/// first text line rather than aligning the top edges of their layout boxes.
/// Keep the entire touch target inside the row, including at large text sizes.
({double title, double toggle}) _titleSwitchInsets(
  BuildContext context, String title, TextStyle? style,
) {
  final painter = TextPainter(
    text: TextSpan(text: title.isEmpty ? ' ' : title,
      style: DefaultTextStyle.of(context).style.merge(style)),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final delta = (kMinInteractiveDimension - painter.height) / 2;
  painter.dispose();
  return (title: delta > 0 ? delta : 0.0, toggle: delta < 0 ? -delta : 0.0);
}
