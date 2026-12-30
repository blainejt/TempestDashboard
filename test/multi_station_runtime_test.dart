// Tempest Dashboard
// FB Changed (20261226): focused tests for the multi device WebSocket, the
// per-account socket routing and the keyed per-station pollers.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
// FB Changed (20261226): SizedBox comes from the widgets library.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// FB Changed (20261228): the socket rejection test checks the health state.
import 'package:tempest_dashboard/core/health.dart';
// FB Changed (20261228): the log label tests capture the app log.
import 'package:tempest_dashboard/core/log.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/secrets.dart';
import 'package:tempest_dashboard/core/weather_station_source.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_socket.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/station_catalog.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';

// FB Changed (20261226): a socket test double that records start and stop
// without a real WebSocket connection.
class _RecordingSocket extends WeatherFlowSocket {
  _RecordingSocket({
    required super.token,
    required super.deviceIds,
    required super.onObservation,
    required super.onRapidWind,
    required super.onStrike,
    required super.onState,
    // FB Changed (20261228): record the socket problem callback too.
    required super.onProblem,
  });

  bool started = false;
  // FB Changed (20261228): the controller reads the socket retry and live
  // values for the Data status row. A test can set them on the double. These
  // fields are new.
  int attemptCountForTest = 0;
  DateTime? nextRetryForTest;
  DateTime? lastLiveForTest;

  @override
  int get attemptCount => attemptCountForTest;

  @override
  DateTime? get nextRetryAt => nextRetryForTest;

  @override
  DateTime? get lastLiveAt => lastLiveForTest;

  @override
  void start() {
    started = true;
  }

  @override
  void stop() {
    started = false;
  }

  // FB Changed (20261228): sends a socket state through the same callback the
  // real socket uses, so a test can check the controller reaction. This method
  // is new.
  void emitState(SocketState state, String? message) {
    onState(state, message);
  }

  // FB Changed (20261228): sends a socket problem through the same callback the
  // real socket uses. This method is new.
  void emitProblem(String message) {
    onProblem?.call(message);
  }
}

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

http.Response _json(
  Object body, [
  int status = 200,
  Map<String, String> headers = const <String, String>{},
]) {
  return http.Response(
    jsonEncode(body),
    status,
    headers: <String, String>{
      'content-type': 'application/json',
      ...headers,
    },
  );
}

Map<String, dynamic> _device(int id, [String type = 'ST']) {
  return <String, dynamic>{
    'device_id': id,
    'device_type': type,
    'device_meta': <String, dynamic>{'agl': 2.0},
  };
}

Map<String, dynamic> _homeStation(
  int id,
  String name,
  List<Map<String, dynamic>> devices,
) {
  return <String, dynamic>{
    'station_id': id,
    'name': name,
    'latitude': 40.0 + id / 1000,
    'longitude': -89.0,
    'timezone': 'America/Chicago',
    'timezone_offset_minutes': -360,
    'station_meta': <String, dynamic>{'elevation': 200.0},
    'devices': devices,
  };
}

List<dynamic> _obsStRow({required DateTime time, double temperature = 20}) {
  return <dynamic>[
    time.toUtc().millisecondsSinceEpoch ~/ 1000, // 0 timestamp
    1.0, // 1 wind lull
    2.0, // 2 wind average
    3.0, // 3 wind gust
    90.0, // 4 wind direction
    3, // 5 wind sample interval
    1013.0, // 6 station pressure
    temperature, // 7 temperature
    80.0, // 8 humidity
    0.0, // 9 illuminance
    0.0, // 10 UV
    0.0, // 11 solar radiation
    0.0, // 12 rain accumulated
    0, // 13 precipitation type
    10.0, // 14 strike distance
    0, // 15 strike count
    2.6, // 16 battery
    1, // 17 report interval
    0.0, // 18 measured local day rain
    null, // 19 local day Rain Check interval
    null, // 20 local day Rain Check total
    0, // 21 precipitation analysis type
  ];
}

Map<String, dynamic> _stationObs({
  required DateTime time,
  double temperature = 20,
}) {
  return <String, dynamic>{
    'timestamp': time.toUtc().millisecondsSinceEpoch ~/ 1000,
    'report_interval': 1,
    'air_temperature': temperature,
    'relative_humidity': 80.0,
    'station_pressure': 1013.0,
    'sea_level_pressure': 1015.0,
    'wind_lull': 1.0,
    'wind_avg': 2.0,
    'wind_gust': 3.0,
    'wind_direction': 180.0,
    'precip': 0.0,
    'precip_accum_local_day': 0.0,
    'brightness': 0.0,
    'uv': 0.0,
    'solar_radiation': 0.0,
    'lightning_strike_count': 0,
    'lightning_strike_last_distance': 0,
    'battery': 2.6,
  };
}

AppController _makeController(
  Directory support,
  MockClient mock, {
  WeatherStationSocketBuilder? socketFor,
}) {
  return AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
    secretStore: _TestSecretStore(),
    weatherStationClientFor: (token, model) =>
        WeatherFlowClient(token: token, stationModel: model, client: mock),
    weatherStationSocketFor: socketFor,
  );
}

Future<void> _waitFor(bool Function() ready) async {
  final end = DateTime.now().add(const Duration(seconds: 3));
  while (!ready() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

// FB Changed (20261228): waits for one log line in a temp log folder and
// returns every line read. This helper is new.
Future<List<String>> _waitForLog(Directory logs, String text) async {
  final file = File('${logs.path}/tempest_dashboard.log');
  for (var attempt = 0; attempt < 100; attempt++) {
    if (file.existsSync()) {
      final lines = file.readAsLinesSync();
      if (lines.any((line) => line.contains(text))) {
        return lines;
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  return const <String>[];
}

LayoutSpec _twoTemperatureLayout() {
  return const LayoutSpec(
    id: 'main',
    name: 'Main',
    grid: GridSpec(columns: 12, rowHeight: 96, gap: 8, padding: 12),
    pages: <PageSpec>[
      PageSpec(
        id: 'page1',
        name: 'Page 1',
        tiles: <TileSpec>[
          TileSpec(
            id: 'temp-a',
            type: 'temperature',
            title: 'Temperature A',
            x: 0,
            y: 0,
            w: 3,
            h: 2,
            options: <String, dynamic>{
              'stationSource': 'wf-1',
              'stationId': '111',
            },
          ),
          TileSpec(
            id: 'temp-b',
            type: 'temperature',
            title: 'Temperature B',
            x: 3,
            y: 0,
            w: 3,
            h: 2,
            options: <String, dynamic>{
              'stationSource': 'wf-1',
              'stationId': '222',
            },
          ),
        ],
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('one socket listens to two devices and routes frames by device id',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_multi_socket');
    addTearDown(() => support.deleteSync(recursive: true));
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(111, 'Home', <Map<String, dynamic>>[_device(101)]),
            _homeStation(222, 'Cabin', <Map<String, dynamic>>[_device(102)]),
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = _makeController(support, mock);
    addTearDown(controller.dispose);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': 'tok-a'},
    );
    const key111 = StationKey(sourceId: 'wf-1', stationId: 111);
    const key222 = StationKey(sourceId: 'wf-1', stationId: 222);
    controller.prepareSourceSocketForTest('wf-1', <int>[101, 102]);

    final now = DateTime.utc(2026, 12, 26, 18);
    controller.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'obs_st',
        'device_id': 101,
        'obs': <dynamic>[
          _obsStRow(time: now, temperature: 20),
        ],
      }),
    );
    expect(
      controller.runtimeFor(key111).observation?.temperature,
      closeTo(20, 0.001),
    );
    expect(controller.runtimeFor(key222).observation, isNull);

    controller.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'obs_st',
        'device_id': 102,
        'obs': <dynamic>[
          _obsStRow(time: now.add(const Duration(seconds: 60)), temperature: 10),
        ],
      }),
    );
    expect(
      controller.runtimeFor(key111).observation?.temperature,
      closeTo(20, 0.001),
    );
    expect(
      controller.runtimeFor(key222).observation?.temperature,
      closeTo(10, 0.001),
    );

    final firstRapid = now.add(const Duration(seconds: 3));
    controller.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'rapid_wind',
        'device_id': 101,
        'ob': <dynamic>[
          firstRapid.millisecondsSinceEpoch ~/ 1000,
          5.0,
          90.0,
        ],
      }),
    );
    expect(controller.runtimeFor(key111).rapidWind?.speed, closeTo(5, 0.001));
    expect(controller.runtimeFor(key222).rapidWind, isNull);

    final secondRapid = now.add(const Duration(seconds: 6));
    controller.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'rapid_wind',
        'device_id': 102,
        'ob': <dynamic>[
          secondRapid.millisecondsSinceEpoch ~/ 1000,
          7.0,
          180.0,
        ],
      }),
    );
    expect(controller.runtimeFor(key111).rapidWind?.speed, closeTo(5, 0.001));
    expect(controller.runtimeFor(key222).rapidWind?.speed, closeTo(7, 0.001));

    controller.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'obs_st',
        'device_id': 999,
        'obs': <dynamic>[
          _obsStRow(time: now.add(const Duration(minutes: 2)), temperature: 30),
        ],
      }),
    );
    expect(
      controller.runtimeFor(key111).observation?.temperature,
      closeTo(20, 0.001),
    );
    expect(
      controller.runtimeFor(key222).observation?.temperature,
      closeTo(10, 0.001),
    );
  });

  test('a station with two devices contributes both to the account socket',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_two_devices');
    addTearDown(() => support.deleteSync(recursive: true));
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(111, 'Home', <Map<String, dynamic>>[
              _device(101, 'HB'),
              _device(102, 'ST'),
            ]),
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = _makeController(support, mock);
    addTearDown(controller.dispose);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': 'tok-a'},
    );
    final ids = controller.sourceDeviceIdsForTest('wf-1');
    expect(ids, <int>[101, 102]);
    controller.prepareSourceSocketForTest('wf-1', ids);
    const key111 = StationKey(sourceId: 'wf-1', stationId: 111);
    final now = DateTime.utc(2026, 12, 26, 18);
    controller.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'obs_st',
        'device_id': 101,
        'obs': <dynamic>[
          _obsStRow(time: now, temperature: 20),
        ],
      }),
    );
    expect(
      controller.runtimeFor(key111).observation?.temperature,
      closeTo(20, 0.001),
    );
    controller.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'obs_st',
        'device_id': 102,
        'obs': <dynamic>[
          _obsStRow(time: now.add(const Duration(minutes: 1)), temperature: 12),
        ],
      }),
    );
    expect(
      controller.runtimeFor(key111).observation?.temperature,
      closeTo(12, 0.001),
    );
  });

  test('a socket frame without a device id routes only when there is one device',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_no_device');
    addTearDown(() => support.deleteSync(recursive: true));
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(111, 'Home', <Map<String, dynamic>>[_device(101)]),
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = _makeController(support, mock);
    addTearDown(controller.dispose);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': 'tok-a'},
    );
    const key111 = StationKey(sourceId: 'wf-1', stationId: 111);
    final now = DateTime.utc(2026, 12, 26, 18);
    controller.prepareSourceSocketForTest('wf-1', <int>[101]);
    controller.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'obs_st',
        'obs': <dynamic>[
          _obsStRow(time: now, temperature: 21),
        ],
      }),
    );
    expect(
      controller.runtimeFor(key111).observation?.temperature,
      closeTo(21, 0.001),
    );

    // With two device ids, a frame with no device_id cannot pick a station.
    controller.prepareSourceSocketForTest('wf-1', <int>[101, 102]);
    controller.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'obs_st',
        'obs': <dynamic>[
          _obsStRow(time: now.add(const Duration(minutes: 1)), temperature: 30),
        ],
      }),
    );
    expect(
      controller.runtimeFor(key111).observation?.temperature,
      closeTo(21, 0.001),
    );
  });

  test('two stations on one token poll their own endpoints', () async {
    final support = Directory.systemTemp.createTempSync('tempest_two_polls');
    addTearDown(() => support.deleteSync(recursive: true));
    final requested = <String>[];
    final tokens = <String>[];
    final mock = MockClient((request) async {
      requested.add(request.url.path);
      tokens.add(request.url.queryParameters['token'] ?? '');
      final now = DateTime.now().toUtc();
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(111, 'Home', <Map<String, dynamic>>[_device(101)]),
            _homeStation(222, 'Cabin', <Map<String, dynamic>>[_device(102)]),
          ],
        });
      }
      if (request.url.path.endsWith('/observations/station/111')) {
        return _json(<String, dynamic>{
          'obs': _stationObs(time: now, temperature: 20),
        });
      }
      if (request.url.path.endsWith('/observations/station/222')) {
        return _json(<String, dynamic>{
          'obs': _stationObs(time: now, temperature: 10),
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = _makeController(support, mock);
    addTearDown(controller.dispose);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': 'tok-a'},
    );
    const key111 = StationKey(sourceId: 'wf-1', stationId: 111);
    const key222 = StationKey(sourceId: 'wf-1', stationId: 222);
    final runtime111 = controller.runtimeFor(key111)
      ..setStation(controller.stationListing(key111)!.station);
    final runtime222 = controller.runtimeFor(key222)
      ..setStation(controller.stationListing(key222)!.station);

    await controller.pollWeatherFor(runtime111);
    await controller.pollWeatherFor(runtime222);

    expect(
      requested.where((path) => path.endsWith('/observations/station/111')),
      isNotEmpty,
    );
    expect(
      requested.where((path) => path.endsWith('/observations/station/222')),
      isNotEmpty,
    );
    expect(tokens.toSet(), <String>{'tok-a'});
    expect(runtime111.observation?.temperature, closeTo(20, 0.001));
    expect(runtime222.observation?.temperature, closeTo(10, 0.001));
  });

  test('a 401 on one account does not stop a second account', () async {
    final support = Directory.systemTemp.createTempSync('tempest_401');
    addTearDown(() => support.deleteSync(recursive: true));
    final mock = MockClient((request) async {
      final token = request.url.queryParameters['token'];
      if (request.url.path.endsWith('/stations')) {
        if (token == 'tok-a') {
          return _json(<String, dynamic>{
            'stations': <dynamic>[
              _homeStation(111, 'Home', <Map<String, dynamic>>[_device(101)]),
            ],
          });
        }
        if (token == 'tok-b') {
          return _json(<String, dynamic>{
            'stations': <dynamic>[
              _homeStation(222, 'Cabin', <Map<String, dynamic>>[_device(102)]),
            ],
          });
        }
        return _json(<String, dynamic>{}, 401);
      }
      if (request.url.path.endsWith('/observations/station/111')) {
        return _json(<String, dynamic>{}, 401);
      }
      if (request.url.path.endsWith('/observations/station/222')) {
        return _json(<String, dynamic>{
          'obs': _stationObs(
            time: DateTime.now().toUtc(),
            temperature: 12,
          ),
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = _makeController(support, mock);
    addTearDown(controller.dispose);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'A',
      credentials: <String, String>{'token': 'tok-a'},
    );
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'B',
      credentials: <String, String>{'token': 'tok-b'},
    );
    const keyA = StationKey(sourceId: 'wf-1', stationId: 111);
    const keyB = StationKey(sourceId: 'wf-2', stationId: 222);
    final runtimeA = controller.runtimeFor(keyA)
      ..setStation(controller.stationListing(keyA)!.station);
    final runtimeB = controller.runtimeFor(keyB)
      ..setStation(controller.stationListing(keyB)!.station);

    await controller.pollWeatherFor(runtimeA);
    expect(runtimeA.observation, isNull);
    final errorA = controller.stationSourceError('wf-1');
    expect(errorA, isNotNull);
    expect(errorA, contains('rejected the token'));

    await controller.pollWeatherFor(runtimeB);
    expect(runtimeB.observation?.temperature, closeTo(12, 0.001));
    expect(controller.stationSourceError('wf-2'), isNull);
  });

  test('a 429 pauses only its own account', () async {
    final support = Directory.systemTemp.createTempSync('tempest_429');
    addTearDown(() => support.deleteSync(recursive: true));
    var requestsA = 0;
    var requestsB = 0;
    final mock = MockClient((request) async {
      final token = request.url.queryParameters['token'];
      if (request.url.path.endsWith('/stations')) {
        if (token == 'tok-a') {
          return _json(<String, dynamic>{
            'stations': <dynamic>[
              _homeStation(111, 'Home', <Map<String, dynamic>>[_device(101)]),
            ],
          });
        }
        if (token == 'tok-b') {
          return _json(<String, dynamic>{
            'stations': <dynamic>[
              _homeStation(222, 'Cabin', <Map<String, dynamic>>[_device(102)]),
            ],
          });
        }
        return _json(<String, dynamic>{}, 401);
      }
      if (request.url.path.endsWith('/observations/station/111')) {
        requestsA++;
        return _json(
          <String, dynamic>{},
          429,
          <String, String>{'retry-after': '120'},
        );
      }
      if (request.url.path.endsWith('/observations/station/222')) {
        requestsB++;
        return _json(<String, dynamic>{
          'obs': _stationObs(
            time: DateTime.now().toUtc(),
            temperature: 15,
          ),
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = _makeController(support, mock);
    addTearDown(controller.dispose);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'A',
      credentials: <String, String>{'token': 'tok-a'},
    );
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'B',
      credentials: <String, String>{'token': 'tok-b'},
    );
    const keyA = StationKey(sourceId: 'wf-1', stationId: 111);
    const keyB = StationKey(sourceId: 'wf-2', stationId: 222);
    final runtimeA = controller.runtimeFor(keyA)
      ..setStation(controller.stationListing(keyA)!.station);
    final runtimeB = controller.runtimeFor(keyB)
      ..setStation(controller.stationListing(keyB)!.station);

    await controller.pollWeatherFor(runtimeA);
    expect(runtimeA.observation, isNull);
    expect(requestsA, 1);

    // The second poll of the paused account does not call the service.
    await controller.pollWeatherFor(runtimeA);
    expect(requestsA, 1);

    // The other account keeps polling.
    await controller.pollWeatherFor(runtimeB);
    expect(requestsB, 1);
    expect(runtimeB.observation?.temperature, closeTo(15, 0.001));
    expect(controller.stationSourceError('wf-2'), isNull);
  });

  test('the sync starts the keyed polls of the active station runtimes',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_sync_polls');
    addTearDown(() => support.deleteSync(recursive: true));
    final requested = <String>[];
    final mock = MockClient((request) async {
      requested.add(request.url.path);
      final now = DateTime.now().toUtc();
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(111, 'Home', <Map<String, dynamic>>[_device(101)]),
            _homeStation(222, 'Cabin', <Map<String, dynamic>>[_device(102)]),
          ],
        });
      }
      if (request.url.path.endsWith('/observations/station/111')) {
        return _json(<String, dynamic>{
          'obs': _stationObs(time: now, temperature: 20),
        });
      }
      if (request.url.path.endsWith('/observations/station/222')) {
        return _json(<String, dynamic>{
          'obs': _stationObs(time: now, temperature: 10),
        });
      }
      if (request.url.path.endsWith('/better_forecast')) {
        return _json(<String, dynamic>{});
      }
      if (request.url.path.contains('/observations/stn/')) {
        return _json(<String, dynamic>{
          'ob_fields': <dynamic>['timestamp', 'air_temp'],
          'obs': <dynamic>[],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = _makeController(support, mock);
    addTearDown(controller.dispose);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': 'tok-a'},
    );
    expect(controller.sourceDeviceIdsForTest('wf-1'), <int>[101, 102]);
    // Keep the test socket so the sync does not open a real connection.
    controller.prepareSourceSocketForTest('wf-1', <int>[101, 102]);
    controller.layout = _twoTemperatureLayout();

    await controller.refreshWeatherStations();

    const key111 = StationKey(sourceId: 'wf-1', stationId: 111);
    const key222 = StationKey(sourceId: 'wf-1', stationId: 222);
    await _waitFor(
      () =>
          controller.runtimeFor(key111).observation != null &&
          controller.runtimeFor(key222).observation != null,
    );
    expect(
      controller.runtimeFor(key111).observation?.temperature,
      closeTo(20, 0.001),
    );
    expect(
      controller.runtimeFor(key222).observation?.temperature,
      closeTo(10, 0.001),
    );
    expect(
      requested.where((path) => path.contains('/observations/station/111')),
      isNotEmpty,
    );
    expect(
      requested.where((path) => path.contains('/observations/station/222')),
      isNotEmpty,
    );
    // Temperature tiles do not ask for the station statistics.
    expect(
      requested.where((path) => path.contains('/stats/station/')),
      isEmpty,
    );
  });

  // FB Changed (20261226): after an app restart the account token is only on
  // disk. The keyed poller reads it, and that read must start the account
  // socket.
  test('a saved account socket starts after its missing token is read',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_lazy_token');
    addTearDown(() => support.deleteSync(recursive: true));
    final requested = <String>[];
    final tokens = <String>[];
    final mock = MockClient((request) async {
      requested.add(request.url.path);
      tokens.add(request.url.queryParameters['token'] ?? '');
      final now = DateTime.now().toUtc();
      if (request.url.path.endsWith('/observations/station/111')) {
        return _json(<String, dynamic>{
          'obs': _stationObs(time: now, temperature: 20),
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final sockets = <_RecordingSocket>[];
    final controller = _makeController(
      support,
      mock,
      socketFor: ({
        required String token,
        required List<int> deviceIds,
        required void Function(int, Observation) onObservation,
        required void Function(int, RapidWind) onRapidWind,
        required void Function(int, Strike) onStrike,
        required void Function(SocketState, String?) onState,
        required void Function(String) onProblem,
      }) {
        final socket = _RecordingSocket(
          token: token,
          deviceIds: deviceIds,
          onObservation: onObservation,
          onRapidWind: onRapidWind,
          onStrike: onStrike,
          onState: onState,
          onProblem: onProblem,
        );
        sockets.add(socket);
        return socket;
      },
    );
    addTearDown(controller.dispose);
    // A saved account after a restart: the profile has the account, the token
    // secret is on disk, and the token is not in memory yet.
    const source = WeatherStationSource(
      id: 'wf-1',
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
    );
    controller.profile.stationSources.add(source);
    final station = Station.fromJson(
      _homeStation(111, 'Home', <Map<String, dynamic>>[_device(101)]),
    );
    expect(station, isNotNull);
    controller.stationCatalog.replaceStations(source, <Station>[station!]);
    final secretFile = controller.paths.stationSecretFile('wf-1', 'token');
    secretFile.parent.createSync(recursive: true);
    secretFile.writeAsStringSync('tok-saved');
    const key111 = StationKey(sourceId: 'wf-1', stationId: 111);
    final runtime = controller.runtimeFor(key111)..setStation(station);
    expect(sockets, isEmpty);

    await controller.pollWeatherFor(runtime);

    expect(runtime.observation?.temperature, closeTo(20, 0.001));
    expect(
      requested.where((path) => path.endsWith('/observations/station/111')),
      isNotEmpty,
    );
    expect(tokens, <String>['tok-saved']);
    expect(sockets, hasLength(1));
    expect(sockets.single.token, 'tok-saved');
    expect(sockets.single.deviceIds, <int>[101]);
    expect(sockets.single.started, isTrue);

    // A second poll reuses the running socket and does not start another.
    await controller.pollWeatherFor(runtime);
    expect(sockets, hasLength(1));
  });

  // FB Changed (20261226): a socket prepared by the test hook stays in place
  // when the keyed poll loads a missing token and runs the socket sync.
  test('a prepared test socket survives a lazy token load', () async {
    final support = Directory.systemTemp.createTempSync('tempest_prepared_socket');
    addTearDown(() => support.deleteSync(recursive: true));
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/observations/station/111')) {
        return _json(<String, dynamic>{
          'obs': _stationObs(
            time: DateTime.now().toUtc(),
            temperature: 20,
          ),
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final sockets = <_RecordingSocket>[];
    final controller = _makeController(
      support,
      mock,
      socketFor: ({
        required String token,
        required List<int> deviceIds,
        required void Function(int, Observation) onObservation,
        required void Function(int, RapidWind) onRapidWind,
        required void Function(int, Strike) onStrike,
        required void Function(SocketState, String?) onState,
        required void Function(String) onProblem,
      }) {
        final socket = _RecordingSocket(
          token: token,
          deviceIds: deviceIds,
          onObservation: onObservation,
          onRapidWind: onRapidWind,
          onStrike: onStrike,
          onState: onState,
          onProblem: onProblem,
        );
        sockets.add(socket);
        return socket;
      },
    );
    addTearDown(controller.dispose);
    const source = WeatherStationSource(
      id: 'wf-1',
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
    );
    controller.profile.stationSources.add(source);
    final station = Station.fromJson(
      _homeStation(111, 'Home', <Map<String, dynamic>>[_device(101)]),
    );
    expect(station, isNotNull);
    controller.stationCatalog.replaceStations(source, <Station>[station!]);
    final secretFile = controller.paths.stationSecretFile('wf-1', 'token');
    secretFile.parent.createSync(recursive: true);
    secretFile.writeAsStringSync('tok-saved');
    const key111 = StationKey(sourceId: 'wf-1', stationId: 111);
    final runtime = controller.runtimeFor(key111)..setStation(station);
    controller.prepareSourceSocketForTest('wf-1', <int>[101]);
    expect(sockets, hasLength(1));

    await controller.pollWeatherFor(runtime);

    expect(runtime.observation?.temperature, closeTo(20, 0.001));
    expect(sockets, hasLength(1));
    expect(sockets.single.started, isFalse);
  });

  // FB Changed (20261228): adding a saved account stops the old single station
  // socket and leaves one account socket running for the same token. This test
  // is new.
  test('adding an account stops the old single station socket', () async {
    final support = Directory.systemTemp.createTempSync('tempest_legacy_stop');
    addTearDown(() => support.deleteSync(recursive: true));
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(111, 'Home', <Map<String, dynamic>>[_device(101)]),
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final accountSockets = <_RecordingSocket>[];
    final controller = _makeController(
      support,
      mock,
      socketFor: ({
        required String token,
        required List<int> deviceIds,
        required void Function(int, Observation) onObservation,
        required void Function(int, RapidWind) onRapidWind,
        required void Function(int, Strike) onStrike,
        required void Function(SocketState, String?) onState,
        required void Function(String) onProblem,
      }) {
        final socket = _RecordingSocket(
          token: token,
          deviceIds: deviceIds,
          onObservation: onObservation,
          onRapidWind: onRapidWind,
          onStrike: onStrike,
          onState: onState,
          onProblem: onProblem,
        );
        accountSockets.add(socket);
        return socket;
      },
    );
    addTearDown(controller.dispose);
    const token = 'tok-shared';
    controller
      ..token = token
      ..profile.stationId = '111'
      ..profile.stationName = 'Old Station'
      ..profile.latitude = 40.0
      ..profile.longitude = -89.0;
    final oldStation = Station(
      id: 111,
      name: 'Old Station',
      latitude: 40.0,
      longitude: -89.0,
      deviceId: 101,
    );
    controller.station = oldStation;
    final legacySocket = _RecordingSocket(
      token: token,
      deviceIds: <int>[101],
      onObservation: (deviceId, observation) {},
      onRapidWind: (deviceId, wind) {},
      onStrike: (deviceId, strike) {},
      onState: (state, message) {},
      onProblem: (message) {},
    )..start();
    expect(legacySocket.started, isTrue);
    expect(
      controller.prepareSocketForTest(oldStation, socket: legacySocket),
      same(legacySocket),
    );
    expect(accountSockets, isEmpty);
    // FB Changed (20261228): the layout binds a station tile to the account, so
    // the account socket is active as soon as the account is added. This line
    // is new.
    controller.layout = _twoTemperatureLayout();

    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': token},
    );

    expect(legacySocket.started, isFalse);
    // FB Changed (20261228): the old single station runtime state is stopped
    // too, not only the socket double. These lines are new.
    expect(controller.socketState, SocketState.stopped);
    expect(controller.legacyStationRuntime.socketState, SocketState.stopped);
    expect(accountSockets, hasLength(1));
    expect(accountSockets.single.token, token);
    expect(accountSockets.single.deviceIds, <int>[101]);
    expect(accountSockets.single.started, isTrue);
    final running = <_RecordingSocket>[legacySocket, ...accountSockets]
        .where((socket) => socket.started)
        .toList(growable: false);
    expect(running, hasLength(1));
    expect(running.single, same(accountSockets.single));
    expect(running.single.token, token);

    // FB Changed (20261228): a later station list refresh keeps the same one
    // account socket and leaves the old socket stopped. These lines are new.
    await controller.refreshWeatherStations();
    await pumpEventQueue(times: 20);
    expect(legacySocket.started, isFalse);
    expect(accountSockets, hasLength(1));
    expect(accountSockets.single.started, isTrue);
    final runningAfterRefresh =
        <_RecordingSocket>[legacySocket, ...accountSockets]
            .where((socket) => socket.started)
            .toList(growable: false);
    expect(runningAfterRefresh, hasLength(1));
    expect(runningAfterRefresh.single, same(accountSockets.single));
    expect(runningAfterRefresh.single.token, token);
  });

  // FB Changed (20261228): a socket the service rejects marks the station
  // health as an error with the cause, so the footer and the Data status dialog
  // can show it. This test is new.
  test('a rejected account socket marks station health with the cause', () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_socket_rejected',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final mock = MockClient((request) async => _json(<String, dynamic>{}, 404));
    final sockets = <_RecordingSocket>[];
    final controller = _makeController(
      support,
      mock,
      socketFor: ({
        required String token,
        required List<int> deviceIds,
        required void Function(int, Observation) onObservation,
        required void Function(int, RapidWind) onRapidWind,
        required void Function(int, Strike) onStrike,
        required void Function(SocketState, String?) onState,
        required void Function(String) onProblem,
      }) {
        final socket = _RecordingSocket(
          token: token,
          deviceIds: deviceIds,
          onObservation: onObservation,
          onRapidWind: onRapidWind,
          onStrike: onStrike,
          onState: onState,
          onProblem: onProblem,
        );
        sockets.add(socket);
        return socket;
      },
    );
    addTearDown(controller.dispose);
    const source = WeatherStationSource(
      id: 'wf-1',
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
    );
    controller.profile.stationSources.add(source);
    final station = Station.fromJson(
      _homeStation(111, 'Home', <Map<String, dynamic>>[_device(101)]),
    );
    expect(station, isNotNull);
    controller.stationCatalog.replaceStations(source, <Station>[station!]);
    final secretFile = controller.paths.stationSecretFile('wf-1', 'token');
    secretFile.parent.createSync(recursive: true);
    secretFile.writeAsStringSync('tok-saved');
    const key111 = StationKey(sourceId: 'wf-1', stationId: 111);
    final runtime = controller.runtimeFor(key111)..setStation(station);
    controller.prepareSourceSocketForTest('wf-1', <int>[101]);
    expect(sockets, hasLength(1));

    sockets.single.emitState(
      SocketState.rejected,
      'WeatherFlow rejected the token',
    );

    expect(runtime.socketState, SocketState.rejected);
    final item = controller.health.items.firstWhere(
      (entry) => entry.id == runtime.dataHealthId,
    );
    expect(item.state, HealthState.error);
    expect(item.message, 'WeatherFlow rejected the token');

    // FB Changed (20261228): a connect failure reason also reaches the station
    // health entry, so the footer dialog shows the cause. These lines are new.
    sockets.single.emitProblem(
      'Live socket connect failed: Failed host lookup',
    );
    final problem = controller.health.items.firstWhere(
      (entry) => entry.id == runtime.dataHealthId,
    );
    expect(problem.state, HealthState.error);
    expect(
      problem.message,
      'Live socket connect failed: Failed host lookup',
    );

    // FB Changed (20261228): a good REST read while the socket error is open
    // must not clear the socket error. These lines are new.
    runtime.health.markOk(runtime.dataHealthId, message: 'Live');
    final afterRest = controller.health.items.firstWhere(
      (entry) => entry.id == runtime.dataHealthId,
    );
    expect(afterRest.state, HealthState.error);
    expect(
      afterRest.message,
      'Live socket connect failed: Failed host lookup',
    );

    // FB Changed (20261228): the Data status row gets the reconnecting phase,
    // attempt count, next retry time and last live time, and a live socket
    // clears the error. These lines are new.
    final nextRetry = DateTime.now().toUtc().add(const Duration(seconds: 12));
    final lastLive = DateTime.now().toUtc().subtract(const Duration(minutes: 2));
    sockets.single
      ..attemptCountForTest = 2
      ..nextRetryForTest = nextRetry
      ..lastLiveForTest = lastLive;
    sockets.single.emitState(SocketState.waiting, 'Reconnecting in 12s');
    expect(runtime.socketState, SocketState.waiting);
    final reconnecting = controller.health.items.firstWhere(
      (entry) => entry.id == runtime.dataHealthId,
    );
    expect(reconnecting.state, HealthState.error);
    expect(reconnecting.liveSocketPhase, LiveSocketPhase.reconnecting);
    expect(reconnecting.liveSocketAttempt, 2);
    expect(reconnecting.liveSocketNextRetry, nextRetry);
    expect(reconnecting.liveSocketLastLive, lastLive);

    sockets.single
      ..attemptCountForTest = 0
      ..nextRetryForTest = null;
    sockets.single.emitState(SocketState.live, null);
    expect(runtime.socketState, SocketState.live);
    final live = controller.health.items.firstWhere(
      (entry) => entry.id == runtime.dataHealthId,
    );
    expect(live.state, HealthState.ok);
    expect(live.message, 'Live');
    expect(live.liveSocketPhase, LiveSocketPhase.live);
    expect(live.liveSocketAttempt, 0);
    expect(live.liveSocketNextRetry, isNull);
    expect(live.liveSocketLastLive, lastLive);
    // FB Changed (20261230): rapid wind and strike frames move the last live
    // time forward too. These lines are new.
    final windLive = lastLive.add(const Duration(seconds: 30));
    sockets.single.lastLiveForTest = windLive;
    sockets.single.onRapidWind(
      101,
      RapidWind(time: windLive, speed: 3.5, direction: 180),
    );
    expect(
      controller.health.items
          .firstWhere((entry) => entry.id == runtime.dataHealthId)
          .liveSocketLastLive,
      windLive,
    );
    final strikeLive = windLive.add(const Duration(seconds: 20));
    sockets.single.lastLiveForTest = strikeLive;
    sockets.single.onStrike(101, Strike(time: strikeLive, distanceKm: 12));
    expect(
      controller.health.items
          .firstWhere((entry) => entry.id == runtime.dataHealthId)
          .liveSocketLastLive,
      strikeLive,
    );
  });

  // FB Changed (20261228): the old single station socket follows the same Data
  // status row details and clears its error when live. This test is new.
  test('the legacy socket shows retry details and clears its error', () async {
    final support = Directory.systemTemp.createTempSync('tempest_legacy_row');
    addTearDown(() => support.deleteSync(recursive: true));
    final mock = MockClient((request) async => _json(<String, dynamic>{}, 404));
    final controller = _makeController(support, mock);
    addTearDown(controller.dispose);
    const token = 'tok-legacy-row';
    controller
      ..token = token
      ..profile.stationId = '111'
      ..profile.stationName = 'Old Station'
      ..profile.latitude = 40.0
      ..profile.longitude = -89.0;
    controller.health.ensure('weatherflow', 'WeatherFlow');
    final station = Station(
      id: 111,
      name: 'Old Station',
      latitude: 40.0,
      longitude: -89.0,
      deviceId: 101,
    );
    controller.station = station;
    final socket = controller.prepareSocketForTest(station);
    expect(socket, isNotNull);
    final nextRetry = DateTime.now().toUtc().add(const Duration(seconds: 12));
    final lastLive = DateTime.now().toUtc().subtract(const Duration(minutes: 2));
    socket!.handleStateForTest(
      SocketState.waiting,
      'Reconnecting in 12s',
      attempt: 2,
      nextRetry: nextRetry,
      lastLive: lastLive,
    );
    expect(controller.socketState, SocketState.waiting);
    final waiting = controller.health.items.firstWhere(
      (entry) => entry.id == 'weatherflow',
    );
    expect(waiting.liveSocketPhase, LiveSocketPhase.reconnecting);
    expect(waiting.liveSocketAttempt, 2);
    expect(waiting.liveSocketNextRetry, nextRetry);
    expect(waiting.liveSocketLastLive, lastLive);

    socket.handleStateForTest(
      SocketState.rejected,
      'WeatherFlow rejected the token',
      attempt: 0,
      nextRetry: null,
      lastLive: lastLive,
    );
    final rejected = controller.health.items.firstWhere(
      (entry) => entry.id == 'weatherflow',
    );
    expect(rejected.state, HealthState.error);
    expect(rejected.message, 'WeatherFlow rejected the token');
    expect(rejected.liveSocketPhase, LiveSocketPhase.rejected);

    socket.handleStateForTest(
      SocketState.live,
      null,
      attempt: 0,
      nextRetry: null,
      lastLive: lastLive,
    );
    final live = controller.health.items.firstWhere(
      (entry) => entry.id == 'weatherflow',
    );
    expect(live.state, HealthState.ok);
    expect(live.message, 'Live');
    expect(live.liveSocketPhase, LiveSocketPhase.live);
    expect(live.liveSocketAttempt, 0);
    expect(live.liveSocketNextRetry, isNull);
    expect(live.liveSocketLastLive, lastLive);

    // FB Changed (20261228): a live frame moves the last live time forward, and
    // a socket live event does not clear an error from another source. These
    // lines are new.
    final newerLive = lastLive.add(const Duration(seconds: 30));
    controller.health.noteLiveSocketTime('weatherflow', newerLive);
    expect(live.liveSocketLastLive, newerLive);
    controller.health.markError('weatherflow', 'Could not read the station list');
    socket.handleStateForTest(
      SocketState.live,
      null,
      attempt: 0,
      nextRetry: null,
      lastLive: newerLive,
    );
    final keptError = controller.health.items.firstWhere(
      (entry) => entry.id == 'weatherflow',
    );
    expect(keptError.state, HealthState.error);
    expect(keptError.message, 'Could not read the station list');

  });

  // FB Changed (20261228): a socket error frame in the nested status shape
  // reports its masked reason to the problem callback, and a nested 401 frame
  // rejects the socket. This test is new.
  test('a socket error frame reports its reason and nested 401 rejects', () {
    final problems = <String>[];
    final states = <SocketState>[];
    final socket = WeatherFlowSocket(
      token: 'tok-frame',
      deviceIds: <int>[101],
      onObservation: (deviceId, observation) {},
      onRapidWind: (deviceId, wind) {},
      onStrike: (deviceId, strike) {},
      onState: (state, message) => states.add(state),
      onProblem: problems.add,
    );
    socket.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'error',
        'status': <String, dynamic>{
          'status_code': 400,
          'status_message': 'listen_start failed token=secret',
        },
      }),
    );
    expect(problems, hasLength(1));
    expect(problems.single, contains('listen_start failed'));
    expect(problems.single, isNot(contains('secret')));
    socket.handleMessageForTest(
      jsonEncode(<String, dynamic>{
        'type': 'error',
        'status': <String, dynamic>{
          'status_code': 401,
          'status_message': 'bad token',
        },
      }),
    );
    expect(states, contains(SocketState.rejected));
  });

  // FB Changed (20261226): a real socket does not connect during a test run.
  test('a real socket stays stopped during a test run', () {
    final socket = WeatherFlowSocket(
      token: 'tok-a',
      deviceIds: <int>[101],
      onObservation: (deviceId, observation) {},
      onRapidWind: (deviceId, wind) {},
      onStrike: (deviceId, strike) {},
      onState: (state, message) {},
    );
    socket.start();
    expect(socket.state, SocketState.stopped);
    socket.stop();
  });

  // FB Changed (20261226): a widget test that syncs an active bound station
  // builds the real socket, and that socket must not open a connection.
  testWidgets('a widget test station sync opens no real socket', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_no_socket');
    addTearDown(() => support.deleteSync(recursive: true));
    final mock = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(111, 'Home', <Map<String, dynamic>>[_device(101)]),
          ],
        });
      }
      if (path.endsWith('/observations/station/111')) {
        return _json(<String, dynamic>{
          'obs': _stationObs(time: DateTime.now().toUtc(), temperature: 20),
        });
      }
      if (path.endsWith('/better_forecast')) {
        return _json(<String, dynamic>{});
      }
      if (path.contains('/observations/stn/')) {
        final from = int.tryParse(
          request.url.queryParameters['time_start'] ?? '',
        );
        final start =
            from ??
            DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
        return _json(<String, dynamic>{
          'ob_fields': <dynamic>[
            'timestamp',
            'air_temp',
            'sea_level_pressure',
          ],
          'obs': <dynamic>[
            <dynamic>[start, 20.0, 1015.0],
            <dynamic>[start + 60, 20.5, 1015.1],
          ],
        });
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = _makeController(support, mock);
    addTearDown(controller.dispose);
    const key111 = StationKey(sourceId: 'wf-1', stationId: 111);
    await tester.runAsync(() async {
      controller.layout = _twoTemperatureLayout();
      await controller.addWeatherStation(
        brand: 'weatherflow',
        model: 'tempest_home',
        label: 'Home',
        credentials: <String, String>{'token': 'tok-a'},
      );
      final runtime = controller.runtimeFor(key111);
      await _waitFor(
        () =>
            runtime.observation != null &&
            runtime.forecastTime != null &&
            runtime.temperatureHistory.isNotEmpty,
      );
    });
    // Without the test guard, the real socket would report connecting or live.
    expect(controller.runtimeFor(key111).socketState, SocketState.stopped);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): a bound station forecast failure logs the same
  // station name that the tile title shows, and uses the shared tile label.
  test('station tile failure log uses the tile title station name', () async {
    final support = Directory.systemTemp.createTempSync('tempest_log_name');
    // FB Changed (20261228): a late async log write can hold the temp file on
    // Windows, so cleanup ignores a file system error. This teardown is new.
    addTearDown(() {
      try {
        if (support.existsSync()) {
          support.deleteSync(recursive: true);
        }
      } on FileSystemException {
        // A temp folder held by a late log write must not fail the test.
      }
    });
    final logs = Directory('${support.path}/logs')..createSync(recursive: true);
    AppLog.instance.attach(logs);
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(111, 'Blaineland', <Map<String, dynamic>>[
              _device(101),
            ]),
          ],
        });
      }
      if (request.url.path.endsWith('/better_forecast')) {
        return _json(<String, dynamic>{}, 500);
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = _makeController(support, mock);
    addTearDown(controller.dispose);
    await controller.addWeatherStation(
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
      credentials: <String, String>{'token': 'tok-log'},
    );
    const key = StationKey(sourceId: 'wf-1', stationId: 111);
    final runtime = controller.runtimeFor(key);
    await controller.pollForecastFor(runtime);
    final lines = await _waitForLog(
      logs,
      'Forecast tile - Blaineland: forecast fetch failed: '
      'WeatherFlow returned HTTP 500',
    );
    expect(
      lines.any(
        (line) => line.contains(
          'Forecast tile - Blaineland: forecast fetch failed: '
          'WeatherFlow returned HTTP 500',
        ),
      ),
      isTrue,
      reason: lines.join('\n'),
    );
    const tile = TileSpec(
      id: 't',
      type: 'temperature',
      title: 'Temperature',
      x: 0,
      y: 0,
      w: 3,
      h: 2,
      options: <String, dynamic>{
        'stationSource': 'wf-1',
        'stationId': '111',
      },
    );
    expect(controller.tileDisplayTitle(tile), 'Temperature - Blaineland');
  });

  // FB Changed (20261228): a forecast 429 pause on the legacy path writes a
  // log line with the Forecast tile name, not a bare message.
  test('forecast pause log names the Forecast tile', () async {
    final support = Directory.systemTemp.createTempSync('tempest_log_pause');
    // FB Changed (20261228): a late async log write can hold the temp file on
    // Windows, so cleanup ignores a file system error. This teardown is new.
    addTearDown(() {
      try {
        if (support.existsSync()) {
          support.deleteSync(recursive: true);
        }
      } on FileSystemException {
        // A temp folder held by a late log write must not fail the test.
      }
    });
    final logs = Directory('${support.path}/logs')..createSync(recursive: true);
    AppLog.instance.attach(logs);
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/stations')) {
        return _json(<String, dynamic>{
          'stations': <dynamic>[
            _homeStation(111, 'Old Station', <Map<String, dynamic>>[
              _device(101),
            ]),
          ],
        });
      }
      if (request.url.path.endsWith('/better_forecast')) {
        return _json(<String, dynamic>{}, 429);
      }
      return _json(<String, dynamic>{}, 404);
    });
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      secretStore: _TestSecretStore(),
      weatherFlowClientFor: (token) =>
          WeatherFlowClient(token: token, client: mock),
      weatherStationClientFor: (token, model) =>
          WeatherFlowClient(token: token, stationModel: model, client: mock),
    );
    addTearDown(controller.dispose);
    controller.profile.stationId = '111';
    controller.profile.stationName = 'Old Station';
    await controller.setToken('tok-pause');
    final lines = await _waitForLog(
      logs,
      'Forecast tile: WeatherFlow asked us to slow down',
    );
    expect(
      lines.any(
        (line) => line.contains(
          'Forecast tile: WeatherFlow asked us to slow down',
        ),
      ),
      isTrue,
      reason: lines.join('\n'),
    );
  });
}
