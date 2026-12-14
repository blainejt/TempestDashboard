// Tempest Console
// FB Changed (20261213): the station history query now carries pressure as
// well as temperature. These tests pin the documented ob_fields order.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempest_console/data/weatherflow/weatherflow_client.dart';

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
}
