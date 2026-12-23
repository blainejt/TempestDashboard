// Tempest Console
// FB Changed (20261215): the lightning tile now has a bolt icon and flashes
// when a new strike is detected. This test drives that animation.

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

// FB Changed (20261223): a live observation helper for the controller tests
// below. The 1h and 3h strike counts are optional, like a socket report.
Observation _observation(DateTime time, {int? last1h, int? last3h}) =>
    Observation(
      time: time,
      windLull: 0,
      windAvg: 1,
      windGust: 2,
      windDirection: 90,
      pressure: 1013,
      temperature: 10,
      humidity: 50,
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
      strikesLast1h: last1h,
      strikesLast3h: last3h,
    );

void main() {
  testWidgets('the lightning bolt flashes when a strike is detected', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_lightning_tile',
    );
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
      id: 'lightning',
      type: 'lightning',
      title: 'Lightning',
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
    }

    await show();
    await tester.pump();
    expect(tester.takeException(), isNull);
    final icon = find.byKey(const ValueKey('lightning-icon'));
    expect(icon, findsOneWidget);
    // FB Changed (20261215): the drawn bolt is bigger than the old 44 px icon.
    final iconSize = tester.getSize(icon);
    expect(iconSize.width, greaterThan(60));
    expect(iconSize.height, greaterThan(100));
    // FB Changed (20261215): the clip is the full icon area, not only the
    // fitted icon box, so the whole bolt can grow on a normal tile.
    final iconArea = find.byKey(const ValueKey('lightning-icon-area'));
    expect(iconArea, findsOneWidget);
    final areaSize = tester.getSize(iconArea);
    expect(areaSize.width, greaterThan(80));
    expect(areaSize.height, greaterThan(150));
    // FB Changed (20261215): the 14% pulse fits inside the full icon area on
    // a normal tile, so the top and bottom are not clipped.
    expect(areaSize.width, greaterThan(iconSize.width * 1.14));
    expect(areaSize.height, greaterThan(iconSize.height * 1.14));
    // The idle tile has no warm flash background, so it matches the others.
    final flash = find.byKey(const ValueKey('lightning-flash'));
    final idleBox = tester.widget<Container>(flash);
    final idleColour = (idleBox.decoration! as BoxDecoration).color;
    expect(idleColour, isNull);

    // A new strike starts the flash and the bolt pulse.
    controller.lastStrike = Strike(
      time: DateTime.now().toUtc(),
      distanceKm: 5,
    );
    await show();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 325));
    expect(tester.takeException(), isNull);
    final flashBox = tester.widget<Container>(flash);
    final flashColour = (flashBox.decoration! as BoxDecoration).color;
    expect(flashColour, isNotNull);
    expect(flashColour!.a, greaterThan(0.0));
    final pulse = tester.widget<Transform>(
      find.byKey(const ValueKey('lightning-bolt-pulse')),
    );
    expect(pulse.transform.getMaxScaleOnAxis(), greaterThan(1.0));

    // After the flash ends, the tile returns to its normal background.
    await tester.pump(const Duration(milliseconds: 400));
    final doneBox = tester.widget<Container>(flash);
    expect((doneBox.decoration! as BoxDecoration).color, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261215): a one-column or short lightning tile must keep the
  // bigger icon without an overflow.
  testWidgets('narrow and short lightning tiles keep the icon', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_lightning_narrow',
    );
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
      id: 'lightning',
      type: 'lightning',
      title: 'Lightning',
      x: 0,
      y: 0,
      w: 1,
      h: 2,
    );
    for (final size in <Size>[
      const Size(86, 150),
      const Size(86, 70),
      const Size(420, 70),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('lightning-icon')), findsOneWidget);
      // FB Changed (20261215): the clip is the full content height, so a
      // short tile clips at its edge and a normal tile lets the bolt grow.
      final area = tester.getSize(
        find.byKey(const ValueKey('lightning-icon-area')),
      );
      expect(area.height, closeTo(size.height, 1.0));
    }
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261223): the wind and lightning frame times must show the
  // live data time, not the 30 minute stats poll time.
  test('wind and lightning update times use live data, not stats time', () {
    final support = Directory.systemTemp.createTempSync('tempest_live_time');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final observed = DateTime.utc(2026, 12, 23, 18, 29);
    final strikeAt = DateTime.utc(2026, 12, 23, 18, 35);
    controller.lightningStatsTime = DateTime.utc(2026, 12, 23, 18, 2);
    controller.observation = _observation(observed);
    expect(controller.updatedForTile('wind'), observed);
    expect(controller.updatedForTile('lightning'), observed);
    controller.lastStrike = Strike(time: strikeAt, distanceKm: 12);
    expect(controller.updatedForTile('lightning'), strikeAt);
    controller.observation = null;
    controller.lastStrike = null;
    expect(
      controller.updatedForTile('lightning'),
      controller.lightningStatsTime,
    );
  });

  // FB Changed (20261223): today's total must not fall below live 1h/3h counts
  // when their windows are inside today. The old bug showed 152 today beside
  // 181 in the last three hours.
  test('today never falls below live counts inside today', () {
    final support = Directory.systemTemp.createTempSync('tempest_today_clamp');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime(2026, 12, 23, 18, 37);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.lightningStats = const LightningStats(todayCount: 152);
    controller.lightningStatsTime = now;
    controller.applyObservationForTest(
      _observation(
        DateTime(2026, 12, 23, 18, 29).toUtc(),
        last1h: 174,
        last3h: 181,
      ),
    );
    expect(controller.lightningToday, 181);
    // A larger official daily total still wins.
    controller.lightningStats = const LightningStats(todayCount: 400);
    expect(controller.lightningToday, 400);
  });

  // FB Changed (20261223): a 1h or 3h window that crosses local midnight must
  // not push the new day's total up. Each window counts only after it is fully
  // inside the day.
  test('today ignores live windows that cross local midnight', () {
    var now = DateTime(2026, 12, 24, 0, 20);
    final support = Directory.systemTemp.createTempSync('tempest_midnight');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.lightningStats = const LightningStats(todayCount: 2);
    controller.lightningStatsTime = now;
    controller.applyObservationForTest(
      _observation(
        DateTime(2026, 12, 24, 0, 15).toUtc(),
        last1h: 100,
        last3h: 181,
      ),
    );
    expect(controller.lightningToday, 2);

    now = DateTime(2026, 12, 24, 1, 30);
    controller.lightningStats = const LightningStats(todayCount: 3);
    controller.lightningStatsTime = now;
    controller.applyObservationForTest(
      _observation(
        DateTime(2026, 12, 24, 1, 25).toUtc(),
        last1h: 40,
        last3h: 181,
      ),
    );
    expect(controller.lightningToday, 40);

    now = DateTime(2026, 12, 24, 3, 5);
    controller.lightningStats = const LightningStats(todayCount: 4);
    controller.lightningStatsTime = now;
    controller.applyObservationForTest(
      _observation(
        DateTime(2026, 12, 24, 3, 0).toUtc(),
        last1h: 40,
        last3h: 181,
      ),
    );
    expect(controller.lightningToday, 181);
  });

  // FB Changed (20261223): stats from before midnight cannot show yesterday's
  // highest gust after the date changes.
  test('yesterday stats give no highest gust today', () {
    final support = Directory.systemTemp.createTempSync('tempest_gust_day');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime(2026, 12, 24, 0, 20);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.lightningStats = const LightningStats(windGustToday: 4.78);
    controller.lightningStatsTime = DateTime(2026, 12, 23, 23, 55);
    expect(controller.windGustToday, isNull);
    controller.lightningStatsTime = now;
    expect(controller.windGustToday, 4.78);
  });

  // FB Changed (20261223): when the official stats have not loaded yet, a valid
  // live 1h/3h count still gives a lower bound instead of a blank total.
  test('live counts show today when official stats are missing', () {
    final support = Directory.systemTemp.createTempSync('tempest_live_only');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime(2026, 12, 23, 18, 37);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.applyObservationForTest(
      _observation(
        DateTime(2026, 12, 23, 18, 29).toUtc(),
        last1h: 174,
        last3h: 181,
      ),
    );
    expect(controller.lightningToday, 181);
  });

  // FB Changed (20261223): a Pi set to another timezone keeps the station day
  // across the device local midnight, so the station stats do not blank out.
  test('today follows the station local day across device midnight', () {
    final support = Directory.systemTemp.createTempSync('tempest_station_day');
    addTearDown(() => support.deleteSync(recursive: true));
    final base = DateTime(2026, 12, 24);
    var now = base.subtract(const Duration(minutes: 5));
    final after = base.add(const Duration(minutes: 5));
    final stationOffset = base.timeZoneOffset.inMinutes - 60;
    final stationDate = now.toUtc().add(Duration(minutes: stationOffset));
    final dateKey = '${stationDate.year.toString().padLeft(4, '0')}-'
        '${stationDate.month.toString().padLeft(2, '0')}-'
        '${stationDate.day.toString().padLeft(2, '0')}';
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
      timezoneOffsetMinutes: stationOffset,
    );
    final row = <dynamic>[
      dateKey,
      ...List<dynamic>.filled(23, 0),
      5,
    ];
    controller.lightningStats = LightningStats.fromJson(
      <String, dynamic>{
        'stats_day': <dynamic>[row],
        'stats_month': <dynamic>[
          <dynamic>[
            '${dateKey.substring(0, 7)}-01',
            ...List<dynamic>.filled(23, 0),
            42,
          ],
        ],
        'stats_year': <dynamic>[
          <dynamic>[
            '${dateKey.substring(0, 4)}-01-01',
            ...List<dynamic>.filled(23, 0),
            130,
          ],
        ],
      },
      now: now,
      timezoneOffsetMinutes: stationOffset,
    );
    controller.lightningStatsTime = now;
    expect(controller.lightningToday, 5);
    now = after;
    expect(controller.lightningToday, 5);
  });

  // FB Changed (20261223): month and year totals follow the station local month
  // and year and the controller clock, not the device month and year.
  test('month and year totals follow the station local period', () {
    final support = Directory.systemTemp.createTempSync('tempest_station_month');
    addTearDown(() => support.deleteSync(recursive: true));
    var now = DateTime.utc(2027, 1, 1, 0, 10);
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
    controller.lightningStats = const LightningStats(
      monthCount: 42,
      yearCount: 130,
      rainMonth: 30.48,
      rainMonthFinal: 45.72,
      rainYear: 60.96,
      rainYearFinal: 91.44,
    );
    controller.lightningStatsTime = now;
    // 00:10 UTC on Jan 1 is 19:10 on Dec 31 at the UTC-5 station.
    expect(controller.lightningMonth, 42);
    expect(controller.lightningYear, 130);
    expect(controller.rainMonth, 30.48);
    expect(controller.rainYear, 60.96);
    controller.profile.showNearcastRain = true;
    expect(controller.rainMonth, 45.72);
    expect(controller.rainYear, 91.44);
    // 05:10 UTC on Jan 1 is 00:10 on Jan 1 at the station, so the old month
    // and year rows are hidden until the next stats load.
    now = DateTime.utc(2027, 1, 1, 5, 10);
    expect(controller.lightningMonth, isNull);
    expect(controller.lightningYear, isNull);
    expect(controller.rainMonth, isNull);
    expect(controller.rainYear, isNull);
  });

  // FB Changed (20261223): the live strike floor is also a lower bound for the
  // month and year totals, which include today.
  test('month and year totals never fall below live counts inside today', () {
    final support = Directory.systemTemp.createTempSync('tempest_month_floor');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime(2026, 12, 23, 18, 37);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.lightningStats = const LightningStats(
      todayCount: 152,
      monthCount: 42,
      yearCount: 50,
    );
    controller.lightningStatsTime = now;
    controller.applyObservationForTest(
      _observation(
        DateTime(2026, 12, 23, 18, 29).toUtc(),
        last1h: 174,
        last3h: 181,
      ),
    );
    expect(controller.lightningToday, 181);
    expect(controller.lightningMonth, 181);
    expect(controller.lightningYear, 181);
    controller.lightningStats = const LightningStats(
      todayCount: 400,
      monthCount: 450,
      yearCount: 900,
    );
    expect(controller.lightningToday, 400);
    expect(controller.lightningMonth, 450);
    expect(controller.lightningYear, 900);
  });

  // FB Changed (20261223): each live count uses its own report time. A report
  // with only the 1h count must not reuse an older 3h count from yesterday.
  test('live floor ignores a count from an older report', () {
    final support = Directory.systemTemp.createTempSync('tempest_floor_time');
    addTearDown(() => support.deleteSync(recursive: true));
    var now = DateTime(2026, 12, 23, 23, 50);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.lightningStats = const LightningStats(todayCount: 5);
    controller.lightningStatsTime = now;
    controller.applyObservationForTest(
      _observation(now.toUtc(), last1h: 50, last3h: 181),
    );
    // The 23:50 report's 1h and 3h windows are wholly inside Dec 23.
    expect(controller.lightningToday, 181);
    now = DateTime(2026, 12, 24, 3, 5);
    controller.applyObservationForTest(
      _observation(
        DateTime(2026, 12, 24, 3, 0).toUtc(),
        last1h: 40,
      ),
    );
    // Only the 1h count has a report from today, so the old 3h count and stats
    // row must not push today back up to 181.
    expect(controller.lightningToday, 40);
  });
}
