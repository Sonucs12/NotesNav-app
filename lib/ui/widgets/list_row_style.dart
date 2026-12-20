import 'package:flutter/material.dart';

/// Compact multiline titles shared by PDF, quiz and quiz-history rows.
/// Keep individual font weight and color choices without repeating metrics.
const double listRowTitleHeight = 1.25;

TextStyle listRowTitleStyle(
  BuildContext context, {
  FontWeight fontWeight = FontWeight.w500,
  Color? color,
  String? fontFamily,
  double? letterSpacing,
}) {
  final theme = Theme.of(context);
  return (theme.textTheme.bodyLarge ?? const TextStyle()).copyWith(
    height: listRowTitleHeight,
    fontWeight: fontWeight,
    color: color ?? theme.colorScheme.onSurface,
    fontFamily: fontFamily,
    letterSpacing: letterSpacing,
  );
}

/// Base catalog title typography.
TextStyle materialListTitleStyle(BuildContext context) => listRowTitleStyle(
  context,
  fontFamily: 'sans-serif-medium',
  letterSpacing: 0,
  fontWeight: FontWeight.w400,
  color: Theme.of(context).colorScheme.onSurfaceVariant,
);

/// Shared PDF filename/title style. Keep the compact metrics and improve contrast.
TextStyle pdfListTitleStyle(BuildContext context) => materialListTitleStyle(context).copyWith(
  fontSize: 15,
  color: Theme.of(context).colorScheme.onSurface,
);
