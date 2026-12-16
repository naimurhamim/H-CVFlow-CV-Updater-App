import 'package:flutter/material.dart';
import '../widgets/app_animations.dart';
import 'mono_tokens.dart';

/// Builds pure 100% Black & White monochrome light and dark [ThemeData].
abstract final class AppTheme {
  static ThemeData get light => _buildTheme(MonoTokens.light);
  static ThemeData get dark => _buildTheme(MonoTokens.dark);

  static ThemeData _buildTheme(MonoTokens t) {
    final brightness = t.isDark ? Brightness.dark : Brightness.light;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: t.primary,
      onPrimary: t.onPrimary,
      secondary: t.surfaceSubtle,
      onSecondary: t.textPrimary,
      error: t.textPrimary,
      onError: t.onPrimary,
      surface: t.surface,
      onSurface: t.textPrimary,
      surfaceContainerHighest: t.surfaceSubtle,
      onSurfaceVariant: t.textSecondary,
      outline: t.border,
      outlineVariant: t.borderStrong,
    );

    final baseText =
        (t.isDark ? Typography.whiteMountainView : Typography.blackMountainView)
            .apply(
      fontFamily: 'Roboto',
      bodyColor: t.textPrimary,
      displayColor: t.textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Roboto',
      colorScheme: colorScheme,
      scaffoldBackgroundColor: t.bg,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: AppSlidePageTransitionsBuilder(),
          TargetPlatform.windows: AppSlidePageTransitionsBuilder(),
          TargetPlatform.iOS: AppSlidePageTransitionsBuilder(),
          TargetPlatform.macOS: AppSlidePageTransitionsBuilder(),
          TargetPlatform.linux: AppSlidePageTransitionsBuilder(),
        },
      ),
      textTheme: baseText,
      dividerColor: t.border,
      iconTheme: IconThemeData(color: t.textPrimary, size: 20),
      appBarTheme: AppBarTheme(
        backgroundColor: t.bg,
        foregroundColor: t.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: t.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(color: t.border),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return t.primary;
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(t.onPrimary),
        side: BorderSide(color: t.borderStrong, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return t.onPrimary;
          return t.textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return t.primary;
          return t.surfaceSubtle;
        }),
        trackOutlineColor: WidgetStatePropertyAll(t.border),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.bgSubtle,
        hintStyle: TextStyle(color: t.textSecondary, fontSize: 13.5),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: t.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: t.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: t.primary, width: 1.4),
        ),
      ),
      extensions: [t],
    );
  }
}
