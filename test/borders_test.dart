// Tempest Console
// FB Changed (20261213): tests for the bundled country boundary lines. They
// check the GeoJSON parser and prove the asset is present and readable.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/map/borders.dart';
import 'package:tempest_dashboard/data/map/borders.dart';

void main() {
  test('line and multi-line features become open paths', () {
    final lines = countryLinesFromGeoJson(<String, dynamic>{
      'type': 'FeatureCollection',
      'features': <dynamic>[
        <String, dynamic>{
          'type': 'Feature',
          'geometry': <String, dynamic>{
            'type': 'LineString',
            'coordinates': <dynamic>[
              <dynamic>[-100.0, 36.0],
              <dynamic>[-99.5, 36.2],
              <dynamic>[-99.0, 36.0],
            ],
          },
        },
        <String, dynamic>{
          'type': 'Feature',
          'geometry': <String, dynamic>{
            'type': 'MultiLineString',
            'coordinates': <dynamic>[
              <dynamic>[
                <dynamic>[-97.0, 35.0],
                <dynamic>[-96.0, 35.0],
              ],
              <dynamic>[
                <dynamic>[-95.0, 34.0],
                <dynamic>[-94.0, 34.0],
              ],
            ],
          },
        },
        // A point feature and a short line must be skipped.
        <String, dynamic>{
          'type': 'Feature',
          'geometry': <String, dynamic>{
            'type': 'Point',
            'coordinates': <dynamic>[-98.0, 35.0],
          },
        },
        <String, dynamic>{
          'type': 'Feature',
          'geometry': <String, dynamic>{
            'type': 'LineString',
            'coordinates': <dynamic>[
              <dynamic>[-98.0, 35.0],
            ],
          },
        },
      ],
    });
    expect(lines.length, 3);
    expect(lines.first.length, 3);
    expect(lines.first.first.latitude, 36.0);
    expect(lines.first.first.longitude, -100.0);
    expect(lines.last.length, 2);
  });

  test('bad input gives an empty list, not an error', () {
    expect(countryLinesFromGeoJson(null), isEmpty);
    expect(countryLinesFromGeoJson(<String, dynamic>{}), isEmpty);
    expect(
      countryLinesFromGeoJson(<String, dynamic>{'features': 'no'}),
      isEmpty,
    );
  });

  testWidgets('the app bundle serves the border files', (tester) async {
    // FB Changed (20261213): asset reads use the real bundle, so they must run
    // outside the fake async zone. Without this the read never completes.
    for (final name in <String>[
      CountryBorders.assetName,
      StateBorders.assetName,
    ]) {
      final text = await tester.runAsync(() => rootBundle.loadString(name));
      expect(text, isNotNull);
      expect(text!.length, greaterThan(100000));
    }
  });

  test('the bundled Natural Earth file is present and has lines', () {
    final file = File(CountryBorders.assetName);
    expect(file.existsSync(), isTrue);
    final decoded = jsonDecode(file.readAsStringSync());
    final lines = countryLinesFromGeoJson(decoded);
    expect(lines.length, greaterThan(100));
    expect(lines.first.length, greaterThanOrEqualTo(2));
  });
}
