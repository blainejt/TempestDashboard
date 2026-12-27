// Tempest Dashboard
// FB Changed (20261227): tests for the OpenAQ air quality client, the air
// quality band, and the Air tile. The tests use the documented OpenAQ v3
// response shapes: locations carry distance and sensors, and latest results
// carry sensorsId without a parameter map.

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
import 'package:tempest_dashboard/data/sources/air.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

DateTime _now() => DateTime.utc(2026, 12, 27, 1);

http.Response _jsonResponse(Object body, {int status = 200}) {
  return http.Response(
    jsonEncode(body),
    status,
    headers: <String, String>{'content-type': 'application/json'},
  );
}

Map<String, dynamic> _sensor(int id, String name, String units) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'parameter': <String, dynamic>{
      'id': id,
      'name': name,
      'units': units,
      'displayName': name.toUpperCase(),
    },
  };
}

Map<String, dynamic> _location({
  required int id,
  required String name,
  required num? distance,
  double? latitude,
  double? longitude,
  required List<dynamic> sensors,
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'distance': distance,
    'coordinates': <String, dynamic>{
      'latitude': latitude,
      'longitude': longitude,
    },
    'sensors': sensors,
    'licenses': <dynamic>[
      <String, dynamic>{'name': 'Test licence'},
    ],
  };
}

Map<String, dynamic> _latestItem({
  required int sensorId,
  required Object? value,
  String utc = '2026-12-27T00:00:00Z',
}) {
  return <String, dynamic>{
    'sensorsId': sensorId,
    'value': value,
    'datetime': <String, dynamic>{'utc': utc, 'local': utc},
  };
}

http.Response _latestResponse(List<dynamic> items) {
  return _jsonResponse(<String, dynamic>{
    'meta': <String, dynamic>{'name': 'openaq-api'},
    'results': items,
  });
}

AppController _controller(Directory support) {
  return AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
  );
}

TileSpec _airTile(String id, double latitude, double longitude) {
  return TileSpec(
    id: id,
    type: 'air',
    title: 'Air',
    x: 0,
    y: 0,
    w: 4,
    h: 2,
    options: <String, dynamic>{
      'latitude': latitude,
      'longitude': longitude,
    },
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
                    width: 360,
                    height: 230,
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
  // FB Changed (20261227): the client must use the nearest station, because
  // OpenAQ orders locations by id. Each latest reading has a sensorsId and no
  // parameter map, so the name and units come from the location sensors.
  test('the air client picks the nearest station and maps sensor ids',
      () async {
    final requested = <Uri>[];
    final client = AirClient(
      now: _now,
      client: MockClient((request) async {
        requested.add(request.url);
        if (request.url.path.endsWith('/locations')) {
          return _jsonResponse(<String, dynamic>{
            'results': <dynamic>[
              // Far station with the lowest id, as the API returns it first.
              _location(
                id: 2027,
                name: 'Near Road OKC',
                distance: 19206.21,
                sensors: <dynamic>[
                  _sensor(25299, 'pm10', 'µg/m³'),
                  _sensor(25300, 'pm25', 'µg/m³'),
                ],
              ),
              _location(
                id: 6328960,
                name: 'North OKC',
                distance: 6394.08,
                sensors: <dynamic>[
                  _sensor(16109469, 'pm10', 'µg/m³'),
                  _sensor(16109471, 'pm25', 'µg/m³'),
                  _sensor(16109475, 'co', 'ppm'),
                ],
              ),
            ],
          });
        }
        if (request.url.path.endsWith('/locations/6328960/latest')) {
          return _latestResponse(<dynamic>[
            _latestItem(
              sensorId: 16109475,
              value: 0.4,
              utc: '2026-12-27T01:00:00Z',
            ),
            _latestItem(sensorId: 16109471, value: 4.3),
            _latestItem(
              sensorId: 16109469,
              value: 14.0,
              utc: '2026-12-26T23:00:00Z',
            ),
            _latestItem(sensorId: 999, value: 7.0),
          ]);
        }
        return _jsonResponse(<String, dynamic>{}, status: 404);
      }),
    );

    final air = await client.fetch(const LatLng(35.6659, -97.5061), 'key');

    expect(air, isNotNull);
    expect(air!.stationName, 'North OKC');
    expect(air.distanceKm, closeTo(6.39408, 0.0001));
    expect(air.pm25, 4.3);
    expect(air.pm10, 14.0);
    expect(air.pm25Unit, 'µg/m³');
    expect(air.pm10Unit, 'µg/m³');
    expect(air.updated, DateTime.utc(2026, 12, 27));
    expect(air.band, 'Good');
    expect(requested.first.queryParameters['limit'], '100');
    expect(requested.first.queryParameters['radius'], '25000');
    expect(requested.last.path, endsWith('/locations/6328960/latest'));
  });

  // FB Changed (20261227): a nearer station with no PM2.5 or PM10 sensor is
  // skipped, so the tile shows a station that can give a reading.
  test('the air client skips a nearer station without a PM sensor', () async {
    final requestedPaths = <String>[];
    final client = AirClient(
      now: _now,
      client: MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path.endsWith('/locations')) {
          return _jsonResponse(<String, dynamic>{
            'results': <dynamic>[
              _location(
                id: 1,
                name: 'Traffic only',
                distance: 500,
                sensors: <dynamic>[
                  _sensor(10, 'co', 'ppm'),
                ],
              ),
              _location(
                id: 2,
                name: 'PM station',
                distance: 4000,
                sensors: <dynamic>[
                  _sensor(20, 'pm25', 'µg/m³'),
                ],
              ),
            ],
          });
        }
        if (request.url.path.endsWith('/locations/2/latest')) {
          return _latestResponse(<dynamic>[
            _latestItem(sensorId: 20, value: 20.0),
          ]);
        }
        return _jsonResponse(<String, dynamic>{}, status: 404);
      }),
    );

    final air = await client.fetch(const LatLng(35.6659, -97.5061), 'key');

    expect(air, isNotNull);
    expect(air!.stationName, 'PM station');
    expect(air.distanceKm, closeTo(4.0, 0.0001));
    expect(air.pm25, 20.0);
    expect(air.pm10, isNull);
    expect(air.band, 'Moderate');
    expect(requestedPaths.any((path) => path.endsWith('/locations/1/latest')),
        isFalse);
  });

  // FB Changed (20261227): when the locations response has no distance, the
  // client measures the distance itself with the haversine formula.
  test('the air client falls back to the haversine distance', () async {
    final client = AirClient(
      now: _now,
      client: MockClient((request) async {
        if (request.url.path.endsWith('/locations')) {
          return _jsonResponse(<String, dynamic>{
            'results': <dynamic>[
              _location(
                id: 5,
                name: 'No distance',
                distance: null,
                latitude: 35.6659,
                longitude: -97.4061,
                sensors: <dynamic>[
                  _sensor(30, 'pm25', 'µg/m³'),
                ],
              ),
            ],
          });
        }
        return _latestResponse(<dynamic>[
          _latestItem(sensorId: 30, value: 3.0),
        ]);
      }),
    );

    final air = await client.fetch(const LatLng(35.6659, -97.5061), 'key');

    expect(air, isNotNull);
    expect(air!.distanceKm, closeTo(9.03, 0.02));
    expect(air.pm25, 3.0);
    expect(air.band, 'Good');
  });

  // FB Changed (20261227): a latest result that carries its own parameter map
  // still gives the name and units.
  test('the air client reads an inline parameter map', () async {
    final client = AirClient(
      now: _now,
      client: MockClient((request) async {
        if (request.url.path.endsWith('/locations')) {
          return _jsonResponse(<String, dynamic>{
            'results': <dynamic>[
              _location(
                id: 6,
                name: 'Inline',
                distance: 1000,
                sensors: <dynamic>[],
              ),
            ],
          });
        }
        return _latestResponse(<dynamic>[
          <String, dynamic>{
            'sensorsId': 40,
            'value': 8.0,
            'datetime': <String, dynamic>{
              'utc': '2026-12-27T00:00:00Z',
              'local': '2026-12-27T00:00:00Z',
            },
            'parameter': <String, dynamic>{
              'name': 'PM2.5',
              'units': 'µg/m³',
            },
          },
        ]);
      }),
    );

    final air = await client.fetch(const LatLng(35.6659, -97.5061), 'key');

    expect(air, isNotNull);
    expect(air!.pm25, 8.0);
    expect(air.pm25Unit, 'µg/m³');
  });

  // FB Changed (20261227): a station with no PM value gives no reading, not a
  // clean "Good" band.
  test('the air client reports no reading when no PM value exists', () async {
    final client = AirClient(
      now: _now,
      client: MockClient((request) async {
        if (request.url.path.endsWith('/locations')) {
          return _jsonResponse(<String, dynamic>{
            'results': <dynamic>[
              _location(
                id: 7,
                name: 'Gas only',
                distance: 2000,
                sensors: <dynamic>[
                  _sensor(50, 'co', 'ppm'),
                ],
              ),
            ],
          });
        }
        return _latestResponse(<dynamic>[
          _latestItem(sensorId: 50, value: 0.4),
        ]);
      }),
    );

    final air = await client.fetch(const LatLng(35.6659, -97.5061), 'key');

    expect(air, isNotNull);
    expect(air!.pm25, isNull);
    expect(air.pm10, isNull);
    expect(air.band, 'No reading');
  });

  // FB Changed (20261227): a station with only an old PM value is skipped so
  // the next station with a current reading can fill the tile.
  test('the air client skips a station with only an old PM value', () async {
    final requestedPaths = <String>[];
    final client = AirClient(
      now: _now,
      client: MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path.endsWith('/locations')) {
          return _jsonResponse(<String, dynamic>{
            'results': <dynamic>[
              _location(
                id: 10,
                name: 'Old PM',
                distance: 1000,
                sensors: <dynamic>[
                  _sensor(60, 'pm25', 'µg/m³'),
                ],
              ),
              _location(
                id: 11,
                name: 'Fresh PM',
                distance: 3000,
                sensors: <dynamic>[
                  _sensor(61, 'pm25', 'µg/m³'),
                ],
              ),
            ],
          });
        }
        if (request.url.path.endsWith('/locations/10/latest')) {
          return _latestResponse(<dynamic>[
            _latestItem(
              sensorId: 60,
              value: 5.0,
              utc: '2026-07-01T00:00:00Z',
            ),
          ]);
        }
        if (request.url.path.endsWith('/locations/11/latest')) {
          return _latestResponse(<dynamic>[
            _latestItem(
              sensorId: 61,
              value: 9.0,
              utc: '2026-12-26T23:00:00Z',
            ),
          ]);
        }
        return _jsonResponse(<String, dynamic>{}, status: 404);
      }),
    );

    final air = await client.fetch(const LatLng(35.6659, -97.5061), 'key');

    expect(air, isNotNull);
    expect(air!.stationName, 'Fresh PM');
    expect(air.distanceKm, closeTo(3.0, 0.0001));
    expect(air.pm25, 9.0);
    expect(air.band, 'Good');
    expect(requestedPaths.any((path) => path.endsWith('/locations/10/latest')),
        isTrue);
    expect(requestedPaths.any((path) => path.endsWith('/locations/11/latest')),
        isTrue);
  });

  // FB Changed (20261227): when every PM value is too old, the tile gets no
  // reading and no old number is shown as current.
  test('the air client drops a reading older than 24 hours', () async {
    final client = AirClient(
      now: _now,
      client: MockClient((request) async {
        if (request.url.path.endsWith('/locations')) {
          return _jsonResponse(<String, dynamic>{
            'results': <dynamic>[
              _location(
                id: 12,
                name: 'Old station',
                distance: 500,
                sensors: <dynamic>[
                  _sensor(70, 'pm25', 'µg/m³'),
                ],
              ),
            ],
          });
        }
        return _latestResponse(<dynamic>[
          _latestItem(
            sensorId: 70,
            value: 5.0,
            utc: '2026-07-01T00:00:00Z',
          ),
        ]);
      }),
    );

    final air = await client.fetch(const LatLng(35.6659, -97.5061), 'key');

    expect(air, isNotNull);
    expect(air!.stationName, 'Old station');
    expect(air.pm25, isNull);
    expect(air.pm10, isNull);
    expect(air.updated, isNull);
    expect(air.band, 'No reading');
  });

  // FB Changed (20261227): the band uses PM2.5 limits for PM2.5, PM10 limits
  // for PM10, and says "No reading" when both values are missing.
  test('the air quality band follows the reading that exists', () {
    AirQuality build({double? pm25, double? pm10}) {
      return AirQuality(
        stationName: 'Station',
        distanceKm: 1.0,
        pm25: pm25,
        pm10: pm10,
        updated: null,
        licence: 'Test',
      );
    }

    expect(build(pm25: 12).band, 'Good');
    expect(build(pm25: 12.1).band, 'Moderate');
    expect(build(pm25: 35.4).band, 'Moderate');
    expect(build(pm25: 35.5).band, 'Unhealthy for some');
    expect(build(pm25: 55.4).band, 'Unhealthy for some');
    expect(build(pm25: 55.5).band, 'Unhealthy');
    expect(build(pm25: 150.4).band, 'Unhealthy');
    expect(build(pm25: 150.5).band, 'Very unhealthy');
    expect(build(pm10: 54).band, 'Good');
    expect(build(pm10: 54.1).band, 'Moderate');
    expect(build(pm10: 154).band, 'Moderate');
    expect(build(pm10: 154.1).band, 'Unhealthy for some');
    expect(build(pm10: 254).band, 'Unhealthy for some');
    expect(build(pm10: 254.1).band, 'Unhealthy');
    expect(build(pm10: 354).band, 'Unhealthy');
    expect(build(pm10: 354.1).band, 'Very unhealthy');
    expect(build().band, 'No reading');
    expect(build(pm25: 4.3, pm10: 60).band, 'Good');
  });

  // FB Changed (20261227): the tile shows PM2.5 and PM10 when both exist,
  // PM10 when PM2.5 is missing, and "--" with "No reading" when both are
  // missing.
  testWidgets('the Air tile shows PM2.5, PM10, or No reading',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_air_tile');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = LayoutSpec(
      id: 'main',
      name: 'Main',
      grid: const GridSpec(columns: 12, rowHeight: 96, gap: 8, padding: 12),
      pages: <PageSpec>[
        PageSpec(
          id: 'page1',
          name: 'Page 1',
          tiles: <TileSpec>[
            _airTile('both', 40.0, -89.0),
            _airTile('pm10', 35.67, -97.51),
            _airTile('empty', 10.0, 10.0),
          ],
        ),
      ],
    );
    final both = controller.layout!.pages.first.tiles[0];
    final onlyPm10 = controller.layout!.pages.first.tiles[1];
    final empty = controller.layout!.pages.first.tiles[2];
    controller.locationRuntimeForTile(both).air = AirQuality(
      stationName: 'North station',
      distanceKm: 2.0,
      pm25: 4.3,
      pm10: 14.0,
      updated: DateTime.utc(2026, 12, 27),
      licence: 'Test',
    );
    controller.locationRuntimeForTile(onlyPm10).air = AirQuality(
      stationName: 'South station',
      distanceKm: 3.0,
      pm25: null,
      pm10: 60.0,
      updated: DateTime.utc(2026, 12, 27),
      licence: 'Test',
    );
    controller.locationRuntimeForTile(empty).air = AirQuality(
      stationName: 'Empty station',
      distanceKm: 4.0,
      pm25: null,
      pm10: null,
      updated: null,
      licence: 'Test',
    );

    await _pumpTiles(
      tester,
      controller,
      controller.layout!.pages.first.tiles,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('PM2.5 µg/m³'), findsNWidgets(2));
    expect(find.text('PM10 14 µg/m³'), findsOneWidget);
    expect(find.text('60'), findsOneWidget);
    expect(find.text('PM10 µg/m³'), findsOneWidget);
    expect(find.text('--'), findsOneWidget);
    expect(find.text('Good'), findsOneWidget);
    expect(find.text('Moderate'), findsOneWidget);
    expect(find.text('No reading'), findsOneWidget);
    expect(find.text('North station · 2.0 km'), findsOneWidget);
    expect(find.text('South station · 3.0 km'), findsOneWidget);
    expect(find.text('Empty station · 4.0 km'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
