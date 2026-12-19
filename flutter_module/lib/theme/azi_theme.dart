import 'package:flutter/widgets.dart';

/// Pure WidgetsApp accent palette descriptor (zero material_ui dependency).
enum AziAccentPalette {
  platinum(
    id: 'platinum',
    label: 'Платина',
    darkAccent: Color(0xFFF3F1EC),
    darkOnAccent: Color(0xFF0A0A0D),
    lightAccent: Color(0xFF141519),
    lightOnAccent: Color(0xFFF6F5F1),
  ),
  champagne(
    id: 'champagne',
    label: 'Шампань',
    darkAccent: Color(0xFFE9C783),
    darkOnAccent: Color(0xFF161108),
    lightAccent: Color(0xFF8C621D),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  amber(
    id: 'amber',
    label: 'Янтарь',
    darkAccent: Color(0xFFFFA85C),
    darkOnAccent: Color(0xFF1C0E03),
    lightAccent: Color(0xFFC25E0C),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  crimson(
    id: 'crimson',
    label: 'Кармин',
    darkAccent: Color(0xFFFA586A),
    darkOnAccent: Color(0xFFFFFFFF),
    lightAccent: Color(0xFFD9263F),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  fuchsia(
    id: 'fuchsia',
    label: 'Фуксия',
    darkAccent: Color(0xFFF266C8),
    darkOnAccent: Color(0xFF1D0417),
    lightAccent: Color(0xFFB3248B),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  lavender(
    id: 'lavender',
    label: 'Лаванда',
    darkAccent: Color(0xFFB294FF),
    darkOnAccent: Color(0xFF120829),
    lightAccent: Color(0xFF5E3BC2),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  cobalt(
    id: 'cobalt',
    label: 'Кобальт',
    darkAccent: Color(0xFF6BA8FF),
    darkOnAccent: Color(0xFF071329),
    lightAccent: Color(0xFF1F52B3),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  azure(
    id: 'azure',
    label: 'Лазурь',
    darkAccent: Color(0xFF56D2F5),
    darkOnAccent: Color(0xFF041A24),
    lightAccent: Color(0xFF0F7494),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  emerald(
    id: 'emerald',
    label: 'Изумруд',
    darkAccent: Color(0xFF5AD9A4),
    darkOnAccent: Color(0xFF061B12),
    lightAccent: Color(0xFF19754F),
    lightOnAccent: Color(0xFFFFFFFF),
  ),
  mint(
    id: 'mint',
    label: 'Мята',
    darkAccent: Color(0xFF6FF2DC),
    darkOnAccent: Color(0xFF041F1A),
    lightAccent: Color(0xFF0D7A69),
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
    return AziAccentPalette.platinum;
  }
}
