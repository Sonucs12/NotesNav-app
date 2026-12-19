import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'widgets/ui_spacing.dart';

const _seed = Color(0xFF00897B);

ThemeData appTheme(Brightness brightness) {
  final mobile = defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  final colors = ColorScheme.fromSeed(
    seedColor: _seed,
    brightness: brightness,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: colors);
  final text = base.textTheme;
  return base.copyWith(
    textTheme: text.copyWith(
      headlineLarge: text.headlineLarge?.copyWith(fontWeight: FontWeight.w700),
      headlineMedium: text.headlineMedium?.copyWith(
        fontSize: 26, fontWeight: FontWeight.w700, height: 1.2,
      ),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, height: 1.3),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.3),
      titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w500, height: 1.3),
      bodyLarge: text.bodyLarge?.copyWith(color: colors.onSurfaceVariant, fontWeight: FontWeight.w400),
      bodyMedium: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant, fontWeight: FontWeight.w400),
      bodySmall: text.bodySmall?.copyWith(color: colors.onSurfaceVariant, fontWeight: FontWeight.w400),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      linearMinHeight: 6,
      borderRadius: BorderRadius.circular(3),
      trackGap: 0,
      stopIndicatorRadius: 0,
      strokeCap: StrokeCap.round,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(3.0),
      radius: const Radius.circular(3),
      interactive: true,
      thumbColor: WidgetStateProperty.resolveWith<Color>((states) {
        final active = states.contains(WidgetState.dragged) ||
            states.contains(WidgetState.hovered);
        return brightness == Brightness.dark
            ? (active ? const Color(0xFF929997) : const Color(0xFF646C69))
            : (active ? const Color(0xFF858B89) : const Color(0xFFADB3B1));
      }),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(
        fontSize: 19, fontWeight: FontWeight.w700, height: 1.3, color: colors.onSurface,
      ),
    ),
    dialogTheme: DialogThemeData(
      insetPadding: mobile
          ? const EdgeInsets.symmetric(horizontal: 24, vertical: 24)
          : null,
      constraints: mobile
          ? const BoxConstraints(minWidth: 320, maxWidth: 480)
          : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: UiSpacing.controlBorder(colors),
      ),
      titleTextStyle: text.titleLarge?.copyWith(
        fontSize: 18,
        color: colors.onSurface,
        fontWeight: FontWeight.w700,
        height: 1.3,
      ),
      contentTextStyle: text.bodyMedium?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(style: ButtonStyle(
      side: WidgetStatePropertyAll(UiSpacing.controlBorder(colors)),
    )),
    cardTheme: CardThemeData(
      elevation: 0,
      color: colors.surfaceContainerHigh,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    hoverColor: colors.onSurface.withValues(alpha: 0.08),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(UiSpacing.rowRadius)),
      contentPadding: const EdgeInsets.symmetric(horizontal: UiSpacing.rowInner),
      horizontalTitleGap: 10,
      minVerticalPadding: 4,
      titleTextStyle: text.bodyLarge?.copyWith(color: colors.onSurfaceVariant, fontWeight: FontWeight.w400),
      subtitleTextStyle: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant, fontWeight: FontWeight.w400),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
