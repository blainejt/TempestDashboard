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

  // FB Changed (20261220): the combined Sun and moon tile is retired. It stays
  // valid for old layouts and is dropped when the layout loads; the picker has
  // no entry.
  test('the retired combined Sun and moon tile is not in the picker', () {
    expect(tileTypeLabels.containsKey('astronomy'), isFalse);
    expect(tileTypes.contains('astronomy'), isTrue);
    final layout = LayoutSpec.fromJson(<String, dynamic>{
      'schema': 'tempest.layout/1',
      'id': 'old',
      'grid': <String, dynamic>{
        'columns': 12,
        'rowHeight': 82,
        'gap': 8,
        'padding': 12,
      },
      'pages': <dynamic>[
        <String, dynamic>{
          'id': 'main',
          'name': 'Main',
          'tiles': <dynamic>[
            <String, dynamic>{
              'id': 'old_sun_moon',
              'type': 'astronomy',
              'title': 'Sun and moon',
              'x': 0,
              'y': 0,
              'w': 4,
              'h': 2,
              'options': <String, dynamic>{},
            },
            <String, dynamic>{
              'id': 'sun',
              'type': 'sun',
              'title': 'Sun',
              'x': 4,
              'y': 0,
              'w': 4,
              'h': 2,
              'options': <String, dynamic>{},
            },
          ],
        },
      ],
    });
    expect(layout.pages.first.tiles.map((tile) => tile.id), <String>['sun']);
  });

  // FB Changed (20261221): the tile data picker is grouped and sorted. Every
  // picker label appears in exactly one group, the groups follow the agreed
  // order, and the labels inside each group are in alphabetical order.
  test('the tile picker groups and sorts every tile type', () {
    expect(
      tileTypeGroups.map((group) => group.title).toList(),
      <String>[
        'Tempest station data',
        '3rd party weather',
        'Outer space',
        'Dashboard tools',
      ],
    );
    final seen = <String>[];
    for (final group in tileTypeGroups) {
      final labels = group.types
          .map((type) => tileTypeLabels[type] ?? '')
          .toList();
      expect(labels.every((label) => label.isNotEmpty), isTrue);
      final sorted = List<String>.from(labels)..sort();
      expect(labels, sorted, reason: group.title);
      seen.addAll(group.types);
    }
    expect(seen.toSet().length, seen.length);
    expect(seen.toSet(), tileTypeLabels.keys.toSet());
    expect(
      tileTypeGroups.first.types,
      <String>[
        'forecast',
        'lightning',
        'pressure',
        'rain',
        'temperature',
        'wind',
      ],
    );
    expect(tileTypeGroups[1].types.first, 'air');
    // FB Changed (20261225): the Santa tracker tile joins the outer space
    // group. The old line is kept, commented, for history.
    // expect(tileTypeGroups[2].types, <String>['iss', 'moon', 'sun']);
    expect(tileTypeGroups[2].types, <String>['iss', 'moon', 'santa', 'sun']);
    expect(tileTypeGroups[3].types, <String>['clock', 'status', 'spacer']);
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

  // FB Changed (20261223): tile sizes can use half steps. An old layout with
  // whole numbers loads and measures as before. A half-step layout loads,
  // measures in pixels and saves as a normal layout file.
  test('half-step tile sizes load and keep old layouts the same', () {
    final oldRaw = _read('config/layouts/default.json');
    expect(validateLayout(oldRaw), isEmpty);
    final oldLayout = LayoutSpec.fromJson(oldRaw);
    final oldMain = oldLayout.pages.first;
    final oldTemp = oldMain.tiles.first;
    expect(oldTemp.x, 0);
    expect(oldTemp.y, 0);
    expect(oldTemp.w, 4);
    expect(oldTemp.h, 2);
    expect(pagePixelHeight(oldMain, oldLayout.grid), 1522);
    final oldPages = oldLayout.toJson()['pages'] as List<dynamic>;
    final oldTiles =
        (oldPages.first as Map<String, dynamic>)['tiles'] as List<dynamic>;
    final savedTemp = oldTiles.first as Map<String, dynamic>;
    expect(savedTemp['w'], isA<int>());
    expect(savedTemp['h'], isA<int>());

    final raw = <String, dynamic>{
      'schema': 'tempest.layout/1',
      'id': 'half',
      'name': 'Half',
      'grid': <String, dynamic>{
        'columns': 12,
        'rowHeight': 82,
        'gap': 8,
        'padding': 12,
      },
      'pages': <dynamic>[
        <String, dynamic>{
          'id': 'main',
          'name': 'Main',
          'tiles': <dynamic>[
            <String, dynamic>{
              'id': 'temperature',
              'type': 'temperature',
              'title': 'Temperature',
              'x': 0.5,
              'y': 0.5,
              'w': 2.5,
              'h': 1.5,
              'options': <String, dynamic>{},
            },
          ],
        },
      ],
    };
    expect(validateLayout(raw), isEmpty);
    final layout = LayoutSpec.fromJson(raw);
    final tile = layout.pages.first.tiles.single;
    expect(tile.x, 0.5);
    expect(tile.y, 0.5);
    expect(tile.w, 2.5);
    expect(tile.h, 1.5);
    expect(pagePixelHeight(layout.pages.first, layout.grid), 172);
    final copy = LayoutSpec.fromJson(layout.toJson());
    expect(copy.pages.first.tiles.single.x, 0.5);
    expect(copy.pages.first.tiles.single.y, 0.5);
    expect(copy.pages.first.tiles.single.w, 2.5);
    expect(copy.pages.first.tiles.single.h, 1.5);
  });

  // FB Changed (20261223): a value that is not a whole or half step is
  // rejected, so a broken layout file gives a clear error.
  test('a tile size that is not a half step is rejected', () {
    Map<String, dynamic> layoutWith(Object? w, Object? h) {
      return <String, dynamic>{
        'schema': 'tempest.layout/1',
        'id': 'bad',
        'grid': <String, dynamic>{
          'columns': 12,
          'rowHeight': 82,
          'gap': 8,
          'padding': 12,
        },
        'pages': <dynamic>[
          <String, dynamic>{
            'id': 'main',
            'name': 'Main',
            'tiles': <dynamic>[
              <String, dynamic>{
                'id': 'temperature',
                'type': 'temperature',
                'title': 'Temperature',
                'x': 0,
                'y': 0,
                'w': w,
                'h': h,
                'options': <String, dynamic>{},
              },
            ],
          },
        ],
      };
    }

    expect(validateLayout(layoutWith(2.25, 2)), isNotEmpty);
    expect(validateLayout(layoutWith(2, 1.3)), isNotEmpty);
    expect(validateLayout(layoutWith(0, 2)), isNotEmpty);
    expect(validateLayout(layoutWith(2, '2')), isNotEmpty);
    // FB Changed (20261223): the smallest tile is still one cell, so 0.5 is
    // rejected and 1.5 is a valid half step. The old line is kept, commented,
    // for history.
    // expect(validateLayout(layoutWith(0.5, 0.5)), isEmpty);
    expect(validateLayout(layoutWith(0.5, 2)), isNotEmpty);
    expect(validateLayout(layoutWith(1, 1.5)), isEmpty);
  });
}
