import 'package:flutter/material.dart';

/// Quiet colors for long reading: warm paper by day, soft charcoal by night.
/// Neither pure white nor pure black, which tire the eyes.
ThemeData appTheme(Brightness brightness) {
  final isLight = brightness == Brightness.light;
  final seeded = ColorScheme.fromSeed(
    seedColor: const Color(0xFF2F6F73),
    brightness: brightness,
  );
  final colors = isLight
      ? seeded.copyWith(
          surface: const Color(0xFFFAF8F3),
          surfaceContainerLowest: const Color(0xFFFFFDF9),
          surfaceContainerLow: const Color(0xFFF4F1EA),
          surfaceContainer: const Color(0xFFEFECE4),
          surfaceContainerHigh: const Color(0xFFE9E5DC),
          surfaceContainerHighest: const Color(0xFFE3DFD5),
          onSurface: const Color(0xFF26292A),
          onSurfaceVariant: const Color(0xFF555C5D),
          outlineVariant: const Color(0xFFD5D0C4),
        )
      : seeded.copyWith(
          surface: const Color(0xFF17191B),
          surfaceContainerLowest: const Color(0xFF121415),
          surfaceContainerLow: const Color(0xFF1E2123),
          surfaceContainer: const Color(0xFF23272A),
          surfaceContainerHigh: const Color(0xFF2A2F32),
          surfaceContainerHighest: const Color(0xFF33393C),
          onSurface: const Color(0xFFDEDDD8),
          onSurfaceVariant: const Color(0xFFA9AFAE),
          outlineVariant: const Color(0xFF3B4144),
        );
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
  );
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surface,
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: colors.primary,
      foregroundColor: colors.onPrimary,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: colors.surfaceContainerLow,
      margin: EdgeInsets.zero,
      shape: rounded,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colors.surfaceContainerLow,
      side: BorderSide.none,
      shape: const StadiumBorder(),
    ),
    dialogTheme: DialogThemeData(backgroundColor: colors.surfaceContainer),
    popupMenuTheme: PopupMenuThemeData(
      color: colors.surfaceContainer,
      shape: rounded,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: rounded,
    ),
  );
}
