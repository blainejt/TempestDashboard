// Tempest Console
// FB Changed (20261215): the forecast tile now shows a sky icon for each day
// and rounds the high and low to whole degrees.
// FB Changed (20261231): the Tempest forecast tile now shares the six-column
// icon-heading layout with the Open-Meteo tile, with wind and conditions.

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
      // FB Changed (20261231): the tile now shows the wind direction and the
      // precipitation type in their columns. These lines are new.
      windDirectionDeg: 270,
      precipType: 'storm',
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
    // FB Changed (20261231): each day is now one line in six columns, so the
    // high and low are separate texts in their own column, with the conditions,
    // the precipitation chance and amount over the type, and the wind speed
    // over the direction. The old combined pair lines are kept, commented, for
    // history.
    // final tempText = find.text(
    //   '${units.temperatureLabel(day.max, digits: 0)} / '
    //   '${units.temperatureLabel(day.min, digits: 0)}',
    // );
    // expect(tempText, findsOneWidget);
    // FB Changed (20261215): the rounded pair reaches the right edge of the
    // row, so the row does not leave a large blank gap on the right.
    // final tileRight = tester.getTopRight(find.byType(TileBuilder)).dx;
    // expect(tester.getTopRight(tempText).dx, greaterThan(tileRight - 10.0));
    final highText = find.text(units.temperatureLabel(day.max, digits: 0));
    final lowText = find.text(units.temperatureLabel(day.min, digits: 0));
    final windText = find.text(units.windLabel(day.windAvg));
    expect(highText, findsOneWidget);
    expect(lowText, findsOneWidget);
    expect(find.text('Rain'), findsOneWidget);
    expect(
      find.text(
        '${day.precipProbability}% '
        '${units.rainLabel(day.precipMm, digits: 1)}',
      ),
      findsOneWidget,
    );
    expect(find.text('Storm'), findsOneWidget);
    expect(windText, findsOneWidget);
    expect(find.text('W'), findsOneWidget);
    // FB Changed (20261231): the Tempest tile has the same icon headings as the
    // Open-Meteo tile, and each value sits under its heading. These lines are
    // new.
    for (final entry in <String, String>{
      'forecast-heading-day': 'Day',
      'forecast-heading-sky': 'Sky',
      'forecast-heading-conditions': 'Conditions',
      'forecast-heading-precipitation':
          'Precipitation chance, amount and type',
      'forecast-heading-temperature': 'High and low temperature',
      // FB Changed (20261231): the Tempest wind is the daily average, so the
      // wind tooltip says so. The old line is kept, commented, for history.
      // 'forecast-heading-wind': 'Wind speed and direction',
      'forecast-heading-wind': 'Average wind speed and direction',
    }.entries) {
      expect(
        find.byKey(ValueKey<String>(entry.key)),
        findsOneWidget,
        reason: entry.key,
      );
      expect(
        find.byTooltip(entry.value),
        findsOneWidget,
        reason: entry.value,
      );
    }
    void sameColumn(String headingKey, Finder value) {
      final headingX = tester
          .getCenter(find.byKey(ValueKey<String>(headingKey)))
          .dx;
      final dataX = tester.getCenter(value).dx;
      expect(dataX, closeTo(headingX, 1.0), reason: headingKey);
    }
    sameColumn('forecast-heading-temperature', highText);
    sameColumn('forecast-heading-wind', windText);
    // FB Changed (20261231): a very short Tempest tile hides the heading row
    // instead of overflowing. These lines are new.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              height: 58,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey<String>('forecast-heading-day')),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261231): a four-day Tempest tile fits its normal size and
  // shows dashes for a day with no wind or rain data. This test is new.
  testWidgets('the forecast tile fits four days and shows missing values', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_forecast_four',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    ForecastDay buildDay(int offset, {bool known = true}) {
      final missing = offset == 0 && !known;
      return ForecastDay(
        time: DateTime(2026, 12, 28).add(Duration(days: offset)),
        min: 2.0 + offset,
        max: 10.0 + offset,
        icon: missing ? 'clear-day' : 'rainy',
        precipProbability: missing ? 0 : 20,
        precipMm: missing ? 0 : 5.0,
        windAvg: missing ? 0 : 3.0,
        windDirectionDeg: 270,
        precipType: missing ? '' : 'rain',
        conditions: missing ? 'Clear' : 'Rain',
        windKnown: known,
        precipKnown: known,
      );
    }

    controller.forecast = Forecast(
      days: <ForecastDay>[
        buildDay(0, known: false),
        buildDay(1),
        buildDay(2),
        buildDay(3),
      ],
      hours: const [],
    );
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
              width: 452,
              height: 263,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    for (var i = 0; i < 4; i++) {
      final day = DateTime(2026, 12, 28).add(Duration(days: i));
      expect(
        find.byKey(
          ValueKey<String>('forecast-icon-${day.millisecondsSinceEpoch}'),
        ),
        findsOneWidget,
        reason: 'day $i',
      );
    }
    // The first day has no known wind speed or rain total, so it shows dashes
    // instead of a false calm or dry value. The other days show their values
    // and their wind direction.
    expect(find.text('0% —'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.text('20% 0.2 in'), findsNWidgets(3));
    expect(find.text('W'), findsNWidgets(3));
    expect(
      find.byKey(const ValueKey<String>('forecast-heading-day')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261231): a calm dry Tempest day hides the wind direction and
  // the precipitation type, like the Open-Meteo tile. This test is new.
  testWidgets('a calm dry Tempest day hides direction and type', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_forecast_calm',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final day = ForecastDay(
      time: DateTime(2026, 12, 28),
      min: 2.0,
      max: 10.0,
      icon: 'partly-cloudy-day',
      precipProbability: 0,
      precipMm: 0,
      windAvg: 0,
      windDirectionDeg: 270,
      precipType: 'rain',
      conditions: 'Partly Cloudy',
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
              width: 420,
              height: 200,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('0% 0.0 in'), findsOneWidget);
    expect(find.text('0 mph'), findsOneWidget);
    expect(find.text('W'), findsNothing);
    expect(find.text('Rain'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
