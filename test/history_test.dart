// Tempest Console
// FB Changed (20261213): the station history query now carries pressure as
// well as temperature. These tests pin the documented ob_fields order.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/weatherflow/weatherflow_client.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';

void main() {
  test('station history rows keep temperature and pressure', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/swd/rest/observations/stn/134458');
      expect(request.url.queryParameters['bucket'], '5');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'ob_fields': <String>['timestamp', 'air_temp', 'station_pressure'],
          'obs': <dynamic>[
            <dynamic>[1797000000, 10.0, 1012.3],
            <dynamic>[1797000300, 10.2, 1012.1],
          ],
        }),
        200,
      );
    });
    final wf = WeatherFlowClient(token: 'test-token', client: client);
    final rows = await wf.temperaturesBetween(
      134458,
      DateTime.utc(2026, 12, 13, 9),
      DateTime.utc(2026, 12, 13, 12),
    );
    expect(rows.length, 2);
    expect(rows.first.value, 10.0);
    expect(rows.first.pressure, 1012.3);
    expect(rows.last.pressure, 1012.1);
  });

  test('a row without pressure leaves it null', () async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'ob_fields': <String>['timestamp', 'air_temp'],
          'obs': <dynamic>[
            <dynamic>[1797000000, 10.0],
          ],
        }),
        200,
      );
    });
    final wf = WeatherFlowClient(token: 'test-token', client: client);
    final rows = await wf.temperaturesBetween(
      134458,
      DateTime.utc(2026, 12, 13, 9),
      DateTime.utc(2026, 12, 13, 12),
    );
    expect(rows.single.pressure, isNull);
  });

  // FB Changed (20261214): the daily high and low need the exact minute, so the
  // client must pass the one minute bucket when the controller asks for it.
  test('a one minute request sends bucket 1', () async {
    final client = MockClient((request) async {
      expect(request.url.queryParameters['bucket'], '1');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'ob_fields': <String>['timestamp', 'air_temp'],
          'obs': <dynamic>[
            <dynamic>[1797000000, 10.0],
          ],
        }),
        200,
      );
    });
    final wf = WeatherFlowClient(token: 'test-token', client: client);
    final rows = await wf.temperaturesBetween(
      134458,
      DateTime.utc(2026, 12, 13, 9),
      DateTime.utc(2026, 12, 13, 12),
      bucket: 1,
    );
    expect(rows.single.value, 10.0);
  });

  // FB Changed (20261214): the station leaves station_pressure out unless the
  // request sends a field list, so the pressure trend seed depends on it.
  // FB Changed (20261216): the official station history page and schema name
  // the query parameter ob_fields. The old test name and lines are kept,
  // commented, for history.
  // test('a field list is sent as obs_fields', () async {
  test('a field list is sent as ob_fields', () async {
    final client = MockClient((request) async {
      // FB Changed (20261216): the wrong key must not be sent. The old block is
      // kept, commented, for history.
      /*
      expect(
        request.url.queryParameters['obs_fields'],
        'timestamp,air_temp,station_pressure',
      );
      */
      expect(
        request.url.queryParameters['ob_fields'],
        'timestamp,air_temp,station_pressure',
      );
      expect(request.url.queryParameters.containsKey('obs_fields'), isFalse);
      return http.Response(
        jsonEncode(<String, dynamic>{
          'ob_fields': <String>['timestamp', 'station_pressure', 'air_temp'],
          'obs': <dynamic>[
            <dynamic>[1797000000, 1012.3, 10.0],
          ],
        }),
        200,
      );
    });
    final wf = WeatherFlowClient(token: 'test-token', client: client);
    final rows = await wf.temperaturesBetween(
      134458,
      DateTime.utc(2026, 12, 13, 9),
      DateTime.utc(2026, 12, 13, 12),
      wantedFields: const <String>['timestamp', 'air_temp', 'station_pressure'],
    );
    expect(rows.single.pressure, 1012.3);
  });

  // FB Changed (20261215): sea level pressure wins over station pressure when
  // the response has both columns.
  test('sea level pressure wins when both pressure columns are sent', () async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'ob_fields': <String>[
            'timestamp',
            'air_temp',
            'station_pressure',
            'sea_level_pressure',
          ],
          'obs': <dynamic>[
            <dynamic>[1797000000, 7.5, 975.7, 1017.9],
          ],
        }),
        200,
      );
    });
    final wf = WeatherFlowClient(token: 'test-token', client: client);
    final rows = await wf.temperaturesBetween(
      134458,
      DateTime.utc(2026, 12, 13, 9),
      DateTime.utc(2026, 12, 13, 12),
      bucket: 1,
      wantedFields: const <String>[
        'timestamp',
        'air_temp',
        'sea_level_pressure',
        'station_pressure',
      ],
    );
    expect(rows.single.value, 7.5);
    expect(rows.single.pressure, 1017.9);
  });

  // FB Changed (20261215): when sea level pressure is missing or zero, the
  // station pressure fallback is used for the whole response.
  test('a missing sea level value falls back to station pressure', () async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'ob_fields': <String>[
            'timestamp',
            'air_temp',
            'station_pressure',
            'sea_level_pressure',
          ],
          'obs': <dynamic>[
            <dynamic>[1797000000, 7.5, 975.7, null],
            <dynamic>[1797000060, 7.6, 975.8, 0],
          ],
        }),
        200,
      );
    });
    final wf = WeatherFlowClient(token: 'test-token', client: client);
    final rows = await wf.temperaturesBetween(
      134458,
      DateTime.utc(2026, 12, 13, 9),
      DateTime.utc(2026, 12, 13, 12),
      bucket: 1,
      wantedFields: const <String>[
        'timestamp',
        'air_temp',
        'sea_level_pressure',
        'station_pressure',
      ],
    );
    expect(rows.length, 2);
    expect(rows.first.pressure, 975.7);
    expect(rows.last.pressure, 975.8);
  });

  // FB Changed (20261215): a row that fell back to station_pressure is marked
  // for the sea level reduction, and a row with sea_level_pressure is not.
  test('a station pressure fallback is marked for sea level reduction', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      if (calls == 1) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'ob_fields': <String>['timestamp', 'air_temp', 'station_pressure'],
            'obs': <dynamic>[
              <dynamic>[1797000000, 7.5, 975.7],
            ],
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'ob_fields': <String>[
            'timestamp',
            'air_temp',
            'station_pressure',
            'sea_level_pressure',
          ],
          'obs': <dynamic>[
            <dynamic>[1797000000, 7.5, 975.7, 1017.9],
          ],
        }),
        200,
      );
    });
    final wf = WeatherFlowClient(token: 'test-token', client: client);
    final raw = await wf.temperaturesBetween(
      134458,
      DateTime.utc(2026, 12, 13, 9),
      DateTime.utc(2026, 12, 13, 10),
      wantedFields: const <String>['timestamp', 'air_temp'],
    );
    expect(raw.single.pressure, 975.7);
    expect(raw.single.pressureIsStation, isTrue);
    final sea = await wf.temperaturesBetween(
      134458,
      DateTime.utc(2026, 12, 13, 9),
      DateTime.utc(2026, 12, 13, 10),
      wantedFields: const <String>['timestamp', 'air_temp'],
    );
    expect(sea.single.pressure, 1017.9);
    expect(sea.single.pressureIsStation, isFalse);
  });
}
