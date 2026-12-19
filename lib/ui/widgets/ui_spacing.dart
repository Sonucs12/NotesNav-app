import 'package:flutter/material.dart';

/// Shared page, card and row spacing. The two row insets retain the original
/// text alignment but leave room for a rounded hover highlight.
abstract final class UiSpacing {
  static const page = EdgeInsets.all(12);
  static const pageGap = 12.0;
  static const courseResultsGap = 6.0;
  static const dashboardShortcutGap = 6.0;
  static const compactSearchHeight = 44.0;
  static const card = EdgeInsets.symmetric(horizontal: 8, vertical: 12);
  static const cardGap = 10.0;
  static const rowOuter = 8.0;
  static const rowInner = 8.0;
  static const rowRadius = 12.0;
  static const noteIconSize = 38.0;
  static const actionTarget = 48.0;
  static const controlBorderWidth = 1.0;
  static BorderSide controlBorder(ColorScheme colors) => BorderSide(
    width: controlBorderWidth,
    color: colors.onSurface.withValues(alpha: colors.brightness == Brightness.dark ? .14 : .10),
  );
  static const sheetActions = EdgeInsets.fromLTRB(12, 0, 12, 16);
  static const sheetMenuInset = 8.0;
  static const sheetHeadingGap = 10.0;
  static const sheetActionHeading = EdgeInsets.fromLTRB(sheetMenuInset, 0, sheetMenuInset, sheetHeadingGap);
  static const sheetActionHeight = 44.0;
}
