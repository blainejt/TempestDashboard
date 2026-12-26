// Tempest Dashboard
// FB Changed (20261226): tests for station binding of Tempest tiles and for
// two station runtimes shown at the same time.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/secrets.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/station_catalog.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

const String _needsStation = 'Needs a Tempest station';

class _TestSecretStore extends SecretStore {
  @override
  Future<void> write(File file, String value) async {
    final parent = file.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    await file.writeAsString(value.trim(), flush: true);
  }
}

http.Response _json(Object body, [int status = 200]) {
  return http.Response(
    jsonEncode(body),
    status,
    headers: <String, String>{'content-type': 'application/json'},
  );
}

Map<String, dynamic> _homeStation(int id, String name, List<int> devices) {
  return <String, dynamic>{
    'station_id': id,
    'name': name,
    'latitude': 40.0 + id / 1000,
    'longitude': -89.0,
    'timezone': 'America/Chicago',
    'timezone_offset_minutes': -360,
    'station_meta': <String, dynamic>{'elevation': 200.0},
    'devices': devices
        .map(
          (deviceId) => <String, dynamic>{
            'device_id': deviceId,
            'device_type': 'ST',
            'device_meta': <String, dynamic>{'agl': 2.0},
          },
        )
        .toList(),
  };
}

Observation _obs({required DateTime time, required double temperature}) {
  return Observation(
    time: time,
    windLull: 0,
    windAvg: 1,
    windGust: 2,
    windDirection: 180,
    pressure: 1013,
    temperature: temperature,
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
    dayRainFinal: null,
  );
}

Future<AppController> _makeController(
  WidgetTester tester,
  Directory support,
  List<Map<String, dynamic>> stations,
) async {
  final mock = MockClient((request) async {
    if (request.url.path.endsWith('/stations')) {
      return _json(<String, dynamic>{'stations': stations});
    }
    return _json(<String, dynamic>{}, 404);
  });
  final controller = AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
    secretStore: _TestSecretStore(),
    weatherStationClientFor: (token, model) =>
        WeatherFlowClient(token: token, stationModel: model, client: mock),
  );
  if (stations.isNotEmpty) {
    await tester.runAsync(
      () => controller.addWeatherStation(
        brand: 'weatherflow',
        model: 'tempest_home',
        label: 'Home',
        credentials: <String, String>{'token': 'tok-a'},
      ),
    );
  }
  return controller;
}

TileSpec _tempTile(String id, {Map<String, dynamic>? options}) {
  return TileSpec(
    id: id,
    type: 'temperature',
    title: 'Temperature',
    x: 0,
    y: 0,
    w: 3,
    h: 2,
    options: options ?? const <String, dynamic>{},
  );
}

Future<void> _pumpTiles(
  WidgetTester tester,
  AppController controller,
  List<TileSpec> tiles,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: tiles
                .map(
                  (tile) => SizedBox(
                    width: 300,
                    height: 200,
                    child: TileBuilder(tile: tile, controller: controller),
                  ),
                )
                .toList(),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('two temperature tiles show two stations at the same time', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_multi_tiles');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = await _makeController(tester, support, [
      _homeStation(111, 'Home', [101]),
      _homeStation(222, 'Cabin', [102]),
    ]);
    addTearDown(controller.dispose);

    const keyA = StationKey(sourceId: 'wf-1', stationId: 111);
    const keyB = StationKey(sourceId: 'wf-1', stationId: 222);
    final at = DateTime.now().toUtc();
    controller.runtimeFor(keyA).applyObservation(
      _obs(time: at, temperature: 20),
    );
    controller.runtimeFor(keyB).applyObservation(
      _obs(time: at, temperature: 10),
    );
    final units = controller.profile.units;
    final tileA = _tempTile(
      'a',
      options: <String, dynamic>{'stationSource': 'wf-1', 'stationId': '111'},
    );
    final tileB = _tempTile(
      'b',
      options: <String, dynamic>{'stationSource': 'wf-1', 'stationId': '222'},
    );
    expect(controller.stationKeyForTile(tileA), keyA);
    expect(controller.stationKeyForTile(tileB), keyB);
    await _pumpTiles(tester, controller, [tileA, tileB]);
    expect(tester.takeException(), isNull);
    expect(find.text(units.temperatureLabel(20, digits: 1)), findsOneWidget);
    expect(find.text(units.temperatureLabel(10, digits: 1)), findsOneWidget);
  });

  testWidgets('one station is the default for a Tempest tile with no station option',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_one_station');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = await _makeController(tester, support, [
      _homeStation(111, 'Home', [101]),
    ]);
    addTearDown(controller.dispose);
    const key = StationKey(sourceId: 'wf-1', stationId: 111);
    final at = DateTime.now().toUtc();
    controller.runtimeFor(key).applyObservation(
      _obs(time: at, temperature: 20),
    );
    final tile = _tempTile('t');
    expect(controller.stationKeyForTile(tile), key);
    await _pumpTiles(tester, controller, [tile]);
    expect(
      find.text(controller.profile.units.temperatureLabel(20, digits: 1)),
      findsOneWidget,
    );
  });

  testWidgets('two stations and no station option asks the user to pick one', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_pick_station');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = await _makeController(tester, support, [
      _homeStation(111, 'Home', [101]),
      _homeStation(222, 'Cabin', [102]),
    ]);
    addTearDown(controller.dispose);
    final tile = _tempTile('t');
    expect(controller.stationKeyForTile(tile), isNull);
    await _pumpTiles(tester, controller, [tile]);
    expect(find.text(_needsStation), findsOneWidget);
  });

  testWidgets('a tile with an explicit station option wins over the default', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_explicit');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = await _makeController(tester, support, [
      _homeStation(111, 'Home', [101]),
      _homeStation(222, 'Cabin', [102]),
    ]);
    addTearDown(controller.dispose);
    const key = StationKey(sourceId: 'wf-1', stationId: 222);
    final at = DateTime.now().toUtc();
    controller.runtimeFor(key).applyObservation(
      _obs(time: at, temperature: 10),
    );
    final tile = _tempTile(
      't',
      options: <String, dynamic>{'stationSource': 'wf-1', 'stationId': '222'},
    );
    expect(controller.stationKeyForTile(tile), key);
    await _pumpTiles(tester, controller, [tile]);
    expect(
      find.text(controller.profile.units.temperatureLabel(10, digits: 1)),
      findsOneWidget,
    );
  });

  testWidgets('a tile bound to a removed weather station asks for a station', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_removed');
    addTearDown(() => support.deleteSync(recursive: true));
    // Two home accounts make the single-station default not apply after the
    // first account is removed.
    final mock = MockClient((request) async {
      return _json(<String, dynamic>{
        'stations': [_homeStation(111, 'Home', [101])],
      });
    });
    final multi = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      secretStore: _TestSecretStore(),
      weatherStationClientFor: (token, model) =>
          WeatherFlowClient(token: token, stationModel: model, client: mock),
    );
    addTearDown(multi.dispose);
    await tester.runAsync(
      () => multi.addWeatherStation(
        brand: 'weatherflow',
        model: 'tempest_home',
        label: 'Home',
        credentials: <String, String>{'token': 'tok-a'},
      ),
    );
    await tester.runAsync(
      () => multi.addWeatherStation(
        brand: 'weatherflow',
        model: 'tempest_home',
        label: 'Other',
        credentials: <String, String>{'token': 'tok-b'},
      ),
    );
    final tile = _tempTile(
      't',
      options: <String, dynamic>{'stationSource': 'wf-1', 'stationId': '111'},
    );
    expect(multi.stationKeyForTile(tile), isNotNull);
    await tester.runAsync(() => multi.removeWeatherStation('wf-1'));
    expect(multi.stationKeyForTile(tile), isNull);
    await _pumpTiles(tester, multi, [tile]);
    expect(find.text(_needsStation), findsOneWidget);
  });

  testWidgets('a legacy observation with no station options keeps old tile tests working',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_legacy_tile');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.stationId = '123';
    final at = DateTime.now().toUtc();
    controller.observation = _obs(time: at, temperature: 20);
    final tile = _tempTile('t');
    final key = controller.stationKeyForTile(tile);
    expect(key, isNotNull);
    expect(key!.sourceId, '');
    await _pumpTiles(tester, controller, [tile]);
    expect(
      find.text(controller.profile.units.temperatureLabel(20, digits: 1)),
      findsOneWidget,
    );
  });

  testWidgets('the tile update time comes from its own station', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_time');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = await _makeController(tester, support, [
      _homeStation(111, 'Home', [101]),
      _homeStation(222, 'Cabin', [102]),
    ]);
    addTearDown(controller.dispose);
    const keyA = StationKey(sourceId: 'wf-1', stationId: 111);
    const keyB = StationKey(sourceId: 'wf-1', stationId: 222);
    final timeA = DateTime.utc(2026, 12, 26, 10);
    final timeB = DateTime.utc(2026, 12, 26, 11);
    controller.runtimeFor(keyA).applyObservation(
      _obs(time: timeA, temperature: 20),
    );
    controller.runtimeFor(keyB).applyObservation(
      _obs(time: timeB, temperature: 10),
    );
    final tileA = _tempTile(
      'a',
      options: <String, dynamic>{'stationSource': 'wf-1', 'stationId': '111'},
    );
    final tileB = _tempTile(
      'b',
      options: <String, dynamic>{'stationSource': 'wf-1', 'stationId': '222'},
    );
    expect(controller.updatedForSource(tileA), timeA);
    expect(controller.updatedForSource(tileB), timeB);
  });
}
