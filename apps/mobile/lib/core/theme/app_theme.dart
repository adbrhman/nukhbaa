library;

import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'app_colors.dart';
import '../design/app_colors_light.dart';
import '../design/app_opacity.dart';
import '../design/app_radius.dart';
import '../design/app_tokens.dart';
import '../design/app_typography.dart';

abstract final class AppTheme {
  // PERF: a getter rebuilt the whole ThemeData (and every nested
  // *ThemeData sub-object) on each MaterialApp rebuild, then leaned on deep
  // value equality to avoid re-notifying the tree. Built once instead.
  static final ThemeData dark = _build(
    brightness: Brightness.dark,
    tokens: AppTokens.dark,
    scheme: const ColorScheme.dark(
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      primaryContainer: AppColors.primaryDark,
      onPrimaryContainer: AppColors.textPrimary,
      secondary: AppColors.gold,
      onSecondary: AppColors.onGold,
      secondaryContainer: AppColors.goldDark,
      // Dark text on the gold: white read 3.3:1 there, on every tonal
      // button (the retry buttons, sign-in by fingerprint) and a
      // selected chip (2026-10-15 colour audit); 7.0:1 since script 162.
      onSecondaryContainer: AppColors.onGold,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      surfaceContainerHighest: AppColors.surfaceElevated,
      onSurfaceVariant: AppColors.textSecondary,
      error: AppColors.error,
      onError: AppColors.onError,
      errorContainer: AppColors.errorContainer,
      onErrorContainer: AppColors.textPrimary,
      outline: AppColors.textMuted,
      outlineVariant: AppColors.border,
    ),
    scaffold: AppColors.background,
    // Headers share the page colour: a black (white) band on some tabs and
    // none on others read as three header styles (UI-20).
    appBarBg: AppColors.background,
    divider: AppColors.border,
  );

  static final ThemeData light = _build(
    brightness: Brightness.light,
    tokens: AppTokens.light,
    scheme: const ColorScheme.light(
      primary: AppColorsLight.primary,
      onPrimary: AppColorsLight.onPrimary,
      primaryContainer: AppColorsLight.primaryDark,
      onPrimaryContainer: AppColorsLight.onPrimary,
      secondary: AppColorsLight.gold,
      onSecondary: AppColorsLight.onGold,
      secondaryContainer: AppColorsLight.goldFill,
      onSecondaryContainer: AppColorsLight.onGoldFill,
      surface: AppColorsLight.surface,
      onSurface: AppColorsLight.textPrimary,
      surfaceContainerHighest: AppColorsLight.surfaceElevated,
      onSurfaceVariant: AppColorsLight.textSecondary,
      error: AppColorsLight.error,
      onError: AppColorsLight.onError,
      errorContainer: AppColorsLight.errorContainer,
      onErrorContainer: AppColorsLight.textPrimary,
      outline: AppColorsLight.textMuted,
      outlineVariant: AppColorsLight.border,
    ),
    scaffold: AppColorsLight.background,
    appBarBg: AppColorsLight.background,
    divider: AppColorsLight.border,
  );

  static ThemeData _build({
    required Brightness brightness,
    required AppTokens tokens,
    required ColorScheme scheme,
    required Color scaffold,
    required Color appBarBg,
    required Color divider,
  }) {
    // WCAG AA: blue text is `primaryText` in both themes -- the plain
    // `primary` reads 3.5:1 on a dark card and `primaryLight` only 4.5:1 on a
    // dark field (2026-10-15 colour audit). The same blue labels the
    // selected tab, a focused field's label, a selected list tile, the
    // snack bar's action and today in the date picker, whose Material
    // defaults are `primary` (or white, for the snack bar action, which
    // vanished on the light bar).
    final Color linkColor = tokens.primaryText;
    // A field's outline must reach 3:1 against what surrounds it (WCAG
    // 1.4.11). The shared hairline `border` token sits near 1.3:1, which
    // left text fields almost invisible on the dark background.
    final Color fieldOutline = brightness == Brightness.dark
        ? tokens.textMuted.withValues(alpha: 0.7)
        : tokens.textMuted;

    final TextTheme textTheme = AppTypography.textTheme.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
      fontFamily: AppTypography.fontFamily,
    );

    return ThemeData(
      useMaterial3: true,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: FadeThroughPageTransitionsBuilder(),
        },
      ),
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffold,
      canvasColor: scaffold,
      dividerColor: divider,
      fontFamily: AppTypography.fontFamily,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: appBarBg,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: textTheme.titleLarge,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size.fromHeight(52),
          textStyle: textTheme.labelLarge,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.brButton),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          minimumSize: const Size.fromHeight(52),
          textStyle: textTheme.labelLarge,
          side: BorderSide(color: tokens.controlBorder),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.brButton),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: linkColor,
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surfaceElevated,
        hintStyle: textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (Set<WidgetState> states) => textTheme.bodyMedium!.copyWith(
            color: states.contains(WidgetState.error)
                ? tokens.errorText
                : (states.contains(WidgetState.focused)
                      ? linkColor
                      : tokens.textSecondary),
          ),
        ),
        errorStyle: textTheme.bodySmall?.copyWith(color: tokens.errorText),
        labelStyle: textTheme.bodyMedium?.copyWith(color: tokens.textSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadius.brButton,
          borderSide: BorderSide(color: fieldOutline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.brButton,
          borderSide: BorderSide(color: fieldOutline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.brButton,
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.brButton,
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.brButton,
          borderSide: BorderSide(color: scheme.error, width: 1.6),
        ),
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.brCard,
          side: BorderSide(color: tokens.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.brXxl),
        titleTextStyle: textTheme.headlineSmall?.copyWith(
          color: tokens.textPrimary,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: tokens.textSecondary,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        elevation: 0,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: linkColor,
        unselectedLabelColor: tokens.textSecondary,
        indicatorColor: scheme.primary,
      ),
      listTileTheme: ListTileThemeData(selectedColor: linkColor),
      datePickerTheme: DatePickerThemeData(
        todayForegroundColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : linkColor,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        actionTextColor: linkColor,
        backgroundColor: tokens.surfaceHigh,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: tokens.textPrimary,
        ),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.brButton),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
      // White on the dark danger red is 3.5:1; every Badge (the unread
      // count) takes the fill made for white text instead (UI-05).
      badgeTheme: BadgeThemeData(
        backgroundColor: tokens.errorFill,
        textColor: scheme.onError,
      ),
      // One switch for the app (UI-31): on is a white thumb on the action
      // blue (4.5:1 dark, 6.7:1 light), off is a muted thumb in an outlined
      // track that holds 3:1 against the page. Before, the dark-mode toggle
      // painted a blue thumb on a blue track and the light off state fell
      // back to Material's grey.
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.disabled)) {
            return tokens.textMuted.withValues(alpha: AppOpacity.disabled);
          }
          return states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : tokens.controlBorder;
        }),
        trackColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          final bool on = states.contains(WidgetState.selected);
          if (states.contains(WidgetState.disabled)) {
            return (on ? scheme.primary : tokens.surfaceHigh).withValues(
              alpha: AppOpacity.disabled,
            );
          }
          return on ? scheme.primary : tokens.surfaceHigh;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((
          Set<WidgetState> states,
        ) {
          if (states.contains(WidgetState.selected)) return scheme.primary;
          if (states.contains(WidgetState.disabled)) {
            return tokens.controlBorder.withValues(alpha: AppOpacity.disabled);
          }
          return tokens.controlBorder;
        }),
      ),
      // NKscr05b: one chip theme for the app. A selected chip took Material's
      // secondaryContainer -- the celebration gold -- so a chosen answer in
      // «غرفة جديدة» read gold while every other choice in the
      // app is blue. Selected is the action blue with white text; an
      // unselected chip is the elevated surface. No check mark: six number
      // chips do not fit one 360px row with it.
      chipTheme: ChipThemeData(
        backgroundColor: tokens.surfaceElevated,
        selectedColor: scheme.primary,
        disabledColor: tokens.surfaceHigh,
        checkmarkColor: scheme.onPrimary,
        labelStyle: textTheme.labelLarge?.copyWith(color: tokens.textPrimary),
        secondaryLabelStyle: textTheme.labelLarge?.copyWith(
          color: scheme.onPrimary,
        ),
        side: BorderSide(color: tokens.controlBorder),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.brButton),
        showCheckmark: false,
      ),

      dividerTheme: DividerThemeData(color: divider, thickness: 1, space: 1),
    );
  }
}
