// Tempest Console
// FB Changed (20261215): controller-level tests for the sea level pressure
// merge: a socket report before the first station reply, a socket report
// after it, and a station change that clears the kept sea level value.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/paths.dart';
import 'package:tempest_dashboard/core/paths.dart';
// import 'package:tempest_console/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
// import 'package:tempest_console/data/weatherflow/weatherflow_client.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';

AppController _controller(
  Directory support, {
  WeatherFlowClient Function(String token)? weatherFlowClientFor,
}) {
  for (final name in <String>[
    'layouts',
    'themes',
    'sources',
    'secrets',
    'logs',
  ]) {
    Directory('${support.path}/$name').createSync(recursive: true);
  }
  final controller = AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
    weatherFlowClientFor: weatherFlowClientFor,
  );
  // The app registers this health entry at start. A live report marks it ok.
  controller.health.ensure('weatherflow', 'WeatherFlow');
  return controller;
}

// A socket obs_st report in the documented index order. It carries station
// pressure at index 6 and no sea level pressure.
Observation _socketReport(double stationPressure, {int? seconds}) {
  final stamp = seconds ?? DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
  final observation = Observation.fromObsSt(<dynamic>[
    stamp, // 0 time
    0.5, // 1 wind lull
    1.5, // 2 wind average
    2.0, // 3 wind gust
    240.0, // 4 wind direction
    3.0, // 5 wind sample interval
    stationPressure, // 6 station pressure
    7.5, // 7 air temperature
    55.0, // 8 humidity
    1000.0, // 9 illuminance
    0.5, // 10 UV
    50.0, // 11 solar radiation
    0.0, // 12 rain accumulated
    0, // 13 precipitation type
    0.0, // 14 strike distance
    0, // 15 strike count
    2.6, // 16 battery
    1, // 17 report interval
    0.0, // 18 rain today
    0.0, // 19 rain final
    null, // 20 rain today final
    null, // 21 analysis type
  ]);
  expect(observation, isNotNull);
  return observation!;
}

// A station object report with the official sea level pressure.
Observation _stationReport(double seaLevelPressure, {int? seconds}) {
  final stamp = seconds ?? DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
  final observation = Observation.fromStationObs(<String, dynamic>{
    'timestamp': stamp,
    'station_pressure': 975.7,
    'sea_level_pressure': seaLevelPressure,
    'air_temperature': 7.5,
  });
  expect(observation, isNotNull);
  return observation!;
}

void main() {
  test('a socket report before the first station reply derives sea pressure', () {
    final support = Directory.systemTemp.createTempSync('tempest_slp_first');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    // The station list arrives first and gives the height. The station
    // observation (the station reply) has not arrived yet.
    controller.station = Station(
      id: 134458,
      name: 'Blaineland',
      latitude: 40.0,
      longitude: -89.0,
      elevation: 353.541,
      deviceAgl: 2.286,
    );
    final seconds = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    controller.applyObservationForTest(_socketReport(975.7, seconds: seconds));
    final obs = controller.observation;
    expect(obs, isNotNull);
    // The raw station pressure is 975.7 mbar (28.8 inHg). The derived sea
    // level pressure is about 1017.9 mbar (30.06 inHg), like PiConsole.
    expect(obs!.pressure, closeTo(1017.88, 0.05));
    expect(obs.seaLevelPressure, closeTo(1017.88, 0.05));
    expect(obs.pressure, greaterThan(1000.0));
    expect(controller.pressureHistory.last.value, closeTo(1017.88, 0.05));
  });

  test('a socket report after the station reply keeps sea level pressure', () {
    final support = Directory.systemTemp.createTempSync('tempest_slp_after');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    // A station without elevation metadata has only the kept sea level value
    // to fall back on for a socket report.
    controller.station = Station(
      id: 134458,
      name: 'Blaineland',
      latitude: 40.0,
      longitude: -89.0,
    );
    final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    controller.applyObservationForTest(_stationReport(1017.9, seconds: now));
    expect(controller.observation!.pressure, 1017.9);
    // One minute later the socket report carries only station pressure. The
    // tile must keep showing the sea level value, not 975.7.
    controller.applyObservationForTest(
      _socketReport(975.7, seconds: now + 60),
    );
    final obs = controller.observation;
    expect(obs, isNotNull);
    expect(obs!.pressure, 1017.9);
    expect(obs.seaLevelPressure, 1017.9);
    expect(controller.pressureHistory.last.value, 1017.9);
    expect(
      controller.pressureHistory.any((point) => point.value < 1000.0),
      isFalse,
    );
  });

  test('a station change clears the kept sea level pressure', () async {
    final support = Directory.systemTemp.createTempSync('tempest_slp_station');
    addTearDown(() => support.deleteSync(recursive: true));
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/stations')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'stations': <dynamic>[
              <String, dynamic>{
                'station_id': 222,
                'name': 'New Station',
                'latitude': 41.0,
                'longitude': -90.0,
              },
            ],
          }),
          200,
        );
      }
      return http.Response('{"error":"test"}', 500);
    });
    final controller = _controller(
      support,
      weatherFlowClientFor: (_) =>
          WeatherFlowClient(token: 'test-token', client: client),
    );
    addTearDown(controller.dispose);
    controller.token = 'test-token';
    controller.profile.stationId = '111';
    controller.station = Station(
      id: 111,
      name: 'Old Station',
      latitude: 40.0,
      longitude: -89.0,
    );
    final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    controller.applyObservationForTest(_stationReport(1017.9, seconds: now));
    expect(controller.observation!.pressure, 1017.9);
    await controller.updateProfile(stationId: '222');
    // FB Changed (20261215): flush the unawaited station polls of the new
    // station before the test checks the state and disposes the controller.
    // The old fixed 80 ms sleep could flake on a slow machine and is kept,
    // commented, for history.
    // await Future<void>.delayed(const Duration(milliseconds: 80));
    await pumpEventQueue(times: 20);
    expect(controller.station?.id, 222);
    expect(controller.observation, isNull);
    // The old kept sea level pressure must not touch the new station report.
    // With no kept value and no elevation, the station pressure is the
    // fallback.
    controller.applyObservationForTest(
      _socketReport(990.0, seconds: now + 60),
    );
    final obs = controller.observation;
    expect(obs, isNotNull);
    expect(obs!.pressure, 990.0);
    expect(obs.seaLevelPressure, isNull);
    expect(controller.pressureHistory.last.value, 990.0);
  });
}
