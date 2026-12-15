// Tempest Console
// FB Changed (20261215): the forecast tile now shows a sky icon for each day
// and rounds the high and low to whole degrees.

import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

void main() {
  testWidgets('the forecast tile shows an icon and whole degrees', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_forecast_tile',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final day = ForecastDay(
      time: DateTime.now(),
      min: 2.6,
      max: 10.4,
      icon: 'rainy',
      precipProbability: 60,
      precipMm: 5.0,
      windAvg: 3.0,
      conditions: 'Rain',
    );
    controller.forecast = Forecast(days: <ForecastDay>[day], hours: const []);
    const tile = TileSpec(
      id: 'forecast',
      type: 'forecast',
      title: 'Forecast',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              height: 200,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(
        ValueKey<String>(
          'forecast-icon-${day.time.millisecondsSinceEpoch}',
        ),
      ),
      findsOneWidget,
    );
    final units = controller.profile.units;
    final tempText = find.text(
      '${units.temperatureLabel(day.max, digits: 0)} / '
      '${units.temperatureLabel(day.min, digits: 0)}',
    );
    expect(tempText, findsOneWidget);
    // FB Changed (20261215): the rounded pair reaches the right edge of the
    // row, so the row does not leave a large blank gap on the right.
    final tileRight = tester.getTopRight(find.byType(TileBuilder)).dx;
    expect(tester.getTopRight(tempText).dx, greaterThan(tileRight - 10.0));
    await tester.pumpWidget(const SizedBox());
  });
}
