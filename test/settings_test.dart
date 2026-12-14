// Tempest Console
// FB Changed (20261213): added tests for the new time formats, profile fields
// and the layout editor's save format.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_console/core/profile.dart';
import 'package:tempest_console/core/time_format.dart';
import 'package:tempest_console/ui/layout/layout_spec.dart';

void main() {
  test('clock follows the 24 or 12 hour choice', () {
    final time = DateTime(2026, 12, 13, 13, 5);
    expect(clock(time), '13:05');
    expect(clock(time, hour12: true), '1:05 PM');
    expect(clock(DateTime(2026, 12, 13, 0, 7), hour12: true), '12:07 AM');
    expect(clock(DateTime(2026, 12, 13, 12, 0), hour12: true), '12:00 PM');
  });

  test('date styles match the settings labels', () {
    final time = DateTime(2026, 12, 13);
    expect(dateLabel(time, 'iso'), '2026-12-13');
    expect(dateLabel(time, 'monthDay'), 'Dec 13, 2026');
    expect(dateLabel(time, 'dayMonth'), '13 Dec 2026');
    expect(dateLabel(time, 'weekday'), 'Sun 13 Dec');
  });

  test('an old profile keeps safe defaults for the new fields', () {
    final profile = Profile.fromJson(<String, dynamic>{
      'stationId': '134458',
      'units': <String, dynamic>{'temperature': 'fahrenheit'},
    });
    expect(profile.hour12, isFalse);
    expect(profile.dateStyle, 'weekday');
    expect(profile.loopMs, 900);
    expect(profile.radarSource, isEmpty);
  });

  test('new profile fields survive a JSON round trip', () {
    final profile = Profile()
      ..hour12 = true
      ..dateStyle = 'iso'
      ..loopMs = 1400
      ..radarSource = 'noaa_ktlx_loop'
      ..satelliteSource = 'gibs_goes_east';
    final copy = Profile.fromJson(
      jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>,
    );
    expect(copy.hour12, isTrue);
    expect(copy.dateStyle, 'iso');
    expect(copy.loopMs, 1400);
    expect(copy.radarSource, 'noaa_ktlx_loop');
    expect(copy.satelliteSource, 'gibs_goes_east');
  });

  test('an empty page has zero height', () {
    const grid = GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12);
    const page = PageSpec(
      id: 'blank',
      name: 'Blank',
      tiles: <TileSpec>[],
    );
    expect(pagePixelHeight(page, grid), 0);
  });

  test('a layout survives the editor save and load', () {
    final raw = jsonDecode(
      File('config/layouts/default.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final layout = LayoutSpec.fromJson(raw);
    final copy = LayoutSpec.fromJson(layout.toJson());
    expect(copy.id, layout.id);
    expect(copy.pages.length, layout.pages.length);
    expect(copy.pages.first.tiles.length, layout.pages.first.tiles.length);
    final pressure = copy.pages.first.tiles
        .firstWhere((tile) => tile.type == 'pressure');
    expect(pressure.optionString('style', 'line'), 'line');
  });
}
