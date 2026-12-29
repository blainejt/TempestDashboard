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
    // FB Changed (20261223): a live forecast carries its load time, so the
    // station day check can tell it from yesterday's forecast.
    controller.forecastTime = DateTime.now();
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

  // FB Changed (20261223): the measured daily total now comes only from the
  // REST forecast. The WebSocket station daily rain field is wrong, so it must
  // not change the tile. The old live-first comment is kept, commented, for
  // history.
  // // FB Changed (20261223): the measured daily total must follow each live
  // // station report, even while the forecast poll is old. A restart used to
  // // hide this because it fetched a new forecast.
  // testWidgets('the rain tile updates today from the live station report', (
  testWidgets('the rain tile uses only the REST forecast rain total', (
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
    // FB Changed (20261223): the REST forecast must belong to today.
    controller.forecastTime = DateTime.now();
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

    // FB Changed (20261223): the next WebSocket station report says 2.54 mm,
    // but the WebSocket daily rain value is wrong. The tile must keep the REST
    // forecast 1.27 mm total. The old comment and expectation are kept,
    // commented, for history.
    // // The next live station report adds rain while the forecast stays at the
    // // old 1.27 mm value. The tile must show the live 2.54 mm total now.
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
    // expect(find.text('0.10 in'), findsOneWidget);
    expect(find.text('0.05 in'), findsOneWidget);
    expect(find.text('0.10 in'), findsNothing);
    expect(controller.rainToday, closeTo(1.27, 0.0001));

    // FB Changed (20261223): without a REST forecast, the tile shows a dash,
    // not the WebSocket value. The old comment and expectation are kept,
    // commented, for history.
    // // Without any forecast data, the live station total still shows.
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
    // expect(find.text('0.10 in'), findsOneWidget);
    expect(find.text('0.10 in'), findsNothing);
    expect(find.text('—'), findsOneWidget);
    expect(controller.rainToday, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261223): the REST forecast measured daily total is the value
  // the Tempest apps show, even when the raw station daily field is lower. The
  // WebSocket increase must not change the REST total. The old comment is
  // kept, commented, for history.
  // // FB Changed (20261223): the forecast measured daily total is the value the
  // // Tempest apps show, even when the raw station daily field is lower. The
  // // tile starts at 0.30 in and adds new live rain above the forecast baseline.
  // testWidgets('the rain tile uses the forecast measured total and adds live rain', (
  testWidgets('the rain tile keeps the REST total when WebSocket rain rises', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_rain_forecast');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime(2026, 12, 23, 18, 30);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.token = 'test-token';
    controller.profile.stationId = '123';
    controller.forecastTime = now;
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        precipToday: 7.65,
        precipTodayIsRainCheck: false,
      ),
    );
    controller.observation = Observation.fromStationObs(<String, dynamic>{
      'timestamp': now.toUtc().millisecondsSinceEpoch ~/ 1000,
      'precip_accum_local_day': 6.064714,
    });
    const tile = TileSpec(
      id: 'rain',
      type: 'rain',
      title: 'Rain',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );
    Future<void> show() async {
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
    }

    await show();
    expect(tester.takeException(), isNull);
    // The raw station 6.064714 mm is 0.24 in; the forecast 7.65 mm is the
    // 0.30 in total the Tempest apps show.
    expect(controller.rainToday, closeTo(7.65, 0.0001));
    expect(find.text('0.30 in'), findsOneWidget);
    expect(find.text('0.24 in'), findsNothing);

    // FB Changed (20261223): a later WebSocket report adds 0.508 mm, but the
    // WebSocket daily rain value is wrong. The tile must stay at the REST
    // forecast 0.30 in total. The old comment and expectations are kept,
    // commented, for history.
    // // A later live report adds 0.508 mm of new rain. The shown total follows
    // // that live increase above the forecast baseline.
    controller.observation = Observation.fromStationObs(<String, dynamic>{
      'timestamp':
          now.add(const Duration(minutes: 1)).toUtc().millisecondsSinceEpoch ~/
          1000,
      'precip_accum_local_day': 6.572714,
    });
    await show();
    expect(tester.takeException(), isNull);
    // expect(controller.rainToday, closeTo(8.158, 0.0001));
    // expect(find.text('0.32 in'), findsOneWidget);
    expect(controller.rainToday, closeTo(7.65, 0.0001));
    expect(find.text('0.30 in'), findsOneWidget);
    expect(find.text('0.32 in'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261223): the REST forecast total updates the tile, and live
  // station rain does not change it. The old baseline comment and test name
  // are kept, commented, for history.
  // // FB Changed (20261223): a new forecast rebases the live rain baseline, so
  // // the new forecast measured total becomes the shown total.
  // test('a new forecast rebases the live rain baseline', () {
  test('the REST forecast total updates and ignores station rain', () {
    final support = Directory.systemTemp.createTempSync('tempest_rain_rebase');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime(2026, 12, 23, 18, 30);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.forecastTime = now;
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        precipToday: 7.65,
        precipTodayIsRainCheck: false,
      ),
    );
    controller.observation = Observation.fromStationObs(<String, dynamic>{
      'timestamp': now.toUtc().millisecondsSinceEpoch ~/ 1000,
      'precip_accum_local_day': 6.064714,
    });
    expect(controller.rainToday, closeTo(7.65, 0.0001));
    controller.observation = Observation.fromStationObs(<String, dynamic>{
      'timestamp':
          now.add(const Duration(minutes: 1)).toUtc().millisecondsSinceEpoch ~/
          1000,
      'precip_accum_local_day': 6.572714,
    });
    // expect(controller.rainToday, closeTo(8.158, 0.0001));
    // FB Changed (20261223): the live rise no longer adds to the REST total.
    expect(controller.rainToday, closeTo(7.65, 0.0001));
    // A lower live reading must not drop the total below the forecast value.
    controller.observation = Observation.fromStationObs(<String, dynamic>{
      'timestamp':
          now.add(const Duration(minutes: 2)).toUtc().millisecondsSinceEpoch ~/
          1000,
      'precip_accum_local_day': 6.064714,
    });
    expect(controller.rainToday, closeTo(7.65, 0.0001));
    // The next forecast poll starts a fresh baseline from the current report.
    controller.forecastTime = now.add(const Duration(minutes: 15));
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        precipToday: 8.1,
        precipTodayIsRainCheck: false,
      ),
    );
    expect(controller.rainToday, closeTo(8.1, 0.0001));
  });

  // FB Changed (20261223): a REST forecast refresh replaces the measured total
  // and WebSocket rain never changes it. The old baseline comment and test name
  // are kept, commented, for history.
  // // FB Changed (20261223): a forecast refresh with the same measured total must
  // // keep live rain that arrived since the previous poll, while a changed
  // // forecast total starts a new baseline.
  // test('a repeated forecast total keeps live rain from the last poll', () {
  test('a REST forecast refresh replaces the total and ignores WebSocket rain', () {
    final support = Directory.systemTemp.createTempSync('tempest_rain_repeat');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime(2026, 12, 23, 18, 30);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.applyForecastForTest(
      Forecast(
        days: const [],
        hours: const [],
        current: CurrentConditions(
          icon: 'rainy',
          conditions: 'Rain',
          uv: 0,
          solarRadiation: 0,
          precipToday: 7.65,
          precipTodayIsRainCheck: false,
        ),
      ),
      at: now,
    );
    controller.applyObservationForTest(
      Observation.fromStationObs(<String, dynamic>{
        'timestamp': now.toUtc().millisecondsSinceEpoch ~/ 1000,
        'precip_accum_local_day': 6.064714,
      })!,
    );
    expect(controller.rainToday, closeTo(7.65, 0.0001));
    controller.applyObservationForTest(
      Observation.fromStationObs(<String, dynamic>{
        'timestamp':
            now.add(const Duration(minutes: 1)).toUtc().millisecondsSinceEpoch ~/
            1000,
        'precip_accum_local_day': 6.572714,
      })!,
    );
    // expect(controller.rainToday, closeTo(8.158, 0.0001));
    // FB Changed (20261223): the WebSocket rise above the station value must
    // not change the REST total.
    expect(controller.rainToday, closeTo(7.65, 0.0001));
    // The next poll still reports 7.65 mm. The WebSocket rise must not add to
    // the REST total.
    controller.applyForecastForTest(
      Forecast(
        days: const [],
        hours: const [],
        current: CurrentConditions(
          icon: 'rainy',
          conditions: 'Rain',
          uv: 0,
          solarRadiation: 0,
          precipToday: 7.65,
          precipTodayIsRainCheck: false,
        ),
      ),
      at: now.add(const Duration(minutes: 15)),
    );
    // expect(controller.rainToday, closeTo(8.158, 0.0001));
    // FB Changed (20261223): the repeated REST total stays at 7.65 mm.
    expect(controller.rainToday, closeTo(7.65, 0.0001));
    // A poll with a changed REST forecast total shows the new total.
    controller.applyForecastForTest(
      Forecast(
        days: const [],
        hours: const [],
        current: CurrentConditions(
          icon: 'rainy',
          conditions: 'Rain',
          uv: 0,
          solarRadiation: 0,
          precipToday: 8.1,
          precipTodayIsRainCheck: false,
        ),
      ),
      at: now.add(const Duration(minutes: 30)),
    );
    expect(controller.rainToday, closeTo(8.1, 0.0001));
  });

  // FB Changed (20261223): a forecast value marked as Rain Check is nearcast
  // data, so the measured total is unknown. The WebSocket station value is not
  // a fallback. The old comment is kept, commented, for history.
  // // FB Changed (20261223): a forecast value marked as Rain Check is nearcast
  // // data, so the measured total keeps using the live station measurement.
  test('a Rain Check forecast does not pass as measured rain', () {
    final support = Directory.systemTemp.createTempSync('tempest_rain_rc');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime(2026, 12, 23, 18, 30);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.forecastTime = now;
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        precipToday: 7.65,
        precipTodayIsRainCheck: true,
      ),
    );
    controller.observation = Observation.fromStationObs(<String, dynamic>{
      'timestamp': now.toUtc().millisecondsSinceEpoch ~/ 1000,
      'precip_accum_local_day': 6.064714,
    });
    // expect(controller.rainToday, closeTo(6.064714, 0.0001));
    // FB Changed (20261223): the station has 6.064714 mm, but the REST
    // forecast is marked Rain Check, so the measured total must be unknown.
    expect(controller.rainToday, isNull);
  });

  // FB Changed (20261223): a station report without the measured daily rain
  // field still shows the REST forecast total instead of a false zero. The old
  // comment and test name are kept, commented, for history.
  // // FB Changed (20261223): a station report without the measured daily rain
  // // field must fall back to the forecast instead of showing a false zero.
  // test('missing station daily rain falls back to the forecast', () {
  test('missing station daily rain uses the REST forecast total', () {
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
    // FB Changed (20261223): the fallback forecast is from today.
    controller.forecastTime = DateTime.now();
    expect(controller.rainToday, 1.27);
  });

  // FB Changed (20261223): a live report from before local midnight must not
  // show yesterday's full daily total as today's total, and the REST forecast
  // total for today is used. The old test name is kept, commented, for history.
  // test('yesterday live rain report does not show as today total', (
  test('yesterday live rain report is ignored for today REST total', () {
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
    // FB Changed (20261223): the fallback forecast was loaded today at 00:05.
    controller.forecastTime = now;
    expect(controller.rainToday, 0.25);
  });

  // FB Changed (20261223): when the live Rain Check daily field is missing,
  // the Nearcast total follows the live measured station total instead of
  // waiting for the 15 minute forecast poll.
  test('nearcast total uses live rain when its live field is missing', () {
    final support = Directory.systemTemp.createTempSync('tempest_nc_missing');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime(2026, 12, 23, 18, 30);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.profile.showNearcastRain = true;
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        precipToday: 1.27,
        precipTodayIsRainCheck: true,
      ),
    );
    final first = Observation.fromStationObs(<String, dynamic>{
      'timestamp': now.toUtc().millisecondsSinceEpoch ~/ 1000,
      'precip_accum_local_day': 2.54,
    });
    expect(first, isNotNull);
    expect(first!.dayRainFinal, isNull);
    controller.observation = first;
    expect(controller.rainToday, 2.54);
    // FB Changed (20261223): the fallback source is reported as measured.
    expect(controller.nearcastRainUsesMeasuredFallback, isTrue);
    controller.observation = Observation.fromStationObs(<String, dynamic>{
      'timestamp': now.toUtc().millisecondsSinceEpoch ~/ 1000,
      'precip_accum_local_day': 3.81,
    });
    expect(controller.rainToday, 3.81);
    expect(controller.nearcastRainUsesMeasuredFallback, isTrue);
  });

  // FB Changed (20261223): the tile itself must show the live Nearcast fallback
  // total when the live Rain Check field is missing, without a forecast poll.
  testWidgets('the tile updates live Nearcast total when its field is missing', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_nc_tile');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.token = 'test-token';
    controller.profile.stationId = '123';
    controller.profile.showNearcastRain = true;
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        precipToday: 1.27,
        precipTodayIsRainCheck: true,
      ),
    );
    controller.observation = _rainObservation(2.54);
    const tile = TileSpec(
      id: 'rain',
      type: 'rain',
      title: 'Rain',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );
    Future<void> show() async {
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
    }

    await show();
    expect(tester.takeException(), isNull);
    // FB Changed (20261223): the label must say Measured when Nearcast falls
    // back to the live measured total. The old Nearcast expectation is kept,
    // commented, for history.
    // expect(find.text('Nearcast'), findsOneWidget);
    expect(find.text('Measured'), findsOneWidget);
    expect(find.text('Nearcast'), findsNothing);
    expect(find.text('0.10 in'), findsOneWidget);
    controller.observation = _rainObservation(3.81);
    await show();
    expect(tester.takeException(), isNull);
    expect(find.text('Measured'), findsOneWidget);
    expect(find.text('0.15 in'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261223): when no live total is usable for today, the
  // Nearcast total still falls back to the forecast Rain Check value.
  test('nearcast total falls back to forecast for stale or missing live rain', () {
    final support = Directory.systemTemp.createTempSync('tempest_nc_fallback');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime(2026, 12, 23, 18, 30);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.profile.showNearcastRain = true;
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        precipToday: 1.27,
        precipTodayIsRainCheck: true,
      ),
    );
    // FB Changed (20261223): the fallback forecast is from the current day.
    controller.forecastTime = now;
    final yesterday = DateTime(2026, 12, 22, 23, 55);
    final stale = Observation.fromStationObs(<String, dynamic>{
      'timestamp': yesterday.toUtc().millisecondsSinceEpoch ~/ 1000,
      'precip_accum_local_day': 3.81,
      'precip_accum_local_day_final': 7.62,
    });
    expect(stale, isNotNull);
    controller.observation = stale;
    expect(controller.rainToday, 1.27);
    // FB Changed (20261223): a forecast Rain Check value keeps the Nearcast
    // source label, not the measured fallback label.
    expect(controller.nearcastRainUsesMeasuredFallback, isFalse);
    final missing = Observation.fromStationObs(<String, dynamic>{
      'timestamp': now.toUtc().millisecondsSinceEpoch ~/ 1000,
    });
    expect(missing, isNotNull);
    controller.observation = missing;
    expect(controller.rainToday, 1.27);
    expect(controller.nearcastRainUsesMeasuredFallback, isFalse);
  });

  // FB Changed (20261223): the wet-day flag follows the station day and the
  // controller clock. A wet report from before station midnight must not show
  // Trace after the station day rolls over.
  test('stale forecast rain does not show on the new station day', () {
    final support = Directory.systemTemp.createTempSync('tempest_rain_stale_fc');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime.utc(2026, 12, 24, 5, 5);
    final staleAt = DateTime.utc(2026, 12, 24, 4, 55);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.station = Station(
      id: 1,
      name: 'Test',
      latitude: 40,
      longitude: -89,
      timezoneOffsetMinutes: -300,
    );
    final live = Observation.fromStationObs(<String, dynamic>{
      'timestamp': now.millisecondsSinceEpoch ~/ 1000,
    });
    expect(live, isNotNull);
    controller.observation = live;
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        yesterdayRain: 2.54,
        precipToday: 1.27,
        precipTodayIsRainCheck: false,
        precipMinutesToday: 2,
      ),
    );
    // 04:55 UTC is 23:55 on Dec 23 at the UTC-5 station, while now is 00:05
    // on Dec 24 at the station, so the forecast belongs to yesterday.
    controller.forecastTime = staleAt;
    expect(controller.rainToday, isNull);
    expect(controller.rainYesterday, isNull);
    expect(controller.sawRainToday, isFalse);
    controller.forecastTime = now;
    expect(controller.rainToday, 1.27);
    expect(controller.rainYesterday, 2.54);
    expect(controller.sawRainToday, isTrue);
    // The Rain Check fallback follows the same station day rule.
    controller.profile.showNearcastRain = true;
    controller.forecast = Forecast(
      days: const [],
      hours: const [],
      current: CurrentConditions(
        icon: 'rainy',
        conditions: 'Rain',
        uv: 0,
        solarRadiation: 0,
        yesterdayRain: 0.88,
        precipToday: 0.99,
        precipTodayIsRainCheck: true,
        precipYesterdayIsRainCheck: true,
      ),
    );
    controller.forecastTime = staleAt;
    expect(controller.rainToday, isNull);
    expect(controller.rainYesterday, isNull);
    controller.forecastTime = now;
    expect(controller.rainToday, 0.99);
    expect(controller.rainYesterday, 0.88);
  });

  test('wet report from yesterday station day does not mark today wet', () {
    final support = Directory.systemTemp.createTempSync('tempest_rain_wetday');
    addTearDown(() => support.deleteSync(recursive: true));
    var now = DateTime.utc(2026, 12, 24, 4, 55);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.station = Station(
      id: 1,
      name: 'Test',
      latitude: 40,
      longitude: -89,
      timezoneOffsetMinutes: -300,
    );
    final wet = Observation.fromStationObs(<String, dynamic>{
      'timestamp':
          DateTime.utc(2026, 12, 23, 23, 50).millisecondsSinceEpoch ~/ 1000,
      'precip': 0.5,
      'precip_accum_local_day': 0.5,
    });
    expect(wet, isNotNull);
    controller.applyObservationForTest(wet!);
    // 04:55 UTC is 23:55 at the UTC-5 station, still the same station day.
    expect(controller.sawRainToday, isTrue);
    // 05:10 UTC is 00:10 at the station, so the wet report is yesterday now.
    now = DateTime.utc(2026, 12, 24, 5, 10);
    expect(controller.sawRainToday, isFalse);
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

  // FB Changed (20261228): a clear-day rain tile shows only the still sun and
  // runs no animation ticker. This test is new.
  testWidgets('a clear-day rain tile runs no animation ticker', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_rain_clear_day',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.token = 'test-token';
    controller.profile.stationId = '123';
    controller.profile.latitude = 35.47;
    controller.profile.longitude = -97.52;
    final now = DateTime.now().toUtc();
    controller.forecast = Forecast(
      days: <ForecastDay>[
        ForecastDay(
          time: now,
          min: 2,
          max: 10,
          icon: 'clear-day',
          precipProbability: 0,
          precipMm: 0,
          windAvg: 1,
          sunrise: now.subtract(const Duration(hours: 1)),
          sunset: now.add(const Duration(hours: 1)),
        ),
      ],
      hours: const <ForecastHour>[],
    );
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
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('rain-condition-icon')), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
