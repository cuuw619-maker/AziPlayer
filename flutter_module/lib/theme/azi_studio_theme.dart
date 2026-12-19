import 'package:flutter/widgets.dart';

/// 7 cohesive, smooth, muted studio accent palettes for Dark Studio & Light Alabaster modes.
/// An 8th circular pencil swatch lets users pick any custom color automatically clamped
/// into the same smooth muted studio saturation/lightness range (`#RRGGBB`).
enum AziStudioAccent {
  platinum(
    id: 'platinum',
    label: 'Платина',
    darkAccent: Color(0xFFD9D8D3),
    darkOnAccent: Color(0xFF101114),
    darkGlow: Color(0xFF8C909C),
    lightAccent: Color(0xFF3E414A),
    lightOnAccent: Color(0xFFF6F5F1),
    lightGlow: Color(0xFF8A8E99),
  ),
  champagne(
    id: 'champagne',
    label: 'Шампань',
    darkAccent: Color(0xFFD6BE96),
    darkOnAccent: Color(0xFF18140E),
    darkGlow: Color(0xFF9F8967),
    lightAccent: Color(0xFF8A6F46),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFFC2A982),
  ),
  rosewood(
    id: 'rosewood',
    label: 'Пыльная роза',
    darkAccent: Color(0xFFD49EA4),
    darkOnAccent: Color(0xFF1C1012),
    darkGlow: Color(0xFF9E6E74),
    lightAccent: Color(0xFF8C535A),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFFC49298),
  ),
  indigo(
    id: 'indigo',
    label: 'Дымчатый индиго',
    darkAccent: Color(0xFFA9A6D4),
    darkOnAccent: Color(0xFF11101E),
    darkGlow: Color(0xFF7470A3),
    lightAccent: Color(0xFF56528A),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFF9895C4),
  ),
  slate(
    id: 'slate',
    label: 'Грифельный',
    darkAccent: Color(0xFF9BB4CC),
    darkOnAccent: Color(0xFF0D141C),
    darkGlow: Color(0xFF6A839C),
    lightAccent: Color(0xFF47637D),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFF8CA5BD),
  ),
  sage(
    id: 'sage',
    label: 'Шалфей',
    darkAccent: Color(0xFFA3BDA8),
    darkOnAccent: Color(0xFF0E1710),
    darkGlow: Color(0xFF6E8A74),
    lightAccent: Color(0xFF4B6B52),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFF91AB96),
  ),
  emerald(
    id: 'emerald',
    label: 'Мягкий изумруд',
    darkAccent: Color(0xFF8CC2B4),
    darkOnAccent: Color(0xFF0C1815),
    darkGlow: Color(0xFF5A9183),
    lightAccent: Color(0xFF396E61),
    lightOnAccent: Color(0xFFFFFFFF),
    lightGlow: Color(0xFF80B2A5),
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

  static final RegExp _hexReg = RegExp(r'^#[0-9a-fA-F]{6}$');

  static bool isCustomHex(String? raw) {
    final norm = raw?.trim() ?? '';
    return _hexReg.hasMatch(norm);
  }

  /// Clamps an HSL hue into Azi Player's smooth muted studio tone.
  static Color mutedFromHue(double hue, {required bool isDark}) {
    final h = ((hue % 360.0) + 360.0) % 360.0;
    final sat = isDark ? 0.28 : 0.26;
    final light = isDark ? 0.72 : 0.40;
    return HSLColor.fromAHSL(1.0, h, sat, light).toColor();
  }

  /// Clamps an arbitrary color into the tasteful muted `#RRGGBB` palette space.
  static String toMutedHex(Color color) {
    final hsl = HSLColor.fromColor(color);
    final sat = hsl.saturation.clamp(0.14, 0.34);
    final light = hsl.lightness.clamp(0.56, 0.76);
    final clamped = HSLColor.fromAHSL(1.0, hsl.hue, sat, light).toColor();
    final r = (clamped.r * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final g = (clamped.g * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final b = (clamped.b * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    return '#$r$g$b'.toLowerCase();
  }

  static Color? parseHex(String? raw) {
    final norm = raw?.trim() ?? '';
    if (!_hexReg.hasMatch(norm)) return null;
    final val = int.tryParse(norm.substring(1), radix: 16);
    if (val == null) return null;
    return Color(0xFF000000 | val);
  }

  static AziStudioAccent fromId(String? raw) {
    final norm = raw?.trim().toLowerCase();
    for (final item in values) {
      if (item.id == norm) return item;
    }
    // Map legacy ids smoothly without jarring fallbacks.
    switch (norm) {
      case 'amber':
        return AziStudioAccent.champagne;
      case 'crimson':
      case 'fuchsia':
        return AziStudioAccent.rosewood;
      case 'lavender':
      case 'plum':
        return AziStudioAccent.indigo;
      case 'cobalt':
      case 'azure':
      case 'graphite':
        return AziStudioAccent.slate;
      case 'mint':
        return AziStudioAccent.emerald;
      default:
        return AziStudioAccent.platinum;
    }
  }
}

/// Shared spring physics constants for tactile, zero-jank object motion.
class AziSprings {
  AziSprings._();

  static const SpringDescription sheetExpand = SpringDescription(
    mass: 1.0,
    stiffness: 290.0,
    damping: 31.0,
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
    mass: 0.78,
    stiffness: 430.0,
    damping: 30.0,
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

  factory AziStudioColors.dark(
    AziStudioAccent accentPalette, {
    Color? customHexColor,
  }) {
    final Color accent;
    final Color onAccent;
    final Color glow;
    if (customHexColor != null) {
      final hsl = HSLColor.fromColor(customHexColor);
      accent = HSLColor.fromAHSL(
        1.0,
        hsl.hue,
        hsl.saturation.clamp(0.14, 0.34),
        hsl.lightness.clamp(0.64, 0.78),
      ).toColor();
      glow = HSLColor.fromAHSL(
        1.0,
        hsl.hue,
        hsl.saturation.clamp(0.12, 0.30),
        0.52,
      ).toColor();
      onAccent = const Color(0xFF101114);
    } else {
      accent = accentPalette.darkAccent;
      onAccent = accentPalette.darkOnAccent;
      glow = accentPalette.darkGlow;
    }
    return AziStudioColors(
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
      accent: accent,
      onAccent: onAccent,
      accentGlow: glow,
      danger: const Color(0xFFE5787E),
      dangerSurface: const Color(0xFF2B1317),
      success: const Color(0xFF7BC4A4),
      warning: const Color(0xFFD9B87A),
      scrim: const Color(0xCC040407),
    );
  }

  factory AziStudioColors.light(
    AziStudioAccent accentPalette, {
    Color? customHexColor,
  }) {
    final Color accent;
    final Color onAccent;
    final Color glow;
    if (customHexColor != null) {
      final hsl = HSLColor.fromColor(customHexColor);
      accent = HSLColor.fromAHSL(
        1.0,
        hsl.hue,
        hsl.saturation.clamp(0.16, 0.34),
        0.38,
      ).toColor();
      glow = HSLColor.fromAHSL(
        1.0,
        hsl.hue,
        hsl.saturation.clamp(0.14, 0.28),
        0.64,
      ).toColor();
      onAccent = const Color(0xFFFFFFFF);
    } else {
      accent = accentPalette.lightAccent;
      onAccent = accentPalette.lightOnAccent;
      glow = accentPalette.lightGlow;
    }
    return AziStudioColors(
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
      accent: accent,
      onAccent: onAccent,
      accentGlow: glow,
      danger: const Color(0xFFB33944),
      dangerSurface: const Color(0xFFFAE6E8),
      success: const Color(0xFF2E7358),
      warning: const Color(0xFF966B2B),
      scrim: const Color(0x990A0A0D),
    );
  }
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
    this.rawPaletteId = 'platinum',
  });

  final AziStudioColors colors;
  final AziStudioTypography typography;
  final AziStudioAccent accentPalette;
  final String rawPaletteId;

  factory AziStudioThemeData.build({
    required bool isDark,
    required AziStudioAccent accentPalette,
    String? rawPaletteId,
  }) {
    final customHex = AziStudioAccent.parseHex(rawPaletteId);
    final colors = isDark
        ? AziStudioColors.dark(accentPalette, customHexColor: customHex)
        : AziStudioColors.light(accentPalette, customHexColor: customHex);
    return AziStudioThemeData(
      colors: colors,
      typography: AziStudioTypography(colors),
      accentPalette: accentPalette,
      rawPaletteId: rawPaletteId ?? accentPalette.id,
    );
  }

  factory AziStudioThemeData.buildFromRaw({
    required bool isDark,
    required String rawPalette,
  }) {
    return AziStudioThemeData.build(
      isDark: isDark,
      accentPalette: AziStudioAccent.fromId(rawPalette),
      rawPaletteId: rawPalette,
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
        oldWidget.data.rawPaletteId != data.rawPaletteId;
  }
}
