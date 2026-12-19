import 'package:flutter/widgets.dart';

/// Accent palettes for Apple-Music-inspired Dark Studio & Light Alabaster modes.
enum AziStudioAccent {
  platinum(
    id: 'platinum',
    label: 'Платина',
    darkAccent: Color(0xFFF3F1EC),
    darkOnAccent: Color(0xFF0A0A0D),
    darkGlow: Color(0xFF8B92A8),
    lightAccent: Color(0xFF141519),
    lightOnAccent: Color(0xFFF6F5F1),
    lightGlow: Color(0xFF6B6F7E),
  ),
  champagne(
    id: 'champagne',
    label: 'Шампань',
    darkAccent: Color(0xFFE9C783),
    darkOnAccent: Color(0xFF161108),
    darkGlow: Color(0xFFC49244),
    lightAccent: Color(0xFF8C621D),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFFD5AB62),
  ),
  amber(
    id: 'amber',
    label: 'Янтарь',
    darkAccent: Color(0xFFFFA85C),
    darkOnAccent: Color(0xFF1C0E03),
    darkGlow: Color(0xFFC96818),
    lightAccent: Color(0xFFC25E0C),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFFEC9B52),
  ),
  crimson(
    id: 'crimson',
    label: 'Кармин',
    darkAccent: Color(0xFFFA586A),
    darkOnAccent: Color(0xFFFFFFFF),
    darkGlow: Color(0xFFB52E44),
    lightAccent: Color(0xFFD9263F),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFFEB6E7F),
  ),
  fuchsia(
    id: 'fuchsia',
    label: 'Фуксия',
    darkAccent: Color(0xFFF266C8),
    darkOnAccent: Color(0xFF1D0417),
    darkGlow: Color(0xFFB8308F),
    lightAccent: Color(0xFFB3248B),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFFDE70C1),
  ),
  lavender(
    id: 'lavender',
    label: 'Лаванда',
    darkAccent: Color(0xFFB294FF),
    darkOnAccent: Color(0xFF120829),
    darkGlow: Color(0xFF7348C9),
    lightAccent: Color(0xFF5E3BC2),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFF9C80E8),
  ),
  cobalt(
    id: 'cobalt',
    label: 'Кобальт',
    darkAccent: Color(0xFF6BA8FF),
    darkOnAccent: Color(0xFF071329),
    darkGlow: Color(0xFF2E63C4),
    lightAccent: Color(0xFF1F52B3),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFF6697EA),
  ),
  azure(
    id: 'azure',
    label: 'Лазурь',
    darkAccent: Color(0xFF56D2F5),
    darkOnAccent: Color(0xFF041A24),
    darkGlow: Color(0xFF1C84AB),
    lightAccent: Color(0xFF0F7494),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFF63BEE0),
  ),
  emerald(
    id: 'emerald',
    label: 'Изумруд',
    darkAccent: Color(0xFF5AD9A4),
    darkOnAccent: Color(0xFF061B12),
    darkGlow: Color(0xFF268961),
    lightAccent: Color(0xFF19754F),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFF56B78B),
  ),
  mint(
    id: 'mint',
    label: 'Мята',
    darkAccent: Color(0xFF6FF2DC),
    darkOnAccent: Color(0xFF041F1A),
    darkGlow: Color(0xFF239E8C),
    lightAccent: Color(0xFF0D7A69),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFF62C7B7),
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

/// Shared spring physics constants for tactile, zero-jank object motion.
class AziSprings {
  AziSprings._();

  static const SpringDescription sheetExpand = SpringDescription(
    mass: 1.0,
    stiffness: 310.0,
    damping: 28.0,
  );

  static const SpringDescription coverBounce = SpringDescription(
    mass: 0.9,
    stiffness: 360.0,
    damping: 23.0,
  );

  static const SpringDescription coverSwipe = SpringDescription(
    mass: 0.85,
    stiffness: 340.0,
    damping: 27.0,
  );

  static const SpringDescription dockPill = SpringDescription(
    mass: 0.72,
    stiffness: 420.0,
    damping: 20.5,
  );

  static const SpringDescription railPill = SpringDescription(
    mass: 0.74,
    stiffness: 390.0,
    damping: 20.0,
  );

  static const SpringDescription tabSlide = SpringDescription(
    mass: 0.88,
    stiffness: 380.0,
    damping: 31.0,
  );

  static const SpringDescription press = SpringDescription(
    mass: 0.65,
    stiffness: 580.0,
    damping: 28.0,
  );

  static const SpringDescription heartPop = SpringDescription(
    mass: 0.58,
    stiffness: 460.0,
    damping: 16.0,
  );

  static const SpringDescription indicator = SpringDescription(
    mass: 0.82,
    stiffness: 420.0,
    damping: 31.0,
  );

  static const Curve smoothOut = Curves.easeOutCubic;
  static const Curve smoothInOut = Curves.easeInOutCubic;
}

/// Color tokens for the pure WidgetsApp Dark Studio / Matte Alabaster design system.
/// Includes frosted-surface tokens that simulate depth without costly BackdropFilter blur passes.
class AziStudioColors {
  const AziStudioColors({
    required this.isDark,
    required this.background,
    required this.panel,
    required this.panelElevated,
    required this.panelSubtle,
    required this.glassTop,
    required this.glassBottom,
    required this.glassBorder,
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
  final Color glassTop;
  final Color glassBottom;
  final Color glassBorder;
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
        background: const Color(0xFF08080B),
        panel: const Color(0xFF121318),
        panelElevated: const Color(0xFF1C1E26),
        panelSubtle: const Color(0xFF161820),
        glassTop: const Color(0xF01C1E26),
        glassBottom: const Color(0xF0121318),
        glassBorder: const Color(0x2BFFFFFF),
        hairline: const Color(0x14FFFFFF),
        hairlineStrong: const Color(0x26FFFFFF),
        textPrimary: const Color(0xFFF6F5F1),
        textSecondary: const Color(0xFFB5B8C6),
        textMuted: const Color(0xFF838798),
        accent: accentPalette.darkAccent,
        onAccent: accentPalette.darkOnAccent,
        accentGlow: accentPalette.darkGlow,
        danger: const Color(0xFFFF6B73),
        dangerSurface: const Color(0xFF2B1317),
        success: const Color(0xFF5AD9A4),
        warning: const Color(0xFFF2C264),
        scrim: const Color(0xCC040407),
      );

  factory AziStudioColors.light(AziStudioAccent accentPalette) => AziStudioColors(
        isDark: false,
        background: const Color(0xFFF5F4F0),
        panel: const Color(0xFFFFFFFF),
        panelElevated: const Color(0xFFECEAE3),
        panelSubtle: const Color(0xFFE6E3DB),
        glassTop: const Color(0xF5FFFFFF),
        glassBottom: const Color(0xF0F1EFE9),
        glassBorder: const Color(0x1E0A0A0D),
        hairline: const Color(0x120A0A0D),
        hairlineStrong: const Color(0x240A0A0D),
        textPrimary: const Color(0xFF111217),
        textSecondary: const Color(0xFF4D505C),
        textMuted: const Color(0xFF717585),
        accent: accentPalette.lightAccent,
        onAccent: accentPalette.lightOnAccent,
        accentGlow: accentPalette.lightGlow,
        danger: const Color(0xFFC22532),
        dangerSurface: const Color(0xFFFAE6E8),
        success: const Color(0xFF177A52),
        warning: const Color(0xFFA87012),
        scrim: const Color(0x990A0A0D),
      );
}

class AziStudioTypography {
  const AziStudioTypography(this.colors);

  final AziStudioColors colors;

  TextStyle get display => TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 31,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.75,
        height: 1.12,
        color: colors.textPrimary,
      );

  TextStyle get titleLg => TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.45,
        height: 1.18,
        color: colors.textPrimary,
      );

  TextStyle get titleMd => TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
        height: 1.24,
        color: colors.textPrimary,
      );

  TextStyle get titleSm => TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
        height: 1.24,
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
