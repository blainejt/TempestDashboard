// Tempest Dashboard
// FB Changed (20261228): tests for the Open-Meteo forecast client, weather
// code mapping, location poll and forecast tile. No real network is used.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempest_dashboard/core/credits.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/sources/open_meteo.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

Map<String, dynamic> _forecastJson({List<String>? times}) {
  return <String, dynamic>{
    'latitude': 35.47,
    'longitude': -97.52,
    'timezone': 'America/Chicago',
    'daily': <String, dynamic>{
      'time': times ?? <String>['2026-12-28', '2026-12-29'],
      'weather_code': <int>[61, 71],
      'temperature_2m_max': <num>[10.0, 4.0],
      'temperature_2m_min': <num>[2.0, -3.0],
      'wind_speed_10m_max': <num>[5.0, 8.0],
      'wind_direction_10m_dominant': <num>[270.0, 45.0],
      'precipitation_probability_max': <num>[60.0, 40.0],
      'rain_sum': <num>[4.0, 0.0],
      'showers_sum': <num>[1.0, 0.0],
      'snowfall_sum': <num>[0.0, 2.0],
      'precipitation_sum': <num>[5.0, 2.0],
    },
    // FB Changed (20261231): the client now reads hourly wind speed and
    // direction and averages them by day, the same meaning as the Tempest
    // forecast tile. These lines are new.
    'hourly': <String, dynamic>{
      'time': <String>[
        '2026-12-28T00:00',
        '2026-12-28T12:00',
        '2026-12-29T00:00',
        '2026-12-29T12:00',
      ],
      'wind_speed_10m': <num>[4.0, 6.0, 8.0, 8.0],
      'wind_direction_10m': <num>[270.0, 270.0, 45.0, 45.0],
    },
  };
}

OpenMeteoClient _client({List<String>? times, List<Uri>? requested}) {
  return OpenMeteoClient(
    client: MockClient((request) async {
      requested?.add(request.url);
      return http.Response(
        jsonEncode(_forecastJson(times: times)),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      );
    }),
  );
}

AppController _controller(Directory support) {
  return AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
  );
}

TileSpec _tile({Map<String, dynamic>? options}) {
  return TileSpec(
    id: 'open_meteo',
    type: 'openMeteo',
    title: 'Open-Meteo forecast',
    x: 0,
    y: 0,
    w: 4,
    h: 3,
    options:
        options ??
        <String, dynamic>{'latitude': 35.47, 'longitude': -97.52},
  );
}

void main() {
  test('the client asks for the daily Open-Meteo fields and parses them', () async {
    final requested = <Uri>[];
    final client = _client(requested: requested);
    addTearDown(client.close);
    final forecast = await client.fetch(const LatLng(35.47, -97.52));
    expect(requested, hasLength(1));
    final uri = requested.single;
    expect(uri.toString(), startsWith(openMeteoForecastEndpoint));
    expect(uri.queryParameters['latitude'], '35.47000');
    expect(uri.queryParameters['longitude'], '-97.52000');
    expect(uri.queryParameters['timezone'], 'auto');
    expect(uri.queryParameters['forecast_days'], '$openMeteoForecastDays');
    expect(uri.queryParameters['wind_speed_unit'], 'ms');
    final daily = uri.queryParameters['daily'] ?? '';
    for (final field in <String>[
      'weather_code',
      'temperature_2m_max',
      'temperature_2m_min',
      'wind_speed_10m_max',
      'wind_direction_10m_dominant',
      'precipitation_probability_max',
      'rain_sum',
      'showers_sum',
      'snowfall_sum',
      'precipitation_sum',
    ]) {
      expect(daily.split(','), contains(field));
    }
    // FB Changed (20261231): the request now asks for the hourly wind fields.
    // These lines are new.
    final hourly = uri.queryParameters['hourly'] ?? '';
    expect(hourly.split(','), contains('wind_speed_10m'));
    expect(hourly.split(','), contains('wind_direction_10m'));
    expect(forecast.days, hasLength(2));
    final first = forecast.days.first;
    expect(first.date, DateTime(2026, 12, 28));
    expect(first.tempMaxC, 10.0);
    expect(first.tempMinC, 2.0);
    expect(first.windMaxMps, 5.0);
    // FB Changed (20261231): the tile now uses the daily hourly average wind
    // speed. The old daily maximum check above is kept for history.
    expect(first.windAvgMps, 5.0);
    expect(first.windDirectionDeg, 270.0);
    expect(first.precipProbabilityMax, 60.0);
    expect(first.weatherCode, 61);
    expect(first.precipitationType, 'Rain');
    expect(first.conditions, 'Slight rain');
    expect(forecast.days[1].precipitationType, 'Snow');
  });

  // FB Changed (20261231): the daily wind speed is the mean of the hourly
  // values, and the direction is the hourly mean weighted by wind speed. This
  // matches the Tempest forecast tile. This test is new.
  test('the daily wind is the hourly average with a speed weighted direction', () async {
    final client = OpenMeteoClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'daily': <String, dynamic>{
              'time': <String>['2026-12-28'],
              'wind_speed_10m_max': <num>[20.0],
              'wind_direction_10m_dominant': <num>[270.0],
            },
            'hourly': <String, dynamic>{
              'time': <String>['2026-12-28T00:00', '2026-12-28T01:00'],
              'wind_speed_10m': <num>[2.0, 8.0],
              'wind_direction_10m': <num>[270.0, 90.0],
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);
    final day = (await client.fetch(const LatLng(35.47, -97.52))).days.single;
    expect(day.windAvgMps, closeTo(5.0, 0.0001));
    expect(day.windDirectionDeg, closeTo(90.0, 0.0001));
    expect(day.windMaxMps, 20.0);
  });

  // FB Changed (20261231): a daily-only Open-Meteo response has no hourly wind
  // rows, so the day uses the daily maximum wind speed and the daily dominant
  // direction as the fallback, and the tile shows a wind value, not a dash.
  // This test is new.
  test('a daily-only response falls back to the daily wind values', () async {
    final client = OpenMeteoClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'daily': <String, dynamic>{
              'time': <String>['2026-12-28'],
              'wind_speed_10m_max': <num>[7.5],
              'wind_direction_10m_dominant': <num>[225.0],
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);
    final day = (await client.fetch(const LatLng(35.47, -97.52))).days.single;
    expect(day.windAvgMps, 7.5);
    expect(day.windDirectionDeg, 225.0);
    expect(day.windMaxMps, 7.5);
  });

  // FB Changed (20261231): hourly wind speeds with no hourly directions still
  // give the average speed, and the daily dominant direction is the fallback.
  // This test is new.
  test('hourly wind with no directions keeps the daily dominant', () async {
    final client = OpenMeteoClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'daily': <String, dynamic>{
              'time': <String>['2026-12-28'],
              'wind_speed_10m_max': <num>[20.0],
              'wind_direction_10m_dominant': <num>[225.0],
            },
            'hourly': <String, dynamic>{
              'time': <String>['2026-12-28T00:00', '2026-12-28T01:00'],
              'wind_speed_10m': <num>[2.0, 4.0],
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);
    final day = (await client.fetch(const LatLng(35.47, -97.52))).days.single;
    expect(day.windAvgMps, closeTo(3.0, 0.0001));
    expect(day.windDirectionDeg, 225.0);
  });

  test('the precipitation type follows the WMO code and the daily sums', () {
    expect(openMeteoWeatherText(0), 'Clear sky');
    expect(openMeteoWeatherText(95), 'Thunderstorm');
    expect(
      openMeteoPrecipitationType(rainSumMm: 2, probabilityMax: 40),
      'Rain',
    );
    expect(
      openMeteoPrecipitationType(snowfallSumCm: 2, probabilityMax: 40),
      'Snow',
    );
    expect(
      openMeteoPrecipitationType(snowfallSumCm: 2, rainSumMm: 1),
      'Mix',
    );
    expect(openMeteoPrecipitationType(weatherCode: 0), 'None');
    // FB Changed (20261228): a small chance with zero precipitation sums stays
    // None, so a dry overcast day is not labelled Rain. This test is new.
    expect(
      openMeteoPrecipitationType(weatherCode: 3, probabilityMax: 4),
      'None',
    );
    expect(openMeteoPrecipitationType(weatherCode: 80), 'Rain showers');
    expect(openMeteoPrecipitationType(weatherCode: 86), 'Snow showers');
    expect(openMeteoPrecipitationType(weatherCode: 56), 'Freezing rain');
  });

  // FB Changed (20261231): the forecast tile picks a sky icon from the WMO
  // weather code. This test is new.
  test('the WMO weather code maps to a forecast sky icon', () {
    expect(openMeteoWeatherIcon(0), 'clear-day');
    expect(openMeteoWeatherIcon(1), 'clear-day');
    expect(openMeteoWeatherIcon(2), 'partly-cloudy-day');
    expect(openMeteoWeatherIcon(3), 'cloudy');
    expect(openMeteoWeatherIcon(45), 'fog');
    expect(openMeteoWeatherIcon(51), 'drizzle');
    expect(openMeteoWeatherIcon(56), 'freezing-rain');
    expect(openMeteoWeatherIcon(61), 'rain');
    expect(openMeteoWeatherIcon(71), 'snow');
    expect(openMeteoWeatherIcon(80), 'rain-showers');
    expect(openMeteoWeatherIcon(85), 'snow-showers');
    expect(openMeteoWeatherIcon(95), 'thunderstorm');
    expect(openMeteoWeatherIcon(null), 'unknown');
  });

  // FB Changed (20261228): HTTP errors and broken documents give plain
  // Open-Meteo messages. These tests are new.
  test('the client reports an Open-Meteo error reason', () async {
    final client = OpenMeteoClient(
      client: MockClient(
        (request) async => http.Response(
          jsonEncode(<String, dynamic>{
            'error': true,
            'reason': 'Latitude must be in range',
          }),
          400,
        ),
      ),
    );
    addTearDown(client.close);
    await expectLater(
      client.fetch(const LatLng(35.47, -97.52)),
      throwsA(
        isA<OpenMeteoException>().having(
          (error) => error.message,
          'message',
          'Open-Meteo: Latitude must be in range',
        ),
      ),
    );
  });

  test('the client rejects a document without daily forecast', () async {
    final client = OpenMeteoClient(
      client: MockClient(
        (request) async => http.Response(jsonEncode(<String, dynamic>{}), 200),
      ),
    );
    addTearDown(client.close);
    await expectLater(
      client.fetch(const LatLng(35.47, -97.52)),
      throwsA(
        isA<OpenMeteoException>().having(
          (error) => error.message,
          'message',
          'Open-Meteo sent no daily forecast',
        ),
      ),
    );
  });

  test('a location poll stores the forecast for its own runtime', () async {
    final support = Directory.systemTemp.createTempSync('tempest_open_meteo');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final client = _client();
    addTearDown(client.close);
    controller.setLocationClientsForTest(openMeteo: client);
    final tile = _tile();
    controller.layout = LayoutSpec(
      id: 'test',
      name: 'Test',
      grid: const GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
      pages: <PageSpec>[
        PageSpec(id: 'main', name: 'Main', tiles: <TileSpec>[tile]),
      ],
    );
    final runtime = controller.locationRuntimeForTile(tile);
    await controller.pollOpenMeteoFor(runtime);
    expect(runtime.openMeteo?.days, hasLength(2));
    expect(runtime.openMeteoMessage, isNull);
  });

  testWidgets('the tile shows low and high, wind, chance, type and credit', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_open_meteo_ui');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final tile = _tile(options: <String, dynamic>{
      'latitude': 35.47,
      'longitude': -97.52,
      'count': 1,
    });
    final runtime = controller.locationRuntimeForTile(tile);
    runtime.openMeteo = OpenMeteoForecast(
      days: <OpenMeteoDay>[
        OpenMeteoDay(
          date: DateTime(2026, 12, 28),
          tempMaxC: 10,
          tempMinC: 2,
          // FB Changed (20261231): the tile now uses the daily average wind
          // speed. The old line is kept, commented, for history.
          // windMaxMps: 5,
          windAvgMps: 5,
          windDirectionDeg: 270,
          precipProbabilityMax: 60,
          rainSumMm: 4,
          // FB Changed (20261231): the precipitation column now shows the
          // rain total after the chance. This line is new.
          precipitationSumMm: 5,
          weatherCode: 61,
        ),
        OpenMeteoDay(
          date: DateTime(2026, 12, 29),
          tempMaxC: 4,
          tempMinC: -3,
          // FB Changed (20261231): the tile now uses the daily average wind
          // speed. The old line is kept, commented, for history.
          // windMaxMps: 8,
          windAvgMps: 8,
          windDirectionDeg: 45,
          precipProbabilityMax: 40,
          snowfallSumCm: 2,
          // FB Changed (20261231): the second day also has a rain total. This
          // line is new.
          precipitationSumMm: 2,
          weatherCode: 71,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              height: 220,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // FB Changed (20261231): the day row now shows the same sky icon style as
    // the Tempest forecast tile, plus the conditions text. These lines are new.
    expect(
      find.byKey(
        ValueKey<String>(
          'open-meteo-icon-${DateTime(2026, 12, 28).millisecondsSinceEpoch}',
        ),
      ),
      findsOneWidget,
    );
    expect(find.text('Slight rain'), findsOneWidget);
    // FB Changed (20261231): each day is one line in columns, so the high and
    // low, the wind speed and direction, and the chance and type are separate
    // texts. The old combined lines are kept, commented, for history.
    // expect(find.text('50°F / 36°F'), findsOneWidget);
    // expect(find.text('Wind W 11 mph'), findsOneWidget);
    // expect(find.text('60% Rain'), findsOneWidget);
    expect(find.text('50°F'), findsOneWidget);
    expect(find.text('36°F'), findsOneWidget);
    expect(find.text('11 mph'), findsOneWidget);
    expect(find.text('W'), findsOneWidget);
    // FB Changed (20261231): the precipitation column now holds the chance and
    // the rain total on its top line. The old chance only line is kept,
    // commented, for history.
    // expect(find.text('60%'), findsOneWidget);
    expect(find.text('60% 0.2 in'), findsOneWidget);
    expect(find.text('Rain'), findsOneWidget);
    expect(find.text(openMeteoAttribution), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('open-meteo-attribution')), findsOneWidget);
    // FB Changed (20261231): the heading row gives each column an icon
    // heading. These lines are new.
    for (final key in <String>[
      'open-meteo-heading-day',
      'open-meteo-heading-sky',
      'open-meteo-heading-conditions',
      'open-meteo-heading-precipitation',
      'open-meteo-heading-temperature',
      'open-meteo-heading-wind',
    ]) {
      expect(find.byKey(ValueKey<String>(key)), findsOneWidget, reason: key);
    }
    // The count option limits the tile to the first day.
    // FB Changed (20261231): the second day is now separate texts. The old
    // combined lines are kept, commented, for history.
    // expect(find.text('41°F / 27°F'), findsNothing);
    // expect(find.text('40% Snow'), findsNothing);
    expect(find.text('41°F'), findsNothing);
    expect(find.text('27°F'), findsNothing);
    // FB Changed (20261231): the second day would show its chance and rain
    // total together. The old chance only line is kept, commented, for history.
    // expect(find.text('40%'), findsNothing);
    expect(find.text('40% 0.1 in'), findsNothing);
    expect(find.text('Snow'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261231): a dry day with a 0% chance leaves out the None
  // precipitation type, and the tile has icon headings for its columns. This
  // test is new.
  testWidgets('a dry day leaves out None and the tile has icon headings', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_open_meteo_dry');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final tile = _tile(options: <String, dynamic>{
      'latitude': 35.47,
      'longitude': -97.52,
      'count': 1,
    });
    final runtime = controller.locationRuntimeForTile(tile);
    runtime.openMeteo = OpenMeteoForecast(
      days: <OpenMeteoDay>[
        OpenMeteoDay(
          date: DateTime(2026, 12, 28),
          tempMaxC: 10,
          tempMinC: 2,
          // FB Changed (20261231): the tile now uses the daily average wind
          // speed. The old line is kept, commented, for history.
          // windMaxMps: 5,
          windAvgMps: 5,
          windDirectionDeg: 270,
          precipProbabilityMax: 0,
          // FB Changed (20261231): a dry day shows a zero rain total. This line
          // is new.
          precipitationSumMm: 0,
          weatherCode: 3,
        ),
      ],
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
    // FB Changed (20261231): a dry day shows the chance and the zero rain total
    // on one line, with no type. The old chance only line is kept, commented,
    // for history.
    // expect(find.text('0%'), findsOneWidget);
    expect(find.text('0% 0.0 in'), findsOneWidget);
    expect(find.text('None'), findsNothing);
    expect(find.text('Overcast'), findsOneWidget);
    expect(find.text('50°F'), findsOneWidget);
    expect(find.text('36°F'), findsOneWidget);
    expect(find.text('11 mph'), findsOneWidget);
    expect(find.text('W'), findsOneWidget);
    // FB Changed (20261231): each heading sits over its data column, so the
    // table reads in line. These lines are new.
    void sameColumn(String headingKey, String valueText) {
      final headingX = tester
          .getCenter(find.byKey(ValueKey<String>(headingKey)))
          .dx;
      final dataX = tester.getCenter(find.text(valueText)).dx;
      expect(
        dataX,
        closeTo(headingX, 1.0),
        reason: '$headingKey over $valueText',
      );
    }

    sameColumn('open-meteo-heading-day', 'Mon 28 Dec');
    sameColumn('open-meteo-heading-conditions', 'Overcast');
    // FB Changed (20261231): the precipitation heading now sits over the chance
    // and rain total line. The old value line is kept, commented, for history.
    // sameColumn('open-meteo-heading-precipitation', '0%');
    sameColumn('open-meteo-heading-precipitation', '0% 0.0 in');
    sameColumn('open-meteo-heading-temperature', '50°F');
    sameColumn('open-meteo-heading-wind', '11 mph');
    expect(
      tester
          .getCenter(
            find.byKey(
              ValueKey<String>(
                'open-meteo-icon-'
                '${DateTime(2026, 12, 28).millisecondsSinceEpoch}',
              ),
            ),
          )
          .dx,
      closeTo(
        tester
            .getCenter(
              find.byKey(const ValueKey<String>('open-meteo-heading-sky')),
            )
            .dx,
        1.0,
      ),
    );
    // FB Changed (20261231): every column heading is present, and its tooltip
    // names the column. These lines are new.
    for (final entry in <String, String>{
      'open-meteo-heading-day': 'Day',
      'open-meteo-heading-sky': 'Sky',
      'open-meteo-heading-conditions': 'Conditions',
      // FB Changed (20261231): the precipitation heading tooltip now names the
      // amount too. The old line is kept, commented, for history.
      // 'open-meteo-heading-precipitation': 'Precipitation chance and type',
      'open-meteo-heading-precipitation':
          'Precipitation chance, amount and type',
      'open-meteo-heading-temperature': 'High and low temperature',
      // FB Changed (20261231): the Open-Meteo wind is now the daily hourly
      // average, like the Tempest tile, so the wind tooltip names the average.
      // The old lines are kept, commented, for history.
      // 'open-meteo-heading-wind': 'Wind speed and direction',
      // 'open-meteo-heading-wind': 'Maximum wind speed and direction',
      // 'open-meteo-heading-wind': 'Average wind speed and direction',
      // FB Changed (20261231): the fallback wind is the daily maximum, so the
      // tooltip stays neutral. This line is new.
      'open-meteo-heading-wind': 'Wind speed and direction',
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
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261231): the day row has a compact layout for a narrow tile,
  // so the tile content never overflows. These widths match the inner space of
  // a narrow tile after the frame padding. This test is new.
  // FB Changed (20261231): the tile now uses the same column row at every
  // width and each cell scales down, so a narrow tile still never overflows.
  // These comment lines are new.
  testWidgets('the tile fits narrow widths without an overflow', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_open_meteo_narrow');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final tile = _tile(options: <String, dynamic>{
      'latitude': 35.47,
      'longitude': -97.52,
      'count': 4,
    });
    final runtime = controller.locationRuntimeForTile(tile);
    runtime.openMeteo = OpenMeteoForecast(
      days: <OpenMeteoDay>[
        OpenMeteoDay(
          date: DateTime(2026, 12, 28),
          tempMaxC: 10,
          tempMinC: 2,
          // FB Changed (20261231): the tile now uses the daily average wind
          // speed. The old line is kept, commented, for history.
          // windMaxMps: 5,
          windAvgMps: 5,
          windDirectionDeg: 270,
          precipProbabilityMax: 60,
          rainSumMm: 4,
          weatherCode: 61,
        ),
        OpenMeteoDay(
          date: DateTime(2026, 12, 29),
          tempMaxC: 4,
          tempMinC: -3,
          // FB Changed (20261231): the tile now uses the daily average wind
          // speed. The old line is kept, commented, for history.
          // windMaxMps: 8,
          windAvgMps: 8,
          windDirectionDeg: 45,
          precipProbabilityMax: 40,
          snowfallSumCm: 2,
          weatherCode: 71,
        ),
      ],
    );
    for (final width in <double>[96, 77, 34]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                height: 240,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'width $width');
      expect(
        find.byKey(
          ValueKey<String>(
            'open-meteo-icon-${DateTime(2026, 12, 28).millisecondsSinceEpoch}',
          ),
        ),
        findsOneWidget,
      );
    }
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261231): the tile fits its normal 4-day dashboard size with
  // four days, and a very short tile hides the heading row instead of
  // overflowing. Missing values show a dash. This test is new.
  testWidgets('the tile fits a four-day size and a short tile hides headings', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_open_meteo_size',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final tile = _tile(options: <String, dynamic>{
      'latitude': 35.47,
      'longitude': -97.52,
      'count': 4,
    });
    final runtime = controller.locationRuntimeForTile(tile);
    runtime.openMeteo = OpenMeteoForecast(
      days: <OpenMeteoDay>[
        OpenMeteoDay(
          date: DateTime(2026, 12, 28),
          tempMaxC: 10,
          tempMinC: 2,
          // FB Changed (20261231): the tile now uses the daily average wind
          // speed. The old line is kept, commented, for history.
          // windMaxMps: 5,
          windAvgMps: 5,
          windDirectionDeg: 270,
          precipProbabilityMax: 0,
          weatherCode: 3,
        ),
        OpenMeteoDay(
          date: DateTime(2026, 12, 29),
          tempMaxC: 4,
          tempMinC: -3,
          // FB Changed (20261231): the tile now uses the daily average wind
          // speed. The old line is kept, commented, for history.
          // windMaxMps: 8,
          windAvgMps: 8,
          windDirectionDeg: 45,
          precipProbabilityMax: 40,
          snowfallSumCm: 2,
          weatherCode: 71,
        ),
        OpenMeteoDay(
          date: DateTime(2026, 12, 30),
          tempMaxC: 18,
          tempMinC: 11,
          // FB Changed (20261231): the tile now uses the daily average wind
          // speed. The old line is kept, commented, for history.
          // windMaxMps: 10,
          windAvgMps: 10,
          windDirectionDeg: 180,
          precipProbabilityMax: 26,
          rainSumMm: 1,
          weatherCode: 51,
        ),
        OpenMeteoDay(
          date: DateTime(2026, 12, 31),
          tempMaxC: 18,
          tempMinC: 12,
          // FB Changed (20261231): the tile now uses the daily average wind
          // speed. The old line is kept, commented, for history.
          // windMaxMps: 12,
          windAvgMps: 12,
          windDirectionDeg: 225,
          precipProbabilityMax: 94,
          showersSumMm: 6,
          weatherCode: 81,
        ),
      ],
    );

    Future<void> pumpAt(double height) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 452,
                height: height,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await pumpAt(263);
    expect(tester.takeException(), isNull);
    for (final day in <DateTime>[
      DateTime(2026, 12, 28),
      DateTime(2026, 12, 29),
      DateTime(2026, 12, 30),
      DateTime(2026, 12, 31),
    ]) {
      expect(
        find.byKey(
          ValueKey<String>('open-meteo-icon-${day.millisecondsSinceEpoch}'),
        ),
        findsOneWidget,
      );
    }
    expect(find.text('None'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('open-meteo-heading-day')),
      findsOneWidget,
    );

    // FB Changed (20261231): a tile body under 64 pixels is too short for the
    // heading block, so only the day list shows. This size is near a one-row
    // tile body after the credit line. These lines are new.
    await pumpAt(58);
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey<String>('open-meteo-heading-day')),
      findsNothing,
    );

    // FB Changed (20261231): a day with no values shows dashes and no None
    // text, with no overflow. These lines are new.
    runtime.openMeteo = OpenMeteoForecast(
      days: <OpenMeteoDay>[OpenMeteoDay(date: DateTime(2026, 12, 28))],
    );
    await pumpAt(200);
    expect(tester.takeException(), isNull);
    // FB Changed (20261231): a missing chance and rain total show a dash pair
    // on the precipitation line, so three single dashes remain for the high,
    // the low and the wind speed. The old count line is kept, commented, for
    // history.
    // expect(find.text('—'), findsNWidgets(4));
    expect(find.text('—'), findsNWidgets(3));
    expect(find.text('— —'), findsOneWidget);
    expect(find.text('None'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261231): a dry day with a rainy WMO code hides the type, and
  // a calm day hides the wind direction on the Open-Meteo tile. This test is
  // new.
  testWidgets(
    'a rainy code with zero chance hides type and calm wind hides direction',
    (WidgetTester tester) async {
      final support = Directory.systemTemp.createTempSync(
        'tempest_open_meteo_dry_rain',
      );
      addTearDown(() => support.deleteSync(recursive: true));
      final controller = _controller(support);
      addTearDown(controller.dispose);
      final tile = _tile(options: <String, dynamic>{
        'latitude': 35.47,
        'longitude': -97.52,
        'count': 1,
      });
      final runtime = controller.locationRuntimeForTile(tile);
      runtime.openMeteo = OpenMeteoForecast(
        days: <OpenMeteoDay>[
          OpenMeteoDay(
            date: DateTime(2026, 12, 28),
            tempMaxC: 10,
            tempMinC: 2,
            // FB Changed (20261231): the tile now uses the daily average wind
            // speed. The old line is kept, commented, for history.
            // windMaxMps: 0,
            windAvgMps: 0,
            windDirectionDeg: 270,
            precipProbabilityMax: 0,
            precipitationSumMm: 0,
            weatherCode: 61,
          ),
        ],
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
      expect(find.text('Slight rain'), findsOneWidget);
      expect(find.text('Rain'), findsNothing);
      expect(find.text('W'), findsNothing);
      expect(find.text('None'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('the tile asks for a location and keeps the credit line', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_open_meteo_empty');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final tile = _tile(options: <String, dynamic>{});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              height: 180,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Set a location on this tile'), findsOneWidget);
    expect(find.text(openMeteoAttribution), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261231): a daily-only Open-Meteo response shows the daily
  // fallback wind speed and direction on the tile, not a dash. This test is
  // new.
  testWidgets('a daily-only response shows the fallback wind on the tile', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_open_meteo_daily_only',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final tile = _tile(options: <String, dynamic>{
      'latitude': 35.47,
      'longitude': -97.52,
      'count': 1,
    });
    final runtime = controller.locationRuntimeForTile(tile);
    final client = OpenMeteoClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'daily': <String, dynamic>{
              'time': <String>['2026-12-28'],
              'temperature_2m_max': <num>[10.0],
              'temperature_2m_min': <num>[2.0],
              'wind_speed_10m_max': <num>[7.5],
              'wind_direction_10m_dominant': <num>[270.0],
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.close);
    runtime.openMeteo = await client.fetch(const LatLng(35.47, -97.52));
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
    expect(find.text('50°F'), findsOneWidget);
    expect(find.text('36°F'), findsOneWidget);
    expect(find.text('17 mph'), findsOneWidget);
    expect(find.text('W'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('Open-Meteo is in the data credits with its licence link', () {
    final credit = dataCredits.firstWhere((item) => item.name == 'Open-Meteo');
    expect(credit.licence, 'CC BY 4.0');
    expect(credit.url, 'https://open-meteo.com/en/licence');
    expect(openMeteoAttribution, 'Forecast powered by Open-Meteo');
  });
}
