import 'package:flutter/material.dart';

const _seed = Color(0xFF00897B);

ThemeData appTheme(Brightness brightness) {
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
        fontWeight: FontWeight.w700, height: 1.2,
      ),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, height: 1.3),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.3),
      titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.3),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(
        fontWeight: FontWeight.w700, color: colors.onSurface,
      ),
    ),
    dialogTheme: DialogThemeData(
      titleTextStyle: text.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700, color: colors.onSurface,
      ),
      contentTextStyle: text.bodyMedium?.copyWith(
        color: colors.onSurfaceVariant, height: 1.4,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: colors.surfaceContainerHigh,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    hoverColor: colors.onSurface.withValues(alpha: 0.08),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      hoverColor: colors.onSurface.withValues(alpha: 0.08),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
