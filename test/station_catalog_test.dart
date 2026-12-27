// Tempest Dashboard
// FB Changed (20261226): tests for weather station accounts, secret files and
// the station catalog per Tempest model.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/weather_station_source.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/station_catalog.dart';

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

Map<String, dynamic> _oneStation(
  int id,
  String name,
  List<int> devices,
) {
  return <String, dynamic>{
    'station_id': id,
    'station_name': name,
    'lat': 35.0,
    'lon': -97.0,
    'tz': 'America/Chicago',
    'elevation': 300.0,
    'state': 1,
    'capabilities': devices
        .map(
          (deviceId) => <String, dynamic>{
            'device_id': deviceId,
            'capability': 'air_temperature_humidity',
            'agl': 2.0,
            'environment': 'outdoor',
          },
        )
        .toList(),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  AppController makeController(
    Directory support,
    WeatherFlowClient Function(String token, String model) factory,
  ) {
    return AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      weatherStationClientFor: factory,
    );
  }

  test('adding a Tempest Home account lists only Tempest Home API stations',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_catalog');
    addTearDown(() => support.deleteSync(recursive: true));
    final paths = AppPaths(supportDir: support, cacheDir: support);
    final calls = <String>[];
    final mock = MockClient((request) async {
      calls.add(request.url.path);
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'status': <String, dynamic>{'status_code': 0},
          'stations': <dynamic>[
            _homeStation(111, 'One', <int>[1001, 1002]),
            _homeStation(222, 'Two', <int>[2001]),
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = makeController(
      support,
      (token, model) =>
          WeatherFlowClient(token: token, stationModel: model, client: mock),
    );
    addTearDown(controller.dispose);

    final source = await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': 'tok-a'},
    );
    expect(source.id, 'wf-1');
    expect(source.model, 'tempest_home');
    expect(calls.any((path) => path.endsWith('/metadata/network/stations')),
        isFalse);
    expect(controller.tempestStations.length, 2);
    expect(controller.tempestStations.first.sourceLabel, 'Home');
    expect(controller.tempestStations.first.station.deviceIds, <int>[1001, 1002]);
    final secret = paths.stationSecretFile('wf-1', 'token');
    expect(await secret.exists(), isTrue);
    expect(await secret.readAsString(), 'tok-a');
    final profileText =
        await File('${support.path}/profile.json').readAsString();
    expect(profileText.contains('tok-a'), isFalse);
    expect(await controller.readWeatherStationSecret('wf-1', 'token'), 'tok-a');
    expect(
      await controller.readWeatherStationSecret('../bad', 'token'),
      isNull,
    );
  });

  test('a Tempest One account calls the TempestOne station endpoint', () async {
    final support = Directory.systemTemp.createTempSync('tempest_catalog_one');
    addTearDown(() => support.deleteSync(recursive: true));
    final calls = <String>[];
    final cursors = <String?>[];
    final mock = MockClient((request) async {
      calls.add(request.url.path);
      if (request.url.path.endsWith('/metadata/network/stations')) {
        final cursor = request.url.queryParameters['next_cursor'];
        cursors.add(cursor);
        if (cursor == null) {
          return _json(<String, dynamic>{
            'status': <String, dynamic>{'status_code': 0},
            'stations': <dynamic>[
              _oneStation(301, 'One North', <int>[3001, 3002]),
            ],
            'next_cursor': 'page-2',
          });
        }
        return _json(<String, dynamic>{
          'status': <String, dynamic>{'status_code': 0},
          'stations': <dynamic>[
            _oneStation(302, 'One South', <int>[3003]),
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = makeController(
      support,
      (token, model) =>
          WeatherFlowClient(token: token, stationModel: model, client: mock),
    );
    addTearDown(controller.dispose);

    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_one',
      label: 'Office',
      credentials: <String, String>{'token': 'tok-one'},
    );
    // FB Changed (20261226): the TempestOne path also ends in /stations, so
    // check the exact Tempest Home path instead.
    expect(calls.any((path) => path == '/swd/rest/stations'), isFalse);
    expect(cursors, <String?>[null, 'page-2']);
    final listings = controller.stationCatalog
        .listingsForModel('weatherflow', 'tempest_one');
    expect(listings.length, 2);
    expect(listings.first.model, 'tempest_one');
    expect(listings.first.station.name, 'One North');
    expect(listings.first.station.deviceIds, <int>[3001, 3002]);
    expect(listings.last.station.name, 'One South');
    expect(listings.last.latitude, 35.0);
    expect(listings.last.longitude, -97.0);
    expect(controller.stationCatalog.listingsForModel('weatherflow',
        'tempest_home'), isEmpty);
  });

  test('a Tempest Home and a Tempest One account keep separate station lists',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_catalog_two');
    addTearDown(() => support.deleteSync(recursive: true));
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/metadata/network/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _oneStation(301, 'One', <int>[3001]),
          ],
        });
      }
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(111, 'Home', <int>[1001]),
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = makeController(
      support,
      (token, model) =>
          WeatherFlowClient(token: token, stationModel: model, client: mock),
    );
    addTearDown(controller.dispose);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': 'tok-a'},
    );
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_one',
      label: 'Office',
      credentials: <String, String>{'token': 'tok-b'},
    );
    final home = controller.stationCatalog
        .listingsForModel('weatherflow', 'tempest_home');
    final one = controller.stationCatalog
        .listingsForModel('weatherflow', 'tempest_one');
    expect(home.map((listing) => listing.station.id), <int>[111]);
    expect(one.map((listing) => listing.station.id), <int>[301]);
    expect(controller.tempestStations.length, 2);
  });

  test('a second token adds a second account and the picker lists both',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_catalog_2tok');
    addTearDown(() => support.deleteSync(recursive: true));
    final mock = MockClient((request) async {
      final token = request.url.queryParameters['token'];
      if (request.url.path.endsWith('/stations')) {
        if (token == 'tok-a') {
          return _json(<String, dynamic>{
            'stations': <dynamic>[
              _homeStation(111, 'One', <int>[1001]),
            ],
          });
        }
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(222, 'Two', <int>[2001]),
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = makeController(
      support,
      (token, model) =>
          WeatherFlowClient(token: token, stationModel: model, client: mock),
    );
    addTearDown(controller.dispose);
    final first = await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': 'tok-a'},
    );
    final second = await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Cabin',
      credentials: <String, String>{'token': 'tok-b'},
    );
    expect(first.id, 'wf-1');
    expect(second.id, 'wf-2');
    final listings = controller.tempestStations;
    expect(listings.length, 2);
    expect(listings.map((listing) => listing.sourceLabel).toSet(),
        <String>{'Home', 'Cabin'});
    expect(listings.map((listing) => listing.key.id).toSet(),
        <String>{'wf-1:111', 'wf-2:222'});
  });

  test('a rejected token adds no account and no secret file', () async {
    final support = Directory.systemTemp.createTempSync('tempest_catalog_bad');
    addTearDown(() => support.deleteSync(recursive: true));
    final paths = AppPaths(supportDir: support, cacheDir: support);
    final mock = MockClient((request) async => _json(<String, dynamic>{}, 401));
    final controller = makeController(
      support,
      (token, model) =>
          WeatherFlowClient(token: token, stationModel: model, client: mock),
    );
    addTearDown(controller.dispose);
    await expectLater(
      controller.addWeatherStation(
        brand: 'weatherflow',
        model: 'tempest_home',
        label: 'Home',
        credentials: <String, String>{'token': 'bad-token'},
      ),
      throwsA(isA<WeatherStationSourceException>()),
    );
    expect(controller.profile.stationSources, isEmpty);
    expect(controller.tempestStations, isEmpty);
    expect(paths.stationSecretFile('wf-1', 'token').existsSync(), isFalse);
    expect(
      controller.profile.stationSources.any(
        (source) => source.label.contains('bad-token'),
      ),
      isFalse,
    );
  });

  test('one bad account does not hide the stations of another account',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_catalog_iso');
    addTearDown(() => support.deleteSync(recursive: true));
    var failSecond = false;
    final mock = MockClient((request) async {
      final token = request.url.queryParameters['token'];
      if (request.url.path.endsWith('/stations')) {
        if (token == 'tok-b' && failSecond) {
          return _json(<String, dynamic>{}, 401);
        }
        if (token == 'tok-a') {
          return _json(<String, dynamic>{
            'stations': <dynamic>[
              _homeStation(111, 'One', <int>[1001]),
            ],
          });
        }
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(222, 'Two', <int>[2001]),
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = makeController(
      support,
      (token, model) =>
          WeatherFlowClient(token: token, stationModel: model, client: mock),
    );
    addTearDown(controller.dispose);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': 'tok-a'},
    );
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Cabin',
      credentials: <String, String>{'token': 'tok-b'},
    );
    failSecond = true;
    await controller.refreshWeatherStations();
    expect(controller.stationSourceError('wf-1'), isNull);
    expect(controller.stationSourceError('wf-2'), contains('rejected'));
    final listings = controller.tempestStations;
    expect(listings.map((listing) => listing.key.id).toSet(),
        <String>{'wf-1:111', 'wf-2:222'});
  });

  test('removing an account clears its secrets and keeps the other account',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_catalog_rm');
    addTearDown(() => support.deleteSync(recursive: true));
    final paths = AppPaths(supportDir: support, cacheDir: support);
    final mock = MockClient((request) async {
      final token = request.url.queryParameters['token'];
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(token == 'tok-a' ? 111 : 222, 'S', <int>[1001]),
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = makeController(
      support,
      (token, model) =>
          WeatherFlowClient(token: token, stationModel: model, client: mock),
    );
    addTearDown(controller.dispose);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': 'tok-a'},
    );
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Cabin',
      credentials: <String, String>{'token': 'tok-b'},
    );
    await controller.removeWeatherStation('wf-1');
    expect(controller.profile.stationSources.length, 1);
    expect(controller.profile.stationSources.first.id, 'wf-2');
    expect(paths.stationSecretFile('wf-1', 'token').existsSync(), isFalse);
    expect(paths.stationSecretFile('wf-2', 'token').existsSync(), isTrue);
    expect(controller.tempestStations.length, 1);
    expect(controller.tempestStations.first.key.id, 'wf-2:222');
  });

  // FB Changed (20261226): adding a station fills an empty default location
  // with the first valid station point, but a location the owner typed stays.
  test('adding a station fills only an empty default location', () async {
    final support =
        Directory.systemTemp.createTempSync('tempest_catalog_fill_location');
    addTearDown(() => support.deleteSync(recursive: true));
    final mock = MockClient((request) async {
      final token = request.url.queryParameters['token'];
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(token == 'tok-a' ? 111 : 222, 'S', <int>[1001]),
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = makeController(
      support,
      (token, model) =>
          WeatherFlowClient(token: token, stationModel: model, client: mock),
    );
    addTearDown(() async {
      controller.dispose();
      await pumpEventQueue(times: 10);
    });
    await controller.updateLocation(latitude: 12.0, longitude: -45.0);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': 'tok-a'},
    );
    expect(controller.profile.latitude, 12.0);
    expect(controller.profile.longitude, -45.0);
    await controller.updateLocation();
    expect(controller.profile.latitude, isNull);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Cabin',
      credentials: <String, String>{'token': 'tok-b'},
    );
    expect(controller.profile.latitude, closeTo(40.222, 0.000001));
    expect(controller.profile.longitude, closeTo(-89.0, 0.000001));
  });

  test('station keys parse and round trip', () {
    final key = StationKey.parse('wf-1:111');
    expect(key, isNotNull);
    expect(key!.sourceId, 'wf-1');
    expect(key.stationId, 111);
    expect(key.id, 'wf-1:111');
    expect(key, const StationKey(sourceId: 'wf-1', stationId: 111));
    expect(key.hashCode, const StationKey(sourceId: 'wf-1', stationId: 111).hashCode);
    expect(StationKey.parse('wf-1:0'), isNull);
    expect(StationKey.parse(':111'), isNull);
    expect(StationKey.parse('../wf:111'), isNull);
    expect(StationKey.parse('no-colon'), isNull);
    expect(StationKey.parse('wf-1:abc'), isNull);
  });

  test('the TempestOne latest station observation reads ob_fields rows',
      () async {
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/observations/stn/301')) {
        return _json(<String, dynamic>{
          'station_id': 301,
          'type': 'obs_station',
          'ob_fields': <String>[
            'timestamp',
            'air_temp',
            'wind_avg',
            'wind_dir',
            'station_pressure',
            'sea_level_pressure',
            'rh',
            'precip_accumulation',
            'local_day_precip_accumulation',
          ],
          'obs': <dynamic>[
            <dynamic>[1700000000, 10.0, 2.0, 90, 1000.0, 1015.0, 50, 0.0, 0.0],
            <dynamic>[1700000600, 21.5, 3.5, 180, 1001.0, 1016.5, 55, 0.2, 1.2],
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final client = WeatherFlowClient(
      token: 'tok-one',
      stationModel: tempestOneModel,
      client: mock,
    );
    addTearDown(client.close);
    final observation = await client.latestObservation(301);
    expect(observation, isNotNull);
    expect(observation!.temperature, 21.5);
    expect(observation.windAvg, 3.5);
    expect(observation.windDirection, 180);
    expect(observation.seaLevelPressure, 1016.5);
    expect(observation.pressure, 1016.5);
    expect(observation.humidity, 55);
    expect(observation.dayRain, 1.2);
  });
}
