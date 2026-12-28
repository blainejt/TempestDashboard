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

  // FB Changed (20261222): NWS sends the covered area, the full warning text
  // and the safety steps. The parser keeps all three, and the event name is
  // the short title.
  test('NWS alert keeps covered area, full text and safety steps', () async {
    final client = AlertsClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'features': <dynamic>[
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'event': 'Flood Warning',
                  'headline':
                      'Flood Warning issued December 22 at 7:00 AM EST',
                  'severity': 'Severe',
                  'sent': '2026-12-22T12:00:00Z',
                  'ends': '2026-12-22T20:00:00Z',
                  'id': 'https://api.weather.gov/alerts/flood',
                  'senderName': 'NWS State College PA',
                  'areaDesc': 'Blair, PA; Cambria, PA',
                  'description':
                      '* WHAT...Flooding is expected.\n\n* WHERE...Blair County.',
                  'instruction': 'Turn around, don\'t drown.',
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
    final alert = alerts.first;
    expect(alert.title, 'Flood Warning');
    expect(alert.senderName, 'NWS State College PA');
    expect(alert.area, 'Blair, PA; Cambria, PA');
    expect(alert.description, contains('* WHAT...Flooding is expected.'));
    expect(alert.description, contains('* WHERE...Blair County.'));
    expect(alert.instruction, 'Turn around, don\'t drown.');
    expect(alert.ends, DateTime.utc(2026, 12, 22, 20));
    expect(alert.kind, WeatherAlertKind.warning);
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

  // FB Changed (20261222): a live NWS alert keeps a urn identifier in id and
  // its https record in @id. The parser takes the https @id for the official
  // page link, so the button shows for real NWS alerts.
  test('NWS alert page link comes from @id when id is a urn', () async {
    final client = AlertsClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'features': <dynamic>[
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'event': 'Wind Advisory',
                  'id': 'urn:oid:2.49.0.1.840.0.test',
                  '@id': 'https://api.weather.gov/alerts/urn:oid:test',
                  'severity': 'Moderate',
                  'sent': '2026-12-22T17:39:00Z',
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
    expect(alerts.first.url, 'https://api.weather.gov/alerts/urn:oid:test');
    client.close();
  });

  // FB Changed (20261222): ECCC sends its own field names for the alert name,
  // full text, area and end time. The parser reads them, so Canadian alerts
  // show their details too.
  test('ECCC alert keeps area, full text and end time', () async {
    final client = AlertsClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'features': <dynamic>[
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'alert_name_en': 'Snowfall warning',
                  'alert_type': 'warning',
                  'alert_text_en':
                      'Snowfall is expected.\n\nHazard: 15 cm.',
                  'feature_name_en': 'Ottawa - Gatineau',
                  'publication_datetime': '2026-12-22T09:00:00Z',
                  'event_end_datetime': '2026-12-23T12:00:00Z',
                  'expiration_datetime': '2026-12-23T14:00:00Z',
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
    final alert = alerts.first;
    expect(alert.title, 'Snowfall warning');
    expect(alert.kind, WeatherAlertKind.warning);
    expect(alert.area, 'Ottawa - Gatineau');
    expect(alert.description, contains('Hazard: 15 cm.'));
    expect(alert.ends, DateTime.utc(2026, 12, 23, 12));
    client.close();
  });

  // FB Changed (20261222): the ticker shows a short area label with the first
  // area and a count of the rest. A single area stays whole.
  test('short area label names the first area and counts the rest', () {
    expect(
      alertAreaShortLabel('Blair, PA; Cambria, PA; Centre, PA'),
      'Blair, PA +2 more',
    );
    expect(alertAreaShortLabel('Blair County'), 'Blair County');
    expect(alertAreaShortLabel('  '), isNull);
    expect(alertAreaShortLabel(null), isNull);
  });

  // FB Changed (20261222): live NWS text wraps at about 65 characters with
  // single line breaks. The display joins those lines back into one paragraph
  // and keeps blank lines between sections.
  test('hard-wrapped NWS text becomes clean paragraphs', () {
    expect(
      alertParagraphText(
        '* WHAT...Northwest winds 20 to 30 mph with gusts up to 40 to 50 mph\n'
        'expected.\n\n'
        '* WHERE...Portions of central Oklahoma.\n\n'
        '* WHEN...From 9 PM this evening to 5 PM CST Wednesday.',
      ),
      '* WHAT...Northwest winds 20 to 30 mph with gusts up to 40 to 50 mph '
      'expected.\n\n'
      '* WHERE...Portions of central Oklahoma.\n\n'
      '* WHEN...From 9 PM this evening to 5 PM CST Wednesday.',
    );
    expect(alertParagraphText('  '), '');
    expect(alertParagraphText(null), '');
  });

  // FB Changed (20261222): the ticker counts each alert type. The event name
  // sets the type, and a feed that sends only a title still classifies by the
  // words in that title.
  test('alert types come from the event or title words', () {
    final warning = WeatherAlert(
      id: 'warning',
      title: 'Flood Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Flood Warning',
    );
    final watch = WeatherAlert(
      id: 'watch',
      title: 'Winter storm',
      severity: 'Moderate',
      source: 'ECCC',
      event: 'Winter storm watch',
    );
    final advisory = WeatherAlert(
      id: 'advisory',
      title: 'Wind Advisory',
      severity: 'Moderate',
      source: 'NWS',
    );
    final statement = WeatherAlert(
      id: 'statement',
      title: 'Special Weather Statement',
      severity: 'Minor',
      source: 'NWS',
    );
    final other = WeatherAlert(
      id: 'other',
      title: 'Marine alert',
      severity: 'Unknown',
      source: 'NWS',
    );
    expect(warning.kind, WeatherAlertKind.warning);
    expect(watch.kind, WeatherAlertKind.watch);
    expect(advisory.kind, WeatherAlertKind.advisory);
    expect(statement.kind, WeatherAlertKind.statement);
    expect(other.kind, WeatherAlertKind.other);
    expect(
      alertSummaryLabel(<WeatherAlert>[
        warning,
        watch,
        advisory,
        statement,
        other,
      ]),
      '5 alerts · 1 warning · 1 watch · 1 advisory · 1 statement · 1 other alert',
    );
    // FB Changed (20261222): the footer ticker badge shows only the size of
    // the alert list, without the type breakdown.
    expect(
      alertCountLabel(<WeatherAlert>[
        warning,
        watch,
        advisory,
        statement,
        other,
      ]),
      '5 alerts',
    );
    expect(alertCountLabel(<WeatherAlert>[warning]), '1 alert');
    expect(alertCountLabel(<WeatherAlert>[]), 'No active alerts');
  });

  // FB Changed (20261222): the ticker and its dialog show alerts from newest
  // to oldest. The sent time wins, onset is the fallback, and an alert with
  // no time goes last. The original list keeps its order.
  test('alerts sort newest first without changing the source list', () {
    final oldest = WeatherAlert(
      id: 'oldest',
      title: 'Wind Advisory',
      severity: 'Moderate',
      source: 'NWS',
      sent: DateTime.utc(2026, 12, 22, 8),
    );
    final newest = WeatherAlert(
      id: 'newest',
      title: 'Flood Warning',
      severity: 'Severe',
      source: 'NWS',
      sent: DateTime.utc(2026, 12, 22, 12),
    );
    final middle = WeatherAlert(
      id: 'middle',
      title: 'Lake Wind Advisory',
      severity: 'Moderate',
      source: 'NWS',
      onset: DateTime.utc(2026, 12, 22, 10),
    );
    final undated = WeatherAlert(
      id: 'undated',
      title: 'Special Weather Statement',
      severity: 'Minor',
      source: 'NWS',
    );
    final original = <WeatherAlert>[undated, oldest, newest, middle];
    final sorted = sortedAlertsNewestFirst(original);
    expect(sorted.map((alert) => alert.id).toList(), <String>[
      'newest',
      'middle',
      'oldest',
      'undated',
    ]);
    expect(original.map((alert) => alert.id).toList(), <String>[
      'undated',
      'oldest',
      'newest',
      'middle',
    ]);
  });

  // FB Changed (20261222): an ECCC alert can carry alert_type without the
  // class word in its headline. The ticker still gets the right type.
  test('ECCC alert_type sets the alert type', () async {
    final client = AlertsClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'features': <dynamic>[
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'headline': 'Winter storm',
                  'alert_type': 'watch',
                  'severity': 'Moderate',
                  'publication_datetime': '2026-12-22T09:30:00Z',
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
    expect(alerts.first.kind, WeatherAlertKind.watch);
    expect(alerts.first.title, 'Winter storm');
    client.close();
  });

  // FB Changed (20261228): the parser keeps the alert area polygons from the
  // GeoJSON geometry. Each point is [longitude, latitude]. A hole ring stays
  // with its polygon, a MultiPolygon keeps each polygon, and a missing or bad
  // shape leaves the list empty so the alert still shows.
  test('NWS alert keeps its area polygons from the feed geometry', () async {
    final client = AlertsClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'features': <dynamic>[
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'event': 'Tornado Warning',
                  'severity': 'Extreme',
                  'id': 'poly',
                },
                'geometry': <String, dynamic>{
                  'type': 'Polygon',
                  'coordinates': <dynamic>[
                    <dynamic>[
                      <dynamic>[-97.6, 35.4],
                      <dynamic>[-97.4, 35.4],
                      <dynamic>[-97.4, 35.6],
                      <dynamic>[-97.6, 35.6],
                      <dynamic>[-97.6, 35.4],
                    ],
                    <dynamic>[
                      <dynamic>[-97.55, 35.45],
                      <dynamic>[-97.55, 35.55],
                      <dynamic>[-97.45, 35.55],
                      <dynamic>[-97.45, 35.45],
                    ],
                  ],
                },
              },
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'event': 'Flood Watch',
                  'severity': 'Moderate',
                  'id': 'multi',
                },
                'geometry': <String, dynamic>{
                  'type': 'MultiPolygon',
                  'coordinates': <dynamic>[
                    <dynamic>[
                      <dynamic>[
                        <dynamic>[-98.0, 35.0],
                        <dynamic>[-97.8, 35.0],
                        <dynamic>[-97.8, 35.2],
                      ],
                    ],
                    <dynamic>[
                      <dynamic>[
                        <dynamic>[-96.5, 35.0],
                        <dynamic>[-96.3, 35.0],
                        <dynamic>[-96.3, 35.2],
                      ],
                    ],
                  ],
                },
              },
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'event': 'Wind Advisory',
                  'severity': 'Minor',
                  'id': 'none',
                },
                'geometry': null,
              },
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'event': 'Frost Advisory',
                  'severity': 'Minor',
                  'id': 'bad',
                },
                'geometry': <String, dynamic>{
                  'type': 'Polygon',
                  'coordinates': <dynamic>[
                    <dynamic>[
                      <dynamic>[-97.0, 35.0],
                      <dynamic>[-96.0, 35.0],
                    ],
                    'bad ring',
                    <dynamic>[
                      <dynamic>['x', 35.0],
                      <dynamic>[-96.5, 'y'],
                      'bad point',
                    ],
                  ],
                },
              },
            ],
          }),
          200,
        );
      }),
    );
    final alerts = await client.fetchNws(point);
    expect(alerts, hasLength(4));
    final polygon = alerts[0];
    expect(polygon.areas, hasLength(1));
    expect(polygon.areas.first.rings, hasLength(2));
    expect(polygon.areas.first.rings.first.first.latitude, 35.4);
    expect(polygon.areas.first.rings.first.first.longitude, -97.6);
    expect(polygon.areas.first.rings[1], hasLength(4));

    final multi = alerts[1];
    expect(multi.areas, hasLength(2));
    expect(multi.areas.first.rings.first, hasLength(3));

    expect(alerts[2].areas, isEmpty);
    expect(alerts[3].areas, isEmpty);
    client.close();
  });

  // FB Changed (20261228): the alert area hit test uses the even-odd rule, so
  // a point in the hole ring is outside, a point in either MultiPolygon part is
  // inside, and an alert without an area never matches.
  test('the alert area hit test finds inside points and skips holes', () {
    final outer = <LatLng>[
      const LatLng(35.4, -97.6),
      const LatLng(35.4, -97.4),
      const LatLng(35.6, -97.4),
      const LatLng(35.6, -97.6),
    ];
    final hole = <LatLng>[
      const LatLng(35.45, -97.55),
      const LatLng(35.45, -97.45),
      const LatLng(35.55, -97.45),
      const LatLng(35.55, -97.55),
    ];
    final alert = WeatherAlert(
      id: 'hole',
      title: 'Tornado Warning',
      severity: 'Extreme',
      source: 'NWS',
      event: 'Tornado Warning',
      areas: <WeatherAlertArea>[
        WeatherAlertArea(<List<LatLng>>[outer, hole]),
      ],
    );
    expect(alertContainsPoint(alert, const LatLng(35.42, -97.58)), isTrue);
    expect(alertContainsPoint(alert, const LatLng(35.5, -97.5)), isFalse);
    expect(alertContainsPoint(alert, const LatLng(35.7, -97.5)), isFalse);
    expect(
      alertContainsPoint(alert, const LatLng(double.nan, -97.5)),
      isFalse,
    );

    final multi = WeatherAlert(
      id: 'multi',
      title: 'Flood Watch',
      severity: 'Moderate',
      source: 'NWS',
      event: 'Flood Watch',
      areas: <WeatherAlertArea>[
        WeatherAlertArea(<List<LatLng>>[outer]),
        WeatherAlertArea(<List<LatLng>>[
          <LatLng>[
            const LatLng(35.0, -96.5),
            const LatLng(35.0, -96.3),
            const LatLng(35.2, -96.3),
          ],
        ]),
      ],
    );
    expect(alertContainsPoint(multi, const LatLng(35.5, -97.5)), isTrue);
    expect(alertContainsPoint(multi, const LatLng(35.1, -96.4)), isTrue);
    expect(alertContainsPoint(multi, const LatLng(36.0, -96.4)), isFalse);

    final none = WeatherAlert(
      id: 'none',
      title: 'Wind Advisory',
      severity: 'Minor',
      source: 'NWS',
      event: 'Wind Advisory',
    );
    expect(alertContainsPoint(none, const LatLng(35.5, -97.5)), isFalse);
  });

  // FB Changed (20261228): only the four short-fuse warnings belong to the NWS
  // warnings layer. Other warnings, watches and advisories belong to the
  // hazards layer.
  test('only short-fuse warnings use the warnings layer', () {
    WeatherAlert alertOf(String id, String event) => WeatherAlert(
      id: id,
      title: event,
      severity: 'Severe',
      source: 'NWS',
      event: event,
    );
    expect(alertIsShortFuseWarning(alertOf('a1', 'Tornado Warning')), isTrue);
    expect(
      alertIsShortFuseWarning(alertOf('a2', 'Severe Thunderstorm Warning')),
      isTrue,
    );
    expect(
      alertIsShortFuseWarning(alertOf('a3', 'Flash Flood Warning')),
      isTrue,
    );
    expect(
      alertIsShortFuseWarning(alertOf('a4', 'Special Marine Warning')),
      isTrue,
    );
    expect(
      alertIsShortFuseWarning(alertOf('a5', 'Winter Storm Warning')),
      isFalse,
    );
    expect(alertIsShortFuseWarning(alertOf('a6', 'Flood Watch')), isFalse);
    expect(alertIsShortFuseWarning(alertOf('a7', 'Wind Advisory')), isFalse);
  });
}
