// Tempest Console
// FB Changed (20261212): created this file. It turns a theme JSON file into
// colours and type sizes. Themes carry tokens only, never code.

import 'dart:ui';

import '../../core/json_read.dart';
import '../../core/validate.dart';

class ThemeSpec {
  const ThemeSpec({
    required this.id,
    required this.name,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.text,
    required this.textDim,
    required this.accent,
    required this.accentAlt,
    required this.warning,
    required this.danger,
    required this.grid,
    required this.radius,
    required this.titleSize,
    required this.valueSize,
    required this.letterSpacing,
    required this.glow,
    required this.tileOverrides,
  });

  final String id;
  final String name;
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color text;
  final Color textDim;
  final Color accent;
  final Color accentAlt;
  final Color warning;
  final Color danger;
  final Color grid;
  final double radius;
  final double titleSize;
  final double valueSize;
  final double letterSpacing;
  final double glow;
  final Map<String, Map<String, dynamic>> tileOverrides;

  // FB Changed (20261212): added copyWith so an imported theme can get a new
  // id without rebuilding every field by hand.
  ThemeSpec copyWith({String? id, String? name}) {
    return ThemeSpec(
      id: id ?? this.id,
      name: name ?? this.name,
      background: background,
      surface: surface,
      surfaceAlt: surfaceAlt,
      text: text,
      textDim: textDim,
      accent: accent,
      accentAlt: accentAlt,
      warning: warning,
      danger: danger,
      grid: grid,
      radius: radius,
      titleSize: titleSize,
      valueSize: valueSize,
      letterSpacing: letterSpacing,
      glow: glow,
      tileOverrides: tileOverrides,
    );
  }

  Color colorFor(String tileType, String token, Color fallback) {
    final override = tileOverrides[tileType];
    if (override == null) {
      return fallback;
    }
    final value = override[token];
    return value is String ? parseColor(value) ?? fallback : fallback;
  }

  double sizeFor(String tileType, String token, double fallback) {
    final override = tileOverrides[tileType];
    if (override == null) {
      return fallback;
    }
    final value = override[token];
    return value is num ? value.toDouble() : fallback;
  }

  static Color? parseColor(String value) {
    final text = value.replaceFirst('#', '');
    if (text.length != 6) {
      return null;
    }
    final number = int.tryParse(text, radix: 16);
    if (number == null) {
      return null;
    }
    return Color(0xFF000000 | number);
  }

  static ThemeSpec fromJson(Map<String, dynamic> json) {
    final errors = validateTheme(json);
    if (errors.isNotEmpty) {
      throw FormatException(errors.join('; '));
    }
    final read = JsonRead(json, 'theme');
    final tokens = JsonRead(read.requireMap('tokens'), 'tokens');
    Color colour(String key, String fallback) =>
        parseColor(tokens.stringOr(key, fallback)) ?? const Color(0xFF000000);
    final overridesRaw = json['tiles'];
    final overrides = <String, Map<String, dynamic>>{};
    if (overridesRaw is Map<String, dynamic>) {
      for (final entry in overridesRaw.entries) {
        if (entry.value is Map<String, dynamic>) {
          overrides[entry.key] = entry.value as Map<String, dynamic>;
        }
      }
    }
    return ThemeSpec(
      id: read.requireString('id'),
      name: read.stringOr('name', read.requireString('id')),
      background: colour('background', '#050b12'),
      surface: colour('surface', '#0b1826'),
      surfaceAlt: colour('surfaceAlt', '#122437'),
      text: colour('text', '#e6f1ff'),
      textDim: colour('textDim', '#8aa4bd'),
      accent: colour('accent', '#36c5f0'),
      accentAlt: colour('accentAlt', '#7ef0c0'),
      warning: colour('warning', '#ffb347'),
      danger: colour('danger', '#ff5a5a'),
      grid: colour('grid', '#1c3047'),
      radius: tokens.doubleOr('radius', 10),
      titleSize: tokens.doubleOr('titleSize', 13),
      valueSize: tokens.doubleOr('valueSize', 44),
      letterSpacing: tokens.doubleOr('letterSpacing', 1.0),
      glow: tokens.doubleOr('glow', 0),
      tileOverrides: overrides,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schema': 'tempest.theme/1',
        'id': id,
        'name': name,
        'tokens': <String, dynamic>{
          'background': _hex(background),
          'surface': _hex(surface),
          'surfaceAlt': _hex(surfaceAlt),
          'text': _hex(text),
          'textDim': _hex(textDim),
          'accent': _hex(accent),
          'accentAlt': _hex(accentAlt),
          'warning': _hex(warning),
          'danger': _hex(danger),
          'grid': _hex(grid),
          'radius': radius,
          'titleSize': titleSize,
          'valueSize': valueSize,
          'letterSpacing': letterSpacing,
          'glow': glow,
        },
        'tiles': tileOverrides,
      };

  static String _hex(Color colour) {
    final value = colour.toARGB32() & 0xFFFFFF;
    return '#${value.toRadixString(16).padLeft(6, '0')}';
  }
}
