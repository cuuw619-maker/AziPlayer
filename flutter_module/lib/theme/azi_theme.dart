import 'package:material_ui/material_ui.dart';

class AziColors {
  AziColors._();

  // Dark Palette (Default) - Obsidian Velvet & Champagne Gold
  static const Color obsidianBackground = Color(0xFF0B0B0E);
  static const Color obsidianSurface = Color(0xFF131318);
  static const Color obsidianSurfaceContainer = Color(0xFF1C1C24);
  static const Color obsidianSurfaceContainerHigh = Color(0xFF252530);
  static const Color champagneGold = Color(0xFFE5C384);
  static const Color champagneGoldMuted = Color(0xFF3A3020);
  static const Color champagneOnGold = Color(0xFF1E1608);
  static const Color warmIvory = Color(0xFFF4F2EE);
  static const Color mutedSlate = Color(0xFF9B96A4);
  static const Color darkOutline = Color(0xFF2E2E3A);
  static const Color darkError = Color(0xFFFF7A7A);
  static const Color darkOnError = Color(0xFF2D0606);

  // Light Palette - Warm Alabaster & Deep Bronze Gold
  static const Color alabasterBackground = Color(0xFFF7F5F0);
  static const Color alabasterSurface = Color(0xFFFFFFFF);
  static const Color alabasterSurfaceContainer = Color(0xFFECE8DF);
  static const Color alabasterSurfaceContainerHigh = Color(0xFFE2DDD1);
  static const Color deepBronzeGold = Color(0xFF8C6623);
  static const Color deepBronzeContainer = Color(0xFFF2E2C4);
  static const Color lightOnGold = Color(0xFFFFFFFF);
  static const Color obsidianInk = Color(0xFF141418);
  static const Color warmGraphite = Color(0xFF64606A);
  static const Color lightOutline = Color(0xFFD6D0C4);
  static const Color lightError = Color(0xFFBA1A1A);
  static const Color lightOnError = Color(0xFFFFFFFF);
}

class AziTheme {
  AziTheme._();

  static const ColorScheme _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AziColors.champagneGold,
    onPrimary: AziColors.champagneOnGold,
    primaryContainer: AziColors.champagneGoldMuted,
    onPrimaryContainer: AziColors.champagneGold,
    secondary: AziColors.warmIvory,
    onSecondary: AziColors.obsidianBackground,
    secondaryContainer: AziColors.obsidianSurfaceContainerHigh,
    onSecondaryContainer: AziColors.warmIvory,
    surface: AziColors.obsidianSurface,
    onSurface: AziColors.warmIvory,
    surfaceContainerLowest: AziColors.obsidianBackground,
    surfaceContainerLow: AziColors.obsidianSurface,
    surfaceContainer: AziColors.obsidianSurfaceContainer,
    surfaceContainerHigh: AziColors.obsidianSurfaceContainerHigh,
    surfaceContainerHighest: Color(0xFF2E2E3B),
    onSurfaceVariant: AziColors.mutedSlate,
    outline: AziColors.darkOutline,
    outlineVariant: AziColors.darkOutline,
    error: AziColors.darkError,
    onError: AziColors.darkOnError,
  );

  static const ColorScheme _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: AziColors.deepBronzeGold,
    onPrimary: AziColors.lightOnGold,
    primaryContainer: AziColors.deepBronzeContainer,
    onPrimaryContainer: AziColors.obsidianInk,
    secondary: AziColors.obsidianInk,
    onSecondary: AziColors.alabasterSurface,
    secondaryContainer: AziColors.alabasterSurfaceContainerHigh,
    onSecondaryContainer: AziColors.obsidianInk,
    surface: AziColors.alabasterSurface,
    onSurface: AziColors.obsidianInk,
    surfaceContainerLowest: AziColors.alabasterBackground,
    surfaceContainerLow: AziColors.alabasterSurface,
    surfaceContainer: AziColors.alabasterSurfaceContainer,
    surfaceContainerHigh: AziColors.alabasterSurfaceContainerHigh,
    surfaceContainerHighest: Color(0xFFD7D1C3),
    onSurfaceVariant: AziColors.warmGraphite,
    outline: AziColors.lightOutline,
    outlineVariant: AziColors.lightOutline,
    error: AziColors.lightError,
    onError: AziColors.lightOnError,
  );

  static TextTheme _buildTextTheme(ColorScheme scheme) {
    return TextTheme(
      displaySmall: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 32,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        color: scheme.onSurface,
      ),
      headlineMedium: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: scheme.onSurface,
      ),
      headlineSmall: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 22,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        color: scheme.onSurface,
      ),
      titleLarge: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 20,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: scheme.onSurface,
      ),
      titleMedium: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
      bodyLarge: TextStyle(
        fontFamily: 'Inter',
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: scheme.onSurface,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'Inter',
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: scheme.onSurfaceVariant,
      ),
      bodySmall: TextStyle(
        fontFamily: 'Inter',
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: scheme.onSurfaceVariant,
      ),
      labelLarge: TextStyle(
        fontFamily: 'Inter',
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        color: scheme.onSurface,
      ),
      labelMedium: TextStyle(
        fontFamily: 'Inter',
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: scheme.onSurfaceVariant,
      ),
    );
  }

  static ThemeData dark() => _themeFromScheme(_darkScheme);
  static ThemeData light() => _themeFromScheme(_lightScheme);

  static ThemeData _themeFromScheme(ColorScheme scheme) {
    final textTheme = _buildTextTheme(scheme);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surfaceContainerLowest,
      fontFamily: 'Inter',
      textTheme: textTheme,
      splashFactory: InkSparkle.splashFactory,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: const StadiumBorder(),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: const StadiumBorder(),
          side: BorderSide(color: scheme.outline),
          textStyle: textTheme.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
        ),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.surfaceContainerHigh,
        thumbColor: scheme.primary,
        overlayColor: scheme.primary.withValues(alpha: 0.16),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
    );
  }
}
