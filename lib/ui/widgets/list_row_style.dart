import 'package:flutter/material.dart';

/// Compact multiline titles shared by PDF, quiz and quiz-history rows.
/// Keep individual font weight and color choices without repeating metrics.
const double listRowTitleHeight = 1.25;

TextStyle listRowTitleStyle(
  BuildContext context, {
  FontWeight fontWeight = FontWeight.w500,
  Color? color,
  String? fontFamily,
}) {
  final theme = Theme.of(context);
  return (theme.textTheme.bodyLarge ?? const TextStyle()).copyWith(
    height: listRowTitleHeight,
    fontWeight: fontWeight,
    color: color ?? theme.colorScheme.onSurface,
    fontFamily: fontFamily,
  );
}
