// Tempest Console
// FB Changed (20261212): added this test. It checks that the alert issue time
// and the official https link are kept for the alert tile.

// FB Changed (20261228): Completer for the shared zone request test.
import 'dart:async';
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
// FB Changed (20261228): the alert area client test checks the rate limit
// error type.
import 'package:tempest_dashboard/core/rate_limit.dart';
// FB Changed (20261231): the MeteoAlarm tests use the area index that matches
// a point to the official EMMA_ID polygons. This import line is new.
import 'package:tempest_dashboard/data/sources/meteoalarm_areas.dart';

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

  // FB Changed (20261228): the warnings raster draws Snow Squall warnings too,
  // so the zone resolution treats Snow Squall as a warnings layer event while
  // the old short-fuse rule stays the same.
  test('Snow Squall warnings use the warnings layer events', () {
    final squall = WeatherAlert(
      id: 'sq',
      title: 'Snow Squall Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Snow Squall Warning',
    );
    expect(alertIsNwsWarningsLayerEvent(squall), isTrue);
    expect(alertIsShortFuseWarning(squall), isFalse);
    final tornado = WeatherAlert(
      id: 'tor',
      title: 'Tornado Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Tornado Warning',
    );
    expect(alertIsNwsWarningsLayerEvent(tornado), isTrue);
    final watch = WeatherAlert(
      id: 'watch',
      title: 'Flood Watch',
      severity: 'Moderate',
      source: 'NWS',
      event: 'Flood Watch',
    );
    expect(alertIsNwsWarningsLayerEvent(watch), isFalse);
  });

  // FB Changed (20261228): the alert area query addresses the two official
  // NOAA watch, warning and advisory layers with the radar box, simplified
  // geometry and one page of results.
  test('the NWS alert area query uses the official layers and the radar box',
      () {
    const box = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    final warnings = nwsAlertAreasUri(box, shortFuse: true);
    expect(warnings.toString(), startsWith('$nwsAlertAreasBaseUrl/0/query?'));
    expect(warnings.host, 'mapservices.weather.noaa.gov');
    expect(warnings.queryParameters['geometry'], '-100.7,33.1,-94.3,37.9');
    expect(warnings.queryParameters['geometryType'], 'esriGeometryEnvelope');
    expect(warnings.queryParameters['inSR'], '4326');
    expect(warnings.queryParameters['outSR'], '4326');
    expect(
      warnings.queryParameters['spatialRel'],
      'esriSpatialRelIntersects',
    );
    expect(warnings.queryParameters['outFields'], contains('cap_id'));
    expect(warnings.queryParameters['outFields'], contains('prod_type'));
    expect(warnings.queryParameters['returnGeometry'], 'true');
    expect(warnings.queryParameters['maxAllowableOffset'], '0.01');
    expect(warnings.queryParameters['geometryPrecision'], '3');
    expect(warnings.queryParameters['f'], 'geojson');
    expect(warnings.queryParameters['resultOffset'], '0');
    expect(warnings.queryParameters['resultRecordCount'], '4000');

    final hazards = nwsAlertAreasUri(box, shortFuse: false, offset: 8000);
    expect(hazards.toString(), startsWith('$nwsAlertAreasBaseUrl/1/query?'));
    expect(hazards.queryParameters['resultOffset'], '8000');
  });

  // FB Changed (20261228): the alert area parser merges the zone features of
  // one alert into one alert with every polygon, normalizes wrapped names,
  // keeps the office sender and ignores bad features.
  test('the NWS alert areas merge zone features and keep the sender', () {
    Map<String, dynamic> rect(
      double south,
      double west,
      double north,
      double east,
    ) {
      return <String, dynamic>{
        'type': 'Polygon',
        'coordinates': <dynamic>[
          <dynamic>[
            <dynamic>[west, south],
            <dynamic>[east, south],
            <dynamic>[east, north],
            <dynamic>[west, north],
            <dynamic>[west, south],
          ],
        ],
      };
    }

    Map<String, dynamic> feature(
      String capId,
      String product,
      Map<String, dynamic>? geometry, {
      String? url,
      String? issuance,
      String? ends,
      String? expiration,
      String? wfo,
    }) {
      return <String, dynamic>{
        'type': 'Feature',
        'geometry': geometry,
        'properties': <String, dynamic>{
          'cap_id': capId,
          'prod_type': product,
          'url': url,
          'issuance': issuance,
          'ends': ends,
          'expiration': expiration,
          'wfo': wfo,
        },
      };
    }

    final features = <Object?>[
      feature(
        'urn:oid:watch',
        'Flood Watch',
        rect(35.0, -98.0, 35.5, -97.5),
        url: 'https://api.weather.gov/alerts/urn:oid:watch',
        issuance: '2026-12-28T11:33:00-05:00',
        ends: ' ',
        expiration: '2026-12-29T06:00:00-05:00',
        wfo: 'KPHI',
      ),
      feature(
        'urn:oid:watch',
        'Flood Watch',
        rect(35.5, -98.0, 36.0, -97.5),
      ),
      feature(
        'urn:oid:ffw',
        'Flash Flood Warning',
        rect(36.0, -97.0, 36.2, -96.8),
        url: 'http://not-secure.example/alert',
        ends: '2026-12-28T15:00:00Z',
      ),
      feature(
        'urn:oid:wrap',
        'Coastal Flood\nWatch',
        rect(36.5, -97.0, 36.6, -96.9),
      ),
      feature('urn:oid:none', 'Wind Advisory', null),
      feature('urn:oid:bad', '  ', rect(36.0, -97.0, 36.1, -96.9)),
    ];

    final alerts = mergeNwsAlertAreas(features);
    expect(alerts.map((alert) => alert.id), <String>[
      'urn:oid:watch',
      'urn:oid:ffw',
      'urn:oid:wrap',
    ]);
    final watch = alerts.first;
    expect(watch.title, 'Flood Watch');
    expect(watch.event, 'Flood Watch');
    expect(watch.source, 'NWS');
    expect(watch.senderName, 'NWS KPHI');
    expect(watch.areas, hasLength(2));
    expect(watch.sent, DateTime.utc(2026, 12, 28, 16, 33));
    expect(watch.ends, DateTime.utc(2026, 12, 29, 11));
    expect(watch.url, 'https://api.weather.gov/alerts/urn:oid:watch');
    expect(alertContainsPoint(watch, const LatLng(35.25, -97.75)), isTrue);
    expect(alertContainsPoint(watch, const LatLng(35.75, -97.75)), isTrue);
    expect(alerts[2].title, 'Coastal Flood Watch');

    final ffw = alerts[1];
    expect(ffw.id, 'urn:oid:ffw');
    expect(ffw.title, 'Flash Flood Warning');
    expect(ffw.url, isNull);
    expect(ffw.senderName, isNull);
    expect(ffw.sent, isNull);
    expect(ffw.ends, DateTime.utc(2026, 12, 28, 15));
    expect(alertIsShortFuseWarning(ffw), isTrue);
    expect(mergeNwsAlertAreas(const <Object?>['bad', 3]), isEmpty);
  });

  // FB Changed (20261228): the alert area client pages through the service,
  // merges the pages and turns a rate limit, an error status and a broken
  // document into the matching error.
  test('the NWS alert area client pages and merges the results', () async {
    final requested = <Uri>[];
    Map<String, dynamic> body(String id, double south, {required bool more}) {
      return <String, dynamic>{
        'type': 'FeatureCollection',
        'exceededTransferLimit': more,
        'features': <dynamic>[
          <String, dynamic>{
            'type': 'Feature',
            'properties': <String, dynamic>{
              'cap_id': id,
              'prod_type': 'Flood Watch',
            },
            'geometry': <String, dynamic>{
              'type': 'Polygon',
              'coordinates': <dynamic>[
                <dynamic>[
                  <dynamic>[-98.0, south],
                  <dynamic>[-97.5, south],
                  <dynamic>[-97.5, south + 0.5],
                  <dynamic>[-98.0, south + 0.5],
                  <dynamic>[-98.0, south],
                ],
              ],
            },
          },
        ],
      };
    }

    final client = NwsAlertAreasClient(
      client: MockClient((request) async {
        requested.add(request.url);
        if (requested.length == 1) {
          return http.Response(
            jsonEncode(body('urn:oid:watch', 35.0, more: true)),
            200,
          );
        }
        return http.Response(
          jsonEncode(body('urn:oid:watch', 35.5, more: false)),
          200,
        );
      }),
    );
    const box = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    final areas = await client.fetchAreas(box, shortFuse: false);
    expect(requested, hasLength(2));
    expect(requested[0].path, contains('/MapServer/1/query'));
    expect(requested[0].queryParameters['resultOffset'], '0');
    expect(requested[1].path, contains('/MapServer/1/query'));
    expect(requested[1].queryParameters['resultOffset'], '1');
    expect(areas, hasLength(1));
    expect(areas.first.id, 'urn:oid:watch');
    expect(areas.first.areas, hasLength(2));
    client.close();

    final limited = NwsAlertAreasClient(
      client: MockClient((request) async {
        return http.Response(
          'slow down',
          429,
          headers: <String, String>{'retry-after': '120'},
        );
      }),
    );
    await expectLater(
      limited.fetchAreas(box, shortFuse: true),
      throwsA(isA<RateLimited>()),
    );
    limited.close();

    final failing = NwsAlertAreasClient(
      client: MockClient((request) async => http.Response('nope', 500)),
    );
    await expectLater(
      failing.fetchAreas(box, shortFuse: true),
      throwsA(isA<AlertsException>()),
    );
    failing.close();

    final broken = NwsAlertAreasClient(
      client: MockClient((request) async => http.Response('not json', 200)),
    );
    await expectLater(
      broken.fetchAreas(box, shortFuse: true),
      throwsA(isA<AlertsException>()),
    );
    broken.close();
  });

  // FB Changed (20261228): an endless exceeded page answer fails the load
  // instead of returning a partial set of alert areas.
  test('the NWS alert area client stops after the page limit', () async {
    var calls = 0;
    final client = NwsAlertAreasClient(
      client: MockClient((request) async {
        calls++;
        final offset = int.parse(
          request.url.queryParameters['resultOffset'] ?? '0',
        );
        return http.Response(
          jsonEncode(<String, dynamic>{
            'exceededTransferLimit': true,
            'features': <dynamic>[
              <String, dynamic>{
                'type': 'Feature',
                'properties': <String, dynamic>{
                  'cap_id': 'urn:oid:$offset',
                  'prod_type': 'Flood Watch',
                },
                'geometry': <String, dynamic>{
                  'type': 'Polygon',
                  'coordinates': <dynamic>[
                    <dynamic>[
                      <dynamic>[-98.0 + offset, 35.0],
                      <dynamic>[-97.9 + offset, 35.0],
                      <dynamic>[-97.9 + offset, 35.1],
                      <dynamic>[-98.0 + offset, 35.1],
                      <dynamic>[-98.0 + offset, 35.0],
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
    await expectLater(
      client.fetchAreas(
        const LatLngBounds(south: 33, west: -101, north: 38, east: -94),
        shortFuse: false,
      ),
      throwsA(isA<AlertsException>()),
    );
    expect(calls, nwsAlertAreasMaxPages);
    client.close();
  });

  // FB Changed (20261228): the warnings layer keeps every event of its own
  // page, including Snow Squall Warning, and a malformed page fails the load.
  test('the NWS alert area client keeps the layer events and rejects bad pages',
      () async {
    final requested = <Uri>[];
    Map<String, dynamic> feature(String id, String product) {
      return <String, dynamic>{
        'type': 'Feature',
        'properties': <String, dynamic>{'cap_id': id, 'prod_type': product},
        'geometry': <String, dynamic>{
          'type': 'Polygon',
          'coordinates': <dynamic>[
            <dynamic>[
              <dynamic>[-98.0, 35.0],
              <dynamic>[-97.5, 35.0],
              <dynamic>[-97.5, 35.5],
              <dynamic>[-98.0, 35.5],
              <dynamic>[-98.0, 35.0],
            ],
          ],
        },
      };
    }

    final client = NwsAlertAreasClient(
      client: MockClient((request) async {
        requested.add(request.url);
        return http.Response(
          jsonEncode(<String, dynamic>{
            'type': 'FeatureCollection',
            'features': <dynamic>[
              feature('urn:oid:sq', 'Snow Squall Warning'),
              feature('urn:oid:tor', 'Tornado Warning'),
              feature('urn:oid:watch', 'Flood Watch'),
            ],
          }),
          200,
        );
      }),
    );
    const box = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    final areas = await client.fetchAreas(box, shortFuse: true);
    expect(requested, hasLength(1));
    expect(requested.first.path, contains('/MapServer/0/query'));
    expect(areas.map((alert) => alert.title), <String>[
      'Snow Squall Warning',
      'Tornado Warning',
      'Flood Watch',
    ]);
    client.close();

    final noList = NwsAlertAreasClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{'type': 'FeatureCollection'}),
          200,
        );
      }),
    );
    await expectLater(
      noList.fetchAreas(box, shortFuse: false),
      throwsA(isA<AlertsException>()),
    );
    noList.close();

    final emptyExceeded = NwsAlertAreasClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'exceededTransferLimit': true,
            'features': <dynamic>[],
          }),
          200,
        );
      }),
    );
    await expectLater(
      emptyExceeded.fetchAreas(box, shortFuse: false),
      throwsA(isA<AlertsException>()),
    );
    emptyExceeded.close();
  });

  // FB Changed (20261228): a zone based NWS alert keeps only official zone
  // links as plain keys. A link on another host, a bad type, a bad id or a
  // duplicate is dropped, and an alert without affected zones keeps none.
  test('NWS alerts keep their affected zone keys', () async {
    final client = AlertsClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'features': <dynamic>[
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'id': 'urn:oid:zone',
                  'headline': 'Wind Advisory',
                  'event': 'Wind Advisory',
                  'severity': 'Moderate',
                  'geometry': null,
                  'affectedZones': <dynamic>[
                    'https://api.weather.gov/zones/forecast/PAZ057',
                    'https://api.weather.gov/zones/county/PAC101',
                    'https://api.weather.gov/zones/Forecast/PAZ057/',
                    'https://api.weather.gov/zones/forecast/PAZ057',
                    'http://api.weather.gov/zones/forecast/PAZ058',
                    'https://example.com/zones/forecast/PAZ059',
                    'https://api.weather.gov/zones/space/PAZ060',
                    'https://api.weather.gov/zones/forecast/PAZ-061',
                    'https://api.weather.gov/zones/forecast/PAZ062/extra',
                    'https://api.weather.gov/zones/forecast/ABCDEFGHIJKLMNOPQ',
                    42,
                  ],
                },
              },
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'id': 'urn:oid:plain',
                  'headline': 'Flood Watch',
                  'event': 'Flood Watch',
                  'geometry': null,
                },
              },
            ],
          }),
          200,
        );
      }),
    );
    final alerts = await client.fetchNws(point);
    expect(alerts, hasLength(2));
    final zone = alerts.firstWhere((alert) => alert.id == 'urn:oid:zone');
    final plain = alerts.firstWhere((alert) => alert.id == 'urn:oid:plain');
    expect(zone.zones, <String>['forecast/PAZ057', 'county/PAC101']);
    expect(zone.areas, isEmpty);
    expect(plain.zones, isEmpty);
    client.close();
  });

  // FB Changed (20261228): a zone list longer than the cap is cut, so one
  // alert with many zones cannot ask for an endless set of shapes.
  test('NWS alerts cap the affected zone list', () async {
    final zones = <String>[
      for (var i = 0; i < nwsAlertMaxZonesPerAlert + 20; i++)
        'https://api.weather.gov/zones/forecast/PAZ${i.toString().padLeft(3, '0')}',
    ];
    final client = AlertsClient(
      client: MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'features': <dynamic>[
              <String, dynamic>{
                'properties': <String, dynamic>{
                  'id': 'urn:oid:many',
                  'headline': 'Wind Advisory',
                  'event': 'Wind Advisory',
                  'affectedZones': zones,
                },
              },
            ],
          }),
          200,
        );
      }),
    );
    final alerts = await client.fetchNws(point);
    expect(alerts.single.zones, hasLength(nwsAlertMaxZonesPerAlert));
    expect(alerts.single.zones.last, 'forecast/PAZ099');
    client.close();
  });

  // FB Changed (20261228): the zone helpers accept only the official https
  // zone links and plain keys, so a bad link never builds a request.
  test('the NWS zone helpers accept only official zone keys', () {
    expect(
      nwsZoneKeyFromUrl('https://api.weather.gov/zones/forecast/PAZ057'),
      'forecast/PAZ057',
    );
    expect(
      nwsZoneKeyFromUrl('https://api.weather.gov/zones/Forecast/PAZ057/'),
      'forecast/PAZ057',
    );
    for (final bad in <String>[
      'http://api.weather.gov/zones/forecast/PAZ057',
      'https://api.weather.gov.evil.test/zones/forecast/PAZ057',
      'https://example.com/zones/forecast/PAZ057',
      'https://api.weather.gov/zones/PAZ057',
      'https://api.weather.gov/zones/space/PAZ057',
      'https://api.weather.gov/zones/forecast/PAZ-057',
      'https://api.weather.gov/zones/forecast/ABCDEFGHIJKLMNOPQ',
      'https://api.weather.gov/zones/forecast/PAZ057/extra',
      'not a url',
    ]) {
      expect(nwsZoneKeyFromUrl(bad), isNull, reason: bad);
    }
    expect(nwsZoneKey(' forecast/PAZ057 '), 'forecast/PAZ057');
    for (final bad in <String>[
      'space/PAZ057',
      'forecast/PAZ-057',
      'forecast',
      'forecast/PAZ057/extra',
      '../PAZ057',
      'forecast/../alerts',
    ]) {
      expect(nwsZoneKey(bad), isNull, reason: bad);
    }
    expect(
      nwsZoneUri('forecast/PAZ057').toString(),
      'https://api.weather.gov/zones/forecast/PAZ057',
    );
    expect(nwsZoneUri('forecast/../alerts'), isNull);
  });

  // FB Changed (20261228): the zone client resolves zone keys through the
  // official zone endpoint, caches good shapes, holds a failed zone for a
  // short time, asks again after the hold and the cache lifetime, and ignores
  // a bad key with no request.
  test('the NWS zone client resolves, caches and holds zones', () async {
    var now = DateTime.utc(2026, 12, 28, 12);
    final requested = <Uri>[];
    final agents = <String>[];
    var zoneDown = true;
    Map<String, dynamic> polygon(double south) {
      return <String, dynamic>{
        'type': 'Polygon',
        'coordinates': <dynamic>[
          <dynamic>[
            <dynamic>[-98.0, south],
            <dynamic>[-97.5, south],
            <dynamic>[-97.5, south + 0.5],
            <dynamic>[-98.0, south + 0.5],
            <dynamic>[-98.0, south],
          ],
        ],
      };
    }

    final client = NwsZonesClient(
      now: () => now,
      client: MockClient((request) async {
        requested.add(request.url);
        for (final entry in request.headers.entries) {
          if (entry.key.toLowerCase() == 'user-agent') {
            agents.add(entry.value);
          }
        }
        final path = request.url.path;
        if (path == '/zones/forecast/PAZ057') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'type': 'Feature',
              'geometry': polygon(35.0),
            }),
            200,
          );
        }
        if (path == '/zones/county/PAC101') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'type': 'Feature',
              'geometry': <String, dynamic>{
                'type': 'MultiPolygon',
                'coordinates': <dynamic>[
                  <dynamic>[
                    <dynamic>[
                      <dynamic>[-97.0, 37.0],
                      <dynamic>[-96.5, 37.0],
                      <dynamic>[-96.5, 37.5],
                      <dynamic>[-97.0, 37.5],
                      <dynamic>[-97.0, 37.0],
                    ],
                  ],
                  <dynamic>[
                    <dynamic>[
                      <dynamic>[-96.4, 37.0],
                      <dynamic>[-96.0, 37.0],
                      <dynamic>[-96.0, 37.5],
                      <dynamic>[-96.4, 37.5],
                      <dynamic>[-96.4, 37.0],
                    ],
                  ],
                ],
              },
            }),
            200,
          );
        }
        if (path == '/zones/forecast/PAZ999' && !zoneDown) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'type': 'Feature',
              'geometry': polygon(36.5),
            }),
            200,
          );
        }
        return http.Response('nope', 500);
      }),
    );

    final first = await client.resolveZones(<String>[
      'forecast/PAZ057',
      'county/PAC101',
      'forecast/PAZ999',
      'bad/key',
    ]);
    expect(requested, hasLength(3));
    expect(
      requested[0].toString(),
      'https://api.weather.gov/zones/forecast/PAZ057',
    );
    expect(requested[0].host, 'api.weather.gov');
    expect(requested[1].path, '/zones/county/PAC101');
    expect(requested[2].path, '/zones/forecast/PAZ999');
    expect(
      agents,
      everyElement(
        'TempestDashboard/1.0 (weather dashboard; contact: station owner)',
      ),
    );
    expect(
      first.keys.toList(),
      <String>['forecast/PAZ057', 'county/PAC101'],
    );
    final forecast = WeatherAlert(
      id: 'urn:oid:adv',
      title: 'Wind Advisory',
      severity: 'Moderate',
      source: 'NWS',
      zones: <String>['forecast/PAZ057'],
      areas: first['forecast/PAZ057']!,
    );
    expect(alertContainsPoint(forecast, const LatLng(35.25, -97.75)), isTrue);
    expect(alertContainsPoint(forecast, const LatLng(37.25, -96.2)), isFalse);
    final county = WeatherAlert(
      id: 'urn:oid:adv',
      title: 'Wind Advisory',
      severity: 'Moderate',
      source: 'NWS',
      zones: <String>['county/PAC101'],
      areas: first['county/PAC101']!,
    );
    expect(county.areas, hasLength(2));
    expect(alertContainsPoint(county, const LatLng(37.25, -96.75)), isTrue);
    expect(alertContainsPoint(county, const LatLng(37.25, -96.2)), isTrue);
    expect(alertContainsPoint(county, const LatLng(37.25, -95.9)), isFalse);

    // Cached shapes are returned with no request, and the failed zone stays
    // out for its short hold.
    final again = await client.resolveZones(<String>[
      'forecast/PAZ057',
      'county/PAC101',
      'forecast/PAZ999',
    ]);
    expect(requested, hasLength(3));
    expect(
      again.keys.toList(),
      <String>['forecast/PAZ057', 'county/PAC101'],
    );

    // After the hold the failed zone is asked again, and a good answer is
    // kept.
    now = now.add(const Duration(minutes: 6));
    zoneDown = false;
    final retried = await client.resolveZones(<String>[
      'forecast/PAZ057',
      'county/PAC101',
      'forecast/PAZ999',
    ]);
    expect(requested, hasLength(4));
    expect(requested.last.path, '/zones/forecast/PAZ999');
    expect(retried.keys.toList(), <String>[
      'forecast/PAZ057',
      'county/PAC101',
      'forecast/PAZ999',
    ]);

    // After the cache lifetime the shapes are asked again.
    now = now.add(nwsZoneCacheTtl + const Duration(minutes: 1));
    zoneDown = true;
    final stale = await client.resolveZones(<String>[
      'forecast/PAZ057',
      'county/PAC101',
      'forecast/PAZ999',
    ]);
    expect(requested, hasLength(7));
    expect(stale.keys.toList(), <String>['forecast/PAZ057', 'county/PAC101']);
    client.close();
  });

  // FB Changed (20261228): a zone pass keeps within its new fetch budget, stops
  // after a few failures in a row, holds a zone with no shape, and passes a
  // rate limit to the caller.
  test('the NWS zone client limits its pass and passes a rate limit', () async {
    final requested = <String>[];
    final client = NwsZonesClient(
      client: MockClient((request) async {
        requested.add(request.url.path);
        if (request.url.path == '/zones/forecast/PAZ001') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'type': 'Feature',
              'geometry': <String, dynamic>{
                'type': 'Polygon',
                'coordinates': <dynamic>[],
              },
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode(<String, dynamic>{
            'type': 'Feature',
            'geometry': <String, dynamic>{
              'type': 'Polygon',
              'coordinates': <dynamic>[
                <dynamic>[
                  <dynamic>[-98.0, 35.0],
                  <dynamic>[-97.5, 35.0],
                  <dynamic>[-97.5, 35.5],
                  <dynamic>[-98.0, 35.5],
                  <dynamic>[-98.0, 35.0],
                ],
              ],
            },
          }),
          200,
        );
      }),
    );
    final limited = await client.resolveZones(
      <String>['forecast/PAZ001', 'forecast/PAZ002', 'forecast/PAZ003'],
      maxNewZones: 2,
    );
    expect(requested, hasLength(2));
    expect(limited.keys.toList(), <String>['forecast/PAZ002']);
    final next = await client.resolveZones(<String>[
      'forecast/PAZ001',
      'forecast/PAZ002',
      'forecast/PAZ003',
    ]);
    expect(requested, hasLength(3));
    expect(next.keys.toList(), <String>['forecast/PAZ002', 'forecast/PAZ003']);
    client.close();

    // A zone with no shape is a failed zone, held for a short time: it gives
    // no error and no request repeats during the hold.
    final empty = <String>[];
    final noShape = NwsZonesClient(
      client: MockClient((request) async {
        empty.add(request.url.path);
        return http.Response(
          jsonEncode(<String, dynamic>{'type': 'Feature', 'geometry': null}),
          200,
        );
      }),
    );
    expect(await noShape.resolveZones(<String>['forecast/PAZ001']), isEmpty);
    expect(await noShape.resolveZones(<String>['forecast/PAZ001']), isEmpty);
    expect(empty, hasLength(1));
    noShape.close();

    // A few failed zones in a row stop the pass, so a down service cannot hold
    // the layer for one timeout per zone.
    final failing = <String>[];
    final down = NwsZonesClient(
      client: MockClient((request) async {
        failing.add(request.url.path);
        return http.Response('nope', 503);
      }),
    );
    final none = await down.resolveZones(<String>[
      'forecast/PAZ001',
      'forecast/PAZ002',
      'forecast/PAZ003',
      'forecast/PAZ004',
      'forecast/PAZ005',
    ]);
    expect(none, isEmpty);
    expect(failing, hasLength(nwsZoneMaxFailuresPerCall));
    down.close();

    // Two callers that ask for the same zone at the same time share one
    // request, and a cached zone after a full budget still joins the result.
    final sharedPaths = <String>[];
    final gate = Completer<void>();
    final sharedClient = NwsZonesClient(
      client: MockClient((request) async {
        sharedPaths.add(request.url.path);
        await gate.future;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'type': 'Feature',
            'geometry': <String, dynamic>{
              'type': 'Polygon',
              'coordinates': <dynamic>[
                <dynamic>[
                  <dynamic>[-98.0, 35.0],
                  <dynamic>[-97.5, 35.0],
                  <dynamic>[-97.5, 35.5],
                  <dynamic>[-98.0, 35.5],
                  <dynamic>[-98.0, 35.0],
                ],
              ],
            },
          }),
          200,
        );
      }),
    );
    final firstCall = sharedClient.resolveZones(<String>['forecast/PAZ010']);
    final secondCall = sharedClient.resolveZones(<String>['forecast/PAZ010']);
    await Future<void>.delayed(Duration.zero);
    gate.complete();
    final both = await Future.wait(<Future<Map<String, List<WeatherAlertArea>>>>[
      firstCall,
      secondCall,
    ]);
    expect(sharedPaths, <String>['/zones/forecast/PAZ010']);
    expect(both[0].keys, <String>['forecast/PAZ010']);
    expect(both[1].keys, <String>['forecast/PAZ010']);
    final cachedAfterBudget = await sharedClient.resolveZones(
      <String>['forecast/PAZ011', 'forecast/PAZ012', 'forecast/PAZ010'],
      maxNewZones: 1,
    );
    expect(sharedPaths, <String>[
      '/zones/forecast/PAZ010',
      '/zones/forecast/PAZ011',
    ]);
    expect(cachedAfterBudget.keys.toList(), <String>[
      'forecast/PAZ011',
      'forecast/PAZ010',
    ]);
    sharedClient.close();

    final slow = NwsZonesClient(
      client: MockClient((request) async {
        return http.Response(
          'slow down',
          429,
          headers: <String, String>{'retry-after': '120'},
        );
      }),
    );
    await expectLater(
      slow.resolveZones(<String>['forecast/PAZ001']),
      throwsA(isA<RateLimited>()),
    );
    slow.close();
  });

  // FB Changed (20261228): the alert detail request accepts an NWS alert id or
  // its official api.weather.gov alert link, and rejects a synthetic radar id
  // or another address. This test is new.
  test('NWS alert id helper accepts an id or official alert link only', () {
    const id = 'urn:oid:2.49.0.1.840.0.abc.001.1';
    final uri = nwsAlertByIdUri(id);
    expect(uri?.scheme, 'https');
    expect(uri?.host, 'api.weather.gov');
    expect(uri?.pathSegments, <String>['alerts', id]);
    expect(nwsAlertId('https://api.weather.gov/alerts/$id'), id);
    final fromUrl = nwsAlertByIdUri('https://api.weather.gov/alerts/$id');
    expect(fromUrl?.pathSegments, <String>['alerts', id]);
    expect(nwsAlertId('nws_area_Tornado_Warning_KTLX'), isNull);
    expect(nwsAlertId('https://example.com/alerts/$id'), isNull);
    expect(nwsAlertId('https://api.weather.gov/alerts/$id?x=1'), isNull);
    expect(nwsAlertId('https://api.weather.gov/alerts/$id/extra'), isNull);
    expect(nwsAlertByIdUri('urn:oid:'), isNull);
  });

  // FB Changed (20261228): GET /alerts/{id} returns one GeoJSON feature, and
  // the full record keeps the event, severity, covered area, warning text,
  // safety steps and official link. This test is new.
  test('NWS alert by id loads the full record and its area shape', () async {
    const id = 'urn:oid:2.49.0.1.840.0.abc.001.1';
    Uri? requested;
    final client = AlertsClient(
      client: MockClient((request) async {
        requested = request.url;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'type': 'Feature',
            'id': 'https://api.weather.gov/alerts/$id',
            'geometry': <String, dynamic>{
              'type': 'Polygon',
              'coordinates': <dynamic>[
                <dynamic>[
                  <dynamic>[-98.0, 35.0],
                  <dynamic>[-97.5, 35.0],
                  <dynamic>[-97.5, 35.5],
                  <dynamic>[-98.0, 35.5],
                  <dynamic>[-98.0, 35.0],
                ],
              ],
            },
            'properties': <String, dynamic>{
              '@id': 'https://api.weather.gov/alerts/$id',
              'id': id,
              'event': 'Flood Warning',
              'headline': 'Flood Warning issued December 28 at 7:00 AM CST',
              'severity': 'Severe',
              'sent': '2026-12-28T12:00:00Z',
              'ends': '2026-12-28T20:00:00Z',
              'areaDesc': 'Cleveland, OK; McClain, OK',
              'description': 'Flooding caused by heavy rain.',
              'instruction': 'Move to higher ground.',
              'senderName': 'NWS Norman OK',
            },
          }),
          200,
        );
      }),
    );
    final alert = await client.fetchNwsAlertById(id);
    expect(requested?.host, 'api.weather.gov');
    expect(requested?.pathSegments, <String>['alerts', id]);
    expect(alert.id, id);
    expect(alert.title, 'Flood Warning');
    expect(alert.severity, 'Severe');
    expect(alert.area, 'Cleveland, OK; McClain, OK');
    expect(alert.description, 'Flooding caused by heavy rain.');
    expect(alert.instruction, 'Move to higher ground.');
    expect(alert.senderName, 'NWS Norman OK');
    expect(alert.url, 'https://api.weather.gov/alerts/$id');
    expect(alert.areas, hasLength(1));
    client.close();
  });

  // FB Changed (20261228): a bad id starts no request, and an HTTP error, a
  // rate limit or a record without an alert becomes an alert error that the
  // local radar details keep as a fallback. This test is new.
  test('NWS alert by id reports a bad id, HTTP error and rate limit', () async {
    var calls = 0;
    final bad = AlertsClient(
      client: MockClient((request) async {
        calls++;
        return http.Response('{}', 200);
      }),
    );
    await expectLater(
      bad.fetchNwsAlertById('nws_area_Tornado_Warning_KTLX'),
      throwsA(isA<AlertsException>()),
    );
    expect(calls, 0);
    bad.close();

    final notFound = AlertsClient(
      client: MockClient((request) async => http.Response('nope', 404)),
    );
    await expectLater(
      notFound.fetchNwsAlertById('urn:oid:1'),
      throwsA(isA<AlertsException>()),
    );
    notFound.close();

    final limited = AlertsClient(
      client: MockClient(
        (request) async => http.Response(
          'slow down',
          429,
          headers: <String, String>{'retry-after': '120'},
        ),
      ),
    );
    await expectLater(
      limited.fetchNwsAlertById('urn:oid:1'),
      throwsA(isA<RateLimited>()),
    );
    limited.close();

    final empty = AlertsClient(
      client: MockClient(
        (request) async => http.Response(
          jsonEncode(<String, dynamic>{
            'type': 'Feature',
            'properties': <String, dynamic>{},
          }),
          200,
        ),
      ),
    );
    await expectLater(
      empty.fetchNwsAlertById('urn:oid:1'),
      throwsA(isA<AlertsException>()),
    );
    empty.close();
  });

  // FB Changed (20261230): the active-only alert filter drops an ended alert
  // and an alert at its exact end time, keeps a live alert and keeps an alert
  // with no end time. This test is new.
  test('the active alert filter drops ended alerts and keeps open alerts',
      () {
    final now = DateTime.utc(2026, 12, 30, 12);
    final ended = WeatherAlert(
      id: 'ended',
      title: 'Flood Watch',
      severity: 'Moderate',
      source: 'NWS',
      ends: DateTime.utc(2026, 12, 30, 11, 59),
    );
    final atEnd = WeatherAlert(
      id: 'at-end',
      title: 'Wind Advisory',
      severity: 'Moderate',
      source: 'NWS',
      ends: now,
    );
    final live = WeatherAlert(
      id: 'live',
      title: 'Tornado Warning',
      severity: 'Severe',
      source: 'NWS',
      ends: DateTime.utc(2026, 12, 30, 12, 1),
    );
    final open = WeatherAlert(
      id: 'open',
      title: 'Special Weather Statement',
      severity: 'Minor',
      source: 'NWS',
    );
    expect(alertIsActiveAt(atEnd, now), isFalse);
    expect(alertIsActiveAt(open, now), isTrue);
    final active = activeAlertsAt(
      <WeatherAlert>[ended, atEnd, live, open],
      now,
    );
    expect(active.map((alert) => alert.id), <String>['live', 'open']);
    final located = activeLocatedAlertsAt(
      <LocatedAlert>[
        LocatedAlert(alert: ended, locationLabel: 'North'),
        LocatedAlert(alert: live, locationLabel: 'North'),
        LocatedAlert(alert: open, locationLabel: 'South'),
      ],
      now,
    );
    expect(
      located.map((entry) => entry.alert.id),
      <String>['live', 'open'],
    );
  });

  // FB Changed (20261231): the MeteoAlarm feed address is built only from the
  // official feed host and a plain country slug. A bad slug gives no address,
  // so a user source file cannot target another server. This test is new.
  test('the MeteoAlarm feed address accepts only a plain country slug', () {
    expect(
      meteoAlarmFeedUri('Austria').toString(),
      'https://feeds.meteoalarm.org/feeds/meteoalarm-legacy-atom-austria',
    );
    expect(
      meteoAlarmFeedUri('united-kingdom').toString(),
      'https://feeds.meteoalarm.org/feeds/meteoalarm-legacy-atom-united-kingdom',
    );
    for (final bad in <String>[
      '',
      'a',
      '../austria',
      'austria/x',
      'austria?x=1',
      'austria#x',
      'austria--x',
      'austria-',
      'austria_x',
      'Austria Land',
    ]) {
      expect(meteoAlarmFeedUri(bad), isNull, reason: bad);
    }
  });

  // FB Changed (20261231): the bundled MeteoAlarm area index keeps the even-odd
  // ring rule, skips bad rows and rejects a bad document. This test is new.
  test('the MeteoAlarm area index matches areas and skips holes', () {
    final index = MeteoAlarmAreaIndex.fromJson(<String, dynamic>{
      'schema': 'tempest.meteoalarm-areas/1',
      'areas': <dynamic>[
        <dynamic>[
          'AT101',
          'AT',
          'Eisenstadt',
          <dynamic>[
            <dynamic>[
              <dynamic>[
                <dynamic>[47.8, 16.4],
                <dynamic>[47.8, 16.6],
                <dynamic>[47.9, 16.6],
                <dynamic>[47.9, 16.4],
              ],
              <dynamic>[
                <dynamic>[47.83, 16.47],
                <dynamic>[47.83, 16.53],
                <dynamic>[47.87, 16.53],
                <dynamic>[47.87, 16.47],
              ],
            ],
          ],
        ],
        <dynamic>['bad', 'AT', 'Bad row', <dynamic>[]],
        <dynamic>[
          'DE407',
          'DE',
          'Kreis Lippe',
          <dynamic>[
            <dynamic>[
              <dynamic>[
                <dynamic>[51.8, 8.8],
                <dynamic>[51.8, 9.0],
                <dynamic>[52.0, 9.0],
                <dynamic>[52.0, 8.8],
              ],
            ],
          ],
        ],
      ],
    });
    expect(index.regions, hasLength(2));
    expect(index.regions.first.code, 'AT101');
    expect(
      index
          .regionsAt(const LatLng(47.85, 16.45))
          .map((region) => region.code)
          .toList(),
      <String>['AT101'],
    );
    expect(index.regionsAt(const LatLng(47.85, 16.5)), isEmpty);
    expect(
      index
          .regionsAt(const LatLng(51.9, 8.9))
          .map((region) => region.code)
          .toList(),
      <String>['DE407'],
    );
    expect(index.regionsAt(const LatLng(40.0, -75.0)), isEmpty);
    expect(index.regionsAt(const LatLng(double.nan, 16.5)), isEmpty);
    expect(
      () => MeteoAlarmAreaIndex.fromJson(<String, dynamic>{
        'schema': 'other',
        'areas': <dynamic>[],
      }),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => MeteoAlarmAreaIndex.fromJson(<String, dynamic>{
        'schema': 'tempest.meteoalarm-areas/1',
      }),
      throwsA(isA<FormatException>()),
    );
  });

  // FB Changed (20261231): the MeteoAlarm Atom parser keeps only warnings that
  // cover the point. It reads the EMMA_ID from a NUTS entry's official link,
  // attaches the matched area polygon, reads a cap:polygon entry directly,
  // merges repeated CAP identifiers and ignores entries for other areas. This
  // test is new.
  test('the MeteoAlarm parser keeps warnings for the point only', () {
    final areas = MeteoAlarmAreaIndex.fromJson(<String, dynamic>{
      'schema': 'tempest.meteoalarm-areas/1',
      'areas': <dynamic>[
        <dynamic>[
          'AT101',
          'AT',
          'Eisenstadt',
          <dynamic>[
            <dynamic>[
              <dynamic>[
                <dynamic>[47.8, 16.4],
                <dynamic>[47.8, 16.6],
                <dynamic>[47.9, 16.6],
                <dynamic>[47.9, 16.4],
              ],
            ],
          ],
        ],
        <dynamic>[
          'AT102',
          'AT',
          'Rust',
          <dynamic>[
            <dynamic>[
              <dynamic>[
                <dynamic>[47.7, 16.6],
                <dynamic>[47.7, 16.8],
                <dynamic>[47.8, 16.8],
                <dynamic>[47.8, 16.6],
              ],
            ],
          ],
        ],
      ],
    });
    const feed = '''<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:cap="urn:oasis:names:tc:emergency:cap:1.2">
  <entry>
    <cap:geocode>
      <valueName>NUTS3</valueName>
      <value>AT111</value>
    </cap:geocode>
    <link title="Eisenstadt" href="https://meteoalarm.org?geocode=EMMA_ID:AT101" hreflang="en"/>
    <cap:areaDesc>Eisenstadt (Stadt)</cap:areaDesc>
    <cap:event>Wind warning</cap:event>
    <cap:sent>2026-12-31T20:00:00+00:00</cap:sent>
    <cap:expires>2027-01-01T06:00:00+00:00</cap:expires>
    <cap:onset>2026-12-31T21:00:00+00:00</cap:onset>
    <cap:severity>Moderate</cap:severity>
    <cap:identifier>AT-1</cap:identifier>
    <link type="application/cap+xml" href="https://feeds.meteoalarm.org/api/v1/warnings/feeds-austria/1"/>
    <id>entry-1</id>
    <title>Yellow Wind Warning issued for Austria - Eisenstadt</title>
  </entry>
  <entry>
    <cap:geocode>
      <valueName>NUTS3</valueName>
      <value>AT112</value>
    </cap:geocode>
    <link title="Rust" href="https://meteoalarm.org?geocode=EMMA_ID:AT102" hreflang="en"/>
    <cap:areaDesc>Rust</cap:areaDesc>
    <cap:event>Wind warning</cap:event>
    <cap:severity>Moderate</cap:severity>
    <cap:identifier>AT-2</cap:identifier>
    <id>entry-2</id>
    <title>Yellow Wind Warning issued for Austria - Rust</title>
    <link href="https://example.test/not-official"/>
  </entry>
  <entry>
    <cap:polygon>47.84,16.48 47.84,16.52 47.86,16.52 47.86,16.48 47.84,16.48</cap:polygon>
    <link title="Square" href="https://meteoalarm.org?polygon=test-polygon" hreflang="en"/>
    <cap:areaDesc>Square</cap:areaDesc>
    <cap:event>Snow warning</cap:event>
    <cap:sent>2026-12-31T20:05:00Z</cap:sent>
    <cap:severity>Severe</cap:severity>
    <cap:identifier>CH-1</cap:identifier>
    <id>entry-3</id>
    <title>Orange Snow Warning issued for Square</title>
  </entry>
  <entry>
    <cap:polygon>47.0,8.0 47.0,8.1 47.1,8.1 47.1,8.0</cap:polygon>
    <cap:areaDesc>Elsewhere</cap:areaDesc>
    <cap:event>Snow warning</cap:event>
    <cap:severity>Severe</cap:severity>
    <cap:identifier>CH-2</cap:identifier>
    <id>entry-4</id>
    <title>Orange Snow Warning issued for Elsewhere</title>
  </entry>
  <entry>
    <link title="Eisenstadt" href="https://meteoalarm.org?geocode=EMMA_ID:AT101" hreflang="en"/>
    <cap:areaDesc>Eisenstadt Land</cap:areaDesc>
    <cap:event>Wind warning</cap:event>
    <cap:severity>Moderate</cap:severity>
    <cap:identifier>AT-1</cap:identifier>
    <id>entry-5</id>
    <title>Yellow Wind Warning issued for Austria - Eisenstadt Land</title>
  </entry>
  <!-- FB Changed (20270101): live-style event names, an expired row and a
  cancelled row are added below. These rows are new. -->
  <entry>
    <link title="Eisenstadt" href="https://meteoalarm.org?geocode=EMMA_ID:AT101" hreflang="en"/>
    <cap:areaDesc>Eisenstadt</cap:areaDesc>
    <cap:event>Stormwarning</cap:event>
    <cap:expires>2027-01-01T12:00:00+00:00</cap:expires>
    <cap:severity>Moderate</cap:severity>
    <cap:message_type>Update</cap:message_type>
    <cap:identifier>AT-3</cap:identifier>
    <id>entry-6</id>
    <title>Yellow Storm Warning issued for Austria - Eisenstadt</title>
  </entry>
  <entry>
    <link title="Eisenstadt" href="https://meteoalarm.org?geocode=EMMA_ID:AT101" hreflang="en"/>
    <cap:areaDesc>Eisenstadt</cap:areaDesc>
    <cap:event>Thunderstormwarning</cap:event>
    <cap:expires>2027-01-01T00:30:00+00:00</cap:expires>
    <cap:severity>Moderate</cap:severity>
    <cap:message_type>Alert</cap:message_type>
    <cap:identifier>AT-4</cap:identifier>
    <id>entry-7</id>
    <title>Yellow Thunderstorm Warning issued for Austria - Eisenstadt</title>
  </entry>
  <entry>
    <link title="Eisenstadt" href="https://meteoalarm.org?geocode=EMMA_ID:AT101" hreflang="en"/>
    <cap:areaDesc>Eisenstadt</cap:areaDesc>
    <cap:event>Snow-Icewarning</cap:event>
    <cap:expires>2027-01-01T12:00:00+00:00</cap:expires>
    <cap:severity>Moderate</cap:severity>
    <cap:message_type>Cancel</cap:message_type>
    <cap:identifier>AT-5</cap:identifier>
    <id>entry-8</id>
    <title>Yellow Snow-Ice Warning issued for Austria - Eisenstadt</title>
  </entry>
</feed>''';
    // FB Changed (20270101): pass a fixed now time so the expired row check is
    // deterministic. The old call is kept, commented, for history.
    // final alerts = parseMeteoAlarmFeed(
    //   feed,
    //   point: const LatLng(47.85, 16.5),
    //   areas: areas,
    // );
    // expect(alerts.map((alert) => alert.id), <String>['AT-1', 'CH-1']);
    final alerts = parseMeteoAlarmFeed(
      feed,
      point: const LatLng(47.85, 16.5),
      areas: areas,
      now: DateTime.utc(2027, 1, 1, 1),
    );
    expect(alerts.map((alert) => alert.id), <String>['AT-1', 'CH-1', 'AT-3']);
    // FB Changed (20270101): the live Stormwarning event is readable and is a
    // Warning, and the expired and cancelled rows are skipped. These checks
    // are new.
    final storm = alerts.firstWhere((alert) => alert.id == 'AT-3');
    expect(storm.title, 'Storm warning');
    expect(storm.event, 'Storm warning');
    expect(storm.kind, WeatherAlertKind.warning);
    expect(alerts.map((alert) => alert.id), isNot(contains('AT-4')));
    expect(alerts.map((alert) => alert.id), isNot(contains('AT-5')));
    final wind = alerts.firstWhere((alert) => alert.id == 'AT-1');
    expect(wind.title, 'Wind warning');
    expect(wind.event, 'Wind warning');
    expect(wind.source, 'MeteoAlarm');
    expect(wind.severity, 'Moderate');
    expect(wind.area, 'Eisenstadt (Stadt); Eisenstadt Land');
    expect(wind.sent, DateTime.utc(2026, 12, 31, 20));
    expect(wind.onset, DateTime.utc(2026, 12, 31, 21));
    expect(wind.ends, DateTime.utc(2027, 1, 1, 6));
    expect(wind.url, contains('meteoalarm.org'));
    expect(wind.url, isNot(contains('example.test')));
    expect(wind.areas, hasLength(2));
    expect(alertContainsPoint(wind, const LatLng(47.85, 16.45)), isTrue);
    expect(wind.kind, WeatherAlertKind.warning);
    final snow = alerts.firstWhere((alert) => alert.id == 'CH-1');
    expect(snow.severity, 'Severe');
    expect(snow.areas, hasLength(1));
    expect(alertContainsPoint(snow, const LatLng(47.85, 16.5)), isTrue);
  });

  // FB Changed (20261231): a bad MeteoAlarm XML document is an alert error, not
  // an uncaught parser crash. This test is new.
  test('the MeteoAlarm parser rejects a broken document', () {
    expect(
      () => parseMeteoAlarmFeed(
        '<feed><entry>',
        point: const LatLng(47.85, 16.5),
        areas: MeteoAlarmAreaIndex.empty,
      ),
      throwsA(isA<AlertsException>()),
    );
  });

  // FB Changed (20261231): a valid XML document that is not an Atom feed, such
  // as an error page, is an alert error, not a covered point with no warnings.
  // This test is new.
  test('the MeteoAlarm parser rejects a non-feed XML document', () {
    expect(
      () => parseMeteoAlarmFeed(
        '<html><body>Service error</body></html>',
        point: const LatLng(47.85, 16.5),
        areas: MeteoAlarmAreaIndex.empty,
      ),
      throwsA(isA<AlertsException>()),
    );
  });

  // FB Changed (20261231): the MeteoAlarm client fetches only the official feed
  // of the matched country, sends the official feed host and returns the
  // warning that covers the point. It also falls back to the country box for a
  // polygon feed, and reports no coverage when no feed covers the point. This
  // test is new.
  test('the MeteoAlarm client fetches the country feed and filters the point',
      () async {
    final areas = MeteoAlarmAreaIndex.fromJson(<String, dynamic>{
      'schema': 'tempest.meteoalarm-areas/1',
      'areas': <dynamic>[
        <dynamic>[
          'AT101',
          'AT',
          'Eisenstadt',
          <dynamic>[
            <dynamic>[
              <dynamic>[
                <dynamic>[47.8, 16.4],
                <dynamic>[47.8, 16.6],
                <dynamic>[47.9, 16.6],
                <dynamic>[47.9, 16.4],
              ],
            ],
          ],
        ],
      ],
    });
    const feed = '''<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:cap="urn:oasis:names:tc:emergency:cap:1.2">
  <entry>
    <link title="Eisenstadt" href="https://meteoalarm.org?geocode=EMMA_ID:AT101" hreflang="en"/>
    <cap:areaDesc>Eisenstadt</cap:areaDesc>
    <cap:event>Wind warning</cap:event>
    <cap:severity>Moderate</cap:severity>
    <cap:identifier>AT-9</cap:identifier>
    <id>entry-9</id>
    <title>Yellow Wind Warning issued for Austria - Eisenstadt</title>
  </entry>
</feed>''';
    final requested = <Uri>[];
    final source = SourceSpec(
      id: 'meteoalarm_eu',
      kind: 'alerts',
      name: 'MeteoAlarm (Europe)',
      adapter: 'meteoalarm',
      enabled: true,
      bounds: const LatLngBounds(
        south: 30,
        west: -25,
        north: 72,
        east: 45,
      ),
      options: <String, dynamic>{
        'feedSlugs': <String, dynamic>{'AT': 'austria'},
      },
    );
    final client = AlertsClient(
      client: MockClient((request) async {
        requested.add(request.url);
        return http.Response.bytes(utf8.encode(feed), 200);
      }),
    );
    final alerts = await client.fetchMeteoAlarm(
      const LatLng(47.85, 16.5),
      source: source,
      areas: areas,
    );
    expect(alerts, isNotNull);
    expect(alerts, hasLength(1));
    expect(alerts!.single.id, 'AT-9');
    expect(requested, hasLength(1));
    expect(requested.single.host, 'feeds.meteoalarm.org');
    expect(requested.single.path, '/feeds/meteoalarm-legacy-atom-austria');

    final none = await client.fetchMeteoAlarm(
      const LatLng(40.0, -75.0),
      source: source,
      areas: areas,
    );
    expect(none, isNull);
    expect(requested, hasLength(1));
    client.close();

    const polygonFeed = '''<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:cap="urn:oasis:names:tc:emergency:cap:1.2">
  <entry>
    <cap:polygon>46.7,8.1 46.7,8.3 46.9,8.3 46.9,8.1</cap:polygon>
    <cap:areaDesc>Test Swiss area</cap:areaDesc>
    <cap:event>Snow warning</cap:event>
    <cap:severity>Moderate</cap:severity>
    <cap:identifier>CH-7</cap:identifier>
    <id>entry-7</id>
    <title>Yellow Snow Warning issued for Test Swiss area</title>
  </entry>
</feed>''';
    final polygonRequested = <Uri>[];
    final polygonSource = SourceSpec(
      id: 'meteoalarm_eu',
      kind: 'alerts',
      name: 'MeteoAlarm (Europe)',
      adapter: 'meteoalarm',
      enabled: true,
      options: <String, dynamic>{
        'feedSlugs': <String, dynamic>{'CH': 'switzerland'},
        'polygonCountryBounds': <String, dynamic>{
          'CH': <dynamic>[5.9, 45.8, 10.5, 47.85],
        },
      },
    );
    final polygonClient = AlertsClient(
      client: MockClient((request) async {
        polygonRequested.add(request.url);
        return http.Response.bytes(utf8.encode(polygonFeed), 200);
      }),
    );
    final polygonAlerts = await polygonClient.fetchMeteoAlarm(
      const LatLng(46.8, 8.2),
      source: polygonSource,
      areas: MeteoAlarmAreaIndex.empty,
    );
    expect(polygonRequested, hasLength(1));
    expect(
      polygonRequested.single.path,
      '/feeds/meteoalarm-legacy-atom-switzerland',
    );
    expect(polygonAlerts, hasLength(1));
    expect(polygonAlerts!.single.id, 'CH-7');
    polygonClient.close();
  });

  // FB Changed (20261231): a MeteoAlarm rate limit becomes RateLimited, a bad
  // status or broken document becomes AlertsException and a missing feed list
  // is an error. This test is new.
  test('the MeteoAlarm client maps rate limits and feed errors', () async {
    const id = 'AT101';
    final areas = MeteoAlarmAreaIndex.fromJson(<String, dynamic>{
      'schema': 'tempest.meteoalarm-areas/1',
      'areas': <dynamic>[
        <dynamic>[
          id,
          'AT',
          'Eisenstadt',
          <dynamic>[
            <dynamic>[
              <dynamic>[
                <dynamic>[47.8, 16.4],
                <dynamic>[47.8, 16.6],
                <dynamic>[47.9, 16.6],
                <dynamic>[47.9, 16.4],
              ],
            ],
          ],
        ],
      ],
    });
    final source = SourceSpec(
      id: 'meteoalarm_eu',
      kind: 'alerts',
      name: 'MeteoAlarm (Europe)',
      adapter: 'meteoalarm',
      enabled: true,
      options: <String, dynamic>{
        'feedSlugs': <String, dynamic>{'AT': 'austria'},
      },
    );
    final limited = AlertsClient(
      client: MockClient(
        (request) async => http.Response(
          'slow down',
          429,
          headers: <String, String>{'retry-after': '120'},
        ),
      ),
    );
    await expectLater(
      limited.fetchMeteoAlarm(
        const LatLng(47.85, 16.5),
        source: source,
        areas: areas,
      ),
      throwsA(isA<RateLimited>()),
    );
    limited.close();

    final failing = AlertsClient(
      client: MockClient((request) async => http.Response('nope', 503)),
    );
    await expectLater(
      failing.fetchMeteoAlarm(
        const LatLng(47.85, 16.5),
        source: source,
        areas: areas,
      ),
      throwsA(isA<AlertsException>()),
    );
    failing.close();

    // FB Changed (20270101): a redirect is refused, not followed. This block
    // is new.
    final redirecting = AlertsClient(
      client: MockClient(
        (request) async => http.Response(
          '',
          302,
          headers: <String, String>{
            'location': 'https://example.test/elsewhere',
          },
        ),
      ),
    );
    await expectLater(
      redirecting.fetchMeteoAlarm(
        const LatLng(47.85, 16.5),
        source: source,
        areas: areas,
      ),
      throwsA(isA<AlertsException>()),
    );
    redirecting.close();

    final broken = AlertsClient(
      client: MockClient((request) async => http.Response('<feed><entry>', 200)),
    );
    await expectLater(
      broken.fetchMeteoAlarm(
        const LatLng(47.85, 16.5),
        source: source,
        areas: areas,
      ),
      throwsA(isA<AlertsException>()),
    );
    broken.close();

    final noFeeds = AlertsClient(
      client: MockClient((request) async => http.Response('', 200)),
    );
    final emptySource = SourceSpec(
      id: 'meteoalarm_eu',
      kind: 'alerts',
      name: 'MeteoAlarm (Europe)',
      adapter: 'meteoalarm',
      enabled: true,
    );
    await expectLater(
      noFeeds.fetchMeteoAlarm(
        const LatLng(47.85, 16.5),
        source: emptySource,
        areas: areas,
      ),
      throwsA(isA<AlertsException>()),
    );
    noFeeds.close();
  });
}
