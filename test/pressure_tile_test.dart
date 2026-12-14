// Tempest Console
// FB Changed (20261214): the pressure tile shows the chosen unit and prints a
// scale on the gauge and the line graph. This test renders both styles, so a
// bad painter or a clipped scale fails here.

import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_console/core/paths.dart';
import 'package:tempest_console/data/weatherflow/models.dart';
import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_console/ui/layout/layout_spec.dart';
import 'package:tempest_console/ui/tiles/tiles.dart';

void main() {
  testWidgets('the pressure tile shows its unit in both styles', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_pressure');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final now = DateTime.now().toUtc();
    controller.observation = Observation(
      time: now,
      windLull: 0,
      windAvg: 0,
      windGust: 0,
      windDirection: 0,
      pressure: 1013.2,
      temperature: 5,
      humidity: 60,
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
    // A three hour history gives the line graph and the trend real data.
    controller.pressureHistory
      ..clear()
      ..addAll(<PressurePoint>[
        // Oldest first, then a steady rise of 1.5 mbar over three hours.
        for (var i = 6; i >= 0; i--)
          PressurePoint(
            now.subtract(Duration(minutes: i * 30)),
            1011.6 + (6 - i) * 0.25,
          ),
      ]);
    const gaugeTile = TileSpec(
      id: 'pressure-gauge',
      type: 'pressure',
      title: 'Pressure',
      x: 0,
      y: 0,
      w: 3,
      h: 2,
      options: <String, dynamic>{'style': 'gauge', 'pressureUnit': 'inhg'},
    );
    const lineTile = TileSpec(
      id: 'pressure-line',
      type: 'pressure',
      title: 'Pressure',
      x: 0,
      y: 0,
      w: 3,
      h: 2,
      options: <String, dynamic>{'style': 'line', 'pressureUnit': 'mmhg'},
    );

    Future<void> show(TileSpec tile) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 250,
                height: 170,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await show(gaugeTile);
    expect(tester.takeException(), isNull);
    // 1013.2 mbar is 29.92 inches of mercury.
    expect(find.text('29.92'), findsOneWidget);
    expect(find.text('inHg'), findsOneWidget);
    expect(find.textContaining('hPa'), findsNothing);
    // FB Changed (20261214): the trend words sit above the picture.
    final graph = find.byKey(const ValueKey('pressure-graph'));
    expect(graph, findsOneWidget);
    final trend = find.text('Rising');
    expect(trend, findsOneWidget);
    expect(
      tester.getTopLeft(trend).dy,
      lessThan(tester.getTopLeft(graph).dy),
    );
    expect(find.textContaining(' / 3h'), findsOneWidget);

    await show(lineTile);
    expect(tester.takeException(), isNull);
    expect(find.text('760.0'), findsOneWidget);
    expect(find.text('mmHg'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Rising')).dy,
        lessThan(tester.getTopLeft(graph).dy));

    // FB Changed (20261214): a one row tile must scale the block, not overflow
    // it.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 150,
              height: 70,
              child: TileBuilder(tile: gaugeTile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
