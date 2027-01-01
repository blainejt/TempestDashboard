// Tempest Dashboard
// FB Changed (20261226): focused tests for the per-location runtimes of
// Alerts, Air, ISS and the legacy default location fields.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempest_dashboard/core/iss_orbit.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/sources/air.dart';
import 'package:tempest_dashboard/data/sources/alerts.dart';
import 'package:tempest_dashboard/data/sources/iss_tle.dart';
// FB Changed (20261231): the controller MeteoAlarm test reads the bundled area
// index type in the fake client override. This import line is new.
import 'package:tempest_dashboard/data/sources/meteoalarm_areas.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

const String _sampleIssTle =
    'ISS (ZARYA)\n'
    '1 25544U 98067A   26354.54458139  .00003552  00000+0  70354-4 0  9996\n'
    '2 25544  51.6320  97.7367 0006902 149.1063 211.0333 15.49931960600645';

class _FakeAirClient extends AirClient {
  _FakeAirClient();

  @override
  Future<AirQuality?> fetch(LatLng point, String key) async {
    return AirQuality(
      stationName: point.latitude > 38 ? 'North station' : 'South station',
      distanceKm: 2.0,
      pm25: point.latitude > 38 ? 5.0 : 25.0,
      pm10: 10.0,
      updated: DateTime.utc(2026, 12, 26, 12),
      licence: 'Test',
    );
  }
}

class _FakeIssTleClient extends IssTleClient {
  _FakeIssTleClient();

  @override
  Future<IssTle> fetch() async => IssTle.parse(_sampleIssTle);
}

// FB Changed (20261231): a fake MeteoAlarm client records the point, source
// and loaded area index the controller passes, so the controller branch and
// the bundled area asset load can be tested with no network. This class is
// new.
class _FakeMeteoAlarmClient extends AlertsClient {
  _FakeMeteoAlarmClient({required this.result});

  final List<WeatherAlert>? result;
  int calls = 0;
  LatLng? lastPoint;
  SourceSpec? lastSource;
  MeteoAlarmAreaIndex? lastAreas;

  @override
  Future<List<WeatherAlert>?> fetchMeteoAlarm(
    LatLng point, {
    required SourceSpec source,
    required MeteoAlarmAreaIndex areas,
  }) async {
    calls++;
    lastPoint = point;
    lastSource = source;
    lastAreas = areas;
    return result;
  }
}

// FB Changed (20261226): an orbit client whose fetch stays open until the test
// completes it, so two concurrent ISS polls overlap.
class _SlowIssTleClient extends IssTleClient {
  _SlowIssTleClient();

  int fetchCount = 0;
  final Completer<IssTle> completer = Completer<IssTle>();

  @override
  Future<IssTle> fetch() {
    fetchCount++;
    return completer.future;
  }
}

SourceRegistry _alertsRegistry() {
  return SourceRegistry(
    kind: 'alerts',
    sources: <SourceSpec>[
      SourceSpec(
        id: 'nws',
        kind: 'alerts',
        name: 'NWS',
        adapter: 'nws',
        enabled: true,
        bounds: const LatLngBounds(
          south: 24,
          west: -125,
          north: 50,
          east: -66,
        ),
      ),
    ],
  );
}

Map<String, dynamic> _alertFeature(String title, String id) {
  return <String, dynamic>{
    'properties': <String, dynamic>{
      'headline': title,
      'event': title,
      'severity': 'Moderate',
      'sent': '2026-12-26T12:00:00Z',
      'id': 'https://api.weather.gov/alerts/$id',
    },
  };
}

http.Response _alertResponse(String title, String id) {
  return http.Response(
    jsonEncode(<String, dynamic>{
      'features': <dynamic>[_alertFeature(title, id)],
    }),
    200,
    headers: <String, String>{'content-type': 'application/json'},
  );
}

LayoutSpec _layout(List<TileSpec> tiles, {String id = 'main'}) {
  return LayoutSpec(
    id: id,
    name: id,
    grid: const GridSpec(columns: 12, rowHeight: 96, gap: 8, padding: 12),
    pages: <PageSpec>[
      PageSpec(id: 'page1', name: 'Page 1', tiles: tiles),
    ],
  );
}

TileSpec _tile(
  String id,
  String type, {
  Map<String, dynamic> options = const <String, dynamic>{},
}) {
  return TileSpec(
    id: id,
    type: type,
    title: type,
    x: 0,
    y: 0,
    w: 4,
    h: 3,
    options: options,
  );
}

AppController _controller(Directory support) {
  return AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
  );
}

Future<void> _waitFor(bool Function() ready) async {
  final end = DateTime.now().add(const Duration(seconds: 5));
  while (!ready() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Future<void> _pumpTile(
  WidgetTester tester,
  AppController controller,
  TileSpec tile,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 360,
          height: 240,
          child: TileBuilder(tile: tile, controller: controller),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('two Alerts tiles with different points keep their own alerts',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_alerts');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.registries['alerts'] = _alertsRegistry();
    controller.setLocationClientsForTest(
      alerts: AlertsClient(
        client: MockClient((request) async {
          final point = request.url.queryParameters['point'] ?? '';
          if (point.startsWith('40.')) {
            return _alertResponse('North Alert', 'a');
          }
          return _alertResponse('South Alert', 'b');
        }),
      ),
    );
    final tileA = _tile(
      'a',
      'alerts',
      options: <String, dynamic>{'latitude': 40.0, 'longitude': -89.0},
    );
    final tileB = _tile(
      'b',
      'alerts',
      options: <String, dynamic>{'latitude': 35.67, 'longitude': -97.51},
    );
    controller.layout = _layout(<TileSpec>[tileA, tileB]);
    final runtimeA = controller.locationRuntimeForTile(tileA);
    final runtimeB = controller.locationRuntimeForTile(tileB);
    await controller.pollAlertsFor(runtimeA);
    await controller.pollAlertsFor(runtimeB);

    expect(runtimeA.alerts.map((a) => a.title), <String>['North Alert']);
    expect(runtimeB.alerts.map((a) => a.title), <String>['South Alert']);
    expect(runtimeA.alerts, isNot(same(runtimeB.alerts)));
  });

  test('a late alert reply for an old location is dropped', () async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_late');
    addTearDown(() => support.deleteSync(recursive: true));
    Directory('${support.path}/layouts').createSync(recursive: true);
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.registries['alerts'] = _alertsRegistry();
    final gate = Completer<void>();
    controller.setLocationClientsForTest(
      alerts: AlertsClient(
        client: MockClient((request) async {
          final point = request.url.queryParameters['point'] ?? '';
          if (point.startsWith('40.')) {
            await gate.future;
            return _alertResponse('Old Alert', 'old');
          }
          return _alertResponse('New Alert', 'new');
        }),
      ),
    );
    final tileA = _tile(
      'a',
      'alerts',
      options: <String, dynamic>{'latitude': 40.0, 'longitude': -89.0},
    );
    final tileB = _tile(
      'b',
      'alerts',
      options: <String, dynamic>{'latitude': 35.67, 'longitude': -97.51},
    );
    final runtimeA = controller.locationRuntimeForTile(tileA);
    final pending = controller.pollAlertsFor(runtimeA);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    // The default point moves to B, which drops the runtime for A and bumps
    // its run counter so the old reply cannot write anywhere.
    controller.layout = _layout(<TileSpec>[tileB]);
    await controller.saveLayout(controller.layout!);
    final runtimeB = controller.locationRuntimeForTile(tileB);
    await _waitFor(() => runtimeB.alerts.isNotEmpty);
    gate.complete();
    await pending;

    expect(runtimeA.alerts, isEmpty);
    expect(runtimeB.alerts.map((a) => a.title), <String>['New Alert']);
  });

  test('two Air tiles show their own station', () async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_air');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.openAqKey = 'test-key';
    controller.setLocationClientsForTest(air: _FakeAirClient());
    final tileA = _tile(
      'a',
      'air',
      options: <String, dynamic>{'latitude': 40.0, 'longitude': -89.0},
    );
    final tileB = _tile(
      'b',
      'air',
      options: <String, dynamic>{'latitude': 35.67, 'longitude': -97.51},
    );
    controller.layout = _layout(<TileSpec>[tileA, tileB]);
    final runtimeA = controller.locationRuntimeForTile(tileA);
    final runtimeB = controller.locationRuntimeForTile(tileB);
    await controller.pollAirFor(runtimeA);
    await controller.pollAirFor(runtimeB);

    expect(runtimeA.air?.stationName, 'North station');
    expect(runtimeB.air?.stationName, 'South station');
    expect(runtimeA.air?.pm25, 5.0);
    expect(runtimeB.air?.pm25, 25.0);
  });

  test('two ISS tiles with different points get different passes', () async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_iss');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.setLocationClientsForTest(iss: _FakeIssTleClient());
    final tleFile = File('${support.path}/iss_tle.txt');
    tleFile.writeAsStringSync(
      encodeCachedIssTle(DateTime.now().toUtc(), IssTle.parse(_sampleIssTle)),
    );
    final tileA = _tile(
      'a',
      'iss',
      options: <String, dynamic>{
        'latitude': 40.0,
        'longitude': -89.0,
        'days': 14,
      },
    );
    final tileB = _tile(
      'b',
      'iss',
      options: <String, dynamic>{
        'latitude': 35.67,
        'longitude': -97.51,
        'days': 1,
      },
    );
    controller.layout = _layout(<TileSpec>[tileA, tileB]);
    final runtimeA = controller.locationRuntimeForTile(tileA);
    final runtimeB = controller.locationRuntimeForTile(tileB);
    await controller.pollIssFor(runtimeA);
    await controller.pollIssFor(runtimeB);

    expect(runtimeA.issPasses, isNotEmpty);
    expect(runtimeB.issPasses, isNotEmpty);
    expect(
      runtimeA.issPasses.map((p) => p.riseUtc).toList(),
      isNot(runtimeB.issPasses.map((p) => p.riseUtc).toList()),
    );
    final limitedA = controller.issPassesForTile(tileA);
    final limitedB = controller.issPassesForTile(tileB);
    expect(limitedA.length, runtimeA.issPasses.length);
    expect(limitedB.length, lessThanOrEqualTo(runtimeB.issPasses.length));
    final limit = DateTime.now().toUtc().add(const Duration(days: 1));
    for (final pass in limitedB) {
      expect(pass.riseUtc.isBefore(limit), isTrue);
    }
  });

  test('the legacy fields still show the default location data', () {
    final support = Directory.systemTemp.createTempSync('tempest_loc_legacy');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -89.0;
    controller.alerts = <WeatherAlert>[
      WeatherAlert(
        id: 'a',
        title: 'Legacy Alert',
        severity: 'Moderate',
        source: 'NWS',
      ),
    ];
    controller.issPasses = <IssPass>[
      IssPass(
        riseUtc: DateTime.now().toUtc().add(const Duration(hours: 3)),
        peakUtc: DateTime.now().toUtc().add(const Duration(hours: 3, minutes: 4)),
        setUtc: DateTime.now().toUtc().add(const Duration(hours: 3, minutes: 7)),
        maxElevationDeg: 42.4,
        riseAzimuthDeg: 315,
        setAzimuthDeg: 90,
        visualMagnitude: -3.4,
        riseElevationDeg: 5,
        setElevationDeg: 5,
      ),
    ];
    expect(controller.alerts.single.title, 'Legacy Alert');
    expect(controller.issPasses, hasLength(1));
    final defaultRuntime = controller.defaultLocationRuntime;
    expect(defaultRuntime.alerts.single.title, 'Legacy Alert');
    expect(defaultRuntime.issPasses, hasLength(1));
  });

  test('a tile location change updates the poll point', () async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_change');
    addTearDown(() => support.deleteSync(recursive: true));
    Directory('${support.path}/layouts').createSync(recursive: true);
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.registries['alerts'] = _alertsRegistry();
    final requested = <String>[];
    controller.setLocationClientsForTest(
      alerts: AlertsClient(
        client: MockClient((request) async {
          final point = request.url.queryParameters['point'] ?? '';
          requested.add(point);
          if (point.startsWith('40.')) {
            return _alertResponse('North Alert', 'a');
          }
          return _alertResponse('South Alert', 'b');
        }),
      ),
    );
    final tileA = _tile(
      'a',
      'alerts',
      options: <String, dynamic>{'latitude': 40.0, 'longitude': -89.0},
    );
    await controller.saveLayout(_layout(<TileSpec>[tileA], id: 'main'));
    final runtimeA = controller.locationRuntimeForTile(tileA);
    await _waitFor(() => runtimeA.alerts.isNotEmpty);
    expect(runtimeA.alerts.single.title, 'North Alert');

    final tileB = _tile(
      'a',
      'alerts',
      options: <String, dynamic>{'latitude': 35.67, 'longitude': -97.51},
    );
    await controller.saveLayout(_layout(<TileSpec>[tileB], id: 'main'));
    final runtimeB = controller.locationRuntimeForTile(tileB);
    await _waitFor(() => runtimeB.alerts.isNotEmpty);
    expect(requested.any((value) => value.startsWith('35.67')), isTrue);
    expect(runtimeB.alerts.single.title, 'South Alert');
  });

  testWidgets('legacy alerts and ISS passes show in tiles with no options',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_tiles');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -89.0;
    controller.alerts = <WeatherAlert>[
      WeatherAlert(
        id: 'a',
        title: 'Legacy Alert',
        severity: 'Moderate',
        source: 'NWS',
      ),
    ];
    controller.issPasses = <IssPass>[
      IssPass(
        riseUtc: DateTime.now().toUtc().add(const Duration(hours: 3)),
        peakUtc: DateTime.now().toUtc().add(const Duration(hours: 3, minutes: 4)),
        setUtc: DateTime.now().toUtc().add(const Duration(hours: 3, minutes: 7)),
        maxElevationDeg: 42.4,
        riseAzimuthDeg: 315,
        setAzimuthDeg: 90,
        visualMagnitude: -3.4,
        riseElevationDeg: 5,
        setElevationDeg: 5,
      ),
    ];
    final alertsTile = _tile('a', 'alerts');
    await _pumpTile(tester, controller, alertsTile);
    expect(find.text('Legacy Alert'), findsOneWidget);
    final issTile = _tile('i', 'iss');
    await _pumpTile(tester, controller, issTile);
    expect(find.text('Next visible ISS pass'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261226): two ISS tiles that poll together share one CelesTrak
  // orbit fetch, so the service is asked once.
  test('two concurrent ISS polls share one orbit fetch', () async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_iss_shared');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final client = _SlowIssTleClient();
    controller.setLocationClientsForTest(iss: client);
    final tileA = _tile(
      'a',
      'iss',
      options: <String, dynamic>{'latitude': 40.0, 'longitude': -89.0},
    );
    final tileB = _tile(
      'b',
      'iss',
      options: <String, dynamic>{'latitude': 35.67, 'longitude': -97.51},
    );
    controller.layout = _layout(<TileSpec>[tileA, tileB]);
    final runtimeA = controller.locationRuntimeForTile(tileA);
    final runtimeB = controller.locationRuntimeForTile(tileB);
    final first = controller.pollIssFor(runtimeA);
    final second = controller.pollIssFor(runtimeB);
    await _waitFor(() => client.fetchCount > 0);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(client.fetchCount, 1);
    client.completer.complete(IssTle.parse(_sampleIssTle));
    await Future.wait(<Future<void>>[first, second]);
    expect(client.fetchCount, 1);
    expect(runtimeA.issPasses, isNotEmpty);
    expect(runtimeB.issPasses, isNotEmpty);
  });

  // FB Changed (20261231): the controller loads the bundled MeteoAlarm area
  // index once and passes it to the MeteoAlarm source for a point in a covered
  // country, then keeps the returned alert. This test is new.
  test('the controller polls MeteoAlarm with the bundled area index',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_meteo');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.registries['alerts'] = SourceRegistry(
      kind: 'alerts',
      sources: <SourceSpec>[
        SourceSpec(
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
        ),
      ],
    );
    final client = _FakeMeteoAlarmClient(
      result: <WeatherAlert>[
        WeatherAlert(
          id: 'AT-1',
          title: 'Wind warning',
          severity: 'Moderate',
          source: 'MeteoAlarm',
          area: 'Eisenstadt (Stadt)',
          url: 'https://meteoalarm.org?geocode=EMMA_ID:AT101',
        ),
      ],
    );
    controller.setLocationClientsForTest(alerts: client);
    final tile = _tile(
      'a',
      'alerts',
      options: <String, dynamic>{'latitude': 47.85, 'longitude': 16.5},
    );
    controller.layout = _layout(<TileSpec>[tile]);
    final runtime = controller.locationRuntimeForTile(tile);
    await controller.pollAlertsFor(runtime);
    expect(client.calls, 1);
    expect(client.lastPoint!.latitude, closeTo(47.85, 1e-6));
    expect(client.lastSource!.adapter, 'meteoalarm');
    expect(
      client.lastAreas!.regionsAt(const LatLng(47.85, 16.5))
          .map((region) => region.code),
      contains('AT101'),
    );
    expect(runtime.alerts.map((alert) => alert.title), <String>['Wind warning']);
    expect(runtime.alertsMessage, isNull);
  });

  // FB Changed (20261231): a point inside the source bounds but in no
  // MeteoAlarm country leaves the source unused and reports that no feed
  // covers the station, without asking the client for a feed. This test is
  // new.
  test('the controller reports no MeteoAlarm feed for an uncovered point',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_meteo_none');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.registries['alerts'] = SourceRegistry(
      kind: 'alerts',
      sources: <SourceSpec>[
        SourceSpec(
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
        ),
      ],
    );
    // FB Changed (20261231): use the real client with a counting MockClient,
    // because the coverage check happens before any request is made. The old
    // fake client lines are kept, commented, for history.
    // final client = _FakeMeteoAlarmClient(result: const <WeatherAlert>[]);
    // controller.setLocationClientsForTest(alerts: client);
    var requests = 0;
    controller.setLocationClientsForTest(
      alerts: AlertsClient(
        client: MockClient((request) async {
          requests++;
          return http.Response('unexpected request', 500);
        }),
      ),
    );
    final tile = _tile(
      'a',
      'alerts',
      options: <String, dynamic>{'latitude': 35.0, 'longitude': -15.0},
    );
    controller.layout = _layout(<TileSpec>[tile]);
    final runtime = controller.locationRuntimeForTile(tile);
    await controller.pollAlertsFor(runtime);
    // FB Changed (20261231): the old fake counter line is kept, commented,
    // for history.
    // expect(client.calls, 0);
    expect(requests, 0);
    expect(runtime.alerts, isEmpty);
    expect(runtime.alertsMessage, 'No alert feed covers this station');
  });
}
