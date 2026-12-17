import 'package:material_ui/material_ui.dart';

enum AziAccentPalette {
  platinum(
    id: 'platinum',
    label: 'Платина',
    darkPrimary: Color(0xFFE8E6E1),
    darkOnPrimary: Color(0xFF101014),
    darkContainer: Color(0xFF282830),
    lightPrimary: Color(0xFF1C1C22),
    lightOnPrimary: Color(0xFFF7F6F3),
    lightContainer: Color(0xFFE3E1DA),
  ),
  champagne(
    id: 'champagne',
    label: 'Шампань',
    darkPrimary: Color(0xFFE5C384),
    darkOnPrimary: Color(0xFF1E1608),
    darkContainer: Color(0xFF3A3020),
    lightPrimary: Color(0xFF8C6623),
    lightOnPrimary: Color(0xFFFFFFFF),
    lightContainer: Color(0xFFF2E2C4),
  ),
  crimson(
    id: 'crimson',
    label: 'Кармин',
    darkPrimary: Color(0xFFE57B84),
    darkOnPrimary: Color(0xFF26080D),
    darkContainer: Color(0xFF3D1D22),
    lightPrimary: Color(0xFFA62936),
    lightOnPrimary: Color(0xFFFFFFFF),
    lightContainer: Color(0xFFF7D9DC),
  ),
  cobalt(
    id: 'cobalt',
    label: 'Кобальт',
    darkPrimary: Color(0xFF84AEFF),
    darkOnPrimary: Color(0xFF071633),
    darkContainer: Color(0xFF1B2B4A),
    lightPrimary: Color(0xFF2255B2),
    lightOnPrimary: Color(0xFFFFFFFF),
    lightContainer: Color(0xFFD9E5FA),
  ),
  emerald(
    id: 'emerald',
    label: 'Изумруд',
    darkPrimary: Color(0xFF72CFA6),
    darkOnPrimary: Color(0xFF062116),
    darkContainer: Color(0xFF183629),
    lightPrimary: Color(0xFF1D7854),
    lightOnPrimary: Color(0xFFFFFFFF),
    lightContainer: Color(0xFFD3EFE2),
  );

  const AziAccentPalette({
    required this.id,
    required this.label,
    required this.darkPrimary,
    required this.darkOnPrimary,
    required this.darkContainer,
    required this.lightPrimary,
    required this.lightOnPrimary,
    required this.lightContainer,
  });

  final String id;
  final String label;
  final Color darkPrimary;
  final Color darkOnPrimary;
  final Color darkContainer;
  final Color lightPrimary;
  final Color lightOnPrimary;
  final Color lightContainer;

  static AziAccentPalette fromId(String? id) {
    final normalized = id?.trim().toLowerCase();
    for (final item in values) {
      if (item.id == normalized) return item;
    }
    return AziAccentPalette.platinum;
  }
}

class AziColors {
  AziColors._();

  // Dark Architectural Base
  static const Color obsidianBackground = Color(0xFF0B0B0E);
  static const Color obsidianSurface = Color(0xFF131318);
  static const Color obsidianSurfaceContainer = Color(0xFF1B1B22);
  static const Color obsidianSurfaceContainerHigh = Color(0xFF24242D);
  static const Color warmIvory = Color(0xFFF4F2EE);
  static const Color mutedSlate = Color(0xFF9A96A3);
  static const Color darkOutline = Color(0xFF2D2D38);
  static const Color darkError = Color(0xFFFF7A7A);
  static const Color darkOnError = Color(0xFF2D0606);

  // Light Architectural Base
  static const Color alabasterBackground = Color(0xFFF6F5F1);
  static const Color alabasterSurface = Color(0xFFFFFFFF);
  static const Color alabasterSurfaceContainer = Color(0xFFECEAE3);
  static const Color alabasterSurfaceContainerHigh = Color(0xFFE2DFD6);
  static const Color obsidianInk = Color(0xFF141418);
  static const Color warmGraphite = Color(0xFF63606B);
  static const Color lightOutline = Color(0xFFD5D1C7);
  static const Color lightError = Color(0xFFBA1A1A);
  static const Color lightOnError = Color(0xFFFFFFFF);
}

class AziTheme {
  AziTheme._();

  static ColorScheme _darkScheme(AziAccentPalette palette) => ColorScheme(
        brightness: Brightness.dark,
        primary: palette.darkPrimary,
        onPrimary: palette.darkOnPrimary,
        primaryContainer: palette.darkContainer,
        onPrimaryContainer: palette.darkPrimary,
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
        surfaceContainerHighest: const Color(0xFF2E2E3A),
        onSurfaceVariant: AziColors.mutedSlate,
        outline: AziColors.darkOutline,
        outlineVariant: AziColors.darkOutline,
        error: AziColors.darkError,
        onError: AziColors.darkOnError,
      );

  static ColorScheme _lightScheme(AziAccentPalette palette) => ColorScheme(
        brightness: Brightness.light,
        primary: palette.lightPrimary,
        onPrimary: palette.lightOnPrimary,
        primaryContainer: palette.lightContainer,
        onPrimaryContainer: palette.lightPrimary,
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
        surfaceContainerHighest: const Color(0xFFD7D4CA),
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

  static ThemeData dark([
    AziAccentPalette palette = AziAccentPalette.platinum,
  ]) =>
      _themeFromScheme(_darkScheme(palette));

  static ThemeData light([
    AziAccentPalette palette = AziAccentPalette.platinum,
  ]) =>
      _themeFromScheme(_lightScheme(palette));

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
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelMedium?.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          );
        }),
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
