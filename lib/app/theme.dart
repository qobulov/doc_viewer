import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../shared/platform.dart';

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
  final theme = ThemeData(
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
  return isIos ? _forIos(theme) : theme;
}

/// The page and the cards of lists on iOS, where the cards are the lighter ones.
extension GroupedColors on ColorScheme {
  bool get _isLight => brightness == Brightness.light;

  Color get groupedPage =>
      _isLight ? surfaceContainerLow : surfaceContainerLowest;

  Color get groupedCard =>
      _isLight ? surfaceContainerLowest : surfaceContainerLow;
}

/// The same colors with the bars, sizes of text and touches of iOS.
ThemeData _forIos(ThemeData theme) {
  final colors = theme.colorScheme;
  final hairline = BorderSide(color: colors.outlineVariant, width: 0.5);
  final texts = _iosTexts(theme.textTheme);
  return theme.copyWith(
    textTheme: texts,
    splashFactory: NoSplash.splashFactory,
    highlightColor: colors.onSurface.withValues(alpha: 0.08),
    dividerTheme: DividerThemeData(
      color: colors.outlineVariant,
      space: 0.5,
      thickness: 0.5,
    ),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(CupertinoIcons.back, size: 28),
      closeButtonIconBuilder: (_) => const Icon(CupertinoIcons.xmark, size: 22),
    ),
    appBarTheme: theme.appBarTheme.copyWith(
      centerTitle: true,
      toolbarHeight: kMinInteractiveDimensionCupertino,
      titleTextStyle: texts.titleMedium?.copyWith(color: colors.onSurface),
      iconTheme: IconThemeData(color: colors.primary, size: 24),
      actionsIconTheme: IconThemeData(color: colors.primary, size: 24),
      shape: Border(bottom: hairline),
    ),
    cardTheme: theme.cardTheme.copyWith(
      color: colors.groupedCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    chipTheme: theme.chipTheme.copyWith(
      backgroundColor: colors.groupedCard,
      labelStyle: texts.bodyMedium?.copyWith(color: colors.onSurface),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: texts.bodyLarge?.copyWith(color: colors.onSurface),
      subtitleTextStyle: texts.bodySmall?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    ),
    cupertinoOverrideTheme: CupertinoThemeData(
      primaryColor: colors.primary,
      barBackgroundColor: colors.groupedPage.withValues(alpha: 0.85),
      scaffoldBackgroundColor: colors.groupedPage,
    ),
  );
}

/// Apple's sizes: 17 for what is read, 15 and 13 for what stands beside it.
TextTheme _iosTexts(TextTheme texts) {
  TextStyle? of(
    TextStyle? style,
    double size,
    double spacing, [
    bool? strong,
  ]) => style?.copyWith(
    fontSize: size,
    letterSpacing: spacing,
    fontWeight: strong ?? false ? FontWeight.w600 : FontWeight.w400,
  );
  return texts.copyWith(
    titleLarge: of(texts.titleLarge, 20, -0.45, true),
    titleMedium: of(texts.titleMedium, 17, -0.43, true),
    titleSmall: of(texts.titleSmall, 15, -0.23, true),
    bodyLarge: of(texts.bodyLarge, 17, -0.43),
    bodyMedium: of(texts.bodyMedium, 15, -0.23),
    bodySmall: of(texts.bodySmall, 13, -0.08),
    labelLarge: of(texts.labelLarge, 17, -0.43, true),
    labelMedium: of(texts.labelMedium, 13, -0.08),
    labelSmall: of(texts.labelSmall, 11, 0.06),
  );
}
