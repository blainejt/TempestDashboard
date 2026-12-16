// Tempest Console
// FB Changed (20261214): added this test for the measured one hour and ten
// minute temperature trend.

// FB Changed (20261216): the 24 hour difference test needs a controller, a
// temporary support folder and the station observation model.
import 'dart:convert';
import 'dart:io';

// FB Changed (20261216): the end to end trend test renders the tile too.
// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261216): the end to end trend test mocks the WeatherFlow
// history responses.
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// FB Changed (20261216): the 24 hour difference test uses the app folders and
// the observation model.
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
// FB Changed (20261214): the day extreme choice needs the history row type.
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/weatherflow/weatherflow_client.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// FB Changed (20261215): the trend test checks the Fahrenheit label too.
import 'package:tempest_dashboard/core/units.dart';
// FB Changed (20261216): the end to end test renders the temperature tile.
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

void main() {
  test('the nearest measured samples give the 1h and 10m changes', () {
    final now = DateTime.utc(2026, 12, 14, 12);
    final history = <PressurePoint>[
      PressurePoint(now.subtract(const Duration(minutes: 65)), 9.0),
      PressurePoint(now.subtract(const Duration(hours: 1)), 10.0),
      PressurePoint(now.subtract(const Duration(minutes: 11)), 11.0),
      PressurePoint(now.subtract(const Duration(minutes: 10)), 11.2),
    ];

    expect(
      temperatureChangeFromHistory(
        history,
        now,
        12.0,
        const Duration(hours: 1),
        const Duration(minutes: 20),
      ),
      closeTo(2.0, 0.0001),
    );
    expect(
      temperatureChangeFromHistory(
        history,
        now,
        12.0,
        const Duration(minutes: 10),
        const Duration(minutes: 6),
      ),
      closeTo(0.8, 0.0001),
    );
  });

  test('a history gap gives no trend', () {
    final now = DateTime.utc(2026, 12, 14, 12);
    final history = <PressurePoint>[
      PressurePoint(now.subtract(const Duration(hours: 5)), 10.0),
    ];

    expect(
      temperatureChangeFromHistory(
        history,
        now,
        12.0,
        const Duration(hours: 1),
        const Duration(minutes: 20),
      ),
      isNull,
    );
  });

  // FB Changed (20261214): the low first appeared at 08:26 in one minute rows.
  // The five minute bucket row at 08:30 carries the same value, and the first
  // minute must win, so the tile no longer says 08:30.
  test('a flat low keeps the first minute it happened', () {
    final samples = <TemperatureSample>[
      TemperatureSample(DateTime.utc(2026, 12, 14, 14, 26), -0.4),
      TemperatureSample(DateTime.utc(2026, 12, 14, 14, 30), -0.4),
      TemperatureSample(DateTime.utc(2026, 12, 14, 14, 45), -0.4),
      TemperatureSample(DateTime.utc(2026, 12, 14, 19, 55), 8.8),
    ];
    final low = dayExtremeFrom(samples, high: false);
    final high = dayExtremeFrom(samples, high: true);
    expect(low, isNotNull);
    expect(low!.value, -0.4);
    expect(low.time, DateTime.utc(2026, 12, 14, 14, 26));
    expect(high, isNotNull);
    expect(high!.value, 8.8);
    expect(high.time, DateTime.utc(2026, 12, 14, 19, 55));
    expect(dayExtremeFrom(const <TemperatureSample>[], high: true), isNull);
  });

  test('a sample after the current time is not used', () {
    final now = DateTime.utc(2026, 12, 14, 12);
    final history = <PressurePoint>[
      PressurePoint(now.add(const Duration(minutes: 10)), 10.0),
    ];

    expect(
      temperatureChangeFromHistory(
        history,
        now,
        12.0,
        const Duration(minutes: 10),
        const Duration(minutes: 30),
      ),
      isNull,
    );
  });

  // FB Changed (20261215): the trend history now uses the station's one minute
  // rows. The 1h and 10m targets pick the minute row, not the later five
  // minute row, and the raw change is kept without rounding.
  test('one minute rows give the full change at the target minute', () {
    final now = DateTime.utc(2026, 12, 15, 16, 13, 14);
    final history = <PressurePoint>[
      PressurePoint(DateTime.utc(2026, 12, 15, 15, 12), 0.1),
      PressurePoint(DateTime.utc(2026, 12, 15, 15, 13), 0.1),
      PressurePoint(DateTime.utc(2026, 12, 15, 15, 15), 0.3),
      PressurePoint(DateTime.utc(2026, 12, 15, 16, 2), 3.1),
      PressurePoint(DateTime.utc(2026, 12, 15, 16, 3), 3.1),
      PressurePoint(DateTime.utc(2026, 12, 15, 16, 5), 3.3),
    ];
    final change1h = temperatureChangeFromHistory(
      history,
      now,
      3.8,
      const Duration(hours: 1),
      const Duration(minutes: 10),
    );
    final change10m = temperatureChangeFromHistory(
      history,
      now,
      3.8,
      const Duration(minutes: 10),
      const Duration(minutes: 6),
    );
    expect(change1h, closeTo(3.7, 0.000001));
    expect(change10m, closeTo(0.7, 0.000001));
    const fahrenheit = Units(temp: TempUnit.fahrenheit);
    expect(fahrenheit.temperatureDeltaLabel(change1h!.abs()), '6.7°F');
    expect(fahrenheit.temperatureDeltaLabel(change10m!.abs()), '1.3°F');
  });

  // FB Changed (20261216): the PiConsole 3h rate uses the row nearest three
  // hours ago and divides by the actual elapsed hours. The live numbers that
  // gave +3.1 F for the 1h change give +3.8 F/hr for the PiConsole rate.
  test('the PiConsole 3h rate uses the actual elapsed hours', () {
    final now = DateTime.utc(2026, 12, 16, 17, 20);
    final history = <PressurePoint>[
      PressurePoint(now.subtract(const Duration(hours: 3)), 3.8),
      PressurePoint(now.subtract(const Duration(hours: 1)), 8.4),
    ];
    final rate = temperatureRateFromHistory(
      history,
      now,
      10.1,
      const Duration(hours: 3),
      const Duration(minutes: 5),
    );
    expect(rate, isNotNull);
    final value = rate!;
    expect(value, closeTo(2.1, 0.0001));
    const fahrenheit = Units(temp: TempUnit.fahrenheit);
    expect(fahrenheit.temperatureDeltaLabel(value.abs()), '3.8°F');
    // The rate uses the real gap between the two readings, not a fixed 3.
    final actual = temperatureRateFromHistory(
      <PressurePoint>[
        PressurePoint(now.subtract(const Duration(hours: 3, minutes: 3)), 3.8),
      ],
      now,
      10.1,
      const Duration(hours: 3),
      const Duration(minutes: 5),
    );
    expect(actual, isNotNull);
    expect(actual!, closeTo(6.3 / 3.05, 0.0001));
    // A row more than five minutes from three hours ago gives no rate.
    expect(
      temperatureRateFromHistory(
        <PressurePoint>[
          PressurePoint(
            now.subtract(const Duration(hours: 3, minutes: 6)),
            3.8,
          ),
        ],
        now,
        10.1,
        const Duration(hours: 3),
        const Duration(minutes: 5),
      ),
      isNull,
    );
    // FB Changed (20261216): a row exactly five minutes from three hours ago
    // is not accepted, because PiConsole uses a strict five minute window.
    expect(
      temperatureRateFromHistory(
        <PressurePoint>[
          PressurePoint(now.subtract(const Duration(hours: 3, minutes: 5)), 3.8),
        ],
        now,
        10.1,
        const Duration(hours: 3),
        const Duration(minutes: 5),
      ),
      isNull,
    );
    // A bad current value gives no rate.
    expect(
      temperatureRateFromHistory(
        history,
        now,
        double.nan,
        const Duration(hours: 3),
        const Duration(minutes: 5),
      ),
      isNull,
    );
  });

  // FB Changed (20261215): the trend history keeps one row per minute and the
  // one minute row wins over a five minute row at the same minute.
  test('trend history keeps one row per minute and one minute rows win', () {
    final minute = DateTime.utc(2026, 12, 15, 16, 0);
    final rows = trendHistoryFrom(<TemperatureSample>[
      TemperatureSample(minute.add(const Duration(minutes: 1)), 3.8),
      TemperatureSample(minute, 3.71),
      TemperatureSample(minute, 3.66),
      TemperatureSample(minute.subtract(const Duration(minutes: 5)), 3.5),
    ]);
    expect(rows.length, 3);
    expect(rows[0].time, minute.subtract(const Duration(minutes: 5)));
    expect(rows[1].time, minute);
    expect(rows[1].value, 3.71);
    expect(rows[2].time, minute.add(const Duration(minutes: 1)));
    expect(trendHistoryFrom(const <TemperatureSample>[]), isEmpty);
  });

  // FB Changed (20261215): rows from before midnight join the rows from today,
  // so the trend works across the date change. A single row is not a trend.
  test('trend history joins rows from before and after midnight', () {
    final midnight = DateTime.utc(2026, 12, 16);
    final rows = trendHistoryFrom(<TemperatureSample>[
      TemperatureSample(midnight.add(const Duration(minutes: 2)), 1.0),
      TemperatureSample(midnight.subtract(const Duration(minutes: 2)), 0.8),
      TemperatureSample(midnight.subtract(const Duration(minutes: 5)), 0.7),
    ]);
    expect(rows.map((row) => row.value).toList(), <double>[0.7, 0.8, 1.0]);
    expect(rows.first.time.isBefore(midnight), isTrue);
    expect(rows.last.time.isAfter(midnight), isTrue);
    expect(
      trendHistoryFrom(<TemperatureSample>[
        TemperatureSample(midnight, 0.9),
      ]).length,
      1,
    );
  });

  // FB Changed (20261215): the pressure seed uses the same minute rule. The
  // one minute row wins over a five minute fallback row at the same minute,
  // and the pressure travels with the row.
  test('minute rows keep one row per minute and keep pressure', () {
    final minute = DateTime.utc(2026, 12, 15, 16, 0);
    final rows = minuteSamples(<TemperatureSample>[
      TemperatureSample(minute, 3.71, pressure: 1017.9),
      TemperatureSample(minute, 3.66, pressure: 975.7),
      TemperatureSample(
        minute.subtract(const Duration(minutes: 5)),
        3.5,
        pressure: 1017.8,
      ),
    ]);
    expect(rows.length, 2);
    expect(rows.first.pressure, 1017.8);
    expect(rows.last.value, 3.71);
    expect(rows.last.pressure, 1017.9);
  });

  // FB Changed (20261215): the pressure history keeps every minute row over
  // the three and a half hour window, not a 120 point cap. A later reading
  // in the same minute replaces the first, and old points fall away.
  test('pressure history keeps every minute and replaces one minute', () {
    final start = DateTime.utc(2026, 12, 15, 12);
    final history = <PressurePoint>[];
    for (var i = 0; i < 181; i++) {
      addPressurePoint(
        history,
        start.add(Duration(minutes: i)),
        1017.0 + i * 0.01,
      );
    }
    expect(history.length, 181);
    final lastMinute = start.add(const Duration(minutes: 180));
    addPressurePoint(
      history,
      lastMinute.add(const Duration(seconds: 30)),
      1019.5,
    );
    expect(history.length, 181);
    expect(history.last.value, 1019.5);
    expect(history.last.time, lastMinute.add(const Duration(seconds: 30)));
    addPressurePoint(
      history,
      lastMinute.add(const Duration(minutes: 120)),
      1020.0,
    );
    // The point at 17:00 keeps rows from 13:30 on, so the row at 13:30 stays
    // and the row at 13:29 is dropped.
    expect(
      history.first.time.toUtc(),
      start.add(const Duration(hours: 1, minutes: 30)),
    );
    expect(
      history.any(
        (point) =>
            point.time.toUtc() ==
            start.add(const Duration(hours: 1, minutes: 29)),
      ),
      isFalse,
    );
    expect(history.any((point) => point.value == 1019.5), isTrue);
    addPressurePoint(
      history,
      lastMinute.add(const Duration(minutes: 121)),
      0,
    );
    expect(history.last.value, 1020.0);
  });

  // FB Changed (20261215): a socket report has only station pressure. The
  // station elevation and the device height reduce it to sea level, the way
  // PiConsole does. The live station values are 975.7 mbar at 353.54 m and
  // 2.286 m, with a sea level value of 1017.9 mbar.
  test('sea level pressure comes from station pressure and height', () {
    final reduced = seaLevelPressureFrom(975.7, 353.541, 2.286);
    expect(reduced, isNotNull);
    expect(reduced!, closeTo(1017.88, 0.05));
    // Without the device height the value is a little lower, as PiConsole's
    // formula gives.
    final ground = seaLevelPressureFrom(975.7, 353.541, null);
    expect(ground, isNotNull);
    expect(ground!, closeTo(1017.6, 0.1));
    // Missing or bad inputs give null, so the caller keeps its fallback.
    expect(seaLevelPressureFrom(975.7, null, 2.286), isNull);
    expect(seaLevelPressureFrom(0, 353.541, 2.286), isNull);
    expect(seaLevelPressureFrom(975.7, double.nan, 2.286), isNull);
    expect(seaLevelPressureFrom(975.7, 0, 0), 975.7);
  });

  // FB Changed (20261215): the history seed reduces a raw station pressure
  // row with the station height, so it matches the live sea level value and
  // does not create a huge false pressure trend. A sea level row is used as
  // is, and a bad row gives null.
  test('a history row on station pressure reduces to sea level', () {
    final minute = DateTime.utc(2026, 12, 15, 16, 0);
    // FB Changed (20261215): DateTime.utc is not const, so the sample uses
    // final. The const line is kept, commented, for history.
    // const raw = TemperatureSample(
    final raw = TemperatureSample(
      DateTime.utc(2026, 12, 15, 16, 0),
      7.5,
      pressure: 975.7,
      pressureIsStation: true,
    );
    final reduced = seaLevelPressureForHistorySample(
      raw,
      elevation: 353.541,
      height: 2.286,
    );
    expect(reduced, isNotNull);
    expect(reduced!, closeTo(1017.88, 0.05));
    final sea = TemperatureSample(minute, 7.5, pressure: 1017.9);
    expect(
      seaLevelPressureForHistorySample(
        sea,
        elevation: 353.541,
        height: 2.286,
      ),
      1017.9,
    );
    // FB Changed (20261215): a final sample replaces the non-const DateTime
    // sample. The old line is kept, commented, for history.
    // const bad = TemperatureSample(
    final bad = TemperatureSample(
      DateTime.utc(2026, 12, 15, 16, 0),
      7.5,
      pressure: double.nan,
      pressureIsStation: true,
    );
    expect(
      seaLevelPressureForHistorySample(
        bad,
        elevation: 353.541,
        height: 2.286,
      ),
      isNull,
    );
    // FB Changed (20261215): a final sample replaces the non-const DateTime
    // sample. The old line is kept, commented, for history.
    // const none = TemperatureSample(
    final none = TemperatureSample(
      DateTime.utc(2026, 12, 15, 16, 0),
      7.5,
    );
    expect(
      seaLevelPressureForHistorySample(
        none,
        elevation: 353.541,
        height: 2.286,
      ),
      isNull,
    );
    // FB Changed (20261215): without station elevation the raw station
    // pressure is kept as the history value, the same fallback the live tile
    // uses, so the history is not dropped.
    expect(
      seaLevelPressureForHistorySample(
        raw,
        elevation: null,
        height: null,
      ),
      975.7,
    );
  });

  // FB Changed (20261215): a bad current temperature gives no trend, and a
  // bad history row is skipped instead of making a NaN trend.
  test('a bad temperature value gives no trend', () {
    final now = DateTime.utc(2026, 12, 15, 12);
    final history = <PressurePoint>[
      PressurePoint(now.subtract(const Duration(hours: 1)), double.nan),
      PressurePoint(now.subtract(const Duration(hours: 1)), 9.0),
    ];
    expect(
      temperatureChangeFromHistory(
        history,
        now,
        10.0,
        const Duration(hours: 1),
        const Duration(minutes: 10),
      ),
      1.0,
    );
    expect(
      temperatureChangeFromHistory(
        history,
        now,
        double.nan,
        const Duration(hours: 1),
        const Duration(minutes: 10),
      ),
      isNull,
    );
    // FB Changed (20261215): a bad day row is skipped, a flat low keeps its
    // first minute, and a day with only bad rows gives no extreme.
    final daySamples = <TemperatureSample>[
      TemperatureSample(now, double.nan),
      TemperatureSample(now.subtract(const Duration(minutes: 5)), 8.0),
      TemperatureSample(now.subtract(const Duration(minutes: 10)), 8.0),
      TemperatureSample(now.subtract(const Duration(minutes: 15)), 12.0),
    ];
    final high = dayExtremeFrom(daySamples, high: true);
    expect(high, isNotNull);
    expect(high!.value, 12.0);
    expect(high.time, now.subtract(const Duration(minutes: 15)));
    final low = dayExtremeFrom(daySamples, high: false);
    expect(low, isNotNull);
    expect(low!.value, 8.0);
    expect(low.time, now.subtract(const Duration(minutes: 5)));
    expect(
      dayExtremeFrom(
        <TemperatureSample>[TemperatureSample(now, double.nan)],
        high: true,
      ),
      isNull,
    );
  });

  // FB Changed (20261216): the 24 hour difference picks the row nearest the
  // current reading time minus 24 hours from the full yesterday window, not a
  // value frozen at the last history refresh. The saved single value stays
  // the fallback when the window is empty.
  test('the 24 hour difference follows the reading time', () async {
    final support = Directory.systemTemp.createTempSync('tempest_temp_24h');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final now = DateTime.utc(2026, 12, 16, 2);
    Observation observation(double temperature, DateTime time) => Observation(
      time: time,
      windLull: 0,
      windAvg: 0,
      windGust: 0,
      windDirection: 0,
      pressure: 1013.2,
      temperature: temperature,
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
    controller.observation = observation(10.0, now);
    controller.temperature24hAgo = 4.0;
    controller.temperature24hSamples
      ..clear()
      ..add(
        PressurePoint(
          now.subtract(const Duration(hours: 24, minutes: 20)),
          4.0,
        ),
      )
      ..add(PressurePoint(now.subtract(const Duration(hours: 24)), 5.8))
      ..add(
        PressurePoint(
          now.subtract(const Duration(hours: 23, minutes: 40)),
          6.0,
        ),
      );
    // At the load time the same minute yesterday reads 5.8 C, not the saved
    // 4.0 C, so the 24 hour difference is +4.2 C.
    expect(controller.temperatureChange24h, closeTo(4.2, 0.0001));
    // Twenty minutes later the matching minute moves to the 6.0 C row.
    final later = now.add(const Duration(minutes: 20));
    controller.observation = observation(10.0, later);
    expect(controller.temperatureChange24h, closeTo(4.0, 0.0001));
    // With no window rows the saved single value is still the fallback.
    controller.temperature24hSamples.clear();
    expect(controller.temperatureChange24h, closeTo(6.0, 0.0001));
  });

  // FB Changed (20261216): run the real station lookup and history load
  // against a mocked WeatherFlow client with one minute rows. The current
  // reading is 10.0 C, the same minute one hour ago is 11.3 C and the same
  // minute yesterday is 5.8 C, so the tile must show 24hr diff +7.6 F and
  // 1h -2.3 F.
  testWidgets(
    'the history load gives the expected 24h and 1h changes',
    (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_temp_e2e');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime.now().toUtc();
    final stamp = now.millisecondsSinceEpoch ~/ 1000;
    final currentTime = DateTime.fromMillisecondsSinceEpoch(
      stamp * 1000,
      isUtc: true,
    );
    double tempAt(DateTime t) {
      final seconds = t.difference(currentTime).inSeconds;
      if (seconds.abs() <= 30 * 60) {
        return 10.0;
      }
      if ((seconds + 3600).abs() <= 15 * 60) {
        return 11.3;
      }
      if ((seconds + 24 * 3600).abs() <= 45 * 60) {
        return 5.8;
      }
      return 9.0;
    }

    final client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/stations')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'stations': <dynamic>[
              <String, dynamic>{
                'station_id': 134458,
                'name': 'Test Station',
                'latitude': 40.0,
                'longitude': -89.0,
              },
            ],
          }),
          200,
        );
      }
      if (path.contains('/observations/station/')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'obs': <String, dynamic>{
              'timestamp': stamp,
              'station_pressure': 975.7,
              'sea_level_pressure': 1017.9,
              'air_temperature': 10.0,
              'relative_humidity': 60.0,
              'wind_lull': 0.0,
              'wind_avg': 0.0,
              'wind_gust': 0.0,
              'wind_direction': 0.0,
              'brightness': 0.0,
              'uv': 0.0,
              'solar_radiation': 0.0,
              'precip': 0.0,
              'precip_accum_local_day': 0.0,
              'battery': 2.6,
              'report_interval': 1,
            },
          }),
          200,
        );
      }
      if (path.contains('/observations/stn/')) {
        final start =
            int.tryParse(request.url.queryParameters['time_start'] ?? '') ?? 0;
        final end =
            int.tryParse(request.url.queryParameters['time_end'] ?? '') ?? 0;
        final bucket =
            int.tryParse(request.url.queryParameters['bucket'] ?? '5') ?? 5;
        final fields =
            (request.url.queryParameters['ob_fields'] ??
                    'timestamp,air_temp,station_pressure,sea_level_pressure')
                .split(',');
        final rows = <dynamic>[];
        for (var t = start; t <= end; t += bucket * 60) {
          final time = DateTime.fromMillisecondsSinceEpoch(
            t * 1000,
            isUtc: true,
          );
          final row = <dynamic>[];
          for (final field in fields) {
            switch (field) {
              case 'timestamp':
                row.add(t);
              case 'air_temp':
                row.add(tempAt(time));
              case 'station_pressure':
                row.add(975.7);
              case 'sea_level_pressure':
                row.add(1017.9);
              default:
                row.add(null);
            }
          }
          rows.add(row);
        }
        return http.Response(
          jsonEncode(<String, dynamic>{'ob_fields': fields, 'obs': rows}),
          200,
        );
      }
      return http.Response('{"error":"test"}', 500);
    });
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      weatherFlowClientFor: (_) =>
          WeatherFlowClient(token: 'test-token', client: client),
    );
    addTearDown(controller.dispose);
    // FB Changed (20261216): the network work runs outside the fake clock, so
    // the mocked responses flow through the real history load.
    await tester.runAsync(() async {
      controller.token = 'test-token';
      await controller.updateProfile(stationId: '134458');
      await pumpEventQueue(times: 50);
    });
    expect(controller.observation, isNotNull);
    expect(controller.observation!.temperature, closeTo(10.0, 0.0001));
    expect(controller.temperatureChange24h, isNotNull);
    expect(controller.temperatureChange24h!, closeTo(4.2, 0.02));
    expect(controller.temperatureChange1h, isNotNull);
    expect(controller.temperatureChange1h!, closeTo(-1.3, 0.02));
    // FB Changed (20261216): the PiConsole 3h rate uses the same history.
    // The 3 hour old row is 9.0 C, so the rate is (10.0 - 9.0) / 3 C per hour.
    expect(controller.temperatureRate3h, isNotNull);
    expect(controller.temperatureRate3h!, closeTo(1 / 3, 0.02));
    const fahrenheit = Units(temp: TempUnit.fahrenheit);
    expect(
      fahrenheit.temperatureDeltaLabel(controller.temperatureChange24h!.abs()),
      '7.6°F',
    );
    expect(
      fahrenheit.temperatureDeltaLabel(controller.temperatureChange1h!.abs()),
      '2.3°F',
    );
    // FB Changed (20261216): the tile itself shows the same two numbers.
    const tile = TileSpec(
      id: 'temp',
      type: 'temperature',
      title: 'Temperature',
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
    expect(find.text('24hr diff +7.6°F'), findsOneWidget);
    expect(find.textContaining('1h -2.3°F'), findsOneWidget);
  });
}
