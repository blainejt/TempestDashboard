// Tempest Console
// FB Changed (20261212): added this test. It checks that the alert issue time
// and the official https link are kept for the alert tile.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/data/sources/alerts.dart';
import 'package:tempest_dashboard/data/sources/alerts.dart';
// import 'package:tempest_console/data/sources/registry.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';

void main() {
  const point = LatLng(40.0, -75.0);
  const bounds = LatLngBounds(south: 39, west: -76, north: 41, east: -74);

  test('NWS alert keeps its issue time and page link', () async {
    final client = AlertsClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'features': <dynamic>[
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'headline': 'Wind Advisory',
                  'severity': 'Moderate',
                  'onset': '2026-12-12T10:00:00Z',
                  'sent': '2026-12-12T09:05:00Z',
                  'id': 'https://api.weather.gov/alerts/abc',
                  'areaDesc': 'Test county',
                },
              },
            ],
          }),
          200,
        );
      }),
    );
    final alerts = await client.fetchNws(point);
    expect(alerts, hasLength(1));
    expect(alerts.first.title, 'Wind Advisory');
    expect(alerts.first.onset, DateTime.utc(2026, 12, 12, 10));
    expect(alerts.first.sent, DateTime.utc(2026, 12, 12, 9, 5));
    expect(alerts.first.url, 'https://api.weather.gov/alerts/abc');
    client.close();
  });

  test('ECCC alert link is taken from identifier when it is https', () async {
    final client = AlertsClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'features': <dynamic>[
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'headline': 'Snowfall warning',
                  'severity': 'Severe',
                  'validity_datetime': '2026-12-12T09:30:00Z',
                  'identifier': 'https://weather.gc.ca/warnings/1',
                },
              },
            ],
          }),
          200,
        );
      }),
    );
    final alerts = await client.fetchEccc(bounds);
    expect(alerts, hasLength(1));
    expect(alerts.first.source, 'ECCC');
    expect(alerts.first.onset, DateTime.utc(2026, 12, 12, 9, 30));
    expect(alerts.first.url, 'https://weather.gc.ca/warnings/1');
    client.close();
  });
}
