import 'package:flutter/material.dart';

/// Consistent 4/8dp spacing scale.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Consistent corner radii tokens.
abstract final class AppRadius {
  static const double sm = 10;
  static const double md = 16;
  static const double lg = 22;
  static const double xl = 28;
  static const double pill = 999;
}

/// Shared layout bounds and Android 3-button navigation clearance helpers.
abstract final class AppLayout {
  static const double maxContentWidth = 760;
  static const double desktopBreakpoint = 860;
  static const double navClearance = 92;

  /// Reliable bottom system navigation bar inset across 3-button, gesture,
  /// and edge-to-edge Android windows.
  static double bottomSystemInset(BuildContext context) {
    final mq = MediaQuery.of(context);
    return mq.viewPadding.bottom > mq.padding.bottom
        ? mq.viewPadding.bottom
        : mq.padding.bottom;
  }

  /// Bottom clearance required by scrollable tab bodies and sticky CTAs
  /// above the floating dock and Android system navigation bar.
  static double navBottomClearance(
    BuildContext context, {
    double extra = 24,
  }) {
    return navClearance + bottomSystemInset(context) + extra;
  }
}

/// Strict 100% Black, White, and Grayscale design tokens (zero chromatic color).
@immutable
class MonoTokens extends ThemeExtension<MonoTokens> {
  const MonoTokens({
    required this.bg,
    required this.bgSubtle,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceSubtle,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.primary,
    required this.onPrimary,
    required this.dockBg,
    required this.dockInactive,
    required this.dockActiveBg,
    required this.dockActiveFg,
    required this.heroBg,
    required this.heroFg,
    required this.heroSubFg,
    required this.glassShadow,
    required this.isDark,
  });

  final Color bg;
  final Color bgSubtle;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceSubtle;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color primary;
  final Color onPrimary;
  final Color dockBg;
  final Color dockInactive;
  final Color dockActiveBg;
  final Color dockActiveFg;
  final Color heroBg;
  final Color heroFg;
  final Color heroSubFg;
  final Color glassShadow;
  final bool isDark;

  static const MonoTokens light = MonoTokens(
    bg: Color(0xFFFFFFFF),
    bgSubtle: Color(0xFFF5F5F7),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFAFAFB),
    surfaceSubtle: Color(0xFFEDEDEF),
    border: Color(0xFFE4E4E7),
    borderStrong: Color(0xFFC8C8CE),
    textPrimary: Color(0xFF0A0A0B),
    textSecondary: Color(0xFF6B6B73),
    primary: Color(0xFF111111),
    onPrimary: Color(0xFFFFFFFF),
    dockBg: Color(0xFF111111),
    dockInactive: Color(0xFFA1A1AA),
    dockActiveBg: Color(0xFFFFFFFF),
    dockActiveFg: Color(0xFF000000),
    heroBg: Color(0xFF141416),
    heroFg: Color(0xFFFFFFFF),
    heroSubFg: Color(0xFFC8C8CE),
    glassShadow: Color(0x14000000),
    isDark: false,
  );

  static const MonoTokens dark = MonoTokens(
    bg: Color(0xFF000000),
    bgSubtle: Color(0xFF0A0A0C),
    surface: Color(0xFF0E0E10),
    surfaceElevated: Color(0xFF161618),
    surfaceSubtle: Color(0xFF1C1C1F),
    border: Color(0xFF262629),
    borderStrong: Color(0xFF3C3C42),
    textPrimary: Color(0xFFF5F5F7),
    textSecondary: Color(0xFF9A9AA2),
    primary: Color(0xFFFFFFFF),
    onPrimary: Color(0xFF000000),
    dockBg: Color(0xFF0D0D0F),
    dockInactive: Color(0xFF8A8A93),
    dockActiveBg: Color(0xFFFFFFFF),
    dockActiveFg: Color(0xFF000000),
    heroBg: Color(0xFF161618),
    heroFg: Color(0xFFFFFFFF),
    heroSubFg: Color(0xFFB8B8C0),
    glassShadow: Color(0x88000000),
    isDark: true,
  );

  @override
  MonoTokens copyWith({
    Color? bg,
    Color? bgSubtle,
    Color? surface,
    Color? surfaceElevated,
    Color? surfaceSubtle,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? primary,
    Color? onPrimary,
    Color? dockBg,
    Color? dockInactive,
    Color? dockActiveBg,
    Color? dockActiveFg,
    Color? heroBg,
    Color? heroFg,
    Color? heroSubFg,
    Color? glassShadow,
    bool? isDark,
  }) {
    return MonoTokens(
      bg: bg ?? this.bg,
      bgSubtle: bgSubtle ?? this.bgSubtle,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      dockBg: dockBg ?? this.dockBg,
      dockInactive: dockInactive ?? this.dockInactive,
      dockActiveBg: dockActiveBg ?? this.dockActiveBg,
      dockActiveFg: dockActiveFg ?? this.dockActiveFg,
      heroBg: heroBg ?? this.heroBg,
      heroFg: heroFg ?? this.heroFg,
      heroSubFg: heroSubFg ?? this.heroSubFg,
      glassShadow: glassShadow ?? this.glassShadow,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  MonoTokens lerp(ThemeExtension<MonoTokens>? other, double t) {
    if (other is! MonoTokens) return this;
    return MonoTokens(
      bg: Color.lerp(bg, other.bg, t)!,
      bgSubtle: Color.lerp(bgSubtle, other.bgSubtle, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      dockBg: Color.lerp(dockBg, other.dockBg, t)!,
      dockInactive: Color.lerp(dockInactive, other.dockInactive, t)!,
      dockActiveBg: Color.lerp(dockActiveBg, other.dockActiveBg, t)!,
      dockActiveFg: Color.lerp(dockActiveFg, other.dockActiveFg, t)!,
      heroBg: Color.lerp(heroBg, other.heroBg, t)!,
      heroFg: Color.lerp(heroFg, other.heroFg, t)!,
      heroSubFg: Color.lerp(heroSubFg, other.heroSubFg, t)!,
      glassShadow: Color.lerp(glassShadow, other.glassShadow, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

/// Convenient accessor for [MonoTokens] on any [BuildContext].
extension MonoTokensContext on BuildContext {
  MonoTokens get mono =>
      Theme.of(this).extension<MonoTokens>() ?? MonoTokens.light;
}
