// Tempest Console
// FB Changed (20261223): this focused test sends raw WebSocket frames through
// the real socket message handler and the real controller callbacks into the
// live wind, rain rate, and lightning tiles. The Rain tile total must stay on
// the REST forecast value, not the WebSocket daily rain field.
// // FB Changed (20261223): this focused test sends raw WebSocket frames through
// // the real socket message handler and the real controller callbacks into the
// // live wind, rain, and lightning tiles.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/units.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

List<dynamic> _obsStRow({
  required DateTime time,
  required double dayRain,
  required double rainAccumulated,
}) {
  return <dynamic>[
    time.toUtc().millisecondsSinceEpoch ~/ 1000, // 0 timestamp
    1.0, // 1 wind lull
    2.0, // 2 wind average
    3.0, // 3 wind gust
    90.0, // 4 wind direction
    3, // 5 wind sample interval
    1013.0, // 6 station pressure
    10.0, // 7 temperature
    80.0, // 8 humidity
    0.0, // 9 illuminance
    0.0, // 10 UV
    0.0, // 11 solar radiation
    rainAccumulated, // 12 rain accumulated
    0, // 13 precipitation type
    10.0, // 14 strike distance
    0, // 15 strike count
    2.6, // 16 battery
    1, // 17 report interval
    dayRain, // 18 measured local day rain
    null, // 19 local day Rain Check interval
    null, // 20 local day Rain Check total (missing)
    0, // 21 precipitation analysis type
  ];
}

void main() {
  // FB Changed (20261223): the old test name is kept, commented, for history.
  // testWidgets('raw socket frames update the live wind, rain, and lightning tiles', (
  testWidgets('raw socket frames update live wind, rate and lightning only', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_socket_live');
    addTearDown(() => support.deleteSync(recursive: true));
    var now = DateTime.utc(2026, 12, 23, 18, 0, 0);
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      now: () => now,
    );
    addTearDown(controller.dispose);
    controller.token = 'test-token';
    controller.profile.stationId = '134458';
    final station = Station(
      id: 134458,
      name: 'Test Station',
      latitude: 40,
      longitude: -89,
      deviceId: 75015,
      timezoneOffsetMinutes: 0,
      elevation: 350,
      deviceAgl: 2,
    );
    controller.station = station;
    // FB Changed (20261223): set the REST forecast total the Rain tile must
    // show. The WebSocket daily rain frames below must not change it.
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
    final socket = controller.prepareSocketForTest(station);
    expect(socket, isNotNull);

    const windTile = TileSpec(
      id: 'wind',
      type: 'wind',
      title: 'Wind',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );
    const rainTile = TileSpec(
      id: 'rain',
      type: 'rain',
      title: 'Rain',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );
    const lightningTile = TileSpec(
      id: 'lightning',
      type: 'lightning',
      title: 'Lightning',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnimatedBuilder(
            animation: controller,
            builder: (context, _) {
              return Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 220,
                      height: 170,
                      child: TileBuilder(
                        tile: windTile,
                        controller: controller,
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 220,
                      height: 170,
                      child: TileBuilder(
                        tile: rainTile,
                        controller: controller,
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 220,
                      height: 170,
                      child: TileBuilder(
                        tile: lightningTile,
                        controller: controller,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    final units = controller.profile.units;

    // obs_st is the real WebSocket frame that carries the live rain fields.
    // FB Changed (20261223): the daily rain field is parsed, but the Rain tile
    // total must stay on the REST forecast 0.30 in value.
    socket!.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'obs_st',
        'obs': [
          _obsStRow(time: now, dayRain: 2.54, rainAccumulated: 0),
        ],
      }),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(controller.observation, isNotNull);
    expect(controller.observation!.dayRain, closeTo(2.54, 0.001));
    // expect(find.text(units.rainLabel(2.54)), findsOneWidget);
    // FB Changed (20261223): the REST forecast total is shown, not the
    // WebSocket daily rain value.
    expect(find.text(units.rainLabel(2.54)), findsNothing);
    expect(find.text(units.rainLabel(7.65)), findsOneWidget);
    expect(controller.rainToday, closeTo(7.65, 0.0001));
    expect(
      find.text('From ${Units.compass(90)} · 90°'),
      findsOneWidget,
    );

    // A rapid_wind frame changes the wind tile before the next obs_st frame.
    now = now.add(const Duration(seconds: 3));
    final rapidTime = now;
    socket.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'rapid_wind',
        'ob': [
          rapidTime.millisecondsSinceEpoch ~/ 1000,
          8.0,
          180.0,
        ],
      }),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(controller.rapidWind, isNotNull);
    expect(controller.rapidWind!.speed, closeTo(8, 0.001));
    expect(controller.rapidWind!.direction, closeTo(180, 0.001));
    expect(controller.liveWind?.speed, closeTo(8, 0.001));
    expect(
      find.text(units.windSpeed(8).toStringAsFixed(0)),
      findsOneWidget,
    );
    expect(
      find.text('From ${Units.compass(180)} · 180°'),
      findsOneWidget,
    );
    expect(controller.updatedForTile('wind'), rapidTime);

    // The next obs_st frame carries a higher live rain total.
    now = now.add(const Duration(minutes: 1));
    socket.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'obs_st',
        'obs': [
          _obsStRow(time: now, dayRain: 3.81, rainAccumulated: 0.5),
        ],
      }),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(controller.observation!.dayRain, closeTo(3.81, 0.001));
    // expect(find.text(units.rainLabel(2.54)), findsNothing);
    // expect(find.text(units.rainLabel(3.81)), findsOneWidget);
    // FB Changed (20261223): the higher WebSocket daily rain must not raise
    // the REST forecast total on the tile.
    expect(find.text(units.rainLabel(2.54)), findsNothing);
    expect(find.text(units.rainLabel(3.81)), findsNothing);
    expect(find.text(units.rainLabel(7.65)), findsOneWidget);
    expect(controller.rainToday, closeTo(7.65, 0.0001));
    // 0.5 mm over 63 seconds is 28.57 mm/h, which the tile calls Heavy rain.
    expect(controller.rainRate, isNotNull);
    expect(controller.rainRate!, closeTo(28.5714, 0.01));
    expect(find.textContaining('Heavy rain'), findsOneWidget);

    // An evt_strike frame updates the last strike and flashes the tile.
    final strikeTime = now;
    socket.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'evt_strike',
        'evt': [
          strikeTime.millisecondsSinceEpoch ~/ 1000,
          34.0,
          0,
        ],
      }),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(controller.lastStrike, isNotNull);
    expect(controller.lastStrike!.distanceKm, closeTo(34, 0.001));
    expect(controller.lastStrike!.time, strikeTime);
    expect(find.textContaining('34 km'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 325));
    final flash = find.byKey(const ValueKey('lightning-flash'));
    final flashBox = tester.widget<Container>(flash);
    expect((flashBox.decoration! as BoxDecoration).color, isNotNull);

    await tester.pumpWidget(const SizedBox());
  });
}
