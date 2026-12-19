import 'package:flutter/widgets.dart';

/// Pure WidgetsApp accent palette descriptor (7 cohesive muted studio presets).
/// Custom muted `#RRGGBB` colors are selected via the 8th pencil swatch.
enum AziAccentPalette {
  platinum(
    id: 'platinum',
    label: 'Платина',
    darkAccent: Color(0xFFD9D8D3),
    darkOnAccent: Color(0xFF101114),
    lightAccent: Color(0xFF3E414A),
    lightOnAccent: Color(0xFFF6F5F1),
  ),
  champagne(
    id: 'champagne',
    label: 'Шампань',
    darkAccent: Color(0xFFD6BE96),
    darkOnAccent: Color(0xFF18140E),
    lightAccent: Color(0xFF8A6F46),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  rosewood(
    id: 'rosewood',
    label: 'Пыльная роза',
    darkAccent: Color(0xFFD49EA4),
    darkOnAccent: Color(0xFF1C1012),
    lightAccent: Color(0xFF8C535A),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  indigo(
    id: 'indigo',
    label: 'Дымчатый индиго',
    darkAccent: Color(0xFFA9A6D4),
    darkOnAccent: Color(0xFF11101E),
    lightAccent: Color(0xFF56528A),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  slate(
    id: 'slate',
    label: 'Грифельный',
    darkAccent: Color(0xFF9BB4CC),
    darkOnAccent: Color(0xFF0D141C),
    lightAccent: Color(0xFF47637D),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  sage(
    id: 'sage',
    label: 'Шалфей',
    darkAccent: Color(0xFFA3BDA8),
    darkOnAccent: Color(0xFF0E1710),
    lightAccent: Color(0xFF4B6B52),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  emerald(
    id: 'emerald',
    label: 'Мягкий изумруд',
    darkAccent: Color(0xFF8CC2B4),
    darkOnAccent: Color(0xFF0C1815),
    lightAccent: Color(0xFF396E61),
    lightOnAccent: Color(0xFFFFFFFF),
  );

  const AziAccentPalette({
    required this.id,
    required this.label,
    required this.darkAccent,
    required this.darkOnAccent,
    required this.lightAccent,
    required this.lightOnAccent,
  });

  final String id;
  final String label;
  final Color darkAccent;
  final Color darkOnAccent;
  final Color lightAccent;
  final Color lightOnAccent;

  static AziAccentPalette fromId(String? raw) {
    final norm = raw?.trim().toLowerCase();
    for (final p in values) {
      if (p.id == norm) return p;
    }
    switch (norm) {
      case 'amber':
        return AziAccentPalette.champagne;
      case 'crimson':
      case 'fuchsia':
        return AziAccentPalette.rosewood;
      case 'lavender':
      case 'plum':
        return AziAccentPalette.indigo;
      case 'cobalt':
      case 'azure':
      case 'graphite':
        return AziAccentPalette.slate;
      case 'mint':
        return AziAccentPalette.emerald;
      default:
        return AziAccentPalette.platinum;
    }
  }
}
