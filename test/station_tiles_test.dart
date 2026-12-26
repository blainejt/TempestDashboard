// Tempest Dashboard
// FB Changed (20261222): the Tempest station data tiles say they need a
// Tempest station when no station number and token are set. With a station
// set but no data yet they keep their waiting text. No network is used.

import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

// FB Changed (20261222): the message the six station data tiles show when no
// Tempest station is set.
const String _needsStation = 'Needs a Tempest station';

// FB Changed (20261222): the tile types in the Tempest station data group.
const List<String> _stationTiles = <String>[
  'temperature',
  'wind',
  'rain',
  'pressure',
  'lightning',
  'forecast',
];

void main() {
  // FB Changed (20261222): shows one tile in a fixed box, so every tile can be
  // checked for its message and for an overflow.
  Future<void> pumpTile(
    WidgetTester tester,
    AppController controller,
    String type,
  ) async {
    final tile = TileSpec(
      id: type,
      type: type,
      title: type,
      x: 0,
      y: 0,
      w: 3,
      h: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              height: 200,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  // FB Changed (20261222): a location alone, a token alone or a station number
  // alone does not count as a station. All six tiles must say what they need.
  testWidgets('the station data tiles say they need a Tempest station', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_station_msg');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    // A saved latitude and longitude serves the location tiles, not these.
    controller.profile
      ..latitude = 40.0
      ..longitude = -75.0;
    for (final type in _stationTiles) {
      await pumpTile(tester, controller, type);
      expect(tester.takeException(), isNull, reason: type);
      expect(find.text(_needsStation), findsOneWidget, reason: type);
    }
    // FB Changed (20261226): with the station source rule, a saved token or a
    // saved station number binds the legacy station runtime, so the tile shows
    // its waiting text instead of the needs-a-station message. The old lines
    // are kept, commented, for history.
    // // A token alone is not enough.
    // controller.token = 'test-token';
    // await pumpTile(tester, controller, 'temperature');
    // expect(find.text(_needsStation), findsOneWidget);
    controller.token = 'test-token';
    await pumpTile(tester, controller, 'temperature');
    expect(find.text('No observation yet'), findsOneWidget);
    // FB Changed (20261226): a station number alone binds the legacy runtime
    // too. The old expectation is kept, commented, for history.
    // // A station number alone is not enough either.
    // controller.token = null;
    // controller.profile.stationId = '123';
    // await pumpTile(tester, controller, 'temperature');
    // expect(find.text(_needsStation), findsOneWidget);
    controller.token = null;
    controller.profile.stationId = '123';
    await pumpTile(tester, controller, 'temperature');
    expect(find.text('No observation yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261222): with a station number and token saved, the tiles
  // keep their earlier waiting text and placeholder layout until data arrives.
  testWidgets('a set station keeps the waiting text before its data arrives', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_station_wait',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.token = 'test-token';
    controller.profile.stationId = '123';
    const waiting = <String, String>{
      'temperature': 'No observation yet',
      'wind': 'No wind data yet',
      'pressure': 'No pressure yet',
      'forecast': 'Forecast not loaded',
    };
    for (final entry in waiting.entries) {
      await pumpTile(tester, controller, entry.key);
      expect(tester.takeException(), isNull, reason: entry.key);
      expect(find.text(entry.value), findsOneWidget, reason: entry.key);
      expect(find.text(_needsStation), findsNothing, reason: entry.key);
    }
    // The rain tile shows its placeholder layout, not the station message.
    await pumpTile(tester, controller, 'rain');
    expect(tester.takeException(), isNull);
    expect(find.text(_needsStation), findsNothing);
    expect(find.byKey(const ValueKey('rain-gauge')), findsOneWidget);
    // The lightning tile shows its placeholder layout too.
    await pumpTile(tester, controller, 'lightning');
    expect(tester.takeException(), isNull);
    expect(find.text(_needsStation), findsNothing);
    expect(find.byKey(const ValueKey('lightning-icon')), findsOneWidget);
    // Unmount the tiles, so the rain and lightning animations stop.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
