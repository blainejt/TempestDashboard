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
    expect(forecast.days, hasLength(2));
    final first = forecast.days.first;
    expect(first.date, DateTime(2026, 12, 28));
    expect(first.tempMaxC, 10.0);
    expect(first.tempMinC, 2.0);
    expect(first.windMaxMps, 5.0);
    expect(first.windDirectionDeg, 270.0);
    expect(first.precipProbabilityMax, 60.0);
    expect(first.weatherCode, 61);
    expect(first.precipitationType, 'Rain');
    expect(first.conditions, 'Slight rain');
    expect(forecast.days[1].precipitationType, 'Snow');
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
          windMaxMps: 5,
          windDirectionDeg: 270,
          precipProbabilityMax: 60,
          rainSumMm: 4,
          weatherCode: 61,
        ),
        OpenMeteoDay(
          date: DateTime(2026, 12, 29),
          tempMaxC: 4,
          tempMinC: -3,
          windMaxMps: 8,
          windDirectionDeg: 45,
          precipProbabilityMax: 40,
          snowfallSumCm: 2,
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
    expect(find.text('50°F / 36°F'), findsOneWidget);
    expect(find.text('Wind W 11 mph'), findsOneWidget);
    expect(find.text('60% Rain'), findsOneWidget);
    expect(find.text(openMeteoAttribution), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('open-meteo-attribution')), findsOneWidget);
    // The count option limits the tile to the first day.
    expect(find.text('41°F / 27°F'), findsNothing);
    expect(find.text('40% Snow'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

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

  test('Open-Meteo is in the data credits with its licence link', () {
    final credit = dataCredits.firstWhere((item) => item.name == 'Open-Meteo');
    expect(credit.licence, 'CC BY 4.0');
    expect(credit.url, 'https://open-meteo.com/en/licence');
    expect(openMeteoAttribution, 'Forecast powered by Open-Meteo');
  });
}
