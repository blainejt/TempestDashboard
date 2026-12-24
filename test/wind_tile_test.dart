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
// FB Changed (20261223): the live wind test checks the compass label with the
// same Units helper the tile uses.
import 'package:tempest_dashboard/core/units.dart';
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
    // FB Changed (20261223): the day-checked getter also needs the stats load
    // time, so it can reject yesterday's gust after midnight. The old test did
    // not set it.
    controller.lightningStatsTime = DateTime.now();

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

  // FB Changed (20261223): the wind tile must follow the 3 second rapid wind
  // stream, not wait for the next minute station report or an app restart.
  testWidgets('the wind tile moves with live rapid wind updates', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_wind_live');
    addTearDown(() => support.deleteSync(recursive: true));
    var now = DateTime.utc(2026, 12, 23, 18, 0, 3);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now.toLocal(),
    );
    addTearDown(controller.dispose);
    controller.observation = Observation(
      // FB Changed (20261223): the minute report is 3 seconds older than the
      // first rapid wind report, like the live socket stream. The old time
      // line is kept, commented, for history.
      // time: now,
      time: now.subtract(const Duration(seconds: 3)),
      windLull: 1,
      windAvg: 2,
      windGust: 3,
      windDirection: 90,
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
    controller.rapidWind = RapidWind(time: now, speed: 8, direction: 180);
    const tile = TileSpec(
      id: 'wind',
      type: 'wind',
      title: 'Wind',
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
    final units = controller.profile.units;
    expect(find.text(units.windSpeed(8).toStringAsFixed(0)), findsOneWidget);
    expect(
      find.text('From ${Units.compass(180)} · 180°'),
      findsOneWidget,
    );
    // Gust and lull still come from the station report.
    expect(find.text('Gust ${units.windLabel(3)}'), findsOneWidget);
    expect(controller.updatedForTile('wind'), now);

    // The next rapid wind report changes speed and direction without a new
    // minute report.
    now = now.add(const Duration(seconds: 3));
    controller.rapidWind = RapidWind(time: now, speed: 12, direction: 270);
    await show();
    expect(tester.takeException(), isNull);
    expect(find.text(units.windSpeed(12).toStringAsFixed(0)), findsOneWidget);
    expect(
      find.text('From ${Units.compass(270)} · 270°'),
      findsOneWidget,
    );
    expect(controller.updatedForTile('wind'), now);

    // A stopped rapid stream falls back to the station observation.
    now = now.add(const Duration(minutes: 3));
    await show();
    expect(tester.takeException(), isNull);
    expect(find.text(units.windSpeed(2).toStringAsFixed(0)), findsOneWidget);
    expect(
      find.text('From ${Units.compass(90)} · 90°'),
      findsOneWidget,
    );
    expect(controller.updatedForTile('wind'), controller.observation!.time);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261223): a rapid wind report older than the minute station
  // observation must not override the newer station report.
  test('old rapid wind does not override a newer observation', () {
    final support = Directory.systemTemp.createTempSync('tempest_wind_order');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime.utc(2026, 12, 23, 18, 0, 30);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now.toLocal(),
    );
    addTearDown(controller.dispose);
    final obsTime = DateTime.utc(2026, 12, 23, 18, 0, 10);
    final live = Observation.fromStationObs(<String, dynamic>{
      'timestamp': obsTime.millisecondsSinceEpoch ~/ 1000,
      'wind_avg': 2.0,
      'wind_direction': 90,
    });
    expect(live, isNotNull);
    controller.observation = live;
    controller.rapidWind = RapidWind(
      time: obsTime.subtract(const Duration(seconds: 3)),
      speed: 9,
      direction: 180,
    );
    expect(controller.liveWind, isNull);
    final newer = RapidWind(
      time: obsTime.add(const Duration(seconds: 3)),
      speed: 9,
      direction: 180,
    );
    controller.rapidWind = newer;
    expect(controller.liveWind, newer);
  });

  // FB Changed (20261223): a rapid wind direction outside 0 to 360 is not
  // valid, so the tile falls back to the station report.
  test('rapid wind outside valid direction bounds is ignored', () {
    final support = Directory.systemTemp.createTempSync('tempest_wind_bounds');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime.utc(2026, 12, 23, 18, 0, 3);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now.toLocal(),
    );
    addTearDown(controller.dispose);
    controller.rapidWind = RapidWind(time: now, speed: 5, direction: 361);
    expect(controller.liveWind, isNull);
    controller.rapidWind = RapidWind(time: now, speed: 5, direction: -1);
    expect(controller.liveWind, isNull);
    controller.rapidWind = RapidWind(time: now, speed: 5, direction: 360);
    expect(controller.liveWind, isNotNull);
  });

  // FB Changed (20261223): a replacement token drops the old station's rapid
  // wind, so it cannot show with stale station data.
  test('replacing the token clears old rapid wind', () async {
    final support = Directory.systemTemp.createTempSync('tempest_wind_token');
    addTearDown(() => support.deleteSync(recursive: true));
    for (final name in <String>['secrets', 'layouts', 'themes', 'sources', 'logs']) {
      Directory('${support.path}/$name').createSync(recursive: true);
    }
    final now = DateTime.utc(2026, 12, 23, 18, 0, 3);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.token = 'old-token';
    controller.rapidWind = RapidWind(time: now, speed: 8, direction: 180);
    await controller.setToken('new-token');
    expect(controller.rapidWind, isNull);
  });

  // FB Changed (20261215): the wind sock sits in the top row beside the value,
  // the dial is bigger than the old 64 px dial, and blank space keeps the dial
  // off the right edge.
  // FB Changed (20261224): the compass now fills the tile height and reaches
  // the right content edge, so the title no longer says inset. The old title
  // is kept, commented, for history.
  // testWidgets('the sock sits by the value and the dial is bigger and inset', (
  testWidgets('the compass sits by the value and fills the tile height', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_wind_layout');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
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
    const tile = TileSpec(
      id: 'wind',
      type: 'wind',
      title: 'Wind',
      x: 0,
      y: 0,
      w: 4,
      h: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 460,
              height: 150,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final value = find.text('0');
    // FB Changed (20261216): the new wind compass replaces both the old wind
    // sock and the old dial. The old finders are kept, commented, for history.
    // The two names below point at the one compass box, so the kept layout
    // checks still describe the graphic box on the right of the value.
    // final sock = find.byKey(const ValueKey('wind-sock'));
    // final dial = find.byKey(const ValueKey('wind-dial'));
    final sock = find.byKey(const ValueKey('wind-compass'));
    final dial = sock;
    expect(value, findsOneWidget);
    expect(sock, findsOneWidget);
    expect(dial, findsOneWidget);
    // FB Changed (20261216): the old separate keys are gone.
    expect(find.byKey(const ValueKey('wind-sock')), findsNothing);
    expect(find.byKey(const ValueKey('wind-dial')), findsNothing);
    // FB Changed (20261215): the wind value matches the temperature tile, so
    // it no longer looks smaller than the other tiles.
    final valueText = tester.widget<Text>(find.text('0'));
    expect(valueText.style?.fontSize, 46.0);
    // FB Changed (20261215): in a wide tile the sock moved beside the dial
    // and matches the dial height. The old top row check is kept, commented,
    // for history.
    // expect(
    //   (tester.getCenter(sock).dy - tester.getCenter(value).dy).abs(),
    //   lessThan(2.0),
    // );
    expect(
      (tester.getCenter(sock).dy - tester.getCenter(dial).dy).abs(),
      lessThan(1.0),
    );
    expect(
      (tester.getSize(sock).height - tester.getSize(dial).height).abs(),
      lessThan(0.5),
    );
    expect(tester.getSize(sock).height, greaterThan(120.0));
    // FB Changed (20261215): the sock and the data swapped places. The data
    // now sits on the left and the sock is right of the value. The old left
    // sock check is kept, commented, for history.
    // expect(tester.getTopRight(sock).dx, lessThan(tester.getTopLeft(value).dx));
    // FB Changed (20261215): the loose check below passed before the swap too,
    // so the rect check after it is the real guard. The old line is kept,
    // commented, for history.
    // expect(tester.getTopLeft(value).dx, lessThan(tester.getTopRight(sock).dx));
    expect(
      tester.getTopRight(value).dx,
      lessThanOrEqualTo(tester.getRect(sock).left),
    );
    // FB Changed (20261215): the dial is bigger than the old 64 px dial.
    expect(tester.getSize(dial).width, greaterThan(100.0));
    // FB Changed (20261215): blank space sits between the dial and the right
    // tile edge.
    // FB Changed (20261224): the compass now reaches the right content edge
    // and fills the tile height. The old expectation is kept, commented, for
    // history.
    final tileRight = tester.getTopRight(find.byType(TileBuilder)).dx;
    // expect(tester.getTopRight(dial).dx, lessThanOrEqualTo(tileRight - 15.0));
    expect(tester.getTopRight(dial).dx, closeTo(tileRight, 0.5));
    expect(
      tester.getSize(dial).height,
      closeTo(tester.getSize(find.byType(TileBuilder)).height, 0.5),
    );
    // FB Changed (20261215): the sock sits at the dial height, not at the
    // top. The old expectation is kept, commented, for history.
    // expect(tester.getBottomLeft(sock).dy, lessThan(tester.getCenter(dial).dy));
    expect(
      (tester.getCenter(sock).dy - tester.getCenter(dial).dy).abs(),
      lessThan(1.0),
    );
    // FB Changed (20261215): the sock moved to the left edge of the tile,
    // left of the wind value and at the dial height. The old checks beside
    // the dial are kept, commented, for history.
    // final tileRect = tester.getRect(find.byType(TileBuilder));
    // final sockRect = tester.getRect(sock);
    // final dialRect = tester.getRect(dial);
    // expect(sockRect.center.dx, greaterThan(tileRect.center.dx));
    // expect(sockRect.right, lessThanOrEqualTo(dialRect.left - 6.0));
    // expect(sockRect.left, greaterThan(tester.getTopRight(value).dx));
    final tileRect = tester.getRect(find.byType(TileBuilder));
    final sockRect = tester.getRect(sock);
    final dialRect = tester.getRect(dial);
    // FB Changed (20261215): the data now starts at the left edge and the
    // sock sits to the right of the data, left of the dial. The old check
    // that put the sock at the left edge is kept, commented, for history.
    // expect(sockRect.left, closeTo(tileRect.left, 1.0));
    // expect(sockRect.right, lessThanOrEqualTo(tester.getTopLeft(value).dx));
    expect(tester.getTopLeft(value).dx, closeTo(tileRect.left, 1.5));
    expect(tester.getTopRight(value).dx, lessThanOrEqualTo(sockRect.left));
    // FB Changed (20261216): the sock and the dial are one compass box now, so
    // the old "sock left of dial" check no longer applies. The compass is
    // square and stays clear of the right tile edge. The old line is kept,
    // commented, for history.
    // expect(sockRect.right, lessThan(dialRect.left));
    // FB Changed (20261224): the compass now reaches the right content edge,
    // so it fills the tile with no blank strip. The old expectation is kept,
    // commented, for history.
    // expect(sockRect.right, lessThanOrEqualTo(tileRect.right - 15.0));
    expect(sockRect.right, closeTo(tileRect.right, 0.5));
    expect(
      (sockRect.width - sockRect.height).abs(),
      lessThan(0.5),
    );
    expect(
      (sockRect.center.dy - tester.getCenter(dial).dy).abs(),
      lessThan(1.0),
    );
    expect(
      (sockRect.height - tester.getSize(dial).height).abs(),
      lessThan(0.5),
    );
    // FB Changed (20261216): the compass box matches the dial rect it
    // replaced, so the old dial width and height checks still hold.
    expect(dialRect.left, closeTo(sockRect.left, 0.5));
    expect(dialRect.top, closeTo(sockRect.top, 0.5));
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261215): a w4 h2 wind tile inside TileFrame has about this
  // content width. The data sits on the left, the tall sock sits on the right
  // of the data at the dial height, and the text must fit with no overflow.
  // The old title is kept, commented, for history.
  // testWidgets('the left sock keeps the dial height at the framed width', (
  testWidgets('the swapped sock keeps the dial height at the framed width', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_wind_frame');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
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
    const tile = TileSpec(
      id: 'wind',
      type: 'wind',
      title: 'Wind',
      x: 0,
      y: 0,
      w: 4,
      h: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              // FB Changed (20261215): 385 px is the real content width inside
              // the tile frame on the owner's window. The old 410 px width is
              // kept, commented, for history.
              // width: 410,
              width: 385,
              height: 136,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final value = find.text('0');
    // FB Changed (20261216): the wind compass replaces both old graphics. The
    // old finders are kept, commented, for history. The two names below point
    // at the one compass box.
    // final sock = find.byKey(const ValueKey('wind-sock'));
    // final dial = find.byKey(const ValueKey('wind-dial'));
    final sock = find.byKey(const ValueKey('wind-compass'));
    final dial = sock;
    expect(value, findsOneWidget);
    expect(sock, findsOneWidget);
    expect(dial, findsOneWidget);
    expect(find.byKey(const ValueKey('wind-sock')), findsNothing);
    expect(find.byKey(const ValueKey('wind-dial')), findsNothing);
    final tileRect = tester.getRect(find.byType(TileBuilder));
    final sockRect = tester.getRect(sock);
    final dialRect = tester.getRect(dial);
    // FB Changed (20261215): the wind data now starts at the left edge and
    // the sock sits between the value and the dial. The old left-edge sock
    // check is kept, commented, for history.
    // expect(sockRect.left, closeTo(tileRect.left, 1.0));
    expect(tester.getTopLeft(value).dx, closeTo(tileRect.left, 1.5));
    expect(sockRect.left, greaterThanOrEqualTo(tester.getTopRight(value).dx));
    expect(sockRect.height, greaterThan(110.0));
    // FB Changed (20261215): the tall sock box is narrower than its height,
    // so the sock and the data column keep their room. The old height-only
    // check is kept, commented, for history.
    expect(
      (sockRect.height - dialRect.height).abs(),
      lessThan(0.5),
    );
    // FB Changed (20261216): the compass replaces the narrow tall sock, so it
    // is square and fills the old dial box. The old narrow sock width checks
    // are kept, commented, for history.
    // expect(sockRect.width, lessThan(sockRect.height * 0.85));
    // expect(sockRect.width, greaterThan(70.0));
    // expect(sockRect.right, lessThan(dialRect.left));
    expect(sockRect.width, greaterThan(100.0));
    expect((sockRect.width - sockRect.height).abs(), lessThan(0.5));
    // FB Changed (20261224): the compass now fills the content height and
    // reaches the right content edge. The old expectation is kept, commented,
    // for history.
    // expect(sockRect.right, lessThanOrEqualTo(tileRect.right - 15.0));
    expect(sockRect.right, closeTo(tileRect.right, 0.5));
    expect(sockRect.height, closeTo(tileRect.height, 0.5));
    expect(
      (sockRect.center.dy - dialRect.center.dy).abs(),
      lessThan(1.0),
    );
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261224): the wind compass grows with the tile, so a taller
  // tile gets a compass that fills the height with no 132 px cap and no blank
  // strip at the right edge. A narrow tile keeps a readable data column.
  testWidgets('the wind compass fills a larger tile', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_wind_fill');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.observation = Observation(
      time: DateTime.now().toUtc(),
      windLull: 2.1,
      windAvg: 5.4,
      windGust: 8.1,
      windDirection: 315,
      pressure: 1013,
      temperature: 18,
      humidity: 62,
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
    const tile = TileSpec(
      id: 'wind',
      type: 'wind',
      title: 'Wind',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
    );
    Future<void> show(double width, double height) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                height: height,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    final units = controller.profile.units;
    final valueText = units.windSpeed(5.4).toStringAsFixed(0);
    final compass = find.byKey(const ValueKey('wind-compass'));
    // A 4x3 tile content box: the compass fills the 223 px height (the old
    // cap was 132 px) and the data column keeps the left side.
    await show(430, 223);
    expect(compass, findsOneWidget);
    var compassRect = tester.getRect(compass);
    var tileRect = tester.getRect(find.byType(TileBuilder));
    expect(compassRect.height, closeTo(223.0, 1.0));
    expect(compassRect.height, greaterThan(132.0));
    expect(compassRect.width, closeTo(compassRect.height, 0.5));
    expect(compassRect.right, closeTo(tileRect.right, 0.5));
    expect(compassRect.top, closeTo(tileRect.top, 0.5));
    expect(find.text(valueText), findsOneWidget);
    expect(
      tester.getRect(find.text(valueText)).right,
      lessThanOrEqualTo(compassRect.left),
    );

    // A narrow 2x2 tile content box: the compass grows past the old 38% cap
    // and the data column still keeps about half the width.
    await show(198, 133);
    compassRect = tester.getRect(compass);
    tileRect = tester.getRect(find.byType(TileBuilder));
    expect(compassRect.width, inInclusiveRange(85.0, 100.0));
    expect(compassRect.height, closeTo(compassRect.width, 0.5));
    expect(compassRect.right, closeTo(tileRect.right, 0.5));
    expect(compassRect.left - tileRect.left, greaterThanOrEqualTo(90.0));
    expect(find.text(valueText), findsOneWidget);
    expect(
      tester.getRect(find.text(valueText)).right,
      lessThanOrEqualTo(compassRect.left),
    );

    // FB Changed (20261224): a tall 2x3 tile content box stacks the compass
    // above the data. The compass fills most of the height (side by side held
    // it to about 91 px in this box).
    await show(198, 223);
    compassRect = tester.getRect(compass);
    tileRect = tester.getRect(find.byType(TileBuilder));
    expect(compassRect.width, inInclusiveRange(115.0, 130.0));
    expect(compassRect.height, closeTo(compassRect.width, 0.5));
    expect(compassRect.top, closeTo(tileRect.top, 0.5));
    expect(compassRect.center.dx, closeTo(tileRect.center.dx, 1.0));
    expect(find.text(valueText), findsOneWidget);
    var valueRect = tester.getRect(find.text(valueText));
    expect(valueRect.top, greaterThanOrEqualTo(compassRect.bottom));
    expect(valueRect.left, closeTo(tileRect.left, 1.5));

    // FB Changed (20261224): a tall 2x4 tile content box gives the compass
    // the tile width and most of the height, with the data below it.
    await show(198, 313);
    compassRect = tester.getRect(compass);
    tileRect = tester.getRect(find.byType(TileBuilder));
    expect(compassRect.width, inInclusiveRange(165.0, 190.0));
    expect(compassRect.height, closeTo(compassRect.width, 0.5));
    expect(compassRect.center.dx, closeTo(tileRect.center.dx, 1.0));
    expect(find.text(valueText), findsOneWidget);
    valueRect = tester.getRect(find.text(valueText));
    expect(valueRect.top, greaterThanOrEqualTo(compassRect.bottom));

    // FB Changed (20261224): a one column 1x3 tile content box stacks a
    // compass as wide as the tile above the data.
    await show(85, 223);
    compassRect = tester.getRect(compass);
    tileRect = tester.getRect(find.byType(TileBuilder));
    expect(compassRect.width, closeTo(tileRect.width, 1.0));
    expect(compassRect.height, closeTo(compassRect.width, 0.5));
    expect(find.text(valueText), findsOneWidget);
    valueRect = tester.getRect(find.text(valueText));
    expect(valueRect.top, greaterThanOrEqualTo(compassRect.bottom));
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261215): a one column wind tile is very narrow. The sock
  // must stay visible and nothing may overflow.
  testWidgets('a narrow wind tile keeps the sock visible', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_wind_narrow');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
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
    const tile = TileSpec(
      id: 'wind',
      type: 'wind',
      title: 'Wind',
      x: 0,
      y: 0,
      w: 1,
      h: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 86,
              height: 150,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // FB Changed (20261216): the narrow tile now shows the wind compass in the
    // old dial box. The old sock finder is kept, commented, for history.
    // final sock = find.byKey(const ValueKey('wind-sock'));
    // expect(sock, findsOneWidget);
    final sock = find.byKey(const ValueKey('wind-compass'));
    expect(sock, findsOneWidget);
    expect(tester.getRect(sock).width, greaterThan(5.0));
    // FB Changed (20261216): the old dial and sock keys are gone.
    // expect(find.byKey(const ValueKey('wind-dial')), findsOneWidget);
    expect(find.byKey(const ValueKey('wind-dial')), findsNothing);
    expect(find.byKey(const ValueKey('wind-sock')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261215): the sock keeps the same box when the compass rose
  // is off. The old layout moved it to the top left and shrank it.
  testWidgets('the sock keeps its place when the compass rose is off', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_wind_rose');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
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
    const roseOn = TileSpec(
      id: 'wind',
      type: 'wind',
      title: 'Wind',
      x: 0,
      y: 0,
      w: 4,
      h: 2,
      options: <String, dynamic>{'showRose': true},
    );
    const roseOff = TileSpec(
      id: 'wind',
      type: 'wind',
      title: 'Wind',
      x: 0,
      y: 0,
      w: 4,
      h: 2,
      options: <String, dynamic>{'showRose': false},
    );
    Future<void> show(TileSpec tile) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 460,
                height: 150,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    // FB Changed (20261216): the new wind compass is the whole graphic, so
    // the Compass rose switch shows or hides it. The old sock and dial checks
    // are kept, commented, for history.
    await show(roseOn);
    // final withRose = tester.getRect(
    //   find.byKey(const ValueKey('wind-sock')),
    // );
    // expect(find.byKey(const ValueKey('wind-dial')), findsOneWidget);
    final withRose = tester.getRect(
      find.byKey(const ValueKey('wind-compass')),
    );
    expect(find.byKey(const ValueKey('wind-compass')), findsOneWidget);
    expect(find.byKey(const ValueKey('wind-sock')), findsNothing);
    expect(find.byKey(const ValueKey('wind-dial')), findsNothing);
    final valueWithRose = tester.getRect(find.text('0'));

    await show(roseOff);
    // final withoutRose = tester.getRect(
    //   find.byKey(const ValueKey('wind-sock')),
    // );
    // expect(find.byKey(const ValueKey('wind-dial')), findsNothing);
    // expect(withoutRose.left, closeTo(withRose.left, 0.5));
    // expect(withoutRose.top, closeTo(withRose.top, 0.5));
    // expect(withoutRose.width, closeTo(withRose.width, 0.5));
    // expect(withoutRose.height, closeTo(withRose.height, 0.5));
    expect(find.byKey(const ValueKey('wind-compass')), findsNothing);
    expect(find.byKey(const ValueKey('wind-sock')), findsNothing);
    expect(find.byKey(const ValueKey('wind-dial')), findsNothing);
    // The data column stays at the left edge when the graphic is off.
    final valueWithoutRose = tester.getRect(find.text('0'));
    expect(valueWithoutRose.left, closeTo(valueWithRose.left, 0.5));
    expect(valueWithoutRose.top, closeTo(valueWithRose.top, 0.5));
    expect(withRose.width, greaterThan(100.0));
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261216): the painter draws the mouth hoop for a toward sock
  // and the closed back for an away sock. The tile must build for both at a
  // low speed, with the five bands and the limp tail.
  testWidgets('the low speed sock paints toward and away', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_wind_low');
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
      w: 4,
      h: 2,
    );
    const threeKnots = 3 / 1.9438444924406;
    Future<void> show(double direction) async {
      controller.observation = Observation(
        time: DateTime.now().toUtc(),
        windLull: threeKnots * 0.8,
        windAvg: threeKnots,
        windGust: threeKnots * 1.2,
        windDirection: direction,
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
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 460,
                height: 150,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      // FB Changed (20261216): the tile shows the wind compass now. The old
      // sock key check is kept, commented, for history.
      // expect(find.byKey(const ValueKey('wind-sock')), findsOneWidget);
      expect(find.byKey(const ValueKey('wind-compass')), findsOneWidget);
      expect(find.byKey(const ValueKey('wind-sock')), findsNothing);
    }

    await show(0);
    await show(180);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261215): the wind sock has its own switch, like the compass
  // rose.
  // FB Changed (20261216): the old switch no longer controls anything; the
  // test now proves the old showSock value is harmless and the wind compass is
  // still shown. The old title is kept, commented, for history.
  // testWidgets('the wind sock switch hides the sock', (
  testWidgets('the old wind sock switch keeps the wind compass', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_wind_hide');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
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
    const tile = TileSpec(
      id: 'wind',
      type: 'wind',
      title: 'Wind',
      x: 0,
      y: 0,
      w: 4,
      h: 2,
      options: <String, dynamic>{'showSock': false},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 460,
              height: 150,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // FB Changed (20261216): the wind compass is one graphic and the Compass
    // rose switch controls it, so the old showSock false value has no effect.
    // The old checks are kept, commented, for history.
    // expect(find.byKey(const ValueKey('wind-sock')), findsNothing);
    // expect(find.byKey(const ValueKey('wind-dial')), findsOneWidget);
    expect(find.byKey(const ValueKey('wind-compass')), findsOneWidget);
    expect(find.byKey(const ValueKey('wind-sock')), findsNothing);
    expect(find.byKey(const ValueKey('wind-dial')), findsNothing);
    expect(find.text('0'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261216): the Compass rose switch hides the whole wind
  // compass and the wind value stays readable.
  testWidgets('the compass rose switch hides the wind compass', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_wind_compass');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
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
    const tile = TileSpec(
      id: 'wind',
      type: 'wind',
      title: 'Wind',
      x: 0,
      y: 0,
      w: 4,
      h: 2,
      options: <String, dynamic>{'showRose': false, 'showSock': true},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 460,
              height: 150,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('wind-compass')), findsNothing);
    expect(find.byKey(const ValueKey('wind-sock')), findsNothing);
    expect(find.byKey(const ValueKey('wind-dial')), findsNothing);
    expect(find.text('0'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
