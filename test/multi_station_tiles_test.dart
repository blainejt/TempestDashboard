// Tempest Dashboard
// FB Changed (20261226): tests for station binding of Tempest tiles and for
// two station runtimes shown at the same time.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// FB Changed (20261228): the widget check pumps a bound tile inside its frame,
// so the test needs Riverpod, the clock form, the controller provider and the
// frame.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/secrets.dart';
import 'package:tempest_dashboard/core/time_format.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/state/station_catalog.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// FB Changed (20261228): the station title test pumps the dashboard, so it
// needs the dashboard screen and its theme.
import 'package:tempest_dashboard/ui/shell/dashboard.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tile_frame.dart';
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

  // FB Changed (20261228): the tile frame time must follow the data the tile
  // shows. A live wind tile follows the 3 second rapid wind stream, a
  // lightning tile follows the newest strike and a temperature tile follows its
  // minute observation, while the forecast tile keeps the forecast fetch time.
  // The old rule read the forecast time first for every station tile, so the
  // frame stayed on the 15 minute forecast poll time.
  testWidgets('station tile update times follow their live data', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_live');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = await _makeController(tester, support, [
      _homeStation(111, 'Home', [101]),
    ]);
    addTearDown(controller.dispose);
    const key = StationKey(sourceId: 'wf-1', stationId: 111);
    final runtime = controller.runtimeFor(key);
    final now = DateTime.now().toUtc();
    final obsTime = now.subtract(const Duration(seconds: 40));
    final forecastTime = now.add(const Duration(minutes: 20));
    final rapidTime = now.subtract(const Duration(seconds: 1));
    final strikeTime = now.subtract(const Duration(seconds: 10));
    runtime.applyObservation(_obs(time: obsTime, temperature: 20));
    runtime.forecastTime = forecastTime;
    runtime.rapidWind = RapidWind(time: rapidTime, speed: 5, direction: 90);
    runtime.lastStrike = Strike(time: strikeTime, distanceKm: 8);
    const options = <String, dynamic>{
      'stationSource': 'wf-1',
      'stationId': '111',
    };
    TileSpec stationTile(String id, String type) {
      return TileSpec(
        id: id,
        type: type,
        title: type,
        x: 0,
        y: 0,
        w: 3,
        h: 2,
        options: options,
      );
    }

    final tempTile = _tempTile('t', options: options);
    final windTile = stationTile('w', 'wind');
    final lightningTile = stationTile('l', 'lightning');
    final forecastTile = stationTile('f', 'forecast');
    expect(controller.updatedForSource(tempTile), obsTime);
    expect(controller.updatedForSource(windTile), rapidTime);
    expect(controller.updatedForSource(lightningTile), strikeTime);
    expect(controller.updatedForSource(forecastTile), forecastTime);

    // A stopped rapid stream falls back to the minute station report.
    runtime.rapidWind = RapidWind(
      time: now.subtract(const Duration(minutes: 5)),
      speed: 5,
      direction: 90,
    );
    expect(controller.updatedForSource(windTile), obsTime);

    // A newer minute report wins over an older rapid wind report.
    final reportTime = now;
    runtime.rapidWind = RapidWind(
      time: now.subtract(const Duration(minutes: 1)),
      speed: 5,
      direction: 90,
    );
    runtime.applyObservation(_obs(time: reportTime, temperature: 20));
    expect(controller.updatedForSource(windTile), reportTime);
  });

  // FB Changed (20261228): the user sees the frame time as "Updated HH:MM". A
  // bound wind tile must change that text when a new rapid wind arrives over
  // the station socket, even when no new forecast or minute report arrives.
  testWidgets('a bound wind tile frame shows the rapid wind time', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_frame');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = await _makeController(tester, support, [
      _homeStation(111, 'Home', [101]),
    ]);
    // FB Changed (20261228): the ProviderScope owns this controller and
    // disposes it when the tile unmounts, so the test must not dispose it a
    // second time. The old line is kept, commented, for history.
    // addTearDown(controller.dispose);
    const key = StationKey(sourceId: 'wf-1', stationId: 111);
    final runtime = controller.runtimeFor(key);
    final now = DateTime.now().toUtc();
    final obsTime = now.subtract(const Duration(seconds: 70));
    final rapidTime = now.subtract(const Duration(seconds: 2));
    runtime.applyObservation(_obs(time: obsTime, temperature: 20));
    final tile = TileSpec(
      id: 'w',
      type: 'wind',
      title: 'Wind',
      x: 0,
      y: 0,
      w: 3,
      h: 2,
      options: const <String, dynamic>{
        'stationSource': 'wf-1',
        'stationId': '111',
      },
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appControllerProvider.overrideWith((ref) => controller)],
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                height: 200,
                // FB Changed (20261228): the dashboard watches the controller
                // and passes the new frame time on each change, so the test
                // wrapper does the same. A fixed TileFrame would keep the old
                // updatedAt and never test the frame rebuild.
                child: Consumer(
                  builder: (
                    BuildContext context,
                    WidgetRef ref,
                    Widget? child,
                  ) {
                    final watched = ref.watch(appControllerProvider);
                    return TileFrame(
                      title: tile.title,
                      updatedAt: watched.updatedForSource(tile),
                      child: TileBuilder(tile: tile, controller: watched),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final hour12 = controller.profile.hour12;
    expect(find.textContaining('Updated '), findsOneWidget);
    final initialLabel = tester
        .widget<Text>(find.textContaining('Updated '))
        .data;

    // The station socket delivers a new rapid wind reading for the bound
    // station, with no new minute observation and no new forecast.
    controller.prepareSourceSocketForTest('wf-1', <int>[101]);
    controller.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'rapid_wind',
        'device_id': 101,
        'ob': <dynamic>[
          rapidTime.millisecondsSinceEpoch ~/ 1000,
          7.0,
          270.0,
        ],
      }),
    );
    await tester.pump();
    final rapidLabel = 'Updated ${clock(rapidTime, hour12: hour12)}';
    expect(rapidLabel, isNot(initialLabel));
    expect(find.text(initialLabel ?? ''), findsNothing);
    expect(find.text(rapidLabel), findsOneWidget);
    // FB Changed (20261228): unmount the tile first, so the scope releases the
    // controller before the tear down disposes it.
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261228): a Tempest station tile title shows the station
  // name after the tile title, as in Temperature - Blaineland. A non station
  // tile keeps its plain title, and a title that already names the station is
  // not changed.
  testWidgets('station tile titles include the station name', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_station_title');
    addTearDown(() => support.deleteSync(recursive: true));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
    final controller = await _makeController(tester, support, [
      _homeStation(111, 'Blaineland', [101]),
    ]);
    // FB Changed (20261228): the ProviderScope owns the controller and disposes
    // it when the dashboard unmounts, so the test adds no dispose call.
    const key = StationKey(sourceId: 'wf-1', stationId: 111);
    final now = DateTime.now().toUtc();
    controller.runtimeFor(key).applyObservation(
      _obs(time: now, temperature: 20),
    );
    const options = <String, dynamic>{
      'stationSource': 'wf-1',
      'stationId': '111',
    };
    final plain = _tempTile('t', options: options);
    expect(controller.tileDisplayTitle(plain), 'Temperature - Blaineland');
    const named = TileSpec(
      id: 'n',
      type: 'temperature',
      title: 'Temperature - Blaineland',
      x: 0,
      y: 0,
      w: 3,
      h: 2,
      options: options,
    );
    expect(controller.tileDisplayTitle(named), 'Temperature - Blaineland');
    const spacer = TileSpec(
      id: 's',
      type: 'spacer',
      title: 'Spacer',
      x: 0,
      y: 0,
      w: 3,
      h: 1,
    );
    expect(controller.tileDisplayTitle(spacer), 'Spacer');
    final unbound = TileSpec(
      id: 'u',
      type: 'temperature',
      title: 'Temperature',
      x: 0,
      y: 0,
      w: 3,
      h: 2,
      options: const <String, dynamic>{
        'stationSource': 'wf-1',
        'stationId': '222',
      },
    );
    expect(controller.tileDisplayTitle(unbound), 'Temperature');
    // The dashboard frame shows the title with the station name.
    controller.layout = const LayoutSpec(
      id: 'test',
      name: 'Test',
      grid: GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
      pages: <PageSpec>[
        PageSpec(
          id: 'main',
          name: 'Main',
          tiles: <TileSpec>[
            TileSpec(
              id: 't',
              type: 'temperature',
              title: 'Temperature',
              x: 0,
              y: 0,
              w: 3,
              h: 2,
              options: options,
            ),
          ],
        ),
      ],
    );
    controller.theme = ThemeSpec.fromJson(
      jsonDecode(File('config/themes/minimal.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appControllerProvider.overrideWith((ref) => controller)],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('TEMPERATURE - BLAINELAND'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
