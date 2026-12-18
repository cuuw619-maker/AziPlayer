import 'dart:ui';

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

/// Accent palettes for Dark Studio and Light Alabaster modes.
enum AziStudioAccent {
  platinum(
    id: 'platinum',
    label: 'Платина',
    darkAccent: Color(0xFFEEECE6),
    darkOnAccent: Color(0xFF0A0A0D),
    darkGlow: Color(0xFF8E92A4),
    lightAccent: Color(0xFF141519),
    lightOnAccent: Color(0xFFF6F5F1),
    lightGlow: Color(0xFF6B6F7E),
  ),
  champagne(
    id: 'champagne',
    label: 'Шампань',
    darkAccent: Color(0xFFE7C582),
    darkOnAccent: Color(0xFF161108),
    darkGlow: Color(0xFFC49244),
    lightAccent: Color(0xFF8C621D),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFFD5AB62),
  ),
  crimson(
    id: 'crimson',
    label: 'Кармин',
    darkAccent: Color(0xFFEB7D88),
    darkOnAccent: Color(0xFF1F060A),
    darkGlow: Color(0xFFA83E4C),
    lightAccent: Color(0xFFA32635),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFFD86D78),
  ),
  cobalt(
    id: 'cobalt',
    label: 'Кобальт',
    darkAccent: Color(0xFF7CAEFF),
    darkOnAccent: Color(0xFF071329),
    darkGlow: Color(0xFF3A6EC4),
    lightAccent: Color(0xFF1F52B3),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFF6697EA),
  ),
  emerald(
    id: 'emerald',
    label: 'Изумруд',
    darkAccent: Color(0xFF6ED3A5),
    darkOnAccent: Color(0xFF061B12),
    darkGlow: Color(0xFF2E8C65),
    lightAccent: Color(0xFF19754F),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFF56B78B),
  );

  const AziStudioAccent({
    required this.id,
    required this.label,
    required this.darkAccent,
    required this.darkOnAccent,
    required this.darkGlow,
    required this.lightAccent,
    required this.lightOnAccent,
    required this.lightGlow,
  });

  final String id;
  final String label;
  final Color darkAccent;
  final Color darkOnAccent;
  final Color darkGlow;
  final Color lightAccent;
  final Color lightOnAccent;
  final Color lightGlow;

  static AziStudioAccent fromId(String? raw) {
    final norm = raw?.trim().toLowerCase();
    for (final item in values) {
      if (item.id == norm) return item;
    }
    return AziStudioAccent.platinum;
  }
}

/// Shared spring physics constants for tactile studio transitions.
class AziSprings {
  AziSprings._();

  static const SpringDescription sheetExpand = SpringDescription(
    mass: 1.0,
    stiffness: 290.0,
    damping: 29.0,
  );

  static const SpringDescription press = SpringDescription(
    mass: 0.7,
    stiffness: 520.0,
    damping: 30.0,
  );

  static const SpringDescription indicator = SpringDescription(
    mass: 0.85,
    stiffness: 420.0,
    damping: 32.0,
  );

  static const Curve smoothOut = Curves.easeOutCubic;
  static const Curve smoothInOut = Curves.easeInOutCubic;
}

/// Color tokens for the custom Dark Studio / Matte Alabaster design system.
class AziStudioColors {
  const AziStudioColors({
    required this.isDark,
    required this.background,
    required this.panel,
    required this.panelElevated,
    required this.panelSubtle,
    required this.hairline,
    required this.hairlineStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.onAccent,
    required this.accentGlow,
    required this.danger,
    required this.dangerSurface,
    required this.success,
    required this.warning,
    required this.scrim,
  });

  final bool isDark;
  final Color background;
  final Color panel;
  final Color panelElevated;
  final Color panelSubtle;
  final Color hairline;
  final Color hairlineStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color onAccent;
  final Color accentGlow;
  final Color danger;
  final Color dangerSurface;
  final Color success;
  final Color warning;
  final Color scrim;

  factory AziStudioColors.dark(AziStudioAccent accentPalette) => AziStudioColors(
        isDark: true,
        background: const Color(0xFF0A0A0D),
        panel: const Color(0xFF131419),
        panelElevated: const Color(0xFF1C1E26),
        panelSubtle: const Color(0xFF171820),
        hairline: const Color(0x14FFFFFF),
        hairlineStrong: const Color(0x28FFFFFF),
        textPrimary: const Color(0xFFF5F4F0),
        textSecondary: const Color(0xFFB3B5C2),
        textMuted: const Color(0xFF838696),
        accent: accentPalette.darkAccent,
        onAccent: accentPalette.darkOnAccent,
        accentGlow: accentPalette.darkGlow,
        danger: const Color(0xFFFF7A7A),
        dangerSurface: const Color(0xFF281316),
        success: const Color(0xFF6ED3A5),
        warning: const Color(0xFFE9C46A),
        scrim: const Color(0xCC050508),
      );

  factory AziStudioColors.light(AziStudioAccent accentPalette) => AziStudioColors(
        isDark: false,
        background: const Color(0xFFF4F3EF),
        panel: const Color(0xFFFFFFFF),
        panelElevated: const Color(0xFFECEAE4),
        panelSubtle: const Color(0xFFE6E3DC),
        hairline: const Color(0x140A0A0D),
        hairlineStrong: const Color(0x260A0A0D),
        textPrimary: const Color(0xFF121318),
        textSecondary: const Color(0xFF4F515D),
        textMuted: const Color(0xFF727583),
        accent: accentPalette.lightAccent,
        onAccent: accentPalette.lightOnAccent,
        accentGlow: accentPalette.lightGlow,
        danger: const Color(0xFFBF2630),
        dangerSurface: const Color(0xFFF9E6E8),
        success: const Color(0xFF187A52),
        warning: const Color(0xFFA87012),
        scrim: const Color(0x990A0A0D),
      );
}

class AziStudioTypography {
  const AziStudioTypography(this.colors);

  final AziStudioColors colors;

  TextStyle get display => TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 30,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.7,
        height: 1.15,
        color: colors.textPrimary,
      );

  TextStyle get titleLg => TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.2,
        color: colors.textPrimary,
      );

  TextStyle get titleMd => TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
        height: 1.25,
        color: colors.textPrimary,
      );

  TextStyle get titleSm => TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        height: 1.25,
        color: colors.textPrimary,
      );

  TextStyle get body => TextStyle(
        fontFamily: 'Inter',
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.38,
        color: colors.textPrimary,
      );

  TextStyle get bodyMedium => TextStyle(
        fontFamily: 'Inter',
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.35,
        color: colors.textPrimary,
      );

  TextStyle get caption => TextStyle(
        fontFamily: 'Inter',
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.3,
        color: colors.textMuted,
      );

  TextStyle get monoTimer => TextStyle(
        fontFamily: 'Inter',
        fontSize: 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
        color: colors.textSecondary,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      );

  TextStyle get monoCode => TextStyle(
        fontFamily: 'Inter',
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: colors.textSecondary,
      );
}

class AziStudioThemeData {
  const AziStudioThemeData({
    required this.colors,
    required this.typography,
    required this.accentPalette,
  });

  final AziStudioColors colors;
  final AziStudioTypography typography;
  final AziStudioAccent accentPalette;

  factory AziStudioThemeData.build({
    required bool isDark,
    required AziStudioAccent accentPalette,
  }) {
    final colors = isDark
        ? AziStudioColors.dark(accentPalette)
        : AziStudioColors.light(accentPalette);
    return AziStudioThemeData(
      colors: colors,
      typography: AziStudioTypography(colors),
      accentPalette: accentPalette,
    );
  }
}

/// Pure WidgetsApp InheritedWidget theme provider (zero Material dependency).
class AziStudioTheme extends InheritedWidget {
  const AziStudioTheme({
    super.key,
    required this.data,
    required super.child,
  });

  final AziStudioThemeData data;

  static AziStudioThemeData of(BuildContext context) {
    final inherited =
        context.dependOnInheritedWidgetOfExactType<AziStudioTheme>();
    if (inherited != null) return inherited.data;
    return AziStudioThemeData.build(
      isDark: true,
      accentPalette: AziStudioAccent.platinum,
    );
  }

  static AziStudioColors colorsOf(BuildContext context) => of(context).colors;

  static AziStudioTypography typeOf(BuildContext context) =>
      of(context).typography;

  @override
  bool updateShouldNotify(covariant AziStudioTheme oldWidget) {
    return oldWidget.data.colors.isDark != data.colors.isDark ||
        oldWidget.data.accentPalette != data.accentPalette;
  }
}
