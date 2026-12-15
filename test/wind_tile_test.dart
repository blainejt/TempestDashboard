// Tempest Console
// FB Changed (20261214): the wind tile now shows today's highest gust from the
// official station statistics. This test renders the tile and checks the line.

import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/paths.dart';
import 'package:tempest_dashboard/core/paths.dart';
// import 'package:tempest_console/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// import 'package:tempest_console/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// import 'package:tempest_console/ui/tiles/tiles.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

void main() {
  testWidgets('the wind tile shows the highest gust today', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_wind_tile');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    const tile = TileSpec(
      id: 'wind',
      type: 'wind',
      title: 'Wind',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );

    controller.observation = Observation(
      time: DateTime.now().toUtc(),
      windLull: 0,
      windAvg: 0,
      windGust: 0,
      windDirection: 0,
      pressure: 1013,
      temperature: 5,
      humidity: 80,
      illuminance: 0,
      uv: 0,
      solarRadiation: 0,
      rainAccumulated: 0,
      precipType: 0,
      strikeDistance: 0,
      strikeCount: 0,
      battery: 2.6,
      reportIntervalMinutes: 1,
      dayRain: 0,
      rainFinal: null,
      dayRainFinal: 0,
    );
    // 4.78 m/s is the live daily row value from the station statistics.
    controller.lightningStats = const LightningStats(windGustToday: 4.78);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              height: 170,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    final units = controller.profile.units;
    expect(find.text('Max gust ${units.windLabel(4.78)}'), findsOneWidget);

    // A missing daily row says a dash, never a made up zero.
    controller.lightningStats = null;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              height: 170,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Max gust —'), findsOneWidget);

    // Stop the sock animation so the test leaves no ticker behind.
    await tester.pumpWidget(const SizedBox());
  });
}
