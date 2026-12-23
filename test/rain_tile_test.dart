// Tempest Console
// FB Changed (20261213): the rain tile now leads with today's total, keeps the
// gauge in the middle with the live rate under it, and shows yesterday's total
// at the bottom left. This test renders the tile with no station data yet and
// fails on an overflow or a missing label.
// FB Changed (20261214): the tile now shows the current rain condition with
// the gauge, and the yesterday, month and year totals on the bottom line.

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
// FB Changed (20261213): the second phase feeds the tile real data.
// import 'package:tempest_console/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// import 'package:tempest_console/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// import 'package:tempest_console/ui/tiles/tiles.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

// FB Changed (20261223): a live station observation helper for the rain tests
// below. The measured daily rain is the live local day field.
Observation _rainObservation(double dayRain) => Observation(
  time: DateTime.now().toUtc(),
  windLull: 0,
  windAvg: 0,
  windGust: 0,
  windDirection: 0,
  pressure: 1013,
  temperature: 5,
  humidity: 90,
  illuminance: 0,
  uv: 0,
  solarRadiation: 0,
  rainAccumulated: 0,
  precipType: 0,
  strikeDistance: 0,
  strikeCount: 0,
  battery: 2.6,
  reportIntervalMinutes: 1,
  dayRain: dayRain,
  rainFinal: null,
  dayRainFinal: null,
);

void main() {
  testWidgets('the rain tile shows the total, the gauge and yesterday', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_rain_tile');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    // FB Changed (20261222): a station is set with no data yet, so the tile
    // shows its placeholder layout. With no station it says it needs one.
    controller.token = 'test-token';
    controller.profile.stationId = '123';
    const tile = TileSpec(
      id: 'rain',
      type: 'rain',
      title: 'Rain',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );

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

    // FB Changed (20261214): the status sits at the left edge and the gauge
    // runs the height of the tile on the right.
    final gauge = find.byKey(const ValueKey('rain-gauge'));
    expect(gauge, findsOneWidget);
    expect(tester.getSize(gauge).height, greaterThan(120));
    // FB Changed (20261215): the current state is at the top of the centre
    // section and the sky icon fills the space below it.
    final conditionIcon = find.byKey(
      const ValueKey('rain-condition-icon'),
    );
    expect(conditionIcon, findsOneWidget);
    // FB Changed (20261215): the icon fills the centre area, not just the old
    // 46 px box. The FittedBox scales the icon inside this area.
    final conditionArea = find.byKey(
      const ValueKey('rain-condition-area'),
    );
    expect(conditionArea, findsOneWidget);
    expect(tester.getSize(conditionArea).height, greaterThan(60));
    expect(
      tester.getCenter(conditionIcon).dx,
      greaterThan(tester.getCenter(find.text('—')).dx),
    );
    expect(
      tester.getCenter(conditionIcon).dx,
      lessThan(tester.getCenter(gauge).dx),
    );
    expect(
      tester.getBottomLeft(find.text('No rain')).dy,
      lessThanOrEqualTo(tester.getTopLeft(conditionIcon).dy),
    );
    expect(
      tester.getTopLeft(find.text('No rain')).dx,
      lessThan(tester.getTopLeft(gauge).dx),
    );
    // FB Changed (20261214): the totals line sits on the bottom edge, level
    // with the bottom of the gauge.
    expect(
      tester.getBottomLeft(find.textContaining('Yesterday —')).dy,
      greaterThan(tester.getBottomLeft(gauge).dy - 20),
    );

    // Today's total is unknown before the measured forecast arrives. It must
    // say so, not show a dry 0.00. The old expectation is kept in history.
    // expect(find.text('0.00 in'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.text('in today'), findsOneWidget);
    // FB Changed (20261214): a dry station says No rain. The old rate-only
    // expectation is kept for history.
    // expect(find.text('0.00 in/h'), findsOneWidget);
    // expect(find.text('Yest —'), findsOneWidget);
    expect(find.text('No rain'), findsOneWidget);
    // The period totals are unknown before the first forecast, so they say a
    // dash. Yesterday is written in full.
    expect(find.textContaining('Yesterday —'), findsOneWidget);
    expect(find.textContaining('Month —'), findsOneWidget);
    expect(find.textContaining('Year —'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    // FB Changed (20261213): now give the station real data and check that the
    // big number is today's total, the rate is under the gauge, and yesterday
    // is shown in the owner's unit.
    controller.observation = Observation(
      time: DateTime.now().toUtc(),
      windLull: 0,
      windAvg: 0,
      windGust: 0,
      windDirection: 0,
      pressure: 1013,
      temperature: 5,
      humidity: 90,
      illuminance: 0,
      uv: 0,
      solarRadiation: 0,
      rainAccumulated: 4,
      precipType: 1,
      strikeDistance: 0,
      strikeCount: 0,
      battery: 2.6,
      reportIntervalMinutes: 1,
      // FB Changed (20261223): the official observation fields define
      // local day rain as measured, and the local day Nearcast field as the
      // Rain Check total. The test now gives the station the same 1.27 mm
      // measured total as the forecast instead of 3.81 mm. The old line is
      // kept, commented, for history.
      // dayRain: 3.81,
      dayRain: 1.27,
      rainFinal: null,
      dayRainFinal: 7.62,
      // FB Changed (20261214): the station also has yesterday's nearcast total.
      yesterdayRain: 2.54,
      yesterdayRainFinal: 5.08,
    );
    controller.rainRate = 4;
    // FB Changed (20261214): the official statistics give the month and year
    // totals. The measured and the final values differ, so the rain source
    // switch is visible in the bottom line too.
    controller.lightningStats = const LightningStats(
      rainMonth: 30.48,
      rainMonthFinal: 45.72,
      rainYear: 60.96,
      rainYearFinal: 91.44,
    );
    controller.lightningStatsTime = DateTime.now();
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        yesterdayRain: 2.54,
        // FB Changed (20261214): the measured daily total is different from
        // the station nearcast total, so the switch is visible in the tile.
        precipToday: 1.27,
        precipTodayIsRainCheck: false,
        precipMinutesToday: 2,
      ),
    );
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
    // FB Changed (20261214): with the switch off (the default), the big number
    // is the measured 1.27 mm, not the station's 3.81 mm nearcast value.
    // FB Changed (20261223): the station measured value is now 1.27 mm and the
    // nearcast value is 7.62 mm, matching the official observation fields. The
    // old comment is kept, commented, for history.
    // // FB Changed (20261214): with the switch off (the default), the big number
    // // is the measured 1.27 mm, not the station's 3.81 mm nearcast value.
    expect(find.text('0.05 in'), findsOneWidget);
    expect(find.text('in today'), findsOneWidget);
    // FB Changed (20261214): 4 mm/h is moderate rain, and the number is 0.16
    // in/h. The old rate-only expectation is kept for history.
    // expect(find.text('0.16 in/h'), findsOneWidget);
    // expect(find.text('Yest 0.10 in'), findsOneWidget);
    expect(find.text('Moderate rain · 0.16 in/h'), findsOneWidget);
    // 2.54 mm measured yesterday is 0.10 in at the bottom left, with the
    // measured month and year totals beside it.
    expect(find.textContaining('Yesterday 0.10 in'), findsOneWidget);
    expect(find.textContaining('Month 1.20 in'), findsOneWidget);
    expect(find.textContaining('Year 2.40 in'), findsOneWidget);
    // The tile must not claim a nearcast value while the switch is off.
    expect(find.text('Nearcast'), findsNothing);

    // FB Changed (20261214): turn the switch on and the tile shows the 7.62 mm
    // nearcast total, says so, and uses the nearcast yesterday total. The old
    // expectation of 0.15 in from the station value is kept in history above.
    controller.profile.showNearcastRain = true;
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
    expect(find.text('0.30 in'), findsOneWidget);
    expect(find.text('Nearcast'), findsOneWidget);
    // FB Changed (20261214): the bottom line follows the same switch. The old
    // measured-only expectation is kept for history.
    // expect(find.text('Yest 0.20 in'), findsOneWidget);
    expect(find.textContaining('Yesterday 0.20 in'), findsOneWidget);
    expect(find.textContaining('Month 1.80 in'), findsOneWidget);
    expect(find.textContaining('Year 3.60 in'), findsOneWidget);

    // Stop the drops animation so the test leaves no ticker behind.
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261223): the measured daily total must follow each live
  // station report, even while the forecast poll is old. A restart used to
  // hide this because it fetched a new forecast.
  testWidgets('the rain tile updates today from the live station report', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_rain_live');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.token = 'test-token';
    controller.profile.stationId = '123';
    const tile = TileSpec(
      id: 'rain',
      type: 'rain',
      title: 'Rain',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );
    controller.observation = _rainObservation(1.27);
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        precipToday: 1.27,
        precipTodayIsRainCheck: false,
      ),
    );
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
    expect(find.text('0.05 in'), findsOneWidget);

    // The next live station report adds rain while the forecast stays at the
    // old 1.27 mm value. The tile must show the live 2.54 mm total now.
    controller.observation = _rainObservation(2.54);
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
    expect(find.text('0.10 in'), findsOneWidget);

    // Without any forecast data, the live station total still shows.
    controller.forecast = null;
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
    expect(find.text('0.10 in'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261223): a station report without the measured daily rain
  // field must fall back to the forecast instead of showing a false zero.
  test('missing station daily rain falls back to the forecast', () {
    final support = Directory.systemTemp.createTempSync('tempest_rain_missing');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final live = Observation.fromStationObs(<String, dynamic>{
      'timestamp': DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000,
    });
    expect(live, isNotNull);
    expect(live!.hasDayRain, isFalse);
    controller.observation = live;
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        precipToday: 1.27,
        precipTodayIsRainCheck: false,
      ),
    );
    expect(controller.rainToday, 1.27);
  });

  // FB Changed (20261223): a live report from before local midnight must not
  // show yesterday's full daily total as today's total.
  test('yesterday live rain report does not show as today total', () {
    final support = Directory.systemTemp.createTempSync('tempest_rain_day');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime(2026, 12, 24, 0, 5);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    final yesterday = DateTime(2026, 12, 23, 23, 55);
    final live = Observation.fromStationObs(<String, dynamic>{
      'timestamp': yesterday.toUtc().millisecondsSinceEpoch ~/ 1000,
      'precip_accum_local_day': 3.81,
    });
    expect(live, isNotNull);
    expect(live!.hasDayRain, isTrue);
    controller.observation = live;
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        precipToday: 0.25,
        precipTodayIsRainCheck: false,
      ),
    );
    expect(controller.rainToday, 0.25);
  });

  // FB Changed (20261223): a short socket report must not throw when the
  // optional daily rain indices are missing.
  test('an 18 value socket report has no measured day rain', () {
    final row = List<dynamic>.filled(18, 0);
    row[0] = DateTime.utc(2026, 12, 24, 0, 5).millisecondsSinceEpoch ~/ 1000;
    final live = Observation.fromObsSt(row);
    expect(live, isNotNull);
    expect(live!.hasDayRain, isFalse);
    expect(live.dayRain, 0);
  });
}
