// Tempest Console
// FB Changed (20261212): added tests that every built-in config file parses.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/validate.dart';
import 'package:tempest_dashboard/core/validate.dart';
// import 'package:tempest_console/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// import 'package:tempest_console/ui/theme/theme_spec.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';

Map<String, dynamic> _read(String path) {
  final decoded = jsonDecode(File(path).readAsStringSync());
  return decoded as Map<String, dynamic>;
}

void main() {
  test('default layout validates and parses', () {
    final json = _read('config/layouts/default.json');
    expect(validateLayout(json), isEmpty);
    final layout = LayoutSpec.fromJson(json);
    // FB Changed (20261213): the default layout now has Main, Storms and Sky.
    expect(layout.pages.length, 3);
    expect(layout.pages.first.tiles, isNotEmpty);
    expect(layout.pages.last.tiles.any((tile) => tile.type == 'moon'), isTrue);
    // FB Changed (20261214): the UV tile is retired. Its data lives in the
    // sun tile, so no built-in page offers a UV tile.
    expect(
      layout.pages.expand((page) => page.tiles).any(
        (tile) => tile.type == 'uv',
      ),
      isFalse,
    );
    // FB Changed (20261214): the Now tile is retired. The temperature and
    // wind tiles show the same data, so no built-in page offers it.
    expect(
      layout.pages.expand((page) => page.tiles).any(
        (tile) => tile.type == 'current',
      ),
      isFalse,
    );
  });

  // FB Changed (20261215): the default Main page lists and shows its tiles in
  // the owner's chosen order, from temperature to sources. The test checks the
  // list order, the grid reading order (top to bottom, left to right), the
  // grid width and that no two tiles overlap.
  test('the default layout Main page tiles keep the owner order', () {
    final layout = LayoutSpec.fromJson(_read('config/layouts/default.json'));
    final tiles = layout.pages.first.tiles;
    expect(
      tiles.map((tile) => tile.type).toList(),
      <String>[
        'temperature',
        'wind',
        'pressure',
        'rain',
        'sun',
        'moon',
        'lightning',
        'forecast',
        'alerts',
        'radar',
        'localRadar',
        'satellite',
        'cyclone',
        'air',
        'clock',
        'status',
      ],
    );
    final byGrid = List<TileSpec>.from(tiles)
      ..sort((a, b) {
        final row = a.y.compareTo(b.y);
        return row != 0 ? row : a.x.compareTo(b.x);
      });
    expect(
      byGrid.map((tile) => tile.id).toList(),
      tiles.map((tile) => tile.id).toList(),
    );
    final columns = layout.grid.columns;
    for (var i = 0; i < tiles.length; i++) {
      final a = tiles[i];
      expect(a.x + a.w, lessThanOrEqualTo(columns), reason: a.id);
      for (var j = i + 1; j < tiles.length; j++) {
        final b = tiles[j];
        final apart =
            a.x + a.w <= b.x ||
            b.x + b.w <= a.x ||
            a.y + a.h <= b.y ||
            b.y + b.h <= a.y;
        expect(apart, isTrue, reason: '${a.id} overlaps ${b.id}');
      }
    }
  });

  // FB Changed (20261214): the Now tile is retired and must not be offered in
  // the editor. The type stays valid only for an old saved layout.
  test('the retired Now tile is not in the picker', () {
    expect(tileTypeLabels.containsKey('current'), isFalse);
    expect(tileTypes.contains('current'), isTrue);
  });

  test('minimal layout validates', () {
    final json = _read('config/layouts/minimal.json');
    expect(validateLayout(json), isEmpty);
    expect(LayoutSpec.fromJson(json).pages.first.tiles.length, greaterThan(3));
  });

  test('all themes validate', () {
    for (final path in <String>[
      'config/themes/cockpit.json',
      'config/themes/broadcast.json',
      'config/themes/minimal.json',
    ]) {
      final json = _read(path);
      expect(validateTheme(json), isEmpty, reason: path);
      final theme = ThemeSpec.fromJson(json);
      expect(theme.accent, isNot(equals(theme.background)));
    }
  });

  test('a duplicate tile id is rejected', () {
    final json = _read('config/layouts/default.json');
    final pages = json['pages'] as List<dynamic>;
    final first = pages.first as Map<String, dynamic>;
    final tiles = first['tiles'] as List<dynamic>;
    (tiles[1] as Map<String, dynamic>)['id'] =
        (tiles[0] as Map<String, dynamic>)['id'];
    expect(validateLayout(json), isNotEmpty);
  });

  test('an unknown tile type is rejected', () {
    final json = _read('config/layouts/default.json');
    final pages = json['pages'] as List<dynamic>;
    final tiles = (pages.first as Map<String, dynamic>)['tiles'] as List<dynamic>;
    (tiles.first as Map<String, dynamic>)['type'] = 'laser';
    expect(validateLayout(json), isNotEmpty);
  });

  test('a broken theme colour is rejected', () {
    final json = _read('config/themes/cockpit.json');
    (json['tokens'] as Map<String, dynamic>)['accent'] = 'blue';
    expect(validateTheme(json), isNotEmpty);
  });
}
