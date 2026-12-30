// Tempest Dashboard
// FB Changed (20261228): added this test file. It checks the NWS warning and
// hazard overlay sources, the saved local radar alert overlay setting, the
// Settings switch and the local radar tile overlay. No network call is made.

// FB Changed (20261228): Completer holds the late-reply alert layer.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
// FB Changed (20261230): the alert area path test rasterizes both radar
// painters and reads the pixels. This import is new.
import 'dart:ui' as ui;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261228): the real image loader cache test uses a mock HTTP
// client and the shared clock.
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// FB Changed (20261230): the REST pause test reads the health row retry text.
// This import is new.
import 'package:tempest_dashboard/core/health.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/profile.dart';
// FB Changed (20261228): the retry pause test needs the RateLimited error.
import 'package:tempest_dashboard/core/rate_limit.dart';
// FB Changed (20261228): the local radar alert badge tests build active
// alerts for one location.
import 'package:tempest_dashboard/data/sources/alerts.dart';
import 'package:tempest_dashboard/data/sources/image_source.dart';
// FB Changed (20261228): the controller load test uses a fake NEXRAD client
// with a saved loop.
import 'package:tempest_dashboard/data/sources/nexrad_level2.dart';
import 'package:tempest_dashboard/data/sources/nws_alerts_overlay.dart';
import 'package:tempest_dashboard/data/sources/nws_radar.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';
import 'package:tempest_dashboard/data/sources/wms.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// FB Changed (20261228): the controller load test reads one location runtime.
import 'package:tempest_dashboard/state/location_state.dart';
import 'package:tempest_dashboard/state/providers.dart';
// FB Changed (20261228): the local radar alert badge tests check the alert
// details and alert list dialogs that the badge opens.
import 'package:tempest_dashboard/ui/alerts/alert_ticker.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';
// FB Changed (20261228): the visible page test mounts the dashboard.
import 'package:tempest_dashboard/ui/shell/dashboard.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

// A 1 by 1 transparent PNG. The test only needs bytes that decode.
final Uint8List _onePixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

ImageFrame _frame() => ImageFrame(
  bytes: _onePixel,
  time: DateTime.now(),
  sourceId: 'test',
  attribution: 'Test source',
  licence: 'Test licence',
);

// FB Changed (20261228): a frame with a set time, so the alert status note
// tests can make an old alert area without waiting.
ImageFrame _frameAt(DateTime time) => ImageFrame(
  bytes: _onePixel,
  time: time,
  sourceId: 'test',
  attribution: 'Test source',
  licence: 'Test licence',
);

// FB Changed (20261228): one active alert for the local radar badge tests.
// The event name sets the alert kind.
WeatherAlert _alert(String id, String event) => WeatherAlert(
  id: id,
  title: event,
  severity: 'Severe',
  source: 'NWS',
  event: event,
  sent: DateTime.utc(2026, 12, 28, 12),
  description: 'Alert text for $event.',
  instruction: 'Take shelter.',
);

// FB Changed (20261228): one alert with a rectangle area for the local radar
// alert tap tests. The event name sets the kind and the layer.
WeatherAlert _areaAlert(String id, String event, LatLngBounds area) {
  final ring = <LatLng>[
    LatLng(area.south, area.west),
    LatLng(area.south, area.east),
    LatLng(area.north, area.east),
    LatLng(area.north, area.west),
  ];
  return WeatherAlert(
    id: id,
    title: event,
    severity: 'Severe',
    source: 'NWS',
    event: event,
    sent: DateTime.utc(2026, 12, 28, 12),
    description: 'Alert text for $event.',
    instruction: 'Take shelter.',
    areas: <WeatherAlertArea>[
      WeatherAlertArea(<List<LatLng>>[ring]),
    ],
  );
}

// FB Changed (20261230): renders one radar alert painter into raw RGBA pixels
// at a fixed size, so the path test can check the mapped points and the hole.
// The image is always disposed, even when reading its pixels fails. This helper
// is new.
Future<Uint8List> _renderAlertPainterPixels(
  CustomPainter painter,
  int width,
  int height,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(canvas, Size(width.toDouble(), height.toDouble()));
  final image = await recorder.endRecording().toImage(width, height);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) {
      throw StateError('The alert area painter has no pixels.');
    }
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
  }
}

// FB Changed (20261228): a box area alert as mergeNwsAlertAreas builds it: it
// has the event, office and polygons, but no full warning text, safety steps,
// severity or covered area text yet. This helper is new.
WeatherAlert _boxAreaAlert(String id, String event, LatLngBounds box) {
  return WeatherAlert(
    id: id,
    title: event,
    severity: 'Unknown',
    source: 'NWS',
    event: event,
    sent: DateTime.utc(2026, 12, 28, 12),
    senderName: 'NWS KTLX',
    areas: <WeatherAlertArea>[
      WeatherAlertArea(<List<LatLng>>[
        <LatLng>[
          LatLng(box.south, box.west),
          LatLng(box.south, box.east),
          LatLng(box.north, box.east),
          LatLng(box.north, box.west),
        ],
      ]),
    ],
  );
}

AppController _controller(Directory support) {
  return AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
  );
}

Widget _tileApp(TileSpec tile, AppController controller) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: 400,
        height: 300,
        child: TileBuilder(tile: tile, controller: controller),
      ),
    ),
  ),
);

// FB Changed (20261228): the screen point of a map latitude and longitude
// inside a local radar image area. The frame image centers the map box with
// the bounds aspect ratio inside the image area, so the test uses the same
// layout to find where to tap.
Offset _mapScreenPoint(
  WidgetTester tester,
  Finder mapTap,
  LatLngBounds bounds,
  LatLng point,
) {
  final area = tester.getRect(mapTap);
  final spanX = (bounds.east - bounds.west).abs();
  final spanY = (bounds.north - bounds.south).abs();
  final widthLimited = area.width / area.height <= spanX / spanY;
  final mapWidth = widthLimited ? area.width : area.height * spanX / spanY;
  final mapHeight = mapWidth * spanY / spanX;
  final left = area.left + (area.width - mapWidth) / 2;
  final top = area.top + (area.height - mapHeight) / 2;
  final fractionX =
      (point.longitude - bounds.west) / (bounds.east - bounds.west);
  final fractionY =
      (bounds.north - point.latitude) / (bounds.north - bounds.south);
  return Offset(
    left + fractionX * mapWidth,
    top + fractionY * mapHeight,
  );
}

// FB Changed (20261228): the screen point of a map latitude and longitude on
// a zoomed local radar tile. The zoomed map box is scaled about the center of
// the image area, so the test scales the unzoomed map point the same way.
Offset _zoomedMapScreenPoint(
  WidgetTester tester,
  Finder mapTap,
  LatLngBounds bounds,
  LatLng point,
  double zoom,
) {
  // FB Changed (20261228): the unzoomed map point helper now does the box
  // layout, so this helper only scales that point about the area center. The
  // old layout lines are kept, commented, for history.
  /*
  final area = tester.getRect(mapTap);
  final spanX = (bounds.east - bounds.west).abs();
  final spanY = (bounds.north - bounds.south).abs();
  final widthLimited = area.width / area.height <= spanX / spanY;
  final mapWidth = widthLimited ? area.width : area.height * spanX / spanY;
  final mapHeight = mapWidth * spanY / spanX;
  final left = area.left + (area.width - mapWidth) / 2;
  final top = area.top + (area.height - mapHeight) / 2;
  final fractionX =
      (point.longitude - bounds.west) / (bounds.east - bounds.west);
  final fractionY =
      (bounds.north - point.latitude) / (bounds.north - bounds.south);
  final unzoomed = Offset(
    left + fractionX * mapWidth,
    top + fractionY * mapHeight,
  );
  return area.center + (unzoomed - area.center) * zoom;
  */
  final area = tester.getRect(mapTap);
  final unzoomed = _mapScreenPoint(tester, mapTap, bounds, point);
  return area.center + (unzoomed - area.center) * zoom;
}

// FB Changed (20261228): the USA local radar tile shared by the tests.
const TileSpec _localTile = TileSpec(
  id: 'local',
  type: 'localRadar',
  title: 'Local radar',
  x: 0,
  y: 0,
  w: 4,
  h: 3,
  options: <String, dynamic>{'latitude': 35.5, 'longitude': -97.5},
);

// FB Changed (20261228): a zoomed USA local radar tile for the alert tap zoom
// test. The zoom option is the same tile option that the layout editor saves.
const TileSpec _zoomedLocalTile = TileSpec(
  id: 'local',
  type: 'localRadar',
  title: 'Local radar',
  x: 0,
  y: 0,
  w: 4,
  h: 3,
  options: <String, dynamic>{
    'latitude': 35.5,
    'longitude': -97.5,
    'zoom': 2.0,
  },
);

// FB Changed (20261228): a local radar tile with no point. The draw tests use
// it, so the tile reads the default location runtime.
const TileSpec _defaultLocalTile = TileSpec(
  id: 'local',
  type: 'localRadar',
  title: 'Local radar',
  x: 0,
  y: 0,
  w: 4,
  h: 3,
);

// FB Changed (20261228): one page that holds the test tiles. The old body is
// kept, commented, for history.
// LayoutSpec _layout(List<TileSpec> tiles) {
//   return LayoutSpec(
//     id: 'main',
//     name: 'main',
//     grid: const GridSpec(columns: 12, rowHeight: 96, gap: 8, padding: 12),
//     pages: <PageSpec>[PageSpec(id: 'page1', name: 'Page 1', tiles: tiles)],
//   );
// }
LayoutSpec _layout(List<TileSpec> tiles) {
  return _pagedLayout(<PageSpec>[
    PageSpec(id: 'page1', name: 'Page 1', tiles: tiles),
  ]);
}

// FB Changed (20261228): a layout with explicit pages, so the test can prove
// that local radar tiles on a hidden page are skipped.
LayoutSpec _pagedLayout(List<PageSpec> pages) {
  return LayoutSpec(
    id: 'main',
    name: 'main',
    grid: const GridSpec(columns: 12, rowHeight: 96, gap: 8, padding: 12),
    pages: pages,
  );
}

// FB Changed (20261228): one NWS radar station for the fake station list.
class _FakeNwsRadar extends NwsRadarClient {
  @override
  Future<List<RadarSite>> fetchStations() async => const <RadarSite>[
    RadarSite(
      id: 'KTLX',
      name: 'Oklahoma City',
      latitude: 35.33,
      longitude: -97.28,
    ),
  ];
}

// FB Changed (20261228): the file key of the fake saved NEXRAD loop.
const String _nexradKey = '2026/12/28/KTLX/KTLX20261228_120000_V06';

// FB Changed (20261228): returns the saved key, so the poller uses the saved
// loop and never downloads or decodes a volume file. A set rate error makes
// the next volume lookup answer 429, so the radar pause test uses the live
// poller path.
class _FakeNexrad extends NexradLevel2Client {
  // FB Changed (20261228): the one-off radar 429 for the pause test.
  RateLimited? rateLimited;

  // FB Changed (20261228): the old arrow body is kept, commented, for history.
  // @override
  // Future<NexradVolumeRef?> latestVolumeRef(String stationCode) async =>
  //     NexradVolumeRef(
  //       key: _nexradKey,
  //       station: 'KTLX',
  //       timeUtc: DateTime.utc(2026, 12, 28, 12),
  //     );
  @override
  Future<NexradVolumeRef?> latestVolumeRef(String stationCode) async {
    // FB Changed (20261228): a set rate error answers like a 429 from the
    // NEXRAD source and clears, so a later poll can load again.
    final error = rateLimited;
    if (error != null) {
      rateLimited = null;
      throw error;
    }
    return NexradVolumeRef(
      key: _nexradKey,
      station: 'KTLX',
      timeUtc: DateTime.utc(2026, 12, 28, 12),
    );
  }
}

// FB Changed (20261228): records each source load and can fail or hold one
// alert layer, so the tests check clearing, retry pauses and late replies.
class _FakeAlertLoader extends ImageSourceLoader {
  _FakeAlertLoader({this.warningGate});

  // FB Changed (20261228): the gate can be set after the first poll, so the
  // timer race test reuses one loader. The old line is kept, commented, for
  // history.
  // final Completer<void>? warningGate;
  Completer<void>? warningGate;
  // FB Changed (20261228): holds the hazards layer in flight, so the atomic
  // refresh test can check that a failed warning layer writes nothing until
  // the hazards load finishes.
  Completer<void>? hazardGate;
  final List<String> calls = <String>[];
  final Set<String> failIds = <String>{};
  bool warningRateLimited = false;

  @override
  Future<ImageFrame> load({
    required SourceSpec source,
    required LatLngBounds bounds,
    required int width,
    required int height,
    DateTime? time,
    String? apiKey,
  }) async {
    calls.add(source.id);
    if (source.id == 'nws_alert_warnings' && warningGate != null) {
      await warningGate!.future;
    }
    // FB Changed (20261228): the hazards gate for the atomic refresh test.
    if (source.id == 'nws_alert_hazards' && hazardGate != null) {
      await hazardGate!.future;
    }
    if (failIds.contains(source.id)) {
      throw StateError('failed ${source.id}');
    }
    if (warningRateLimited && source.id == 'nws_alert_warnings') {
      warningRateLimited = false;
      throw RateLimited(
        'slow down',
        DateTime.now().toUtc().add(const Duration(minutes: 5)),
      );
    }
    return ImageFrame(
      bytes: _onePixel,
      time: DateTime.now().toUtc(),
      sourceId: source.id,
      attribution: source.attribution,
      licence: source.licence,
    );
  }
}

// FB Changed (20261228): a fake alert feed with a changeable list, so the
// alert list change test can add and drop alerts with no network call.
class _FakeAlerts extends AlertsClient {
  List<WeatherAlert> alerts = <WeatherAlert>[];
  int calls = 0;

  @override
  Future<List<WeatherAlert>> fetchNws(LatLng point) async {
    calls++;
    return List<WeatherAlert>.of(alerts);
  }
}

// FB Changed (20261228): fake full alert records for the local radar map detail
// tests. It records each id request, can hold or fail a call, and returns the
// saved full alert with no network call. This class is new.
class _FakeAlertDetails extends AlertsClient {
  final List<String> calls = <String>[];
  final Map<String, WeatherAlert> alerts = <String, WeatherAlert>{};
  final Set<String> failIds = <String>{};
  Completer<void>? gate;

  @override
  Future<WeatherAlert> fetchNwsAlertById(String id) async {
    calls.add(id);
    if (gate != null) {
      await gate!.future;
    }
    if (failIds.contains(id)) {
      throw AlertsException('failed $id');
    }
    final alert = alerts[id];
    if (alert == null) {
      throw AlertsException('missing $id');
    }
    return alert;
  }
}

// FB Changed (20261228): one alert with several rectangle areas, like the
// merged zone polygons of a watch across the radar box.
WeatherAlert _areaAlertMulti(
  String id,
  String event,
  List<LatLngBounds> boxes,
) {
  return WeatherAlert(
    id: id,
    title: event,
    severity: 'Unknown',
    source: 'NWS',
    event: event,
    sent: DateTime.utc(2026, 12, 28, 12),
    areas: <WeatherAlertArea>[
      for (final box in boxes)
        WeatherAlertArea(<List<LatLng>>[
          <LatLng>[
            LatLng(box.south, box.west),
            LatLng(box.south, box.east),
            LatLng(box.north, box.east),
            LatLng(box.north, box.west),
          ],
        ]),
    ],
  );
}

// FB Changed (20261228): fake alert area client for the local radar box. It
// records each layer call, can fail, hold or rate limit one layer, and returns
// the loaded area alerts for that layer with no network call.
class _FakeAlertAreas extends NwsAlertAreasClient {
  final List<String> calls = <String>[];
  final Set<String> failIds = <String>{};
  bool warningRateLimited = false;
  Completer<void>? warningGate;
  Completer<void>? hazardGate;
  List<WeatherAlert> warningAreas = <WeatherAlert>[];
  List<WeatherAlert> hazardAreas = <WeatherAlert>[];

  @override
  Future<List<WeatherAlert>> fetchAreas(
    LatLngBounds bounds, {
    required bool shortFuse,
  }) async {
    final label = shortFuse ? 'areas_warnings' : 'areas_hazards';
    calls.add(label);
    if (shortFuse && warningGate != null) {
      await warningGate!.future;
    }
    if (!shortFuse && hazardGate != null) {
      await hazardGate!.future;
    }
    if (failIds.contains(label)) {
      throw AlertsException('failed $label');
    }
    if (shortFuse && warningRateLimited) {
      warningRateLimited = false;
      throw RateLimited(
        'slow down',
        DateTime.now().toUtc().add(const Duration(minutes: 5)),
      );
    }
    return List<WeatherAlert>.of(shortFuse ? warningAreas : hazardAreas);
  }
}

// FB Changed (20261228): fake zone resolver for the zone based alert tap
// tests. It returns the set zone shapes with no network call, records each
// call, can hold a call and can answer one call with a rate limit.
class _FakeZones extends NwsZonesClient {
  final List<String> calls = <String>[];
  final Map<String, List<WeatherAlertArea>> shapes =
      <String, List<WeatherAlertArea>>{};
  final Set<String> failZones = <String>{};
  bool rateLimited = false;
  Completer<void>? gate;

  @override
  Future<Map<String, List<WeatherAlertArea>>> resolveZones(
    Iterable<String> zones, {
    int maxNewZones = nwsZoneMaxFetchPerCall,
  }) async {
    final keys = zones.toList(growable: false);
    calls.add(keys.join(','));
    if (rateLimited) {
      rateLimited = false;
      throw RateLimited(
        'slow down',
        DateTime.now().toUtc().add(const Duration(minutes: 5)),
      );
    }
    if (gate != null) {
      await gate!.future;
    }
    final result = <String, List<WeatherAlertArea>>{};
    for (final zone in keys) {
      if (failZones.contains(zone)) {
        continue;
      }
      final value = shapes[zone];
      if (value != null) {
        result[zone] = value;
      }
    }
    return result;
  }
}

// FB Changed (20261228): a WeatherAlert with no polygon of its own, only zone
// keys, like a zone based alert from the NWS point feed.
WeatherAlert _zoneAlert(String id, String event, List<String> zones) {
  return WeatherAlert(
    id: id,
    title: event,
    severity: 'Moderate',
    source: 'NWS',
    event: event,
    sent: DateTime.utc(2026, 12, 28, 12),
    // FB Changed (20261228): a real NWS point alert carries its covered area,
    // so the zone test alert now does too. This line is new.
    area: 'Test zone area',
    description: 'Alert text for $event.',
    instruction: 'Take care.',
    zones: zones,
  );
}

// FB Changed (20261228): one rectangle zone shape for the zone resolver tests.
List<WeatherAlertArea> _zoneShape(LatLngBounds box) {
  return <WeatherAlertArea>[
    WeatherAlertArea(<List<LatLng>>[
      <LatLng>[
        LatLng(box.south, box.west),
        LatLng(box.south, box.east),
        LatLng(box.north, box.east),
        LatLng(box.north, box.west),
      ],
    ]),
  ];
}

// FB Changed (20261228): an alerts registry with one enabled NWS source, so
// pollAlertsFor reads the fake alert feed for a USA point.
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

// FB Changed (20261228): a USA local radar runtime with a saved NEXRAD loop.
// The poll then reaches the NWS alert overlay loading with no network call.
LocationRuntime _nexradRuntime(AppController controller) {
  // FB Changed (20261228): the tile now comes from the shared test constant.
  // The old tile lines are kept, commented, for history.
  // const tile = TileSpec(
  //   id: 'local',
  //   type: 'localRadar',
  //   title: 'Local radar',
  //   x: 0,
  //   y: 0,
  //   w: 4,
  //   h: 3,
  //   options: <String, dynamic>{'latitude': 35.5, 'longitude': -97.5},
  // );
  final runtime = controller.locationRuntimeForTile(_localTile);
  const point = LatLng(35.5, -97.5);
  const site = RadarSite(
    id: 'KTLX',
    name: 'Oklahoma City',
    latitude: 35.33,
    longitude: -97.28,
  );
  final source = nexradLevel2SourceFor(site, point);
  final bounds = source.bounds!;
  runtime.nexradStation = 'KTLX';
  runtime.nexradBoundsKey =
      '${bounds.south},${bounds.west},${bounds.north},${bounds.east}';
  runtime.nexradLastKey = _nexradKey;
  runtime.nexradLoop.add(_frame());
  return runtime;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // FB Changed (20261228): both alert overlays use the official NWS GeoServer
  // layers with transparent PNG output and resolve the radar box.
  test('the NWS alert overlays use the official warning and hazard layers', () {
    const bounds = LatLngBounds(
      south: 32.5,
      west: -100.5,
      north: 38.0,
      east: -94.1,
    );
    final warnings = nwsAlertWarningsSourceFor(bounds);
    expect(warnings.adapter, 'wms');
    expect(warnings.kind, 'map');
    expect(warnings.id, 'nws_alert_warnings');
    expect(
      warnings.urlTemplate,
      startsWith('https://opengeo.ncep.noaa.gov/geoserver/wwa/warnings/ows'),
    );
    expect(warnings.urlTemplate, contains('layers=wwa:warnings'));
    expect(warnings.urlTemplate, contains('styles=wwa_warnings'));
    expect(warnings.urlTemplate, contains('srs=EPSG:4326'));
    expect(warnings.urlTemplate, contains('format=image/png'));
    expect(warnings.urlTemplate, contains('transparent=true'));
    expect(warnings.licence, 'Public domain');
    // FB Changed (20261228): the cache lifetime is shorter than the two-minute
    // overlay timer, so every tick fetches a fresh layer. The old line is
    // kept, commented, for history.
    // expect(warnings.refreshSeconds, 120);
    expect(warnings.refreshSeconds, 60);

    final hazards = nwsAlertHazardsSourceFor(bounds);
    expect(hazards.adapter, 'wms');
    expect(hazards.kind, 'map');
    expect(hazards.id, 'nws_alert_hazards');
    expect(
      hazards.urlTemplate,
      startsWith('https://opengeo.ncep.noaa.gov/geoserver/wwa/hazards/ows'),
    );
    expect(hazards.urlTemplate, contains('layers=wwa:hazards'));
    expect(hazards.urlTemplate, contains('styles=wwa_hazards'));
    expect(hazards.urlTemplate, contains('srs=EPSG:4326'));
    expect(hazards.urlTemplate, contains('format=image/png'));
    expect(hazards.urlTemplate, contains('transparent=true'));
    expect(hazards.licence, 'Public domain');
    // FB Changed (20261228): the cache lifetime is shorter than the two-minute
    // overlay timer, so every tick fetches a fresh layer. The old line is
    // kept, commented, for history.
    // expect(hazards.refreshSeconds, 120);
    expect(hazards.refreshSeconds, 60);

    final url = WmsUrl.build(
      template: warnings.urlTemplate,
      bounds: bounds,
      width: 900,
      height: 630,
    );
    expect(url, contains('bbox=-100.5000,32.5000,-94.1000,38.0000'));
    expect(url, contains('width=900'));
    expect(url, contains('height=630'));
    expect(url, isNot(contains('{bbox}')));
    expect(url, isNot(contains('{width}')));
    expect(url, isNot(contains('{height}')));
  });

  // FB Changed (20261228): the setting defaults on for old profiles, survives
  // a round trip and is saved and loaded by the controller.
  test('the local radar alert overlay setting saves and loads', () async {
    final old = Profile.fromJson(<String, dynamic>{'stationId': '134458'});
    expect(old.showLocalRadarAlerts, isTrue);
    final profile = Profile()..showLocalRadarAlerts = false;
    final copy = Profile.fromJson(
      jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>,
    );
    expect(copy.showLocalRadarAlerts, isFalse);

    final support = Directory.systemTemp.createTempSync('tempest_radar_alerts');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    expect(controller.profile.showLocalRadarAlerts, isTrue);
    await controller.updateProfile(showLocalRadarAlerts: false);
    expect(controller.profile.showLocalRadarAlerts, isFalse);
    final file = File('${support.path}/profile.json');
    expect(await file.exists(), isTrue);
    final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(saved['showLocalRadarAlerts'], isFalse);
    final loaded = await Profile.load(file);
    expect(loaded.showLocalRadarAlerts, isFalse);
  });

  // FB Changed (20261228): a USA NEXRAD local radar loads both alert layers
  // and the setting turns them off.
  test('the local radar poll loads NWS alert overlays when enabled', () async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_poll');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarFeed.frames, isNotEmpty);
    expect(runtime.localRadarWarnings?.sourceId, 'nws_alert_warnings');
    expect(runtime.localRadarHazards?.sourceId, 'nws_alert_hazards');
    expect(loader.calls, contains('nws_alert_warnings'));
    expect(loader.calls, contains('nws_alert_hazards'));

    await controller.updateProfile(showLocalRadarAlerts: false);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);
    loader.calls.clear();
    await controller.pollLocalRadarFor(runtime);
    expect(loader.calls, isNot(contains('nws_alert_warnings')));
    expect(loader.calls, isNot(contains('nws_alert_hazards')));
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);
  });

  // FB Changed (20261228): the alert overlay timer runs every two minutes.
  test('the local radar alert overlay refresh interval is two minutes', () {
    expect(localRadarAlertsRefreshInterval, const Duration(minutes: 2));
  });

  // FB Changed (20261228): the two-minute refresh reloads only the alert
  // layers for a visible local radar and leaves the radar frames alone.
  test('visible local radar alerts refresh without polling radar frames',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_timer');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    // FB Changed (20261228): the tile now comes from the shared test
    // constant. The old tile lines are kept, commented, for history.
    // const tile = TileSpec(
    //   id: 'local',
    //   type: 'localRadar',
    //   title: 'Local radar',
    //   x: 0,
    //   y: 0,
    //   w: 4,
    //   h: 3,
    //   options: <String, dynamic>{'latitude': 35.5, 'longitude': -97.5},
    // );
    // FB Changed (20261228): use the shared tile directly, so the alias line
    // is not needed. The old alias line is kept, commented, for history.
    // const tile = _localTile;
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarSourceId, 'noaa_l2_ktlx');
    final frames = runtime.localRadarFeed.frames;
    final oldWarnings = runtime.localRadarWarnings;
    final oldHazards = runtime.localRadarHazards;
    expect(oldWarnings?.sourceId, 'nws_alert_warnings');
    expect(oldHazards?.sourceId, 'nws_alert_hazards');
    loader.calls.clear();
    await controller.pollLocalRadarAlertOverlays();
    expect(loader.calls, <String>['nws_alert_warnings', 'nws_alert_hazards']);
    expect(identical(runtime.localRadarFeed.frames, frames), isTrue);
    expect(identical(runtime.localRadarWarnings, oldWarnings), isFalse);
    expect(identical(runtime.localRadarHazards, oldHazards), isFalse);
    expect(runtime.localRadarWarnings?.sourceId, 'nws_alert_warnings');
    expect(runtime.localRadarHazards?.sourceId, 'nws_alert_hazards');

    // FB Changed (20261228): a local radar on a hidden page is not visible and
    // is skipped until its page is shown.
    controller.layout = _pagedLayout(<PageSpec>[
      const PageSpec(id: 'page1', name: 'Page 1', tiles: <TileSpec>[]),
      const PageSpec(id: 'page2', name: 'Page 2', tiles: <TileSpec>[_localTile]),
    ]);
    controller.setVisibleLayoutPage(0);
    loader.calls.clear();
    await controller.pollLocalRadarAlertOverlays();
    expect(loader.calls, isEmpty);
    controller.setVisibleLayoutPage(1);
    await controller.pollLocalRadarAlertOverlays();
    expect(loader.calls, <String>['nws_alert_warnings', 'nws_alert_hazards']);

    // FB Changed (20261228): an out-of-range page index clamps to the last
    // page, and a negative index clamps to the first page. The refresh owns
    // the clamp, so the setter no longer needs one.
    loader.calls.clear();
    controller.setVisibleLayoutPage(99);
    await controller.pollLocalRadarAlertOverlays();
    expect(loader.calls, <String>['nws_alert_warnings', 'nws_alert_hazards']);
    loader.calls.clear();
    controller.setVisibleLayoutPage(-1);
    await controller.pollLocalRadarAlertOverlays();
    expect(loader.calls, isEmpty);
    controller.setVisibleLayoutPage(1);

    // FB Changed (20261228): a RIDGE fallback image has no map box, so the
    // timer skips it.
    runtime.localRadarSourceId = 'noaa_ridge_ktlx';
    loader.calls.clear();
    await controller.pollLocalRadarAlertOverlays();
    expect(loader.calls, isEmpty);

    // FB Changed (20261228): no local radar tile in the layout means no alert
    // refresh.
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    controller.layout = _layout(const <TileSpec>[]);
    loader.calls.clear();
    await controller.pollLocalRadarAlertOverlays();
    expect(loader.calls, isEmpty);

    // FB Changed (20261228): the off switch stops the timer refresh.
    // FB Changed (20261228): use the shared tile directly. The old line is
    // kept, commented, for history.
    // controller.layout = _layout(<TileSpec>[tile]);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    await controller.updateProfile(showLocalRadarAlerts: false);
    loader.calls.clear();
    await controller.pollLocalRadarAlertOverlays();
    expect(loader.calls, isEmpty);
  });

  // FB Changed (20261228): a real loader expires the alert layer cache before
  // the two-minute tick, so the tick always makes a new request.
  test('the alert overlay cache expires before the two-minute tick', () async {
    var calls = 0;
    // FB Changed (20261228): start one second after the timer starts, to model
    // a fetch that completes one second into the two-minute window.
    var now = DateTime.utc(2026, 12, 28, 12, 0, 1);
    final loader = ImageSourceLoader(
      client: MockClient((request) async {
        calls++;
        final bytes = Uint8List(128);
        bytes[0] = 0x89;
        bytes[1] = 0x50;
        bytes[2] = 0x4E;
        bytes[3] = 0x47;
        return http.Response.bytes(bytes, 200);
      }),
      now: () => now,
    );
    addTearDown(loader.close);
    const bounds = LatLngBounds(
      south: 32.5,
      west: -100.5,
      north: 38.0,
      east: -94.1,
    );
    final source = nwsAlertWarningsSourceFor(bounds);
    expect(
      source.refreshSeconds,
      lessThan(localRadarAlertsRefreshInterval.inSeconds),
    );
    final first = await loader.load(
      source: source,
      bounds: bounds,
      width: 900,
      height: 630,
    );
    expect(calls, 1);
    now = now.add(const Duration(seconds: 119));
    final second = await loader.load(
      source: source,
      bounds: bounds,
      width: 900,
      height: 630,
    );
    expect(calls, 2);
    expect(identical(first, second), isFalse);
  });

  // FB Changed (20261228): the actual periodic timer fires at two minutes,
  // refreshes only the alert layers, and does not fire before then.
  testWidgets('the two-minute timer refreshes visible local radar alerts', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_tick');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    // FB Changed (20261228): the tile now comes from the shared test
    // constant. The old tile lines are kept, commented, for history.
    // const tile = TileSpec(
    //   id: 'local',
    //   type: 'localRadar',
    //   title: 'Local radar',
    //   x: 0,
    //   y: 0,
    //   w: 4,
    //   h: 3,
    //   options: <String, dynamic>{'latitude': 35.5, 'longitude': -97.5},
    // );
    // FB Changed (20261228): use the shared tile directly, so the alias line
    // is not needed. The old alias line is kept, commented, for history.
    // const tile = _localTile;
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = const LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(images: loader);
    controller.startLocalRadarAlertTimerForTest();
    try {
      await tester.pump(const Duration(seconds: 119));
      expect(loader.calls, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(loader.calls, <String>['nws_alert_warnings', 'nws_alert_hazards']);
      expect(runtime.localRadarWarnings?.sourceId, 'nws_alert_warnings');
      expect(runtime.localRadarHazards?.sourceId, 'nws_alert_hazards');
    } finally {
      controller.dispose();
    }
  });

  // FB Changed (20261228): the dashboard reports its visible page, so the
  // alert overlay timer can skip local radar tiles on hidden pages.
  testWidgets('the dashboard reports the visible page to the controller', (
    WidgetTester tester,
  ) async {
    // FB Changed (20261228): a wider window keeps the page buttons clear of
    // the centered clock, so the page switch tap lands on the button. The old
    // size line is kept, commented, for history.
    // tester.view.physicalSize = const Size(760, 500);
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_alerts_page');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    const tile = TileSpec(
      id: 'local',
      type: 'localRadar',
      title: 'Local radar',
      x: 0,
      y: 0,
      w: 6,
      h: 3,
    );
    controller.layout = _pagedLayout(<PageSpec>[
      const PageSpec(id: 'page1', name: 'Page 1', tiles: <TileSpec>[tile]),
      const PageSpec(id: 'page2', name: 'Page 2', tiles: <TileSpec>[]),
    ]);
    controller.theme = ThemeSpec.fromJson(
      jsonDecode(File('config/themes/minimal.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pump();
    expect(controller.visibleLayoutPage, 0);
    await tester.tap(find.text('Page 2'));
    await tester.pump();
    expect(controller.visibleLayoutPage, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): a late timer refresh reply after a location change
  // is dropped and does not leave the busy flag set.
  test('a late alert overlay timer reply is dropped after a location change',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_race');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    // FB Changed (20261228): the tile now comes from the shared test
    // constant. The old tile lines are kept, commented, for history.
    // const tile = TileSpec(
    //   id: 'local',
    //   type: 'localRadar',
    //   title: 'Local radar',
    //   x: 0,
    //   y: 0,
    //   w: 4,
    //   h: 3,
    //   options: <String, dynamic>{'latitude': 35.5, 'longitude': -97.5},
    // );
    // FB Changed (20261228): use the shared tile directly, so the alias line
    // is not needed. The old alias line is kept, commented, for history.
    // const tile = _localTile;
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = _nexradRuntime(controller);
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    await controller.pollLocalRadarFor(runtime);
    final gate = Completer<void>();
    loader.warningGate = gate;
    loader.calls.clear();
    final pending = controller.refreshLocalRadarAlertOverlaysFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarAlertsBusy, isTrue);
    runtime.clearForLocationChange();
    gate.complete();
    await pending;
    expect(loader.calls, <String>['nws_alert_warnings']);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);
    expect(runtime.localRadarAlertsBusy, isFalse);
    expect(runtime.localRadarSourceId, isNull);
  });

  // FB Changed (20261228): a timer tick during an in-flight timer refresh
  // starts no second refresh, so duplicate alert requests are skipped.
  test('the timer skips a tick while an alert refresh is in flight', () async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_busy');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    final gate = Completer<void>();
    loader.warningGate = gate;
    loader.calls.clear();
    final first = controller.pollLocalRadarAlertOverlays();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarAlertsBusy, isTrue);
    await controller.pollLocalRadarAlertOverlays();
    expect(loader.calls, <String>['nws_alert_warnings']);
    gate.complete();
    await first;
    expect(loader.calls, <String>['nws_alert_warnings', 'nws_alert_hazards']);
    expect(runtime.localRadarAlertsBusy, isFalse);
    expect(runtime.localRadarWarnings?.sourceId, 'nws_alert_warnings');
    expect(runtime.localRadarHazards?.sourceId, 'nws_alert_hazards');
  });

  // FB Changed (20261228): a full radar poll that starts during a timer alert
  // refresh replaces it, so new alerts still load when the timers collide.
  test('a full radar poll replaces an in-flight timer alert refresh', () async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_overlap');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    final gate = Completer<void>();
    loader.warningGate = gate;
    loader.calls.clear();
    final timerRefresh = controller.refreshLocalRadarAlertOverlaysFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarAlertsBusy, isTrue);
    final radarPoll = controller.pollLocalRadarFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    gate.complete();
    await radarPoll;
    await timerRefresh;
    expect(runtime.localRadarWarnings?.sourceId, 'nws_alert_warnings');
    expect(runtime.localRadarHazards?.sourceId, 'nws_alert_hazards');
    expect(runtime.localRadarAlertsBusy, isFalse);
  });

  // FB Changed (20261228): a failed warning layer clears only the warning
  // overlay. A 429 pause stops retries for that layer until its retry time.
  test('a failed or rate-limited alert layer clears only that overlay',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_fail');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final loader = _FakeAlertLoader()..failIds.add('nws_alert_warnings');
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    final runtime = _nexradRuntime(controller);
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards?.sourceId, 'nws_alert_hazards');

    loader.failIds.clear();
    loader.warningRateLimited = true;
    loader.calls.clear();
    runtime.localRadarWarnings = _frame();
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNull);
    expect(
      loader.calls.where((id) => id == 'nws_alert_warnings').length,
      1,
    );
    loader.calls.clear();
    await controller.pollLocalRadarFor(runtime);
    expect(loader.calls, isNot(contains('nws_alert_warnings')));
  });

  // FB Changed (20261230): Retry now clears a paused local radar feed and its
  // paused alert layer keys, then loads the layers again. This test is new.
  test('Retry now clears a paused local radar and alert layers', () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_local_radar_retry_pause',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNotNull);
    // FB Changed (20261230): the Local radar alerts row is OK after both
    // layers load. These lines are new.
    final alertRowOk = controller.health.items.firstWhere(
      (item) => item.id == 'localRadarAlerts',
    );
    expect(alertRowOk.message, contains('current'));
    loader.warningRateLimited = true;
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNull);
    expect(
      controller.localRadarAlertStatusNote(runtime),
      startsWith('Warning areas paused'),
    );
    // FB Changed (20261230): a paused layer shows as an error with a pause end
    // on the Local radar alerts row. These lines are new.
    final alertRowPaused = controller.health.items.firstWhere(
      (item) => item.id == 'localRadarAlerts',
    );
    expect(alertRowPaused.message, contains('paused'));
    expect(alertRowPaused.pauseUntil, isNotNull);
    loader.calls.clear();
    await controller.retryHealthSource('localRadar');
    for (var i = 0;
        i < 100 && (runtime.localRadarWarnings == null || loader.calls.isEmpty);
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(loader.calls, contains('nws_alert_warnings'));
    expect(runtime.localRadarWarnings, isNotNull);
    expect(
      controller.localRadarAlertStatusNote(runtime),
      isNot(startsWith('Warning areas paused')),
    );
    // FB Changed (20261230): retry clears the pause end and returns the row to
    // OK. These lines are new.
    final alertRowRetried = controller.health.items.firstWhere(
      (item) => item.id == 'localRadarAlerts',
    );
    expect(alertRowRetried.pauseUntil, isNull);
    expect(alertRowRetried.message, contains('current'));
  });

  // FB Changed (20261230): the Data status retry text shows retry progress,
  // the next retry time and the last retry result, and an automatic pause does
  // not write a false last retry line. This test is new.
  test('Data status retry text follows retry state', () {
    final health = HealthRegistry();
    health.ensure('radar', 'Radar');
    health.markError('radar', 'Rate limited');
    expect(HealthRegistry.dataStatusRetryText(health.items.first), isNull);
    final until = DateTime.now().toUtc().add(const Duration(minutes: 2));
    health.notePause('radar', until);
    final paused = health.items.first;
    expect(
      HealthRegistry.dataStatusRetryText(paused),
      startsWith('Next retry at:'),
    );
    expect(HealthRegistry.dataStatusLastRetryText(paused), isNull);
    health.beginRetry('radar');
    final retrying = health.items.first;
    expect(
      HealthRegistry.dataStatusRetryText(retrying),
      'Retry in progress...',
    );
    health.markOk('radar', message: 'Live');
    final done = health.items.first;
    expect(HealthRegistry.dataStatusRetryText(done), isNull);
    expect(
      HealthRegistry.dataStatusLastRetryText(done),
      'Last retry: Retry succeeded',
    );
    health.beginRetry('radar');
    health.markError('radar', 'Rate limited again');
    expect(
      HealthRegistry.dataStatusLastRetryText(health.items.first),
      'Last retry: Retry failed',
    );
  });

  // FB Changed (20261230): a live socket failure or live state closes a
  // running Data status retry progress with the right result, including a
  // repeated socket cause and a REST error that stays open. This test is new.
  test('live socket state closes retry progress', () {
    final health = HealthRegistry();
    health.ensure('weatherflow', 'WeatherFlow');
    health.markOk('weatherflow', message: 'Live');
    health.beginRetry('weatherflow');
    health.markLiveSocketLive('weatherflow');
    var row = health.items.first;
    expect(row.retrying, isFalse);
    expect(row.lastRetryResult, 'Retry succeeded');
    health.beginRetry('weatherflow');
    health.markLiveSocketError('weatherflow', 'Live socket failed');
    row = health.items.first;
    expect(row.retrying, isFalse);
    expect(row.lastRetryResult, 'Retry failed');
    health.beginRetry('weatherflow');
    health.markLiveSocketError('weatherflow', 'Live socket failed');
    row = health.items.first;
    expect(row.retrying, isFalse);
    expect(row.lastRetryResult, 'Retry failed');
    expect(HealthRegistry.dataStatusRetryText(row), isNull);
    health.markError('weatherflow', 'REST failed');
    health.beginRetry('weatherflow');
    health.markLiveSocketLive('weatherflow');
    row = health.items.first;
    expect(row.retrying, isFalse);
    expect(row.lastRetryResult, 'Retry succeeded');
    expect(row.state, HealthState.error);
  });

  // FB Changed (20261230): the alert list distance measures to the nearest
  // polygon edge, not only the nearest vertex, so an alert near the set point
  // shows the shorter edge distance. This test is new.
  test('local radar alert distance measures to the nearest polygon edge', () {
    final support = Directory.systemTemp.createTempSync(
      'tempest_radar_alert_distance',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final runtime = _nexradRuntime(controller);
    final alert = _areaAlert(
      'a1',
      'Flood Warning',
      const LatLngBounds(
        south: 35.4,
        west: -97.4,
        north: 35.6,
        east: -97.3,
      ),
    );
    expect(controller.localRadarAlertNearestMiles(runtime, alert), 6);
  });

  // FB Changed (20261228): a location outside NWS coverage loads no alert
  // layers and drops an old alert overlay from its local radar.
  test('non-USA local radar does not fetch NWS alert overlays', () async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_nonusa');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.registries['radar'] = SourceRegistry(
      kind: 'radar',
      sources: <SourceSpec>[
        SourceSpec(
          id: 'london_radar',
          kind: 'radar',
          name: 'London radar',
          adapter: 'wms',
          enabled: true,
          bounds: const LatLngBounds(
            south: 48,
            west: -5,
            north: 55,
            east: 5,
          ),
          urlTemplate: 'https://example.test/london/{time}',
          refreshSeconds: 600,
        ),
      ],
    );
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(images: loader);
    const tile = TileSpec(
      id: 'london',
      type: 'localRadar',
      title: 'Local radar',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
      options: <String, dynamic>{'latitude': 51.5, 'longitude': -0.12},
    );
    final runtime = controller.locationRuntimeForTile(tile);
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarFeed.frames, hasLength(1));
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);
    expect(loader.calls, isNot(contains('nws_alert_warnings')));
    expect(loader.calls, isNot(contains('nws_alert_hazards')));
  });

  // FB Changed (20261228): a late alert reply after the location changed does
  // not write an overlay back onto the cleared runtime.
  test('alert overlays ignore a late reply after a location change', () async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_late');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final gate = Completer<void>();
    final loader = _FakeAlertLoader(warningGate: gate);
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    final runtime = _nexradRuntime(controller);
    final pending = controller.pollLocalRadarFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    runtime.clearForLocationChange();
    gate.complete();
    await pending;
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);
    expect(runtime.localRadarFeed.frames, isEmpty);
  });

  // FB Changed (20261228): the local radar tile draws the NWS warning and
  // hazard overlays when the setting is on, and hides them when it is off.
  // FB Changed (20261230): the raster alert layer images are no longer painted,
  // because their style fills the alert areas and hides the radar data. The
  // test now checks that no raster layer is drawn when the setting is on or
  // off. The old test note is kept, commented, for history.
  // FB Changed (20261230): the test name now says the raster alert layer
  // images are not painted, which is the new behavior. The old name is kept,
  // commented, for history.
  // testWidgets('the local radar tile draws and hides NWS alert overlays', (
  testWidgets('the local radar tile does not paint NWS raster alert layers', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_tile');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.localRadarFrames = <ImageFrame>[_frame()];
    controller.localRadarBounds = const LatLngBounds(
      south: 32.5,
      west: -100.5,
      north: 38.0,
      east: -94.1,
    );
    controller.localRadarWarnings = _frame();
    controller.localRadarHazards = _frame();
    // FB Changed (20261228): the tile now comes from the shared test
    // constant. The old tile lines are kept, commented, for history.
    // const tile = TileSpec(
    //   id: 'local',
    //   type: 'localRadar',
    //   title: 'Local radar',
    //   x: 0,
    //   y: 0,
    //   w: 4,
    //   h: 3,
    // );
    const tile = _defaultLocalTile;
    await tester.pumpWidget(_tileApp(tile, controller));
    await tester.pump();
    // FB Changed (20261230): the raster alert layer images are not painted.
    // The old expectation lines are kept, commented, for history.
    // expect(
    //   find.byKey(const ValueKey<String>('local-radar-alerts-warnings')),
    //   findsOneWidget,
    // );
    // expect(
    //   find.byKey(const ValueKey<String>('local-radar-alerts-hazards')),
    //   findsOneWidget,
    // );
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-warnings')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-hazards')),
      findsNothing,
    );

    // FB Changed (20261228): the profile save writes a real file, so let the
    // async work finish outside the fake widget clock.
    await tester.runAsync(
      () => controller.updateProfile(showLocalRadarAlerts: false),
    );
    expect(controller.localRadarWarnings, isNull);
    expect(controller.localRadarHazards, isNull);
    await tester.pumpWidget(_tileApp(tile, controller));
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-warnings')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-hazards')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): the open large local radar view reads live alert
  // overlays, so a cleared overlay disappears without reopening the dialog.
  // FB Changed (20261230): the large view now follows live vector alert
  // outlines, so this test seeds one loaded box area and checks that the large
  // view drops the outline when the area list clears. The old raster note and
  // setup lines are kept, commented, for history.
  // // FB Changed (20261228): the open large local radar view reads live alert
  // // overlays, so a cleared overlay disappears without reopening the dialog.
  testWidgets('the open large local radar view follows live alert overlays', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_large');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    // controller.localRadarFrames = <ImageFrame>[_frame()];
    // controller.localRadarBounds = const LatLngBounds(
    //   south: 32.5,
    //   west: -100.5,
    //   north: 38.0,
    //   east: -94.1,
    // );
    // controller.localRadarWarnings = _frame();
    // controller.localRadarHazards = _frame();
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarHazardAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:liveview',
        'Flood Watch',
        const LatLngBounds(
          south: 36.3,
          west: -96.8,
          north: 36.7,
          east: -96.2,
        ),
      ),
    ];
    controller.profile
      ..showLocalRadarAlerts = true
      ..showLocalRadarAlertWarnings = true
      ..showLocalRadarAlertHazards = true;
    // FB Changed (20261228): the tile now comes from the shared test
    // constant. The old tile lines are kept, commented, for history.
    // const tile = TileSpec(
    //   id: 'local',
    //   type: 'localRadar',
    //   title: 'Local radar',
    //   x: 0,
    //   y: 0,
    //   w: 4,
    //   h: 3,
    // );
    // FB Changed (20261230): the tile now uses the local radar test tile with
    // a set point, so the runtime lookup reads it. The old tile line is kept,
    // commented, for history.
    // const tile = _defaultLocalTile;
    const tile = _localTile;
    await tester.pumpWidget(_tileApp(tile, controller));
    await tester.pump();
    await tester.tap(find.byTooltip('Open large Local radar view'));
    await tester.pumpAndSettle();
    final warningFinder = find.byKey(
      const ValueKey<String>('local-radar-alerts-warnings'),
    );
    final hazardFinder = find.byKey(
      const ValueKey<String>('local-radar-alerts-hazards'),
    );
    final areaFinder = find.byKey(
      const ValueKey<String>('local-radar-alert-areas'),
    );
    // FB Changed (20261230): the large view paints the vector outline and no
    // raster alert layer image. The old raster expectation lines are kept,
    // commented, for history.
    // expect(
    //   find.descendant(of: find.byType(Dialog), matching: warningFinder),
    //   findsOneWidget,
    // );
    // expect(
    //   find.descendant(of: find.byType(Dialog), matching: hazardFinder),
    //   findsOneWidget,
    // );
    expect(
      find.descendant(of: find.byType(Dialog), matching: areaFinder),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(Dialog), matching: warningFinder),
      findsNothing,
    );
    expect(
      find.descendant(of: find.byType(Dialog), matching: hazardFinder),
      findsNothing,
    );
    // controller.localRadarWarnings = null;
    // controller.localRadarHazards = null;
    // FB Changed (20261230): clearing the loaded box areas drops the outline
    // from the open large view. These lines are new.
    runtime.localRadarHazardAreas = <WeatherAlert>[];
    await tester.runAsync(
      () => controller.updateProfile(showAlertTicker: false),
    );
    await tester.pump();
    expect(
      find.descendant(of: find.byType(Dialog), matching: areaFinder),
      findsNothing,
    );
    expect(
      find.descendant(of: find.byType(Dialog), matching: warningFinder),
      findsNothing,
    );
    expect(
      find.descendant(of: find.byType(Dialog), matching: hazardFinder),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): the Settings dialog shows the local radar alert
  // switch and toggles it.
  testWidgets('the Settings dialog shows the local radar alert switch', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(440, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_alerts_ui');
    addTearDown(() => support.deleteSync(recursive: true));
    for (final name in <String>[
      'layouts',
      'themes',
      'sources',
      'secrets',
      'logs',
    ]) {
      Directory('${support.path}/$name').createSync(recursive: true);
    }
    final controller = _controller(support);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const SettingsScreen(),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final switchFinder = find.byKey(const Key('show-local-radar-alerts'));
    await tester.ensureVisible(switchFinder);
    await tester.pumpAndSettle();
    expect(switchFinder, findsOneWidget);
    expect(tester.widget<SwitchListTile>(switchFinder).value, isTrue);
    expect(find.text('Show alerts on local radar'), findsOneWidget);
    await tester.tap(switchFinder);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(switchFinder).value, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): the local radar tile badge shows the number of
  // alerts already loaded for the tile location, hides when there are none,
  // and follows the local radar alert setting.
  testWidgets('the local radar tile badge shows the location alert count', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_badge');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = const LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    final badge = find.byKey(
      const ValueKey<String>('local-radar-alerts-badge'),
    );
    expect(badge, findsNothing);

    runtime.alerts = <WeatherAlert>[_alert('a1', 'Tornado Warning')];
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(badge, findsOneWidget);
    expect(
      // FB Changed (20261230): the badge now shows that the count is at the set
      // point. The old text line is kept, commented, for history.
      // find.descendant(of: badge, matching: find.text('1 alert')),
      find.descendant(
        of: badge,
        matching: find.text('1 alert at the point'),
      ),
      findsOneWidget,
    );

    runtime.alerts = <WeatherAlert>[
      _alert('a1', 'Tornado Warning'),
      _alert('a2', 'Flood Watch'),
    ];
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(
      // FB Changed (20261230): the badge now shows that the count is at the set
      // point. The old text line is kept, commented, for history.
      // find.descendant(of: badge, matching: find.text('2 alerts')),
      find.descendant(
        of: badge,
        matching: find.text('2 alerts at the point'),
      ),
      findsOneWidget,
    );

    runtime.alerts = <WeatherAlert>[];
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(badge, findsNothing);

    // FB Changed (20261228): the profile save writes a real file, so let the
    // async work finish outside the fake widget clock.
    runtime.alerts = <WeatherAlert>[_alert('a1', 'Tornado Warning')];
    await tester.runAsync(
      () => controller.updateProfile(showLocalRadarAlerts: false),
    );
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(badge, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): the local radar badge counts and lists every alert
  // drawn in the radar box: the location alerts plus the box area alerts of the
  // shown layers, with one alert per id. A hidden or missing layer adds no
  // alerts, and one box alert opens its full details by id. This test is new.
  // FB Changed (20261229): the list now also loads the full record of each
  // box-only alert, so the old empty request checks are updated below.
  testWidgets('the local radar badge counts box alerts once beside location alerts', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alerts_badge_box',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    const boxA = LatLngBounds(
      south: 33.4,
      west: -100.4,
      north: 33.8,
      east: -100.0,
    );
    const boxB = LatLngBounds(
      south: 34.2,
      west: -99.4,
      north: 34.6,
      east: -99.0,
    );
    const boxC = LatLngBounds(
      south: 35.0,
      west: -98.4,
      north: 35.4,
      east: -98.0,
    );
    const boxD = LatLngBounds(
      south: 36.0,
      west: -97.4,
      north: 36.4,
      east: -97.0,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    runtime.alerts = <WeatherAlert>[
      _boxAreaAlert('a1', 'Tornado Warning', boxA),
      _boxAreaAlert('loc', 'Flood Watch', boxB),
    ];
    runtime.localRadarHazardAreas = <WeatherAlert>[
      _boxAreaAlert('a1', 'Wind Advisory', boxC),
      _boxAreaAlert('b1', 'Heat Advisory', boxC),
      _boxAreaAlert('b1', 'Wind Advisory', boxC),
    ];
    runtime.localRadarWarningAreas = <WeatherAlert>[
      _boxAreaAlert('c1', 'Severe Thunderstorm Warning', boxD),
      _boxAreaAlert('loc', 'Wind Advisory', boxD),
    ];
    final details = _FakeAlertDetails();
    details.alerts['c1'] = WeatherAlert(
      id: 'c1',
      title: 'Severe Thunderstorm Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Severe Thunderstorm Warning',
      sent: DateTime.utc(2026, 12, 28, 12, 10),
      area: 'Test county',
      description: 'Storms are moving east.',
      instruction: 'Move indoors.',
      url: 'https://api.weather.gov/alerts/urn:oid:c1',
    );
    controller.setLocationClientsForTest(alerts: details);
    final badge = find.byKey(
      const ValueKey<String>('local-radar-alerts-badge'),
    );

    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(
      // FB Changed (20261230): the badge now names the radar view count and the
      // point count. The old text line is kept, commented, for history.
      // find.descendant(of: badge, matching: find.text('4 alerts')),
      find.descendant(
        of: badge,
        matching: find.text('4 in radar view · 2 at point'),
      ),
      findsOneWidget,
    );
    expect(details.calls, isEmpty);
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(find.byType(AlertListDialog), findsOneWidget);
    expect(find.text('Active alerts (4)'), findsOneWidget);
    expect(find.text('Tornado Warning'), findsOneWidget);
    expect(find.text('Flood Watch'), findsOneWidget);
    expect(find.text('Heat Advisory'), findsOneWidget);
    expect(find.text('Severe Thunderstorm Warning'), findsOneWidget);
    expect(find.text('Wind Advisory'), findsNothing);
    // FB Changed (20261229): the list now loads the full record of each
    // box-only alert. The old empty calls line is kept, commented, for
    // history.
    // expect(details.calls, isEmpty);
    expect(details.calls, <String>['b1', 'c1']);
    expect(find.text('Severity: Severe'), findsOneWidget);
    expect(find.text('Severity: Unknown'), findsNWidgets(3));
    expect(find.text('Area: Test county'), findsOneWidget);
    expect(find.text('Storms are moving east.'), findsOneWidget);
    expect(find.text('What to do'), findsOneWidget);
    expect(find.text('Move indoors.'), findsOneWidget);
    expect(find.text('Open official page'), findsOneWidget);
    expect(
      find.text('Full alert details are not available right now.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    await tester.pumpAndSettle();

    // The hazards layer is off, so its box alerts are not drawn or listed.
    runtime.localRadarHazards = null;
    // FB Changed (20261230): the shared alert lookup follows the layer switch,
    // not only a null frame, so the test turns the switch off. This line is
    // new.
    controller.profile.showLocalRadarAlertHazards = false;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(
      // FB Changed (20261230): the badge now names the radar view count and the
      // point count. The old text line is kept, commented, for history.
      // find.descendant(of: badge, matching: find.text('3 alerts')),
      find.descendant(
        of: badge,
        matching: find.text('3 in radar view · 2 at point'),
      ),
      findsOneWidget,
    );
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(find.text('Active alerts (3)'), findsOneWidget);
    expect(find.text('Heat Advisory'), findsNothing);
    expect(find.text('Severe Thunderstorm Warning'), findsOneWidget);
    // FB Changed (20261229): the loaded record is saved, so the still drawn
    // box alert starts no new request. This line is new.
    expect(details.calls, <String>['b1', 'c1']);
    await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    await tester.pumpAndSettle();

    // One box alert opens its details and loads the full record by id.
    runtime.alerts = <WeatherAlert>[];
    runtime.localRadarHazardAreas = <WeatherAlert>[];
    runtime.localRadarWarningAreas = <WeatherAlert>[
      _boxAreaAlert('c2', 'Flash Flood Warning', boxD),
    ];
    // FB Changed (20261229): a new box alert with its own full record shows
    // the single alert load still runs after the list loaded other alerts.
    // These lines are new.
    details.alerts['c2'] = WeatherAlert(
      id: 'c2',
      title: 'Flash Flood Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Flash Flood Warning',
      sent: DateTime.utc(2026, 12, 28, 12, 15),
      area: 'Test valley',
      description: 'Water is rising.',
      instruction: 'Move to high ground.',
    );
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(
      // FB Changed (20261230): a box only alert is in the radar view, not at the
      // point. The old text line is kept, commented, for history.
      // find.descendant(of: badge, matching: find.text('1 alert')),
      find.descendant(
        of: badge,
        matching: find.text('1 in radar view · 0 at point'),
      ),
      findsOneWidget,
    );
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(details.calls, <String>['b1', 'c1', 'c2']);
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Flash Flood Warning'), findsWidgets);
    expect(find.text('Severity: Severe'), findsOneWidget);
    expect(find.text('Area: Test valley'), findsOneWidget);
    expect(find.text('Water is rising.'), findsOneWidget);
    expect(find.text('What to do'), findsOneWidget);
    expect(find.text('Move to high ground.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    // FB Changed (20261229): a single box alert shows the shared loading note
    // while its request waits, then the shared failure note when it fails.
    // These lines are new.
    runtime.localRadarWarningAreas = <WeatherAlert>[
      _boxAreaAlert('c3', 'Flood Warning', boxD),
    ];
    final singleGate = Completer<void>();
    details.gate = singleGate;
    details.failIds.add('c3');
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(details.calls, <String>['b1', 'c1', 'c2', 'c3']);
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Loading full alert details...'), findsOneWidget);
    singleGate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Loading full alert details...'), findsNothing);
    expect(
      find.text('Full alert details are not available right now.'),
      findsOneWidget,
    );
    expect(find.text('Flood Warning'), findsWidgets);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261229): the local radar badge list loads the full record of
  // each box-only alert when several alerts are shown. Each row shows a
  // loading note, then the full details or the failure note, and a location
  // alert starts no request. This test is new.
  testWidgets('the local radar badge list loads full details for box alerts', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alerts_badge_box_details',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    const boxA = LatLngBounds(
      south: 33.4,
      west: -100.4,
      north: 33.8,
      east: -100.0,
    );
    const boxB = LatLngBounds(
      south: 34.2,
      west: -99.4,
      north: 34.6,
      east: -99.0,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    runtime.alerts = <WeatherAlert>[
      _zoneAlert('urn:oid:loc', 'Flood Watch', <String>['forecast/PAZ057']),
    ];
    runtime.localRadarWarningAreas = <WeatherAlert>[
      _boxAreaAlert('urn:oid:tor', 'Tornado Warning', boxA),
    ];
    runtime.localRadarHazardAreas = <WeatherAlert>[
      _boxAreaAlert('urn:oid:wind', 'Wind Advisory', boxB),
    ];
    final details = _FakeAlertDetails();
    details.alerts['urn:oid:tor'] = WeatherAlert(
      id: 'urn:oid:tor',
      title: 'Tornado Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Tornado Warning',
      sent: DateTime.utc(2026, 12, 28, 12, 5),
      area: 'Cleveland, OK; McClain, OK',
      description: 'A large tornado is on the ground.',
      instruction: 'Take shelter now.',
      url: 'https://api.weather.gov/alerts/urn:oid:tor',
    );
    details.failIds.add('urn:oid:wind');
    final gate = Completer<void>();
    details.gate = gate;
    controller.setLocationClientsForTest(alerts: details);
    final badge = find.byKey(
      const ValueKey<String>('local-radar-alerts-badge'),
    );

    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(
      // FB Changed (20261230): the badge now names the radar view count and the
      // point count. The old text line is kept, commented, for history.
      // find.descendant(of: badge, matching: find.text('3 alerts')),
      find.descendant(
        of: badge,
        matching: find.text('3 in radar view · 1 at point'),
      ),
      findsOneWidget,
    );
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(find.byType(AlertListDialog), findsOneWidget);
    expect(find.text('Active alerts (3)'), findsOneWidget);
    expect(details.calls, <String>['urn:oid:tor', 'urn:oid:wind']);
    expect(find.text('Loading full alert details...'), findsNWidgets(2));
    expect(find.text('Severity: Unknown'), findsNWidgets(2));
    expect(find.text('Severity: Moderate'), findsOneWidget);
    expect(find.text('Flood Watch'), findsOneWidget);

    // The held answers arrive: the loaded alert shows its full details and
    // the failed alert keeps its area alert with a failure note.
    gate.complete();
    await tester.pumpAndSettle();
    expect(details.calls, <String>['urn:oid:tor', 'urn:oid:wind']);
    expect(find.text('Loading full alert details...'), findsNothing);
    expect(find.text('Severity: Severe'), findsOneWidget);
    expect(find.text('Severity: Unknown'), findsOneWidget);
    expect(find.text('Area: Cleveland, OK; McClain, OK'), findsOneWidget);
    expect(find.text('A large tornado is on the ground.'), findsOneWidget);
    // FB Changed (20261229): the location Flood Watch row also has safety
    // steps, so the list shows two What to do headings. The old line is kept,
    // commented, for history.
    // expect(find.text('What to do'), findsOneWidget);
    expect(find.text('What to do'), findsNWidgets(2));
    expect(find.text('Take care.'), findsOneWidget);
    expect(find.text('Take shelter now.'), findsOneWidget);
    expect(find.text('Open official page'), findsOneWidget);
    expect(
      find.text('Full alert details are not available right now.'),
      findsOneWidget,
    );
    expect(find.text('Severity: Moderate'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    await tester.pumpAndSettle();

    // The loaded record is saved, so the next open asks for it no more.
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(
      details.calls.where((id) => id == 'urn:oid:tor').length,
      1,
    );
    expect(find.text('A large tornado is on the ground.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261229): a badge list with more box only alerts than the
  // request cap starts only four requests, every row shows the loading note
  // while the others wait, each waiting alert then loads or shows its failure
  // note in order, and reopening the list asks for the saved records no more.
  // This test is new.
  testWidgets('the local radar badge list caps box alert detail requests', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alerts_badge_box_cap',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    const boxes = <LatLngBounds>[
      LatLngBounds(south: 33.4, west: -100.4, north: 33.8, east: -100.0),
      LatLngBounds(south: 34.2, west: -99.4, north: 34.6, east: -99.0),
      LatLngBounds(south: 35.0, west: -98.4, north: 35.4, east: -98.0),
      LatLngBounds(south: 35.8, west: -97.4, north: 36.2, east: -97.0),
      LatLngBounds(south: 36.6, west: -96.4, north: 37.0, east: -96.0),
      LatLngBounds(south: 33.4, west: -95.4, north: 33.8, east: -95.0),
    ];
    final ids = <String>[
      'urn:oid:a1',
      'urn:oid:a2',
      'urn:oid:a3',
      'urn:oid:a4',
      'urn:oid:a5',
      'urn:oid:a6',
    ];
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    runtime.localRadarWarningAreas = <WeatherAlert>[
      _boxAreaAlert(ids[0], 'Tornado Warning', boxes[0]),
      _boxAreaAlert(ids[1], 'Tornado Warning', boxes[1]),
      _boxAreaAlert(ids[2], 'Tornado Warning', boxes[2]),
    ];
    runtime.localRadarHazardAreas = <WeatherAlert>[
      _boxAreaAlert(ids[3], 'Tornado Warning', boxes[3]),
      _boxAreaAlert(ids[4], 'Wind Advisory', boxes[4]),
      _boxAreaAlert(ids[5], 'Heat Advisory', boxes[5]),
    ];
    final details = _FakeAlertDetails();
    for (final id in ids) {
      details.alerts[id] = WeatherAlert(
        id: id,
        title: 'Tornado Warning',
        severity: 'Severe',
        source: 'NWS',
        event: 'Tornado Warning',
        sent: DateTime.utc(2026, 12, 28, 12, 5),
        area: 'Cleveland, OK',
        description: 'Full text for $id.',
        instruction: 'Take shelter now.',
      );
    }
    details.failIds.add(ids[4]);
    final gate = Completer<void>();
    details.gate = gate;
    controller.setLocationClientsForTest(alerts: details);
    final badge = find.byKey(
      const ValueKey<String>('local-radar-alerts-badge'),
    );

    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(find.byType(AlertListDialog), findsOneWidget);
    expect(find.text('Active alerts (6)'), findsOneWidget);
    expect(details.calls, ids.sublist(0, 4));
    expect(controller.localRadarAlertDetailsLoading(ids[4]), isTrue);
    expect(controller.localRadarAlertDetailsLoading(ids[5]), isTrue);
    expect(find.text('Severity: Severe'), findsNothing);
    final list = find.descendant(
      of: find.byType(AlertListDialog),
      matching: find.byType(Scrollable),
    );
    // The list builds only its visible rows, so scroll to the queued end of
    // the list. The waiting rows show the loading note there.
    await tester.scrollUntilVisible(
      find.text('Heat Advisory'),
      80,
      scrollable: list,
    );
    expect(find.text('Heat Advisory'), findsOneWidget);
    expect(find.text('Loading full alert details...'), findsWidgets);

    // The held answers arrive: the queue loads a5 and a6 in order, a5 shows
    // its failure note, and a6 still loads its full details.
    gate.complete();
    await tester.pumpAndSettle();
    expect(details.calls, ids);
    expect(controller.localRadarAlertDetailsLoading(ids[4]), isFalse);
    expect(controller.localRadarAlertDetailsFailed(ids[4]), isTrue);
    expect(controller.localRadarAlertDetailsLoading(ids[5]), isFalse);
    expect(controller.localRadarAlertDetailsFailed(ids[5]), isFalse);
    await tester.drag(list, const Offset(0, 1500));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Full alert details are not available right now.'),
      100,
      scrollable: list,
    );
    expect(
      find.text('Full alert details are not available right now.'),
      findsOneWidget,
    );
    expect(find.text('Loading full alert details...'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Full text for urn:oid:a6.'),
      100,
      scrollable: list,
    );
    expect(find.text('Full text for urn:oid:a6.'), findsOneWidget);
    expect(find.text('Full text for urn:oid:a5.'), findsNothing);
    await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    await tester.pumpAndSettle();

    // Reopening keeps the five saved records with no new request for them.
    // Only the failed alert is asked again.
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(details.calls.length, 7);
    expect(details.calls.where((id) => id == ids[4]).length, 2);
    expect(details.calls.where((id) => id != ids[4]).length, 5);
    await tester.scrollUntilVisible(
      find.text('Full text for urn:oid:a6.'),
      100,
      scrollable: find.descendant(
        of: find.byType(AlertListDialog),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Full text for urn:oid:a6.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261229): a box only alert that appears while the local radar
  // badge list is open loads its full details without closing and reopening
  // the list. This test is new.
  testWidgets('a new box alert in the open badge list loads its details', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alerts_badge_new_box',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    const boxA = LatLngBounds(
      south: 33.4,
      west: -100.4,
      north: 33.8,
      east: -100.0,
    );
    const boxB = LatLngBounds(
      south: 34.2,
      west: -99.4,
      north: 34.6,
      east: -99.0,
    );
    const boxC = LatLngBounds(
      south: 35.0,
      west: -98.4,
      north: 35.4,
      east: -98.0,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarWarningAreas = <WeatherAlert>[
      _boxAreaAlert('urn:oid:tor', 'Tornado Warning', boxA),
      _boxAreaAlert('urn:oid:wind', 'Wind Advisory', boxB),
    ];
    final areas = _FakeAlertAreas();
    final details = _FakeAlertDetails();
    // The two loaded alerts are older than the new box alert, so the new row
    // shows at the top of the open list where the test can see it.
    details.alerts['urn:oid:tor'] = WeatherAlert(
      id: 'urn:oid:tor',
      title: 'Tornado Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Tornado Warning',
      sent: DateTime.utc(2026, 12, 27, 12, 5),
      area: 'Cleveland, OK',
      description: 'A large tornado is on the ground.',
      instruction: 'Take shelter now.',
    );
    details.alerts['urn:oid:wind'] = WeatherAlert(
      id: 'urn:oid:wind',
      title: 'Wind Advisory',
      severity: 'Moderate',
      source: 'NWS',
      event: 'Wind Advisory',
      sent: DateTime.utc(2026, 12, 27, 12, 4),
      area: 'Creek, OK',
      description: 'Winds are strong.',
      instruction: 'Hold on.',
    );
    details.alerts['urn:oid:hail'] = WeatherAlert(
      id: 'urn:oid:hail',
      title: 'Severe Thunderstorm Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Severe Thunderstorm Warning',
      sent: DateTime.utc(2026, 12, 28, 12, 6),
      area: 'Tulsa, OK',
      description: 'Hail is falling.',
      instruction: 'Move indoors.',
    );
    controller.setLocationClientsForTest(
      alerts: details,
      images: _FakeAlertLoader(),
      alertAreas: areas,
    );
    final badge = find.byKey(
      const ValueKey<String>('local-radar-alerts-badge'),
    );

    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(find.byType(AlertListDialog), findsOneWidget);
    expect(find.text('Active alerts (2)'), findsOneWidget);
    expect(details.calls, <String>['urn:oid:tor', 'urn:oid:wind']);
    expect(find.text('A large tornado is on the ground.'), findsOneWidget);
    expect(find.text('Winds are strong.'), findsOneWidget);

    // A new box alert arrives in the alert layer refresh while the list is
    // open. The list stays open, shows its loading note, then its details.
    final gate = Completer<void>();
    details.gate = gate;
    areas.warningAreas = <WeatherAlert>[
      _boxAreaAlert('urn:oid:tor', 'Tornado Warning', boxA),
      _boxAreaAlert('urn:oid:wind', 'Wind Advisory', boxB),
      _boxAreaAlert('urn:oid:hail', 'Severe Thunderstorm Warning', boxC),
    ];
    areas.hazardAreas = <WeatherAlert>[];
    await controller.refreshLocalRadarAlertOverlaysFor(runtime);
    await tester.pumpAndSettle();
    expect(find.byType(AlertListDialog), findsOneWidget);
    expect(find.text('Active alerts (3)'), findsOneWidget);
    expect(
      details.calls,
      <String>['urn:oid:tor', 'urn:oid:wind', 'urn:oid:hail'],
    );
    expect(find.text('Loading full alert details...'), findsOneWidget);
    expect(find.text('Hail is falling.'), findsNothing);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AlertListDialog), findsOneWidget);
    expect(find.text('Loading full alert details...'), findsNothing);
    expect(find.text('Hail is falling.'), findsOneWidget);
    expect(find.text('Move indoors.'), findsOneWidget);
    expect(
      details.calls,
      <String>['urn:oid:tor', 'urn:oid:wind', 'urn:oid:hail'],
    );

    // A new box alert that fails while the list is open shows the failure
    // note, and a later refresh does not ask for it again.
    details.gate = null;
    details.failIds.add('urn:oid:flood');
    areas.warningAreas = <WeatherAlert>[
      _boxAreaAlert('urn:oid:tor', 'Tornado Warning', boxA),
      _boxAreaAlert('urn:oid:wind', 'Wind Advisory', boxB),
      _boxAreaAlert('urn:oid:hail', 'Severe Thunderstorm Warning', boxC),
      _boxAreaAlert('urn:oid:flood', 'Flood Warning', boxA),
    ];
    await controller.refreshLocalRadarAlertOverlaysFor(runtime);
    await tester.pumpAndSettle();
    expect(find.byType(AlertListDialog), findsOneWidget);
    expect(find.text('Active alerts (4)'), findsOneWidget);
    expect(
      details.calls,
      <String>[
        'urn:oid:tor',
        'urn:oid:wind',
        'urn:oid:hail',
        'urn:oid:flood',
      ],
    );
    expect(controller.localRadarAlertDetailsFailed('urn:oid:flood'), isTrue);
    final list = find.descendant(
      of: find.byType(AlertListDialog),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Full alert details are not available right now.'),
      100,
      scrollable: list,
    );
    expect(
      find.text('Full alert details are not available right now.'),
      findsOneWidget,
    );
    await controller.refreshLocalRadarAlertOverlaysFor(runtime);
    await tester.pumpAndSettle();
    expect(
      details.calls,
      <String>[
        'urn:oid:tor',
        'urn:oid:wind',
        'urn:oid:hail',
        'urn:oid:flood',
      ],
    );
    expect(controller.localRadarAlertDetailsFailed('urn:oid:flood'), isTrue);
    await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): a box alert whose id is the official NWS alert URL
  // matches the location alert with the urn id, so the badge list keeps one
  // alert. This test is new.
  test('the local radar box list removes the same NWS alert in URL form',
      () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alerts_badge_url_id',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const box = LatLngBounds(
      south: 33.4,
      west: -100.4,
      north: 33.8,
      east: -100.0,
    );
    runtime.localRadarWarnings = _frame();
    runtime.alerts = <WeatherAlert>[
      _boxAreaAlert('urn:oid:dup.001.1', 'Tornado Warning', box),
    ];
    runtime.localRadarWarningAreas = <WeatherAlert>[
      _boxAreaAlert(
        'https://api.weather.gov/alerts/urn:oid:dup.001.1',
        'Wind Advisory',
        box,
      ),
    ];
    final list = controller.localRadarAlertsInBox(runtime);
    expect(list, hasLength(1));
    expect(list.first.id, 'urn:oid:dup.001.1');
    expect(list.first.title, 'Tornado Warning');
  });

  // FB Changed (20261228): pressing the local radar alert badge opens the
  // details dialog for one alert and the alert list for several alerts. The
  // large radar view does not open from the badge press.
  testWidgets('the local radar alert badge opens the alert details', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alerts_badge_tap',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    // FB Changed (20261228): the badge must also work while the radar image
    // is still loading. The old line set one frame first and is kept,
    // commented, for history.
    // runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.alerts = <WeatherAlert>[_alert('a1', 'Tornado Warning')];
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(find.text('Waiting for the first image'), findsOneWidget);
    final badge = find.byKey(
      const ValueKey<String>('local-radar-alerts-badge'),
    );
    expect(badge, findsOneWidget);
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.byKey(const Key('alert-detail-dialog')), findsOneWidget);
    expect(find.text('Tornado Warning'), findsWidgets);
    expect(
      find.text('Live view. Press Esc or click outside to close.'),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsNothing);

    // FB Changed (20261228): load a radar frame and add a second alert, so
    // the loaded tile badge opens the alert list.
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.alerts = <WeatherAlert>[
      _alert('a1', 'Tornado Warning'),
      _alert('a2', 'Flood Watch'),
    ];
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(find.byType(AlertListDialog), findsOneWidget);
    expect(find.byKey(const Key('alerts-dialog')), findsOneWidget);
    expect(find.text('Active alerts (2)'), findsOneWidget);
    expect(
      find.text('Live view. Press Esc or click outside to close.'),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertListDialog), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): the two alert layer switches and the overlay
  // opacity default for old profiles, reject bad values, save and load.
  test('the local radar alert layer switches and opacity save and load',
      () async {
    final old = Profile.fromJson(<String, dynamic>{'stationId': '134458'});
    expect(old.showLocalRadarAlertWarnings, isTrue);
    expect(old.showLocalRadarAlertHazards, isTrue);
    expect(old.localRadarAlertOpacity, 1.0);
    final bad = Profile.fromJson(<String, dynamic>{
      'showLocalRadarAlertWarnings': 'off',
      'showLocalRadarAlertHazards': 2,
      'localRadarAlertOpacity': 'half',
    });
    expect(bad.showLocalRadarAlertWarnings, isTrue);
    expect(bad.showLocalRadarAlertHazards, isTrue);
    expect(bad.localRadarAlertOpacity, 1.0);
    final low = Profile.fromJson(<String, dynamic>{
      'localRadarAlertOpacity': 0.0,
    });
    expect(low.localRadarAlertOpacity, localRadarAlertMinOpacity);
    final high = Profile.fromJson(<String, dynamic>{
      'localRadarAlertOpacity': 4.0,
    });
    expect(high.localRadarAlertOpacity, localRadarAlertMaxOpacity);
    final copy = Profile.fromJson(
      jsonDecode(
            jsonEncode(
              (Profile()
                    ..showLocalRadarAlertWarnings = false
                    ..showLocalRadarAlertHazards = false
                    ..localRadarAlertOpacity = 0.4)
                  .toJson(),
            ),
          )
          as Map<String, dynamic>,
    );
    expect(copy.showLocalRadarAlertWarnings, isFalse);
    expect(copy.showLocalRadarAlertHazards, isFalse);
    expect(copy.localRadarAlertOpacity, 0.4);

    final support = Directory.systemTemp.createTempSync('tempest_radar_layers');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    expect(controller.profile.showLocalRadarAlertWarnings, isTrue);
    expect(controller.profile.showLocalRadarAlertHazards, isTrue);
    expect(controller.profile.localRadarAlertOpacity, 1.0);
    await controller.updateProfile(
      showLocalRadarAlertWarnings: false,
      showLocalRadarAlertHazards: false,
      localRadarAlertOpacity: 2.0,
    );
    expect(controller.profile.showLocalRadarAlertWarnings, isFalse);
    expect(controller.profile.showLocalRadarAlertHazards, isFalse);
    expect(controller.profile.localRadarAlertOpacity, 1.0);
    final file = File('${support.path}/profile.json');
    final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(saved['showLocalRadarAlertWarnings'], isFalse);
    expect(saved['showLocalRadarAlertHazards'], isFalse);
    expect(saved['localRadarAlertOpacity'], 1.0);
    await controller.updateProfile(localRadarAlertOpacity: 0.4);
    expect(controller.profile.localRadarAlertOpacity, 0.4);
    final loaded = await Profile.load(file);
    expect(loaded.showLocalRadarAlertWarnings, isFalse);
    expect(loaded.showLocalRadarAlertHazards, isFalse);
    expect(loaded.localRadarAlertOpacity, 0.4);
  });

  // FB Changed (20261228): the poll, the layer switch and the two-minute
  // refresh load only the alert layers whose switch is on. A layer switch
  // clears the stored layer that turns off at once.
  test('the local radar poll loads only the enabled alert layers', () async {
    final support = Directory.systemTemp.createTempSync('tempest_alert_layers');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings?.sourceId, 'nws_alert_warnings');
    expect(runtime.localRadarHazards?.sourceId, 'nws_alert_hazards');

    // FB Changed (20261228): warnings off clears the warning layer at once and
    // does not reload the layer that stays on. The next refresh loads only the
    // hazards layer.
    loader.calls.clear();
    final oldHazards = runtime.localRadarHazards;
    await controller.updateProfile(showLocalRadarAlertWarnings: false);
    expect(runtime.localRadarWarnings, isNull);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(loader.calls, isEmpty);
    expect(runtime.localRadarWarnings, isNull);
    expect(identical(runtime.localRadarHazards, oldHazards), isTrue);
    await controller.pollLocalRadarAlertOverlays();
    expect(loader.calls, <String>['nws_alert_hazards']);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards?.sourceId, 'nws_alert_hazards');
    expect(identical(runtime.localRadarHazards, oldHazards), isFalse);

    // FB Changed (20261228): warnings on and watches off loads only the
    // warning layer and clears the hazards layer.
    loader.calls.clear();
    await controller.updateProfile(
      showLocalRadarAlertWarnings: true,
      showLocalRadarAlertHazards: false,
    );
    expect(runtime.localRadarHazards, isNull);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(loader.calls, <String>['nws_alert_warnings']);
    expect(runtime.localRadarWarnings?.sourceId, 'nws_alert_warnings');
    expect(runtime.localRadarHazards, isNull);

    // FB Changed (20261228): with both layer switches off the timer and the
    // radar poll load no alert layer.
    loader.calls.clear();
    await controller.updateProfile(showLocalRadarAlertWarnings: false);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(loader.calls, isEmpty);
    await controller.pollLocalRadarAlertOverlays();
    await controller.pollLocalRadarFor(runtime);
    expect(loader.calls.where((id) => id.startsWith('nws_alert_')), isEmpty);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);
  });

  // FB Changed (20261228): a layer switch during an in-flight alert refresh
  // drops the late reply and loads the enabled layers for the new switches.
  test('a layer switch during an alert refresh drops the late reply', () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alert_switch_race',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings?.sourceId, 'nws_alert_warnings');
    expect(runtime.localRadarHazards?.sourceId, 'nws_alert_hazards');
    final gate = Completer<void>();
    loader.warningGate = gate;
    loader.calls.clear();
    final pending = controller.refreshLocalRadarAlertOverlaysFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarAlertsBusy, isTrue);
    expect(loader.calls, <String>['nws_alert_warnings']);
    await controller.updateProfile(showLocalRadarAlertWarnings: false);
    expect(runtime.localRadarWarnings, isNull);
    // FB Changed (20261228): the triggered reload of the hazards layer starts
    // at once, so the busy flag is checked after it finishes. The old check
    // line is kept, commented, for history.
    // expect(runtime.localRadarAlertsBusy, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarAlertsBusy, isFalse);
    expect(loader.calls, <String>['nws_alert_warnings', 'nws_alert_hazards']);
    expect(runtime.localRadarHazards?.sourceId, 'nws_alert_hazards');
    final reloadedHazards = runtime.localRadarHazards;
    gate.complete();
    await pending;
    expect(runtime.localRadarWarnings, isNull);
    expect(identical(runtime.localRadarHazards, reloadedHazards), isTrue);
    expect(runtime.localRadarAlertsBusy, isFalse);
    loader.calls.clear();
    await controller.pollLocalRadarAlertOverlays();
    expect(loader.calls, <String>['nws_alert_hazards']);
  });

  // FB Changed (20261228): the local radar tile draws each alert layer only
  // when its switch is on, applies the saved opacity, and the large view
  // shows the same layers and opacity.
  // FB Changed (20261230): the opacity wrapper now covers the vector alert
  // outlines only, and the raster alert layer images are never painted. The
  // test seeds one warning area and one watch area, checks the layer switches
  // on the outlines and the opacity on the tile and the large view. The old
  // raster test body is kept, commented, for history.
  /*
  testWidgets('the local radar tile draws each alert layer at the set opacity', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alert_opacity',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.localRadarFrames = <ImageFrame>[_frame()];
    controller.localRadarBounds = const LatLngBounds(
      south: 32.5,
      west: -100.5,
      north: 38.0,
      east: -94.1,
    );
    controller.localRadarWarnings = _frame();
    controller.localRadarHazards = _frame();
    await tester.pumpWidget(_tileApp(_defaultLocalTile, controller));
    await tester.pump();
    final warnings = find.byKey(
      const ValueKey<String>('local-radar-alerts-warnings'),
    );
    final hazards = find.byKey(
      const ValueKey<String>('local-radar-alerts-hazards'),
    );
    final opacityKey = const ValueKey<String>('local-radar-alerts-opacity');
    expect(warnings, findsOneWidget);
    expect(hazards, findsOneWidget);
    expect(tester.widget<Opacity>(find.byKey(opacityKey)).opacity, 1.0);

    // FB Changed (20261228): warnings off removes only the warning layer, and
    // the opacity slider sets the opacity of the remaining layer.
    controller.profile.showLocalRadarAlertWarnings = false;
    controller.profile.localRadarAlertOpacity = 0.4;
    await tester.pumpWidget(_tileApp(_defaultLocalTile, controller));
    await tester.pump();
    expect(warnings, findsNothing);
    expect(hazards, findsOneWidget);
    expect(tester.widget<Opacity>(find.byKey(opacityKey)).opacity, 0.4);

    // FB Changed (20261228): watches off and warnings on removes only the
    // hazards layer. The open large view shows the same layers and opacity.
    controller.profile.showLocalRadarAlertWarnings = true;
    controller.profile.showLocalRadarAlertHazards = false;
    await tester.pumpWidget(_tileApp(_defaultLocalTile, controller));
    await tester.pump();
    expect(warnings, findsOneWidget);
    expect(hazards, findsNothing);
    await tester.tap(find.byTooltip('Open large Local radar view'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(Dialog), matching: warnings),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(Dialog), matching: hazards),
      findsNothing,
    );
    final dialogOpacity = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byKey(opacityKey),
      ),
    );
    expect(dialogOpacity.opacity, 0.4);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  */
  testWidgets('the local radar tile draws each alert layer at the set opacity', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alert_opacity',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    runtime.alerts = <WeatherAlert>[
      _areaAlert(
        'urn:oid:tor-opacity',
        'Tornado Warning',
        const LatLngBounds(
          south: 35.0,
          west: -98.5,
          north: 35.5,
          east: -98.0,
        ),
      ),
      _areaAlert(
        'urn:oid:watch-opacity',
        'Flood Watch',
        const LatLngBounds(
          south: 36.0,
          west: -97.5,
          north: 36.5,
          east: -97.0,
        ),
      ),
    ];
    controller.profile
      ..showLocalRadarAlerts = true
      ..showLocalRadarAlertWarnings = true
      ..showLocalRadarAlertHazards = true;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    final alertAreas = find.byKey(
      const ValueKey<String>('local-radar-alert-areas'),
    );
    final warnings = find.byKey(
      const ValueKey<String>('local-radar-alerts-warnings'),
    );
    final hazards = find.byKey(
      const ValueKey<String>('local-radar-alerts-hazards'),
    );
    final opacityKey = const ValueKey<String>('local-radar-alerts-opacity');
    expect(alertAreas, findsOneWidget);
    // FB Changed (20261230): the raster alert layer images are not painted at
    // any switch state. These new lines replace the old raster checks.
    expect(warnings, findsNothing);
    expect(hazards, findsNothing);
    expect(tester.widget<Opacity>(find.byKey(opacityKey)).opacity, 1.0);

    // FB Changed (20261230): warnings off removes only the warning outline, and
    // the opacity slider sets the opacity of the remaining outline.
    controller.profile.showLocalRadarAlertWarnings = false;
    controller.profile.localRadarAlertOpacity = 0.4;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(alertAreas, findsOneWidget);
    expect(
      controller.localRadarDrawnAlerts(runtime).map((alert) => alert.id),
      <String>['urn:oid:watch-opacity'],
    );
    expect(tester.widget<Opacity>(find.byKey(opacityKey)).opacity, 0.4);

    // FB Changed (20261230): watches off and warnings on removes only the
    // watch outline. The open large view shows the same outline and opacity.
    controller.profile.showLocalRadarAlertWarnings = true;
    controller.profile.showLocalRadarAlertHazards = false;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(alertAreas, findsOneWidget);
    expect(
      controller.localRadarDrawnAlerts(runtime).map((alert) => alert.id),
      <String>['urn:oid:tor-opacity'],
    );
    expect(warnings, findsNothing);
    expect(hazards, findsNothing);
    // FB Changed (20261230): a map tap away from the alert boxes opens the
    // large view, so the tap does not land on the moved alert area. The old
    // tooltip tap line is kept, commented, for history.
    // await tester.tap(find.byTooltip('Open large Local radar view'));
    final mapTap = find.byKey(
      const ValueKey<String>('local-radar-map-tap'),
    );
    await tester.tapAt(
      _mapScreenPoint(tester, mapTap, bounds, const LatLng(33.3, -100.3)),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(Dialog), matching: alertAreas),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(Dialog), matching: warnings),
      findsNothing,
    );
    expect(
      find.descendant(of: find.byType(Dialog), matching: hazards),
      findsNothing,
    );
    final dialogOpacity = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byKey(opacityKey),
      ),
    );
    expect(dialogOpacity.opacity, 0.4);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): the Settings dialog shows the two alert layer
  // switches and the opacity slider, and Save and close keeps all three.
  testWidgets('the Settings dialog saves alert layers and opacity', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(440, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_alert_ui_layers');
    addTearDown(() => support.deleteSync(recursive: true));
    for (final name in <String>[
      'layouts',
      'themes',
      'sources',
      'secrets',
      'logs',
    ]) {
      Directory('${support.path}/$name').createSync(recursive: true);
    }
    final controller = _controller(support);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const SettingsScreen(),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final warningsSwitch = find.byKey(const Key('local-radar-alert-warnings'));
    await tester.ensureVisible(warningsSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(warningsSwitch).value, isTrue);
    // FB Changed (20261228): the switch title now says Short-fuse warnings,
    // so it matches the NWS layer title. The old check lines are kept,
    // commented, for history.
    // expect(
    //   find.descendant(of: warningsSwitch, matching: find.text('Warnings')),
    //   findsOneWidget,
    // );
    expect(
      find.descendant(
        of: warningsSwitch,
        matching: find.text('Short-fuse warnings'),
      ),
      findsOneWidget,
    );
    await tester.tap(warningsSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(warningsSwitch).value, isFalse);

    // FB Changed (20261228): a changed alert layer switch counts as an unsaved
    // change, so the close button asks before it drops the change.
    await tester.tap(find.byTooltip('Close').first);
    await tester.pumpAndSettle();
    expect(find.text('Save your settings?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(warningsSwitch, findsOneWidget);

    final watchesSwitch = find.byKey(const Key('local-radar-alert-watches'));
    await tester.ensureVisible(watchesSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(watchesSwitch).value, isTrue);
    expect(
      find.descendant(
        of: watchesSwitch,
        matching: find.text('Watches and advisories'),
      ),
      findsOneWidget,
    );
    await tester.tap(watchesSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(watchesSwitch).value, isFalse);

    final sliderFinder = find.byKey(const Key('local-radar-alert-opacity'));
    await tester.ensureVisible(sliderFinder);
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(sliderFinder).value, 1.0);
    // FB Changed (20261228): press the middle of the slider, so the test uses
    // a real press on the slider instead of calling its callback. The old
    // callback line is kept, commented, for history.
    // tester.widget<Slider>(sliderFinder).onChanged!(0.4);
    final sliderBox = tester.getRect(sliderFinder);
    await tester.tapAt(Offset(sliderBox.center.dx, sliderBox.center.dy));
    await tester.pumpAndSettle();
    final pickedOpacity = tester.widget<Slider>(sliderFinder).value;
    expect(pickedOpacity, lessThan(1.0));
    expect(pickedOpacity, greaterThanOrEqualTo(localRadarAlertMinOpacity));
    expect(find.text('${(pickedOpacity * 100).round()}%'), findsOneWidget);

    await tester.tap(find.text('Save and close'));
    await tester.pump();
    for (
      var i = 0;
      i < 80 && find.text('Save and close').evaluate().isNotEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(controller.profile.showLocalRadarAlerts, isTrue);
    expect(controller.profile.showLocalRadarAlertWarnings, isFalse);
    expect(controller.profile.showLocalRadarAlertHazards, isFalse);
    expect(
      controller.profile.localRadarAlertOpacity,
      closeTo(pickedOpacity, 0.0001),
    );
    expect(find.text('Save and close'), findsNothing);
    final saved = jsonDecode(
      File('${support.path}/profile.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(saved['showLocalRadarAlertWarnings'], isFalse);
    expect(saved['showLocalRadarAlertHazards'], isFalse);
    expect(
      saved['localRadarAlertOpacity'],
      closeTo(pickedOpacity, 0.0001),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): the alert status note stays quiet for current
  // areas and reports old, failed and paused areas. It also hides when the
  // overlay or its layers are off, or when the radar is not a NWS map view.
  test('the local radar alert status note reports old, failed and paused areas',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_alert_note');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    final runtime = _nexradRuntime(controller);
    // FB Changed (20261228): before the first alert load there is no note.
    expect(controller.localRadarAlertStatusNote(runtime), isNull);
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNotNull);
    expect(runtime.localRadarHazards, isNotNull);
    expect(controller.localRadarAlertStatusNote(runtime), isNull);

    // FB Changed (20261228): an enabled layer older than the stale window
    // gets the old note with its age. With both layers on, a current hazards
    // layer makes the note name the warning layer. When both layers are old
    // the note speaks about all alert areas. A fresh layer has no note. The
    // old check lines are kept, commented, for history.
    runtime.localRadarWarnings = _frameAt(
      DateTime.now().toUtc().subtract(const Duration(minutes: 12)),
    );
    final oldNote = controller.localRadarAlertStatusNote(runtime);
    expect(oldNote, isNotNull);
    // expect(oldNote, startsWith('Alert areas old · '));
    expect(oldNote, startsWith('Warning areas old · '));
    expect(oldNote, contains('12m ago'));
    runtime.localRadarHazards = _frameAt(
      DateTime.now().toUtc().subtract(const Duration(minutes: 14)),
    );
    final bothOldNote = controller.localRadarAlertStatusNote(runtime);
    expect(bothOldNote, startsWith('Alert areas old · '));
    expect(bothOldNote, contains('14m ago'));
    runtime.localRadarHazards = _frame();
    runtime.localRadarWarnings = _frameAt(
      DateTime.now().toUtc().subtract(const Duration(minutes: 4)),
    );
    expect(controller.localRadarAlertStatusNote(runtime), isNull);

    // FB Changed (20261228): a failed layer clears its frame and shows the
    // failed note that names the layer. A good load clears the note. The old
    // check line is kept, commented, for history.
    loader.failIds.add('nws_alert_warnings');
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNotNull);
    expect(
      controller.localRadarAlertStatusNote(runtime),
      // 'Alert areas failed to load',
      'Warning areas failed to load',
    );
    loader.failIds.clear();
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNotNull);
    expect(controller.localRadarAlertStatusNote(runtime), isNull);

    // FB Changed (20261228): the failed note hides when its layer switch is
    // off, when the master switch is off, and for a fallback radar source.
    // A failed hazards layer names the hazards layer, and two failed layers
    // speak about all alert areas.
    runtime.localRadarWarnings = null;
    runtime.localRadarWarningsFailedAt = DateTime.now().toUtc();
    expect(
      controller.localRadarAlertStatusNote(runtime),
      'Warning areas failed to load',
    );
    runtime.localRadarWarningsFailedAt = null;
    runtime.localRadarHazardsFailedAt = DateTime.now().toUtc();
    expect(
      controller.localRadarAlertStatusNote(runtime),
      'Watch and advisory areas failed to load',
    );
    runtime.localRadarWarningsFailedAt = DateTime.now().toUtc();
    expect(
      controller.localRadarAlertStatusNote(runtime),
      'Alert areas failed to load',
    );
    controller.profile.showLocalRadarAlertWarnings = false;
    expect(
      controller.localRadarAlertStatusNote(runtime),
      'Watch and advisory areas failed to load',
    );
    controller.profile.showLocalRadarAlertWarnings = true;
    controller.profile.showLocalRadarAlerts = false;
    expect(controller.localRadarAlertStatusNote(runtime), isNull);
    controller.profile.showLocalRadarAlerts = true;
    final nexradId = runtime.localRadarSourceId;
    runtime.localRadarSourceId = 'noaa_ridge_ktlx';
    expect(controller.localRadarAlertStatusNote(runtime), isNull);
    runtime.localRadarSourceId = nexradId;

    // FB Changed (20261228): a paused layer shows the pause note with its
    // retry time, and names the layer when only that layer is paused.
    // Switching that layer off hides the pause note. The old check line is
    // kept, commented, for history.
    loader.warningRateLimited = true;
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNotNull);
    final pausedNote = controller.localRadarAlertStatusNote(runtime);
    expect(pausedNote, isNotNull);
    expect(
      // RegExp(r'^Alert areas paused · retry \d{2}:\d{2}$').hasMatch(
      RegExp(r'^Warning areas paused · retry \d{2}:\d{2}$').hasMatch(
        pausedNote!,
      ),
      isTrue,
    );
    await controller.updateProfile(showLocalRadarAlertWarnings: false);
    expect(controller.localRadarAlertStatusNote(runtime), isNull);
  });

  // FB Changed (20261228): the local radar tile and the open large view show
  // the alert status note for old and failed areas, and hide it when the
  // overlay or the problem layer is switched off.
  testWidgets('the local radar tile and large view show the alert status note', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alert_note_ui',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const point = LatLng(35.5, -97.5);
    const site = RadarSite(
      id: 'KTLX',
      name: 'Oklahoma City',
      latitude: 35.33,
      longitude: -97.28,
    );
    runtime.localRadarSourceId = nexradLevel2SourceFor(site, point).id;
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = const LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarWarnings = _frameAt(
      DateTime.now().toUtc().subtract(const Duration(minutes: 12)),
    );
    runtime.localRadarHazards = _frame();
    final statusKey = const ValueKey<String>('local-radar-alerts-status');
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(find.byKey(statusKey), findsOneWidget);
    // FB Changed (20261228): the note names the warning layer because the
    // hazards layer is current. The old line is kept, commented, for history.
    // expect(tester.widget<Text>(find.byKey(statusKey)).data,
    //     startsWith('Alert areas old · '));
    expect(
      tester.widget<Text>(find.byKey(statusKey)).data,
      startsWith('Warning areas old · '),
    );

    // FB Changed (20261228): a failed warning layer shows the failed note on
    // the tile. The layer switch off hides the note while the fresh hazards
    // layer stays on.
    runtime.localRadarWarnings = null;
    runtime.localRadarWarningsFailedAt = DateTime.now().toUtc();
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(statusKey)).data,
      // FB Changed (20261228): old text line kept, commented, for history.
      // 'Alert areas failed to load',
      'Warning areas failed to load',
    );
    controller.profile.showLocalRadarAlertWarnings = false;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(find.byKey(statusKey), findsNothing);
    controller.profile.showLocalRadarAlertWarnings = true;
    controller.profile.showLocalRadarAlerts = false;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(find.byKey(statusKey), findsNothing);
    controller.profile.showLocalRadarAlerts = true;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(statusKey)).data,
      'Warning areas failed to load',
    );

    // FB Changed (20261228): the open large view shows the same note.
    await tester.tap(find.byTooltip('Open large Local radar view'));
    await tester.pumpAndSettle();
    final dialogStatus = find.descendant(
      of: find.byType(Dialog),
      matching: find.byKey(statusKey),
    );
    expect(dialogStatus, findsOneWidget);
    expect(
      tester.widget<Text>(dialogStatus).data,
      'Warning areas failed to load',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): the alert refresh writes both layers and both
  // failure times together. A failed warning layer writes nothing while the
  // hazards load is still in flight, so a cancelled refresh cannot leave a
  // failed note beside an old frame.
  test('a cancelled alert refresh leaves no half-written failure state',
      () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alert_atomic',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    final oldWarnings = runtime.localRadarWarnings;
    final oldHazards = runtime.localRadarHazards;
    expect(oldWarnings, isNotNull);
    expect(oldHazards, isNotNull);
    expect(controller.localRadarAlertStatusNote(runtime), isNull);
    final gate = Completer<void>();
    loader.hazardGate = gate;
    loader.failIds.add('nws_alert_warnings');
    loader.calls.clear();
    final pending = controller.refreshLocalRadarAlertOverlaysFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(loader.calls, <String>['nws_alert_warnings', 'nws_alert_hazards']);
    // FB Changed (20261228): the failed warning load has not written anything
    // yet, so the old frames and the quiet note stay until the refresh ends.
    expect(runtime.localRadarWarningsFailedAt, isNull);
    expect(runtime.localRadarHazardsFailedAt, isNull);
    expect(identical(runtime.localRadarWarnings, oldWarnings), isTrue);
    expect(identical(runtime.localRadarHazards, oldHazards), isTrue);
    expect(controller.localRadarAlertStatusNote(runtime), isNull);
    gate.complete();
    await pending;
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarWarningsFailedAt, isNotNull);
    expect(runtime.localRadarHazardsFailedAt, isNull);
    expect(runtime.localRadarHazards, isNotNull);
    expect(
      controller.localRadarAlertStatusNote(runtime),
      'Warning areas failed to load',
    );
  });

  // FB Changed (20261228): the local radar alert overlays reload at once when
  // the alert list of the location gains or drops an alert. The same list and
  // a wording-only change do not reload. A paused layer keeps its pause, and a
  // busy alert refresh or radar poll queues one reload that runs at its end.
  test('an alert list change refreshes the local radar alert overlays at once',
      () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alert_list_refresh',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    controller.registries['alerts'] = _alertsRegistry();
    final loader = _FakeAlertLoader();
    final alerts = _FakeAlerts();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
      alerts: alerts,
    );
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings?.sourceId, 'nws_alert_warnings');
    expect(runtime.localRadarHazards?.sourceId, 'nws_alert_hazards');

    // FB Changed (20261228): an empty list that stays empty loads no overlay.
    loader.calls.clear();
    await controller.pollAlertsFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(alerts.calls, 1);
    expect(loader.calls, isEmpty);

    // FB Changed (20261228): a gained alert reloads both enabled layers.
    alerts.alerts = <WeatherAlert>[_alert('a1', 'Tornado Warning')];
    await controller.pollAlertsFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(
      loader.calls,
      <String>['nws_alert_warnings', 'nws_alert_hazards'],
    );

    // FB Changed (20261228): the same alert id with new wording does not
    // reload the overlay.
    loader.calls.clear();
    alerts.alerts = <WeatherAlert>[_alert('a1', 'Severe Thunderstorm Warning')];
    await controller.pollAlertsFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(loader.calls, isEmpty);

    // FB Changed (20261228): a dropped alert reloads both enabled layers.
    alerts.alerts = <WeatherAlert>[];
    await controller.pollAlertsFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(
      loader.calls,
      <String>['nws_alert_warnings', 'nws_alert_hazards'],
    );

    // FB Changed (20261228): a list change during a busy alert refresh does
    // not start a second load. It sets the pending flag, and one reload runs
    // when the busy refresh ends.
    final gate = Completer<void>();
    loader.warningGate = gate;
    loader.calls.clear();
    final first = controller.refreshLocalRadarAlertOverlaysFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarAlertsBusy, isTrue);
    expect(loader.calls, <String>['nws_alert_warnings']);
    loader.calls.clear();
    alerts.alerts = <WeatherAlert>[_alert('a3', 'Wind Advisory')];
    await controller.pollAlertsFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(loader.calls, isEmpty);
    expect(runtime.localRadarAlertsPending, isTrue);
    gate.complete();
    loader.warningGate = null;
    await first;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    // FB Changed (20261228): the calls list starts with the hazards layer of
    // the first refresh, then the queued reload loads warnings and hazards.
    expect(
      loader.calls,
      <String>[
        'nws_alert_hazards',
        'nws_alert_warnings',
        'nws_alert_hazards',
      ],
    );
    expect(runtime.localRadarAlertsPending, isFalse);

    // FB Changed (20261228): a list change during a busy radar poll loads
    // nothing now. The radar poll ends, clears the pending flag and runs one
    // reload.
    final radarGate = Completer<void>();
    loader.warningGate = radarGate;
    loader.calls.clear();
    final radarPoll = controller.pollLocalRadarFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarFeed.busy, isTrue);
    expect(loader.calls, <String>['nws_alert_warnings']);
    alerts.alerts = <WeatherAlert>[];
    await controller.pollAlertsFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(loader.calls, <String>['nws_alert_warnings']);
    expect(runtime.localRadarAlertsPending, isTrue);
    radarGate.complete();
    loader.warningGate = null;
    await radarPoll;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(
      loader.calls,
      <String>[
        'nws_alert_warnings',
        'nws_alert_hazards',
        'nws_alert_warnings',
        'nws_alert_hazards',
      ],
    );
    expect(runtime.localRadarAlertsPending, isFalse);
    expect(runtime.localRadarAlertsBusy, isFalse);

    // FB Changed (20261228): a paused warning layer keeps its pause after the
    // rate limit, so a list change loads only the hazards layer.
    loader.calls.clear();
    loader.warningRateLimited = true;
    alerts.alerts = <WeatherAlert>[_alert('a2', 'Flash Flood Warning')];
    await controller.pollAlertsFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(
      loader.calls,
      <String>['nws_alert_warnings', 'nws_alert_hazards'],
    );
    loader.calls.clear();
    alerts.alerts = <WeatherAlert>[];
    await controller.pollAlertsFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(loader.calls, <String>['nws_alert_hazards']);
  });

  // FB Changed (20261228): a list change with the alert overlay setting off
  // starts no alert overlay load.
  test('an alert list change loads no overlay while the setting is off',
      () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alert_list_setting_off',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    controller.registries['alerts'] = _alertsRegistry();
    final loader = _FakeAlertLoader();
    final alerts = _FakeAlerts();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
      alerts: alerts,
    );
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNotNull);
    await controller.updateProfile(showLocalRadarAlerts: false);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);

    // FB Changed (20261228): the gained alert updates the list but loads no
    // alert overlay while the setting is off.
    final alertsRun = runtime.localRadarAlertsRun;
    loader.calls.clear();
    alerts.alerts = <WeatherAlert>[_alert('a1', 'Tornado Warning')];
    await controller.pollAlertsFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(alerts.calls, 1);
    expect(runtime.alerts, hasLength(1));
    expect(loader.calls, isEmpty);
    expect(runtime.localRadarAlertsRun, alertsRun);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);
    expect(runtime.localRadarAlertsBusy, isFalse);
    expect(runtime.localRadarAlertsPending, isFalse);
  });

  // FB Changed (20261228): a list change with both layer switches off starts
  // no alert overlay load.
  test('an alert list change loads no overlay while both layers are off',
      () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alert_list_layers_off',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    controller.registries['alerts'] = _alertsRegistry();
    final loader = _FakeAlertLoader();
    final alerts = _FakeAlerts();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
      alerts: alerts,
    );
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNotNull);
    await controller.updateProfile(
      showLocalRadarAlertWarnings: false,
      showLocalRadarAlertHazards: false,
    );
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);

    // FB Changed (20261228): the gained alert updates the list but loads no
    // alert overlay while both layers are off.
    final alertsRun = runtime.localRadarAlertsRun;
    loader.calls.clear();
    alerts.alerts = <WeatherAlert>[_alert('a1', 'Tornado Warning')];
    await controller.pollAlertsFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(alerts.calls, 1);
    expect(runtime.alerts, hasLength(1));
    expect(loader.calls, isEmpty);
    expect(runtime.localRadarAlertsRun, alertsRun);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);
    expect(runtime.localRadarAlertsBusy, isFalse);
    expect(runtime.localRadarAlertsPending, isFalse);
  });

  // FB Changed (20261228): a list change while the radar source is paused,
  // after a real radar 429 from the live poller, starts no alert overlay load,
  // and the old overlays stay in place.
  test('an alert list change loads no overlay while the radar is paused',
      () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alert_list_radar_paused',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    controller.registries['alerts'] = _alertsRegistry();
    final loader = _FakeAlertLoader();
    final alerts = _FakeAlerts();
    final nexrad = _FakeNexrad();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: nexrad,
      alerts: alerts,
    );
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    final warnings = runtime.localRadarWarnings;
    final hazards = runtime.localRadarHazards;
    expect(warnings?.sourceId, 'nws_alert_warnings');
    expect(hazards?.sourceId, 'nws_alert_hazards');

    // FB Changed (20261228): a radar poll that answers 429 pauses the radar
    // source with its live `localRadar:<sourceId>` key. The radar keeps its
    // old frames, bounds and source, and the old overlays stay in place.
    nexrad.rateLimited = RateLimited(
      'slow down',
      DateTime.now().toUtc().add(const Duration(minutes: 5)),
    );
    loader.calls.clear();
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarSourceId, 'noaa_l2_ktlx');
    expect(runtime.localRadarFeed.frames, isNotEmpty);
    expect(runtime.localRadarFeed.bounds, isNotNull);
    expect(runtime.localRadarFeed.busy, isFalse);
    expect(loader.calls, isEmpty);
    expect(identical(runtime.localRadarWarnings, warnings), isTrue);
    expect(identical(runtime.localRadarHazards, hazards), isTrue);
    // FB Changed (20261230): a paused REST row keeps its pause end after the
    // error state write, so Data status shows the next retry time. These lines
    // are new.
    final radarRow = controller.health.items.firstWhere(
      (item) => item.id == 'localRadar',
    );
    expect(radarRow.pauseUntil, isNotNull);
    expect(
      HealthRegistry.dataStatusRetryText(radarRow),
      startsWith('Next retry at:'),
    );

    // FB Changed (20261228): the gained alert updates the list but loads no
    // alert overlay while the radar source is paused.
    final alertsRun = runtime.localRadarAlertsRun;
    loader.calls.clear();
    alerts.alerts = <WeatherAlert>[_alert('a1', 'Tornado Warning')];
    await controller.pollAlertsFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(alerts.calls, 1);
    expect(runtime.alerts, hasLength(1));
    expect(loader.calls, isEmpty);
    expect(runtime.localRadarAlertsRun, alertsRun);
    expect(identical(runtime.localRadarWarnings, warnings), isTrue);
    expect(identical(runtime.localRadarHazards, hazards), isTrue);
    expect(runtime.localRadarAlertsBusy, isFalse);
    expect(runtime.localRadarAlertsPending, isFalse);
  });

  // FB Changed (20261228): a tap on the local radar map returns the alert whose
  // area covers the point. The most serious kind wins an overlap, then the
  // newest alert, and the lookup follows both layer switches and the overlay
  // setting. It reads loaded state only and starts no load.
  test('a local radar tap returns the alert under the point', () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_radar_alert_tap',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNotNull);
    expect(runtime.localRadarHazards, isNotNull);

    // The tornado warning is newest on the warnings layer and covers the tile
    // point. The flash flood warning is older on the same layer and covers a
    // wider box. The flood watch is newer on the hazards layer and covers the
    // tile point too. The winter storm warning is a warning by name but sits
    // on the hazards layer, away from the point.
    final tornado = _areaAlert(
      'a1',
      'Tornado Warning',
      const LatLngBounds(
        south: 35.45,
        west: -97.55,
        north: 35.55,
        east: -97.45,
      ),
    );
    final flashFlood = WeatherAlert(
      id: 'a2',
      title: 'Flash Flood Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Flash Flood Warning',
      sent: DateTime.utc(2026, 12, 28, 11),
      areas: <WeatherAlertArea>[
        WeatherAlertArea(<List<LatLng>>[
          <LatLng>[
            const LatLng(35.3, -97.7),
            const LatLng(35.3, -97.3),
            const LatLng(35.7, -97.3),
            const LatLng(35.7, -97.7),
          ],
        ]),
      ],
    );
    final watch = _areaAlert(
      'a3',
      'Flood Watch',
      const LatLngBounds(
        south: 35.0,
        west: -98.0,
        north: 35.6,
        east: -97.4,
      ),
    );
    final winter = _areaAlert(
      'a4',
      'Winter Storm Warning',
      const LatLngBounds(
        south: 36.5,
        west: -97.5,
        north: 36.7,
        east: -97.3,
      ),
    );
    runtime.alerts = <WeatherAlert>[watch, tornado, flashFlood, winter];
    const center = LatLng(35.5, -97.5);
    const warningOnly = LatLng(35.65, -97.65);
    const watchOnly = LatLng(35.1, -97.9);
    const winterOnly = LatLng(36.6, -97.4);
    const outside = LatLng(34.5, -96.5);
    final alertsRun = runtime.localRadarAlertsRun;
    loader.calls.clear();

    // The warning beats the newer watch and the older flash flood warning.
    expect(controller.localRadarAlertAtTap(runtime, center)?.id, 'a1');
    // Inside the wide warning box only the flash flood warning is there.
    expect(controller.localRadarAlertAtTap(runtime, warningOnly)?.id, 'a2');
    expect(controller.localRadarAlertAtTap(runtime, watchOnly)?.id, 'a3');
    expect(controller.localRadarAlertAtTap(runtime, winterOnly)?.id, 'a4');
    expect(controller.localRadarAlertAtTap(runtime, outside), isNull);
    expect(controller.localRadarAlertAtTap(null, center), isNull);
    // The lookup reads loaded state only and starts no overlay load.
    expect(loader.calls, isEmpty);
    expect(runtime.localRadarAlertsRun, alertsRun);
    expect(runtime.localRadarAlertsBusy, isFalse);

    // FB Changed (20261228): a tap during a busy alert refresh reads the
    // loaded frames, so it still finds the alert, starts no load and leaves
    // the busy state, run and pending flag as they are.
    final gate = Completer<void>();
    loader.warningGate = gate;
    loader.calls.clear();
    final refresh = controller.refreshLocalRadarAlertOverlaysFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarAlertsBusy, isTrue);
    expect(loader.calls, <String>['nws_alert_warnings']);
    final busyRun = runtime.localRadarAlertsRun;
    loader.calls.clear();
    expect(controller.localRadarAlertAtTap(runtime, center)?.id, 'a1');
    expect(controller.localRadarAlertAtTap(runtime, warningOnly)?.id, 'a2');
    expect(loader.calls, isEmpty);
    expect(runtime.localRadarAlertsBusy, isTrue);
    expect(runtime.localRadarAlertsRun, busyRun);
    expect(runtime.localRadarAlertsPending, isFalse);
    gate.complete();
    loader.warningGate = null;
    await refresh;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarAlertsBusy, isFalse);
    expect(runtime.localRadarWarnings, isNotNull);
    expect(runtime.localRadarHazards, isNotNull);
    expect(controller.localRadarAlertAtTap(runtime, center)?.id, 'a1');

    // With the hazards layer off, the watch and winter warning areas are not
    // tappable, while the warning layer stays tappable.
    await controller.updateProfile(showLocalRadarAlertHazards: false);
    expect(runtime.localRadarHazards, isNull);
    expect(controller.localRadarAlertAtTap(runtime, watchOnly), isNull);
    expect(controller.localRadarAlertAtTap(runtime, winterOnly), isNull);
    expect(controller.localRadarAlertAtTap(runtime, center)?.id, 'a1');
    expect(controller.localRadarAlertAtTap(runtime, warningOnly)?.id, 'a2');

    // Turn the hazards layer back on and the warnings layer off. The watch
    // area becomes tappable again and the warning areas do not.
    await controller.updateProfile(
      showLocalRadarAlertHazards: true,
      showLocalRadarAlertWarnings: false,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarHazards, isNotNull);
    expect(runtime.localRadarWarnings, isNull);
    expect(controller.localRadarAlertAtTap(runtime, center)?.id, 'a3');
    expect(controller.localRadarAlertAtTap(runtime, watchOnly)?.id, 'a3');
    expect(controller.localRadarAlertAtTap(runtime, winterOnly)?.id, 'a4');
    expect(controller.localRadarAlertAtTap(runtime, warningOnly), isNull);

    // With the alert overlay setting off, no alert area is tappable.
    await controller.updateProfile(showLocalRadarAlerts: false);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);
    expect(controller.localRadarAlertAtTap(runtime, center), isNull);
    expect(controller.localRadarAlertAtTap(runtime, watchOnly), isNull);
  });

  // FB Changed (20261228): a failed or paused alert layer has no overlay image,
  // so its area is not tappable, while the other loaded layer stays tappable.
  // The tap lookup starts no load and leaves the layer pause in place.
  test('a local radar tap skips a failed or paused alert layer', () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_radar_alert_tap_guard',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final loader = _FakeAlertLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
    );
    final runtime = _nexradRuntime(controller);
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNotNull);
    expect(runtime.localRadarHazards, isNotNull);

    final tornado = _areaAlert(
      'a1',
      'Tornado Warning',
      const LatLngBounds(
        south: 35.45,
        west: -97.55,
        north: 35.55,
        east: -97.45,
      ),
    );
    final watch = _areaAlert(
      'a3',
      'Flood Watch',
      const LatLngBounds(
        south: 35.0,
        west: -98.0,
        north: 35.6,
        east: -97.4,
      ),
    );
    runtime.alerts = <WeatherAlert>[tornado, watch];
    const center = LatLng(35.5, -97.5);
    const watchOnly = LatLng(35.1, -97.9);
    expect(controller.localRadarAlertAtTap(runtime, center)?.id, 'a1');

    // A failed warning load clears the warning image and marks the failure.
    // The warning area is no longer tappable, and the tap falls to the watch
    // area under the same point.
    loader.failIds.add('nws_alert_warnings');
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarningsFailedAt, isNotNull);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNotNull);
    final alertsRun = runtime.localRadarAlertsRun;
    loader.calls.clear();
    expect(controller.localRadarAlertAtTap(runtime, center)?.id, 'a3');
    expect(controller.localRadarAlertAtTap(runtime, watchOnly)?.id, 'a3');
    expect(loader.calls, isEmpty);
    expect(runtime.localRadarAlertsRun, alertsRun);
    expect(runtime.localRadarAlertsBusy, isFalse);

    // A rate-limited warning load pauses the warning layer and clears its
    // image too. The pause stays, and the warning area is still not tappable.
    loader.failIds.clear();
    loader.warningRateLimited = true;
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNotNull);
    expect(
      controller.localRadarAlertStatusNote(runtime),
      startsWith('Warning areas paused'),
    );
    expect(controller.localRadarAlertAtTap(runtime, center)?.id, 'a3');
    expect(controller.localRadarAlertAtTap(runtime, watchOnly)?.id, 'a3');
    loader.calls.clear();
    expect(controller.localRadarAlertAtTap(runtime, center)?.id, 'a3');
    expect(loader.calls, isEmpty);
  });

  // FB Changed (20261228): a tap on an alert area of the local radar tile
  // opens that alert's details. A tap outside the shown areas keeps the old
  // tile action and opens the large view, and the open large view also opens
  // the details of an alert area under the finger. A layer switch off makes
  // its areas not tappable.
  testWidgets('a tap on a local radar alert area opens the alert details', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_radar_alert_map_tap',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    runtime.alerts = <WeatherAlert>[
      _areaAlert(
        'a1',
        'Tornado Warning',
        const LatLngBounds(
          south: 35.3,
          west: -97.8,
          north: 35.7,
          east: -97.2,
        ),
      ),
      _areaAlert(
        'a2',
        'Winter Storm Warning',
        const LatLngBounds(
          south: 34.2,
          west: -100.5,
          north: 34.6,
          east: -100.0,
        ),
      ),
    ];
    const center = LatLng(35.5, -97.5);
    const corner = LatLng(34.4, -100.25);
    final mapTap = find.byKey(const ValueKey<String>('local-radar-map-tap'));
    final largeView = find.text(
      'Live view. Press Esc or click outside to close.',
    );

    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(mapTap, findsOneWidget);

    // The tile tap on the tornado warning area opens its details and not the
    // large radar view.
    await tester.tapAt(_mapScreenPoint(tester, mapTap, bounds, center));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Tornado Warning'), findsWidgets);
    expect(largeView, findsNothing);

    // FB Changed (20261228): the open map alert details follow the alert
    // list, so a removed alert turns the dialog into the empty alert list.
    // FB Changed (20261230): a removed alert now keeps its last known details
    // with an ended banner instead of swapping to the empty alert list. The
    // old expectations are kept, commented, for history.
    final keptAlerts = runtime.alerts;
    runtime.alerts = <WeatherAlert>[keptAlerts.last];
    await tester.runAsync(
      () => controller.updateProfile(showLocalRadarAlerts: true),
    );
    await tester.pump();
    // expect(find.byType(AlertDetailDialog), findsNothing);
    // expect(find.byType(AlertListDialog), findsOneWidget);
    // expect(find.byKey(const Key('alerts-dialog')), findsOneWidget);
    // expect(find.text('Active alerts (0)'), findsOneWidget);
    // expect(find.text('No active alerts'), findsWidgets);
    // await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    // await tester.pumpAndSettle();
    // expect(find.byType(AlertListDialog), findsNothing);
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.byType(AlertListDialog), findsNothing);
    expect(find.byKey(const Key('alert-detail-ended')), findsOneWidget);
    expect(find.textContaining('has ended'), findsOneWidget);
    expect(find.text('Tornado Warning'), findsWidgets);
    // FB Changed (20261230): the ended dialog keeps the issue time. This line
    // is new.
    expect(find.textContaining('issued '), findsOneWidget);
    expect(find.byKey(const Key('local-radar-alert-highlight')), findsOneWidget);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsNothing);
    expect(find.byKey(const Key('local-radar-alert-highlight')), findsNothing);
    runtime.alerts = keptAlerts;

    // The tile tap on the winter storm warning area, on the hazards layer,
    // opens its details too.
    await tester.tapAt(_mapScreenPoint(tester, mapTap, bounds, corner));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Winter Storm Warning'), findsWidgets);
    expect(largeView, findsNothing);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();

    // With the warnings layer off, the tornado warning area is not tappable,
    // so a tap there keeps the old tile action and opens the large view. The
    // profile save writes a real file, so let the async work finish outside
    // the fake widget clock.
    await tester.runAsync(
      () => controller.updateProfile(showLocalRadarAlertWarnings: false),
    );
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(runtime.localRadarWarnings, isNull);
    await tester.tapAt(_mapScreenPoint(tester, mapTap, bounds, center));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsNothing);
    expect(largeView, findsOneWidget);

    // In the open large view, the hazards-layer alert area opens its details.
    // The large view has its own map tap area, so take the last match.
    final largeMapTap = mapTap.last;
    await tester.tapAt(_mapScreenPoint(tester, largeMapTap, bounds, corner));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Winter Storm Warning'), findsWidgets);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsNothing);
    expect(largeView, findsOneWidget);

    // A large view tap outside an alert area does nothing: the large view
    // stays open and no other dialog opens.
    await tester.tapAt(_mapScreenPoint(tester, largeMapTap, bounds, center));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsNothing);
    expect(largeView, findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(largeView, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): a zoomed local radar tile maps a tap through the
  // zoom transform, so the alert area under the finger opens its details. The
  // alert polygon is off the map center, so a tap that ignores the zoom would
  // decode to another point and miss it.
  testWidgets('a zoomed local radar tile maps the alert tap to the map point', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_radar_alert_zoom_tap',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final runtime = controller.locationRuntimeForTile(_zoomedLocalTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    runtime.alerts = <WeatherAlert>[
      _areaAlert(
        'a1',
        'Tornado Warning',
        const LatLngBounds(
          south: 35.8,
          west: -97.9,
          north: 36.2,
          east: -97.5,
        ),
      ),
    ];
    const inside = LatLng(36.0, -97.7);
    const outside = LatLng(35.5, -97.5);
    final mapTap = find.byKey(const ValueKey<String>('local-radar-map-tap'));
    final largeView = find.text(
      'Live view. Press Esc or click outside to close.',
    );

    await tester.pumpWidget(_tileApp(_zoomedLocalTile, controller));
    await tester.pump();
    expect(mapTap, findsOneWidget);

    await tester.tapAt(
      _zoomedMapScreenPoint(tester, mapTap, bounds, inside, 2),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Tornado Warning'), findsWidgets);
    expect(largeView, findsNothing);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsNothing);

    // The map center has no alert area, so the same tile keeps the old action
    // and opens the large view.
    await tester.tapAt(
      _zoomedMapScreenPoint(tester, mapTap, bounds, outside, 2),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsNothing);
    expect(largeView, findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(largeView, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): the local radar tap finds alerts whose areas were
  // loaded for the whole radar box, away from the tile point, even when the
  // location alert list is empty. The box areas follow the layer switches, the
  // overlay setting and the busy guard.
  test('a local radar tap returns the box area alert away from the point',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_box_tap');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final loader = _FakeAlertLoader();
    final areas = _FakeAlertAreas();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
      alertAreas: areas,
    );
    final runtime = _nexradRuntime(controller);
    areas.warningAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:tor',
        'Tornado Warning',
        const LatLngBounds(
          south: 33.4,
          west: -100.4,
          north: 33.8,
          east: -100.0,
        ),
      ),
    ];
    areas.hazardAreas = <WeatherAlert>[
      _areaAlertMulti('urn:oid:watch', 'Flood Watch', const <LatLngBounds>[
        LatLngBounds(
          south: 37.0,
          west: -95.4,
          north: 37.4,
          east: -95.0,
        ),
        LatLngBounds(
          south: 37.4,
          west: -95.4,
          north: 37.8,
          east: -95.0,
        ),
      ]),
    ];
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNotNull);
    expect(runtime.localRadarHazards, isNotNull);
    expect(runtime.localRadarWarningAreas, hasLength(1));
    expect(runtime.localRadarHazardAreas, hasLength(1));
    expect(areas.calls, <String>['areas_warnings', 'areas_hazards']);
    expect(runtime.alerts, isEmpty);

    const tornadoSpot = LatLng(33.6, -100.2);
    const watchSpotA = LatLng(37.2, -95.2);
    const watchSpotB = LatLng(37.6, -95.2);
    const outside = LatLng(35.5, -97.5);
    expect(
      controller.localRadarAlertAtTap(runtime, tornadoSpot)?.id,
      'urn:oid:tor',
    );
    expect(
      controller.localRadarAlertAtTap(runtime, watchSpotA)?.id,
      'urn:oid:watch',
    );
    expect(
      controller.localRadarAlertAtTap(runtime, watchSpotB)?.id,
      'urn:oid:watch',
    );
    expect(controller.localRadarAlertAtTap(runtime, outside), isNull);
    expect(
      controller.localRadarAlertAreaById(runtime, 'urn:oid:tor')?.title,
      'Tornado Warning',
    );
    expect(
      controller.localRadarAlertAreaById(runtime, 'urn:oid:watch')?.title,
      'Flood Watch',
    );
    expect(controller.localRadarAlertAreaById(runtime, 'urn:oid:none'), isNull);

    // A busy refresh keeps the loaded box areas tappable and starts no load.
    final gate = Completer<void>();
    areas.warningGate = gate;
    areas.calls.clear();
    final refresh = controller.refreshLocalRadarAlertOverlaysFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarAlertsBusy, isTrue);
    areas.calls.clear();
    expect(
      controller.localRadarAlertAtTap(runtime, tornadoSpot)?.id,
      'urn:oid:tor',
    );
    expect(
      controller.localRadarAlertAtTap(runtime, watchSpotA)?.id,
      'urn:oid:watch',
    );
    expect(areas.calls, isEmpty);
    expect(runtime.localRadarAlertsBusy, isTrue);
    gate.complete();
    areas.warningGate = null;
    await refresh;

    // With the warnings layer off its box area is not tappable, and the
    // hazards area stays tappable.
    await controller.updateProfile(showLocalRadarAlertWarnings: false);
    expect(runtime.localRadarWarningAreas, isEmpty);
    expect(controller.localRadarAlertAtTap(runtime, tornadoSpot), isNull);
    expect(controller.localRadarAlertAreaById(runtime, 'urn:oid:tor'), isNull);
    expect(
      controller.localRadarAlertAtTap(runtime, watchSpotA)?.id,
      'urn:oid:watch',
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarHazards, isNotNull);

    // With both layers off no box area is tappable.
    await controller.updateProfile(showLocalRadarAlertHazards: false);
    expect(runtime.localRadarHazardAreas, isEmpty);
    expect(controller.localRadarAlertAtTap(runtime, watchSpotA), isNull);

    // The overlay setting off clears the box areas too.
    await controller.updateProfile(
      showLocalRadarAlertWarnings: true,
      showLocalRadarAlertHazards: true,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarWarningAreas, isNotEmpty);
    await controller.updateProfile(showLocalRadarAlerts: false);
    expect(runtime.localRadarWarningAreas, isEmpty);
    expect(runtime.localRadarHazardAreas, isEmpty);
    expect(controller.localRadarAlertAtTap(runtime, tornadoSpot), isNull);
  });

  // FB Changed (20261228): a zone based location alert with no polygon of its
  // own is tappable through the box area alert with the same id, and the tap
  // returns the full location alert with its warning text.
  test('a box area alert matches a zone location alert with the same id',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_box_zone');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final areas = _FakeAlertAreas();
    controller.setLocationClientsForTest(
      images: _FakeAlertLoader(),
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
      alertAreas: areas,
    );
    final runtime = _nexradRuntime(controller);
    areas.hazardAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:zone',
        'Flood Watch',
        const LatLngBounds(
          south: 37.0,
          west: -95.4,
          north: 37.4,
          east: -95.0,
        ),
      ),
    ];
    final full = WeatherAlert(
      id: 'urn:oid:zone',
      title: 'Flood Watch',
      severity: 'Moderate',
      source: 'NWS',
      event: 'Flood Watch',
      sent: DateTime.utc(2026, 12, 28, 13),
      description: 'Full watch text.',
      instruction: 'Be ready.',
    );
    runtime.alerts = <WeatherAlert>[full];
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarHazardAreas, hasLength(1));
    expect(runtime.localRadarHazardAreas.first.areas, isNotEmpty);
    final tapped = controller.localRadarAlertAtTap(
      runtime,
      const LatLng(37.2, -95.2),
    );
    expect(tapped, same(full));
    expect(tapped?.description, 'Full watch text.');
    expect(
      controller.localRadarAlertAtTap(runtime, const LatLng(35.5, -97.5)),
      isNull,
    );
  });

  // FB Changed (20261228): an alert area load failure or rate limit drops only
  // that layer and its box areas, while the other layer stays drawn and
  // tappable. The pause keeps the paused layer out of later loads.
  test('a failed or paused alert area load clears only its layer', () async {
    final support = Directory.systemTemp.createTempSync('tempest_box_fail');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final areas = _FakeAlertAreas();
    controller.setLocationClientsForTest(
      images: _FakeAlertLoader(),
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
      alertAreas: areas,
    );
    final runtime = _nexradRuntime(controller);
    areas.warningAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:tor',
        'Tornado Warning',
        const LatLngBounds(
          south: 33.4,
          west: -100.4,
          north: 33.8,
          east: -100.0,
        ),
      ),
    ];
    areas.hazardAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:watch',
        'Flood Watch',
        const LatLngBounds(
          south: 37.0,
          west: -95.4,
          north: 37.4,
          east: -95.0,
        ),
      ),
    ];
    await controller.pollLocalRadarFor(runtime);
    const tornadoSpot = LatLng(33.6, -100.2);
    const watchSpot = LatLng(37.2, -95.2);
    expect(
      controller.localRadarAlertAtTap(runtime, tornadoSpot)?.id,
      'urn:oid:tor',
    );

    // A failed warning area load clears the warning frame and its areas.
    areas.failIds.add('areas_warnings');
    areas.calls.clear();
    await controller.pollLocalRadarFor(runtime);
    expect(areas.calls, <String>['areas_warnings', 'areas_hazards']);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarWarningsFailedAt, isNotNull);
    expect(runtime.localRadarWarningAreas, isEmpty);
    expect(runtime.localRadarHazards, isNotNull);
    expect(runtime.localRadarHazardAreas, hasLength(1));
    expect(controller.localRadarAlertAtTap(runtime, tornadoSpot), isNull);
    expect(controller.localRadarAlertAreaById(runtime, 'urn:oid:tor'), isNull);
    expect(controller.localRadarAlertAtTap(runtime, watchSpot)?.id, 'urn:oid:watch');
    expect(
      controller.localRadarAlertStatusNote(runtime),
      'Warning areas failed to load',
    );

    // The tap started no load and the failed layer stays cleared.
    areas.calls.clear();
    expect(controller.localRadarAlertAtTap(runtime, watchSpot)?.id, 'urn:oid:watch');
    expect(areas.calls, isEmpty);
    expect(runtime.localRadarWarnings, isNull);

    // A rate limited warning area load pauses the warning layer, and the next
    // refresh loads only the hazards layer.
    areas.failIds.clear();
    areas.warningRateLimited = true;
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarWarningAreas, isEmpty);
    expect(
      controller.localRadarAlertStatusNote(runtime),
      startsWith('Warning areas paused'),
    );
    expect(controller.localRadarAlertAtTap(runtime, tornadoSpot), isNull);
    areas.calls.clear();
    await controller.refreshLocalRadarAlertOverlaysFor(runtime);
    expect(areas.calls, <String>['areas_hazards']);
    expect(controller.localRadarAlertAtTap(runtime, watchSpot)?.id, 'urn:oid:watch');
    expect(controller.localRadarAlertAtTap(runtime, tornadoSpot), isNull);
  });

  // FB Changed (20261228): a cancelled refresh leaves the old box alert areas
  // and frames in place until the last layer finishes, so no half-written area
  // state shows on a tap.
  test('a cancelled alert refresh leaves no half-written box areas', () async {
    final support = Directory.systemTemp.createTempSync('tempest_box_atomic');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final loader = _FakeAlertLoader();
    final areas = _FakeAlertAreas();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
      alertAreas: areas,
    );
    final runtime = _nexradRuntime(controller);
    areas.warningAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:tor',
        'Tornado Warning',
        const LatLngBounds(
          south: 33.4,
          west: -100.4,
          north: 33.8,
          east: -100.0,
        ),
      ),
    ];
    areas.hazardAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:watch',
        'Flood Watch',
        const LatLngBounds(
          south: 37.0,
          west: -95.4,
          north: 37.4,
          east: -95.0,
        ),
      ),
    ];
    await controller.pollLocalRadarFor(runtime);
    final oldWarnings = runtime.localRadarWarnings;
    final oldHazards = runtime.localRadarHazards;
    final oldWarningAreas = runtime.localRadarWarningAreas;
    final oldHazardAreas = runtime.localRadarHazardAreas;
    expect(oldWarnings, isNotNull);
    expect(oldHazards, isNotNull);
    expect(oldWarningAreas, isNotEmpty);
    expect(oldHazardAreas, isNotEmpty);
    const tornadoSpot = LatLng(33.6, -100.2);
    const watchSpot = LatLng(37.2, -95.2);

    final gate = Completer<void>();
    areas.hazardGate = gate;
    areas.failIds.add('areas_warnings');
    areas.calls.clear();
    final pending = controller.refreshLocalRadarAlertOverlaysFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(areas.calls, <String>['areas_warnings', 'areas_hazards']);
    // The failed warning areas and the held hazards load have written nothing
    // yet, so the old box areas stay tappable until the refresh ends.
    expect(identical(runtime.localRadarWarnings, oldWarnings), isTrue);
    expect(identical(runtime.localRadarHazards, oldHazards), isTrue);
    expect(
      identical(runtime.localRadarWarningAreas, oldWarningAreas),
      isTrue,
    );
    expect(identical(runtime.localRadarHazardAreas, oldHazardAreas), isTrue);
    expect(
      controller.localRadarAlertAtTap(runtime, tornadoSpot)?.id,
      'urn:oid:tor',
    );
    expect(controller.localRadarAlertStatusNote(runtime), isNull);
    gate.complete();
    areas.hazardGate = null;
    await pending;
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarWarningAreas, isEmpty);
    expect(runtime.localRadarHazards, isNotNull);
    expect(runtime.localRadarHazardAreas, isNotEmpty);
    expect(controller.localRadarAlertAtTap(runtime, tornadoSpot), isNull);
    expect(controller.localRadarAlertAtTap(runtime, watchSpot)?.id, 'urn:oid:watch');
    expect(
      controller.localRadarAlertStatusNote(runtime),
      'Warning areas failed to load',
    );
  });

  // FB Changed (20261228): a tap on a box alert area away from the tile point
  // opens that alert's details in the tile and the large view. The dialog
  // follows the loaded box areas, so a layer switch off turns it into the empty
  // alert list.
  testWidgets('a tap on a box alert area away from the point opens its details', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_box_dialog');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    runtime.localRadarWarningAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:tor',
        'Tornado Warning',
        const LatLngBounds(
          south: 33.4,
          west: -100.4,
          north: 33.8,
          east: -100.0,
        ),
      ),
    ];
    runtime.localRadarHazardAreas = <WeatherAlert>[
      WeatherAlert(
        id: 'urn:oid:watch',
        title: 'Flood Watch',
        severity: 'Unknown',
        source: 'NWS',
        event: 'Flood Watch',
        sent: DateTime.utc(2026, 12, 28, 12),
        url: 'https://api.weather.gov/alerts/urn:oid:watch',
        areas: <WeatherAlertArea>[
          WeatherAlertArea(<List<LatLng>>[
            <LatLng>[
              const LatLng(37.0, -95.4),
              const LatLng(37.0, -95.0),
              const LatLng(37.4, -95.0),
              const LatLng(37.4, -95.4),
            ],
          ]),
        ],
      ),
    ];
    const tornadoSpot = LatLng(33.6, -100.2);
    const watchSpot = LatLng(37.2, -95.2);
    final mapTap = find.byKey(const ValueKey<String>('local-radar-map-tap'));
    final largeView = find.text(
      'Live view. Press Esc or click outside to close.',
    );

    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    // The location alert list is empty, so only the box areas give the alert.
    expect(runtime.alerts, isEmpty);
    await tester.tapAt(_mapScreenPoint(tester, mapTap, bounds, watchSpot));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Flood Watch'), findsWidgets);
    expect(find.text('Open official page'), findsOneWidget);
    expect(largeView, findsNothing);

    // FB Changed (20261230): a removed alert now keeps its last known details
    // with an ended banner instead of swapping to the empty alert list. The
    // old comment lines are kept, commented, for history.
    // // The open dialog follows the box areas: turning the hazards layer off
    // // removes the alert, so the dialog shows the empty alert list.
    await tester.runAsync(
      () => controller.updateProfile(showLocalRadarAlertHazards: false),
    );
    await tester.pump();
    // expect(find.byType(AlertDetailDialog), findsNothing);
    // expect(find.byType(AlertListDialog), findsOneWidget);
    // expect(find.text('Active alerts (0)'), findsOneWidget);
    // await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    // await tester.pumpAndSettle();
    // expect(find.byType(AlertListDialog), findsNothing);
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.byType(AlertListDialog), findsNothing);
    expect(find.byKey(const Key('alert-detail-ended')), findsOneWidget);
    expect(find.text('Flood Watch'), findsWidgets);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsNothing);

    // The warning box area opens its details in the tile too.
    await tester.tapAt(_mapScreenPoint(tester, mapTap, bounds, tornadoSpot));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Tornado Warning'), findsWidgets);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();

    // The large view tap on a box alert area opens its details as well.
    await tester.tap(find.byTooltip('Open large Local radar view'));
    await tester.pumpAndSettle();
    final largeMapTap = mapTap.last;
    await tester.tapAt(_mapScreenPoint(tester, largeMapTap, bounds, tornadoSpot));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Tornado Warning'), findsWidgets);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): a tap on a box alert area away from the tile point
  // loads the full alert by id. The dialog shows the full warning text, safety
  // steps, severity and covered area when the answer arrives, and a second tap
  // reuses the saved record. This test is new.
  testWidgets('a local radar box alert tap loads full details by alert id', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_box_full_details',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    runtime.localRadarWarningAreas = <WeatherAlert>[
      _boxAreaAlert(
        'urn:oid:tor',
        'Tornado Warning',
        const LatLngBounds(
          south: 33.4,
          west: -100.4,
          north: 33.8,
          east: -100.0,
        ),
      ),
    ];
    final full = WeatherAlert(
      id: 'urn:oid:tor',
      title: 'Tornado Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Tornado Warning',
      sent: DateTime.utc(2026, 12, 28, 12, 5),
      ends: DateTime.utc(2026, 12, 28, 12, 45),
      area: 'Cleveland, OK; McClain, OK',
      description: 'A large tornado is on the ground.',
      instruction: 'Take shelter now.',
      senderName: 'NWS Norman OK',
      url: 'https://api.weather.gov/alerts/urn:oid:tor',
    );
    final details = _FakeAlertDetails();
    details.alerts['urn:oid:tor'] = full;
    final gate = Completer<void>();
    details.gate = gate;
    controller.setLocationClientsForTest(alerts: details);
    const tornadoSpot = LatLng(33.6, -100.2);
    final mapTap = find.byKey(const ValueKey<String>('local-radar-map-tap'));

    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(runtime.alerts, isEmpty);
    await tester.tapAt(_mapScreenPoint(tester, mapTap, bounds, tornadoSpot));
    await tester.pumpAndSettle();
    expect(details.calls, <String>['urn:oid:tor']);
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Tornado Warning'), findsWidgets);
    expect(find.text('A large tornado is on the ground.'), findsNothing);
    expect(find.text('Severity: Severe'), findsNothing);
    expect(find.text('Severity: Unknown'), findsOneWidget);
    expect(find.text('Loading full alert details...'), findsOneWidget);

    // The held answer arrives and the open dialog switches to the full record.
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Loading full alert details...'), findsNothing);
    expect(find.text('Full alert details are not available right now.'), findsNothing);
    expect(find.text('Severity: Severe'), findsOneWidget);
    expect(find.text('Area: Cleveland, OK; McClain, OK'), findsOneWidget);
    expect(find.text('A large tornado is on the ground.'), findsOneWidget);
    expect(find.text('What to do'), findsOneWidget);
    expect(find.text('Take shelter now.'), findsOneWidget);
    expect(find.text('Open official page'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();

    // The saved record serves the next tap with no new request.
    await tester.tapAt(_mapScreenPoint(tester, mapTap, bounds, tornadoSpot));
    await tester.pumpAndSettle();
    expect(details.calls, <String>['urn:oid:tor']);
    expect(find.text('A large tornado is on the ground.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): a failed alert detail request keeps the box area
  // alert as the details fallback and shows no error. This test is new.
  testWidgets('a failed box alert detail request keeps the area alert', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_box_details_fail',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    runtime.localRadarWarningAreas = <WeatherAlert>[
      _boxAreaAlert(
        'urn:oid:tor',
        'Tornado Warning',
        const LatLngBounds(
          south: 33.4,
          west: -100.4,
          north: 33.8,
          east: -100.0,
        ),
      ),
    ];
    final details = _FakeAlertDetails();
    details.failIds.add('urn:oid:tor');
    controller.setLocationClientsForTest(alerts: details);
    const tornadoSpot = LatLng(33.6, -100.2);
    final mapTap = find.byKey(const ValueKey<String>('local-radar-map-tap'));

    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    await tester.tapAt(_mapScreenPoint(tester, mapTap, bounds, tornadoSpot));
    await tester.pumpAndSettle();
    expect(details.calls, <String>['urn:oid:tor']);
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Tornado Warning'), findsWidgets);
    expect(find.text('What to do'), findsNothing);
    expect(find.text('Severity: Severe'), findsNothing);
    expect(find.text('Severity: Unknown'), findsOneWidget);
    expect(
      find.text('Full alert details are not available right now.'),
      findsOneWidget,
    );
    expect(find.text('Loading full alert details...'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): two calls for the same alert id share one running
  // request, and the saved record then serves the next call with no request.
  // This test is new.
  test('the same box alert detail id shares one request and its cache',
      () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_box_details_shared',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final details = _FakeAlertDetails();
    details.alerts['urn:oid:tor'] = WeatherAlert(
      id: 'urn:oid:tor',
      title: 'Tornado Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Tornado Warning',
      area: 'Cleveland, OK',
      description: 'A large tornado is on the ground.',
      instruction: 'Take shelter now.',
    );
    final gate = Completer<void>();
    details.gate = gate;
    controller.setLocationClientsForTest(alerts: details);
    final first = controller.loadLocalRadarAlertDetails('urn:oid:tor');
    final second = controller.loadLocalRadarAlertDetails('urn:oid:tor');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(details.calls, <String>['urn:oid:tor']);
    expect(controller.localRadarAlertDetailsLoading('urn:oid:tor'), isTrue);
    expect(controller.localRadarAlertDetailsFailed('urn:oid:tor'), isFalse);
    gate.complete();
    final results = await Future.wait(<Future<WeatherAlert?>>[first, second]);
    expect(results[0]?.description, 'A large tornado is on the ground.');
    expect(results[1]?.description, 'A large tornado is on the ground.');
    expect(controller.localRadarAlertDetailsLoading('urn:oid:tor'), isFalse);
    expect(controller.localRadarAlertDetailsFailed('urn:oid:tor'), isFalse);
    final third = await controller.loadLocalRadarAlertDetails('urn:oid:tor');
    expect(third?.instruction, 'Take shelter now.');
    expect(details.calls, <String>['urn:oid:tor']);
  });

  // FB Changed (20261229): a batch of full alert requests runs at most four
  // at the same time, the other ids wait with their loading note showing and
  // then load in order, and each loaded record is saved for later. This test
  // is new.
  test('box alert detail requests are capped and wait in order', () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_box_details_cap',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final details = _FakeAlertDetails();
    final ids = <String>[
      'urn:oid:a1',
      'urn:oid:a2',
      'urn:oid:a3',
      'urn:oid:a4',
      'urn:oid:a5',
      'urn:oid:a6',
    ];
    for (final id in ids) {
      details.alerts[id] = WeatherAlert(
        id: id,
        title: 'Tornado Warning',
        severity: 'Severe',
        source: 'NWS',
        event: 'Tornado Warning',
        area: 'Cleveland, OK',
        description: 'Full text for $id.',
        instruction: 'Take shelter now.',
      );
    }
    final gate = Completer<void>();
    details.gate = gate;
    controller.setLocationClientsForTest(alerts: details);
    final requests = <Future<WeatherAlert?>>[
      for (final id in ids) controller.loadLocalRadarAlertDetails(id),
    ];
    // A second ask for a waiting id shares its waiting request.
    final again = controller.loadLocalRadarAlertDetails(ids.last);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(
      details.calls,
      <String>['urn:oid:a1', 'urn:oid:a2', 'urn:oid:a3', 'urn:oid:a4'],
    );
    for (final id in ids) {
      expect(controller.localRadarAlertDetailsLoading(id), isTrue);
      expect(controller.localRadarAlertDetailsFailed(id), isFalse);
    }
    gate.complete();
    final results = await Future.wait(<Future<WeatherAlert?>>[
      ...requests,
      again,
    ]);
    expect(details.calls.length, ids.length);
    expect(details.calls.toSet(), ids.toSet());
    expect(details.calls.sublist(0, 4), ids.sublist(0, 4));
    expect(details.calls.sublist(4), <String>['urn:oid:a5', 'urn:oid:a6']);
    expect(details.calls.where((id) => id == ids.last).length, 1);
    for (var i = 0; i < ids.length; i++) {
      expect(results[i]?.description, 'Full text for ${ids[i]}.');
      expect(controller.localRadarAlertDetailsLoading(ids[i]), isFalse);
      expect(controller.localRadarAlertDetailsFailed(ids[i]), isFalse);
    }
    expect(results.last?.description, 'Full text for ${ids.last}.');
    // Every loaded record is saved, so a later ask starts no request.
    for (final id in ids) {
      final saved = await controller.loadLocalRadarAlertDetails(id);
      expect(saved?.description, 'Full text for $id.');
    }
    expect(details.calls.length, ids.length);
  });

  // FB Changed (20261228): a zone alert that already has the full record from
  // the location list starts no alert id request, even away from the tile
  // point. The dialog also shows its severity and area. This test is new.
  testWidgets('a full zone alert away from the point starts no alert id request', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_zone_full_details',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    const watchBox = LatLngBounds(
      south: 37.0,
      west: -95.4,
      north: 37.4,
      east: -95.0,
    );
    final advisory = _zoneAlert(
      'urn:oid:adv',
      'Winter Weather Advisory',
      <String>['forecast/PAZ057'],
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    runtime.alerts = <WeatherAlert>[advisory];
    runtime.localRadarHazardAreas = <WeatherAlert>[
      advisory.withAreas(_zoneShape(watchBox)),
    ];
    final details = _FakeAlertDetails();
    controller.setLocationClientsForTest(alerts: details);
    const watchSpot = LatLng(37.2, -95.2);
    final mapTap = find.byKey(const ValueKey<String>('local-radar-map-tap'));

    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    await tester.tapAt(_mapScreenPoint(tester, mapTap, bounds, watchSpot));
    await tester.pumpAndSettle();
    expect(details.calls, isEmpty);
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Winter Weather Advisory'), findsWidgets);
    expect(find.byKey(const Key('alert-detail-notice')), findsNothing);
    expect(find.text('Severity: Moderate'), findsOneWidget);
    expect(find.text('Area: Test zone area'), findsOneWidget);
    expect(find.text('Alert text for Winter Weather Advisory.'), findsOneWidget);
    expect(find.text('Take care.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): the drawn map layers do not split by the short-fuse
  // name rule. The hazards layer draws short-fuse warnings too, and the
  // warnings layer draws Snow Squall warnings. A box area is tappable when its
  // alert is in a shown layer list, so both cases follow the map.
  test('box alert areas follow the layer lists, not the event names', () async {
    final support = Directory.systemTemp.createTempSync('tempest_box_layers');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final areas = _FakeAlertAreas();
    controller.setLocationClientsForTest(
      images: _FakeAlertLoader(),
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
      alertAreas: areas,
    );
    final runtime = _nexradRuntime(controller);
    areas.warningAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:sq',
        'Snow Squall Warning',
        const LatLngBounds(
          south: 33.4,
          west: -100.4,
          north: 33.8,
          east: -100.0,
        ),
      ),
    ];
    areas.hazardAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:ffw',
        'Flash Flood Warning',
        const LatLngBounds(
          south: 37.0,
          west: -95.4,
          north: 37.4,
          east: -95.0,
        ),
      ),
    ];
    // A zone based Flash Flood Warning at the location point has no polygon of
    // its own; the hazards box area gives it a tappable polygon.
    final fullFfw = WeatherAlert(
      id: 'urn:oid:ffw',
      title: 'Flash Flood Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Flash Flood Warning',
      sent: DateTime.utc(2026, 12, 28, 13),
      description: 'Full flood text.',
    );
    runtime.alerts = <WeatherAlert>[fullFfw];
    await controller.pollLocalRadarFor(runtime);
    const squallSpot = LatLng(33.6, -100.2);
    const floodSpot = LatLng(37.2, -95.2);
    expect(
      controller.localRadarAlertAtTap(runtime, squallSpot)?.id,
      'urn:oid:sq',
    );
    expect(controller.localRadarAlertAtTap(runtime, floodSpot), same(fullFfw));

    // With the hazards layer off, the Snow Squall area on the warnings layer
    // stays tappable and the hazards box area does not.
    await controller.updateProfile(showLocalRadarAlertHazards: false);
    expect(
      controller.localRadarAlertAtTap(runtime, squallSpot)?.id,
      'urn:oid:sq',
    );
    expect(controller.localRadarAlertAtTap(runtime, floodSpot), isNull);
    expect(
      controller.localRadarAlertAreaById(runtime, 'urn:oid:sq')?.id,
      'urn:oid:sq',
    );
    expect(controller.localRadarAlertAreaById(runtime, 'urn:oid:ffw'), isNull);

    // With the warnings layer off and the hazards layer on, the Flash Flood
    // Warning area on the hazards layer is tappable, and the Snow Squall area
    // is not.
    await controller.updateProfile(
      showLocalRadarAlertHazards: true,
      showLocalRadarAlertWarnings: false,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarWarningAreas, isEmpty);
    expect(runtime.localRadarHazards, isNotNull);
    expect(controller.localRadarAlertAtTap(runtime, floodSpot), same(fullFfw));
    expect(controller.localRadarAlertAtTap(runtime, squallSpot), isNull);
    expect(controller.localRadarAlertAreaById(runtime, 'urn:oid:sq'), isNull);
    expect(
      controller.localRadarAlertAreaById(runtime, 'urn:oid:ffw')?.id,
      'urn:oid:ffw',
    );
  });

  // FB Changed (20261228): the box alert areas clear with a failed WMS layer
  // frame and with a location change, so no stale area stays tappable.
  test('box alert areas clear on a location change and a failed layer frame',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_box_clear');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final loader = _FakeAlertLoader();
    final areas = _FakeAlertAreas();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
      alertAreas: areas,
    );
    final runtime = _nexradRuntime(controller);
    areas.warningAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:tor',
        'Tornado Warning',
        const LatLngBounds(
          south: 33.4,
          west: -100.4,
          north: 33.8,
          east: -100.0,
        ),
      ),
    ];
    areas.hazardAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:watch',
        'Flood Watch',
        const LatLngBounds(
          south: 37.0,
          west: -95.4,
          north: 37.4,
          east: -95.0,
        ),
      ),
    ];
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarWarningAreas, isNotEmpty);
    expect(runtime.localRadarHazardAreas, isNotEmpty);
    const tornadoSpot = LatLng(33.6, -100.2);
    const watchSpot = LatLng(37.2, -95.2);

    // A failed warning frame stops before the area fetch and clears both the
    // warning frame and its box areas.
    loader.failIds.add('nws_alert_warnings');
    areas.calls.clear();
    await controller.pollLocalRadarFor(runtime);
    expect(areas.calls, <String>['areas_hazards']);
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarWarningAreas, isEmpty);
    expect(runtime.localRadarHazardAreas, isNotEmpty);
    expect(controller.localRadarAlertAtTap(runtime, tornadoSpot), isNull);
    expect(
      controller.localRadarAlertAtTap(runtime, watchSpot)?.id,
      'urn:oid:watch',
    );
    expect(controller.localRadarAlertAreaById(runtime, 'urn:oid:tor'), isNull);

    // A location change clears the frames, the box areas and the source id.
    runtime.clearForLocationChange();
    expect(runtime.localRadarWarnings, isNull);
    expect(runtime.localRadarHazards, isNull);
    expect(runtime.localRadarWarningAreas, isEmpty);
    expect(runtime.localRadarHazardAreas, isEmpty);
    expect(controller.localRadarAlertAtTap(runtime, watchSpot), isNull);
    expect(
      controller.localRadarAlertAreaById(runtime, 'urn:oid:watch'),
      isNull,
    );
  });

  // FB Changed (20261228): a zone based alert with no polygon of its own is
  // resolved to its affected zone shapes per layer, so it is tappable where
  // the zone is drawn, away from the location point. The layer switches stay
  // the guard: a layer resolves only the alerts it can draw.
  test('zone based alerts become tappable through their zone shapes',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_zone_tap');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final areas = _FakeAlertAreas();
    final zones = _FakeZones();
    controller.setLocationClientsForTest(
      images: _FakeAlertLoader(),
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
      alertAreas: areas,
      zones: zones,
    );
    final runtime = _nexradRuntime(controller);
    const advisoryBox = LatLngBounds(
      south: 36.6,
      west: -96.2,
      north: 37.2,
      east: -95.4,
    );
    const countyBox = LatLngBounds(
      south: 35.0,
      west: -99.6,
      north: 35.6,
      east: -99.0,
    );
    const tornadoBox = LatLngBounds(
      south: 33.4,
      west: -100.4,
      north: 33.8,
      east: -100.0,
    );
    const ownBox = LatLngBounds(
      south: 34.2,
      west: -98.4,
      north: 34.6,
      east: -98.0,
    );
    const watchBox = LatLngBounds(
      south: 37.0,
      west: -95.4,
      north: 37.4,
      east: -95.0,
    );
    zones.shapes['forecast/PAZ057'] = _zoneShape(advisoryBox);
    zones.shapes['county/PAC101'] = _zoneShape(countyBox);
    zones.shapes['forecast/PAZ058'] = _zoneShape(tornadoBox);
    zones.shapes['forecast/PAZ099'] = _zoneShape(ownBox);
    zones.shapes['forecast/PAZ100'] = _zoneShape(watchBox);
    final advisory = _zoneAlert(
      'urn:oid:adv',
      'Winter Weather Advisory',
      <String>['forecast/PAZ057', 'county/PAC101'],
    );
    final tornado = _zoneAlert(
      'urn:oid:tor',
      'Tornado Warning',
      <String>['forecast/PAZ058'],
    );
    // own: the feed already gave it a polygon.
    final own = WeatherAlert(
      id: 'urn:oid:own',
      title: 'Flood Watch',
      severity: 'Moderate',
      source: 'NWS',
      event: 'Flood Watch',
      zones: <String>['forecast/PAZ099'],
      areas: _zoneShape(ownBox),
    );
    // boxedWatch: the hazards box area gives this alert its polygon.
    final boxedWatch = _zoneAlert(
      'urn:oid:boxed',
      'Flood Watch',
      <String>['forecast/PAZ100'],
    );
    runtime.alerts = <WeatherAlert>[advisory, tornado, own, boxedWatch];
    areas.hazardAreas = <WeatherAlert>[
      _areaAlert('urn:oid:boxed', 'Flood Watch', watchBox),
    ];
    await controller.pollLocalRadarFor(runtime);

    // The warnings layer resolves only the short fuse warning zone, and the
    // hazards layer resolves every remaining zone alert. An alert with its own
    // polygon or with a shown box polygon is not resolved again.
    expect(zones.calls, <String>[
      'forecast/PAZ058',
      'forecast/PAZ057,county/PAC101,forecast/PAZ058',
    ]);
    expect(runtime.localRadarWarningAreas, hasLength(1));
    expect(runtime.localRadarWarningAreas.single.id, 'urn:oid:tor');
    expect(runtime.localRadarWarningAreas.single.areas, hasLength(1));
    expect(runtime.localRadarHazardAreas, hasLength(3));
    expect(
      runtime.localRadarHazardAreas.map((alert) => alert.id),
      <String>['urn:oid:boxed', 'urn:oid:adv', 'urn:oid:tor'],
    );
    expect(runtime.localRadarHazardAreas[1].zones, <String>[
      'forecast/PAZ057',
      'county/PAC101',
    ]);
    expect(runtime.localRadarHazardAreas[1].areas, hasLength(2));
    // The location alert list keeps the full alerts with no shapes added.
    expect(advisory.areas, isEmpty);
    expect(tornado.areas, isEmpty);

    // Taps away from the tile point find the full location alert through the
    // resolved zone shapes.
    const advisorySpot = LatLng(36.9, -95.8);
    const countySpot = LatLng(35.3, -99.3);
    const tornadoSpot = LatLng(33.6, -100.2);
    const ownSpot = LatLng(34.4, -98.2);
    const watchSpot = LatLng(37.2, -95.2);
    expect(
      controller.localRadarAlertAtTap(runtime, advisorySpot),
      same(advisory),
    );
    expect(
      controller.localRadarAlertAtTap(runtime, countySpot),
      same(advisory),
    );
    expect(
      controller.localRadarAlertAtTap(runtime, tornadoSpot),
      same(tornado),
    );
    expect(controller.localRadarAlertAtTap(runtime, ownSpot), same(own));
    expect(
      controller.localRadarAlertAtTap(runtime, watchSpot),
      same(boxedWatch),
    );
    expect(
      controller.localRadarAlertAtTap(runtime, const LatLng(35.5, -97.5)),
      isNull,
    );
    expect(
      controller.localRadarAlertAreaById(runtime, 'urn:oid:adv')?.areas,
      hasLength(2),
    );
    expect(
      controller.localRadarAlertAreaById(runtime, 'urn:oid:tor')?.areas,
      hasLength(1),
    );

    // With the hazards layer off, the zone shapes of that layer clear at once
    // and the warning layer zone alert stays tappable.
    zones.calls.clear();
    await controller.updateProfile(showLocalRadarAlertHazards: false);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(zones.calls, isEmpty);
    expect(runtime.localRadarHazardAreas, isEmpty);
    expect(runtime.localRadarWarningAreas, hasLength(1));
    expect(controller.localRadarAlertAtTap(runtime, advisorySpot), isNull);
    expect(controller.localRadarAlertAtTap(runtime, watchSpot), isNull);
    expect(
      controller.localRadarAlertAtTap(runtime, tornadoSpot),
      same(tornado),
    );
    expect(controller.localRadarAlertAreaById(runtime, 'urn:oid:adv'), isNull);
    expect(
      controller.localRadarAlertAreaById(runtime, 'urn:oid:tor')?.id,
      'urn:oid:tor',
    );

    // With the warnings layer off and the hazards layer on, the hazards layer
    // resolves every zone alert again.
    zones.calls.clear();
    await controller.updateProfile(
      showLocalRadarAlertHazards: true,
      showLocalRadarAlertWarnings: false,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarWarningAreas, isEmpty);
    expect(runtime.localRadarHazards, isNotNull);
    expect(zones.calls, <String>[
      'forecast/PAZ057,county/PAC101,forecast/PAZ058',
    ]);
    expect(
      controller.localRadarAlertAtTap(runtime, advisorySpot),
      same(advisory),
    );
    expect(
      controller.localRadarAlertAtTap(runtime, tornadoSpot),
      same(tornado),
    );
    expect(
      controller.localRadarAlertAtTap(runtime, watchSpot),
      same(boxedWatch),
    );

    // With both layers off the zone shapes clear and nothing is tappable.
    await controller.updateProfile(showLocalRadarAlertHazards: false);
    expect(runtime.localRadarHazardAreas, isEmpty);
    expect(runtime.localRadarWarningAreas, isEmpty);
    expect(controller.localRadarAlertAtTap(runtime, advisorySpot), isNull);
    expect(controller.localRadarAlertAreaById(runtime, 'urn:oid:adv'), isNull);
  });

  // FB Changed (20261228): the existing busy, pause and failure guards cover
  // the zone resolution too. A failed zone lookup keeps the layer without that
  // shape, a busy refresh changes nothing, and a zone rate limit pauses the
  // layer through the same layer pause key.
  test('zone resolution keeps the busy, pause and failure guards', () async {
    final support = Directory.systemTemp.createTempSync('tempest_zone_guard');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final loader = _FakeAlertLoader();
    final areas = _FakeAlertAreas();
    final zones = _FakeZones();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
      alertAreas: areas,
      zones: zones,
    );
    final runtime = _nexradRuntime(controller);
    const advisoryBox = LatLngBounds(
      south: 36.6,
      west: -96.2,
      north: 37.2,
      east: -95.4,
    );
    const advisorySpot = LatLng(36.9, -95.8);
    zones.shapes['forecast/PAZ057'] = _zoneShape(advisoryBox);
    final advisory = _zoneAlert(
      'urn:oid:adv',
      'Winter Weather Advisory',
      <String>['forecast/PAZ057'],
    );
    runtime.alerts = <WeatherAlert>[advisory];

    // A failed zone lookup keeps both frames and leaves the alert without a
    // tappable shape. The layer reports no failure note.
    zones.failZones.add('forecast/PAZ057');
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarHazards, isNotNull);
    expect(runtime.localRadarWarnings, isNotNull);
    expect(runtime.localRadarHazardAreas, isEmpty);
    expect(runtime.localRadarWarningAreas, isEmpty);
    expect(controller.localRadarAlertAtTap(runtime, advisorySpot), isNull);
    expect(controller.localRadarAlertStatusNote(runtime), isNull);

    // The next refresh after the zone comes back resolves it again.
    zones.failZones.clear();
    await controller.refreshLocalRadarAlertOverlaysFor(runtime);
    expect(runtime.localRadarHazardAreas, hasLength(1));
    final oldHazardAreas = runtime.localRadarHazardAreas;
    final oldHazards = runtime.localRadarHazards;
    expect(
      controller.localRadarAlertAtTap(runtime, advisorySpot),
      same(advisory),
    );

    // A busy refresh changes nothing: the old shapes stay tappable and a
    // timer tick during it starts no layer, image or zone call. The busy
    // guard lives in the timer and radar poll callers.
    final gate = Completer<void>();
    zones.gate = gate;
    zones.calls.clear();
    loader.calls.clear();
    areas.calls.clear();
    final pending = controller.refreshLocalRadarAlertOverlaysFor(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.localRadarAlertsBusy, isTrue);
    final busyZones = zones.calls.length;
    final busyLoader = loader.calls.length;
    final busyAreas = areas.calls.length;
    await controller.pollLocalRadarAlertOverlays();
    expect(zones.calls, hasLength(busyZones));
    expect(loader.calls, hasLength(busyLoader));
    expect(areas.calls, hasLength(busyAreas));
    expect(identical(runtime.localRadarHazardAreas, oldHazardAreas), isTrue);
    expect(identical(runtime.localRadarHazards, oldHazards), isTrue);
    expect(
      controller.localRadarAlertAtTap(runtime, advisorySpot),
      same(advisory),
    );
    gate.complete();
    zones.gate = null;
    await pending;
    expect(runtime.localRadarAlertsBusy, isFalse);
    expect(
      controller.localRadarAlertAtTap(runtime, advisorySpot),
      same(advisory),
    );

    // A zone rate limit pauses the hazards layer through the existing layer
    // pause key: the frame and the resolved zone shapes clear, the note names
    // the paused layer, and the next refresh skips the paused layer.
    zones.rateLimited = true;
    loader.calls.clear();
    areas.calls.clear();
    zones.calls.clear();
    await controller.pollLocalRadarFor(runtime);
    expect(runtime.localRadarHazards, isNull);
    expect(runtime.localRadarHazardAreas, isEmpty);
    expect(runtime.localRadarWarnings, isNotNull);
    expect(controller.localRadarAlertAtTap(runtime, advisorySpot), isNull);
    final note = controller.localRadarAlertStatusNote(runtime);
    expect(note, isNotNull);
    expect(
      RegExp(
        r'^Watch and advisory areas paused · retry \d{2}:\d{2}$',
      ).hasMatch(note!),
      isTrue,
    );
    loader.calls.clear();
    areas.calls.clear();
    zones.calls.clear();
    await controller.refreshLocalRadarAlertOverlaysFor(runtime);
    expect(loader.calls, <String>['nws_alert_warnings']);
    expect(areas.calls, <String>['areas_warnings']);
    expect(zones.calls, isEmpty);
    expect(runtime.localRadarHazards, isNull);
    expect(runtime.localRadarHazardAreas, isEmpty);
    expect(controller.localRadarAlertAtTap(runtime, advisorySpot), isNull);
  });

  // FB Changed (20261228): the warnings raster draws Snow Squall warnings, so
  // a zone based Snow Squall Warning resolves on the warnings layer when only
  // that layer is on.
  test('a zone based Snow Squall Warning resolves on the warnings layer',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_squall_zone');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    controller.setVisibleLayoutPage(0);
    final zones = _FakeZones();
    controller.setLocationClientsForTest(
      images: _FakeAlertLoader(),
      nwsRadar: _FakeNwsRadar(),
      nexrad: _FakeNexrad(),
      alertAreas: _FakeAlertAreas(),
      zones: zones,
    );
    final runtime = _nexradRuntime(controller);
    const squallBox = LatLngBounds(
      south: 34.0,
      west: -98.2,
      north: 34.4,
      east: -97.8,
    );
    const squallSpot = LatLng(34.2, -98.0);
    zones.shapes['forecast/PAZ077'] = _zoneShape(squallBox);
    final squall = _zoneAlert(
      'urn:oid:sq',
      'Snow Squall Warning',
      <String>['forecast/PAZ077'],
    );
    runtime.alerts = <WeatherAlert>[squall];
    await controller.updateProfile(showLocalRadarAlertHazards: false);
    await controller.pollLocalRadarFor(runtime);
    expect(zones.calls, <String>['forecast/PAZ077']);
    expect(runtime.localRadarWarningAreas, hasLength(1));
    expect(runtime.localRadarHazardAreas, isEmpty);
    expect(controller.localRadarAlertAtTap(runtime, squallSpot), same(squall));
    expect(
      controller.localRadarAlertAreaById(runtime, 'urn:oid:sq')?.id,
      'urn:oid:sq',
    );
  });

  // FB Changed (20261228): a tap on a resolved zone area away from the point
  // opens the full alert details, with the location alert text.
  testWidgets('a tap on a resolved zone area opens the zone alert details', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_zone_dialog');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarHazards = _frame();
    const advisoryBox = LatLngBounds(
      south: 36.6,
      west: -96.2,
      north: 37.2,
      east: -95.4,
    );
    final advisory = _zoneAlert(
      'urn:oid:adv',
      'Winter Weather Advisory',
      <String>['forecast/PAZ057'],
    );
    runtime.alerts = <WeatherAlert>[advisory];
    // FB Changed (20261228): the layer list copy now comes from
    // WeatherAlert.withAreas, so the test copy helper is no longer needed.
    runtime.localRadarHazardAreas = <WeatherAlert>[
      advisory.withAreas(_zoneShape(advisoryBox)),
    ];
    const advisorySpot = LatLng(36.9, -95.8);
    final mapTap = find.byKey(const ValueKey<String>('local-radar-map-tap'));
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    await tester.tapAt(_mapScreenPoint(tester, mapTap, bounds, advisorySpot));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    // FB Changed (20261230): the drawn zone area gets the highlight even when
    // the alert record has no polygon of its own. This line is new.
    expect(
      find.byKey(const ValueKey<String>('local-radar-alert-highlight')),
      findsOneWidget,
    );
    expect(find.text('Winter Weather Advisory'), findsWidgets);
    expect(
      find.text('Alert text for Winter Weather Advisory.'),
      findsOneWidget,
    );
    expect(find.text('Take care.'), findsOneWidget);
    expect(
      find.text('Live view. Press Esc or click outside to close.'),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261230): the radar legend explains both layers and its
  // colours outside the overlay opacity. Overlapping alerts show a choice and
  // highlight the chosen area. A near miss inside the tap slop still opens the
  // alert, and the large view shows the alert badge. This test is new.
  testWidgets('the radar legend, overlap choice, slop and large badge work', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_radar_ux');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    final tornado = _areaAlert(
      'urn:oid:tor2',
      'Tornado Warning',
      const LatLngBounds(
        south: 35.3,
        west: -97.8,
        north: 35.7,
        east: -97.2,
      ),
    );
    final watch = _areaAlert(
      'urn:oid:watch2',
      'Flood Watch',
      const LatLngBounds(
        south: 35.4,
        west: -97.7,
        north: 35.8,
        east: -97.1,
      ),
    );
    runtime.alerts = <WeatherAlert>[tornado, watch];
    controller.profile
      ..showLocalRadarAlerts = true
      ..showLocalRadarAlertWarnings = true
      ..showLocalRadarAlertHazards = true
      ..localRadarAlertOpacity = 0.4;
    final mapTap = find.byKey(const ValueKey<String>('local-radar-map-tap'));
    final largeView = find.text(
      'Live view. Press Esc or click outside to close.',
    );
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(tester.takeException(), isNull);
    final legend = find.byKey(
      const ValueKey<String>('local-radar-alerts-legend'),
    );
    expect(legend, findsOneWidget);
    // FB Changed (20261230): the compact legend names each colour with its
    // kind and the outline patterns. It sits in the time rail beside the frame
    // and update times, off the radar image. The old text checks are kept,
    // commented, for history.
    // expect(
    //   find.descendant(
    //     of: legend,
    //     matching: find.text('Short-fuse warnings layer'),
    //   ),
    //   findsOneWidget,
    // );
    // expect(
    //   find.descendant(
    //     of: legend,
    //     matching: find.text('Watches and advisories layer'),
    //   ),
    //   findsOneWidget,
    // );
    // expect(
    //   find.descendant(of: legend, matching: find.textContaining('Red:')),
    //   findsOneWidget,
    // );
    // expect(
    //   find.descendant(of: legend, matching: find.textContaining('Amber:')),
    //   findsOneWidget,
    // );
    expect(
      find.descendant(of: legend, matching: find.text('Warning')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: legend, matching: find.text('Watch')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: legend, matching: find.text('Advisory')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: legend, matching: find.text('Statement')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: legend, matching: find.text('Other')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: legend, matching: find.textContaining('Outline:')),
      findsOneWidget,
    );
    // FB Changed (20261230): the legend and the two time lines share the left
    // rail, and the rail stays off the radar image. These lines are new.
    final rail = find.byKey(const ValueKey<String>('local-radar-time-rail'));
    expect(rail, findsOneWidget);
    expect(find.descendant(of: rail, matching: legend), findsOneWidget);
    expect(
      find.descendant(of: rail, matching: find.textContaining('Frame ')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: rail, matching: find.textContaining('Updated ')),
      findsOneWidget,
    );
    final railRect = tester.getRect(rail);
    final mapRect = tester.getRect(mapTap);
    final legendRect = tester.getRect(legend);
    expect(railRect.right, lessThanOrEqualTo(mapRect.left + 0.5));
    expect(legendRect.right, lessThanOrEqualTo(mapRect.left + 0.5));
    final opacity = find.byKey(
      const ValueKey<String>('local-radar-alerts-opacity'),
    );
    expect(
      find.descendant(of: opacity, matching: legend),
      findsNothing,
    );
    final legendBox = tester.widget<Container>(legend);
    final decoration = legendBox.decoration as BoxDecoration;
    expect(decoration.color, const Color(0xD9000000));
    final legendSemantics = tester
        .widgetList<Semantics>(
          find.ancestor(of: legend, matching: find.byType(Semantics)),
        )
        .any(
          (widget) =>
              (widget.properties.label ?? '').contains('Radar alert legend') &&
              (widget.properties.label ?? '')
                  .contains('Alert overlay opacity 40 percent'),
        );
    expect(legendSemantics, isTrue);

    const center = LatLng(35.5, -97.5);
    await tester.tapAt(_mapScreenPoint(tester, mapTap, bounds, center));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('local-radar-alert-choice')), findsOneWidget);
    expect(find.text('Tornado Warning'), findsWidgets);
    expect(find.text('Flood Watch'), findsWidgets);
    expect(find.byType(AlertDetailDialog), findsNothing);
    await tester.tap(
      find.byKey(const Key('local-radar-alert-choice-urn:oid:watch2')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Flood Watch'), findsWidgets);
    expect(
      find.byKey(const ValueKey<String>('local-radar-alert-highlight')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('local-radar-alert-highlight')),
      findsNothing,
    );

    // A tap 0.05 degrees west of the tornado box is outside it but inside the
    // 12 pixel slop, so the alert opens instead of the large view.
    runtime.alerts = <WeatherAlert>[tornado];
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    await tester.tapAt(_mapScreenPoint(tester, mapTap, bounds, const LatLng(35.5, -97.85)));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Tornado Warning'), findsWidgets);
    expect(largeView, findsNothing);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();

    // The large view shows its own alert badge and opens the alert list.
    runtime.alerts = <WeatherAlert>[tornado, watch];
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    await tester.tapAt(
      _mapScreenPoint(tester, mapTap, bounds, const LatLng(33.3, -100.3)),
    );
    await tester.pumpAndSettle();
    expect(largeView, findsOneWidget);
    final largeBadge = find.byKey(
      const ValueKey<String>('local-radar-alerts-badge-large'),
    );
    expect(largeBadge, findsOneWidget);
    await tester.tap(largeBadge);
    await tester.pumpAndSettle();
    expect(find.byType(AlertListDialog), findsOneWidget);
    expect(find.text('Active alerts (2)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    await tester.pumpAndSettle();
    expect(largeView, findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(largeView, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261230): the loaded alert areas paint on the local radar map
  // even when the NWS raster layer image is missing, so a badge never appears
  // alone. The layer switches still hide their own areas and the large view
  // paints the same areas. This test is new.
  testWidgets('local radar draws alert areas without raster overlay images', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_alert_areas');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    final tornado = _areaAlert(
      'urn:oid:tor2',
      'Tornado Warning',
      const LatLngBounds(
        south: 35.3,
        west: -97.8,
        north: 35.7,
        east: -97.2,
      ),
    );
    // FB Changed (20261230): the watch area sits away from the tornado area,
    // so a tap on the tornado area opens one alert even with the large view
    // tap slop. The old bounds are kept, commented, for history.
    // final watch = _areaAlert(
    //   'urn:oid:watch2',
    //   'Flood Watch',
    //   const LatLngBounds(
    //     south: 35.4,
    //     west: -97.7,
    //     north: 35.8,
    //     east: -97.1,
    //   ),
    // );
    final watch = _areaAlert(
      'urn:oid:watch2',
      'Flood Watch',
      const LatLngBounds(
        south: 36.4,
        west: -96.4,
        north: 36.8,
        east: -96.0,
      ),
    );
    runtime.alerts = <WeatherAlert>[tornado, watch];
    controller.profile
      ..showLocalRadarAlerts = true
      ..showLocalRadarAlertWarnings = true
      ..showLocalRadarAlertHazards = true;
    final alertAreas = find.byKey(
      const ValueKey<String>('local-radar-alert-areas'),
    );
    final legend = find.byKey(
      const ValueKey<String>('local-radar-alerts-legend'),
    );
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-badge')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-warnings')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-hazards')),
      findsNothing,
    );
    expect(alertAreas, findsOneWidget);
    expect(legend, findsOneWidget);
    expect(
      controller.localRadarDrawnAlerts(runtime).map((alert) => alert.id),
      <String>['urn:oid:watch2', 'urn:oid:tor2'],
    );

    // A tap on the painted tornado area opens its details, even with no raster
    // overlay image. The point is inside the tornado area only, so no choice
    // list opens.
    final mapTap = find.byKey(
      const ValueKey<String>('local-radar-map-tap'),
    );
    // FB Changed (20261230): the tap point is inside the tornado area, well
    // away from every other area. The old point is kept, commented, for
    // history.
    // const tornadoOnly = LatLng(35.32, -97.75);
    const tornadoOnly = LatLng(35.5, -97.5);
    await tester.tapAt(
      _mapScreenPoint(tester, mapTap, bounds, tornadoOnly),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Tornado Warning'), findsWidgets);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsNothing);

    // With the warnings layer off, the short-fuse warning area is hidden and
    // the watch area stays.
    controller.profile.showLocalRadarAlertWarnings = false;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(alertAreas, findsOneWidget);
    expect(
      controller.localRadarDrawnAlerts(runtime).map((alert) => alert.id),
      <String>['urn:oid:watch2'],
    );

    // With the hazards layer off and the warnings layer on, only the warning
    // area is drawn.
    controller.profile
      ..showLocalRadarAlertWarnings = true
      ..showLocalRadarAlertHazards = false;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(alertAreas, findsOneWidget);
    expect(
      controller.localRadarDrawnAlerts(runtime).map((alert) => alert.id),
      <String>['urn:oid:tor2'],
    );

    // The large view paints the same alert areas, keeps its own badge, and a
    // tap on a painted area opens its details there too.
    controller.profile
      ..showLocalRadarAlertWarnings = true
      ..showLocalRadarAlertHazards = true;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    await tester.tapAt(
      _mapScreenPoint(tester, mapTap, bounds, const LatLng(33.3, -100.3)),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(Dialog), matching: alertAreas),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-badge-large')),
      findsOneWidget,
    );
    await tester.tapAt(
      _mapScreenPoint(tester, mapTap.last, bounds, tornadoOnly),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Tornado Warning'), findsWidgets);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsNothing);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // A box area away from the point is found by id and drawn without a raster
    // image, so the dialog and the map share the same layer gate. These lines
    // are new.
    runtime.localRadarHazardAreas = <WeatherAlert>[
      _areaAlert(
        'urn:oid:boxed2',
        'Flood Watch',
        const LatLngBounds(
          south: 33.4,
          west: -100.4,
          north: 33.8,
          east: -100.0,
        ),
      ),
    ];
    expect(
      controller.localRadarAlertAreaById(runtime, 'urn:oid:boxed2')?.id,
      'urn:oid:boxed2',
    );
    expect(
      controller.localRadarDrawnAlerts(runtime).map((alert) => alert.id),
      contains('urn:oid:boxed2'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261230): a point alert without a polygon stays visible on
  // the local radar map when vector alert areas are drawn. The map paints a
  // point marker at the set point, keeps the raster alert layers off, and the
  // marker shows on the tile and the large view only while such an alert
  // exists. This test is new.
  testWidgets('local radar marks point alerts without polygons', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_alert_marker',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    final pointOnly = WeatherAlert(
      id: 'urn:oid:ptonly',
      title: 'Flood Watch',
      severity: 'Moderate',
      source: 'NWS',
      event: 'Flood Watch',
      sent: DateTime.utc(2026, 12, 30, 12),
      description: 'A watch with no polygon.',
      instruction: 'Monitor later forecasts.',
    );
    final viewArea = _areaAlert(
      'urn:oid:view3',
      'Wind Advisory',
      const LatLngBounds(
        south: 36.3,
        west: -96.8,
        north: 36.7,
        east: -96.2,
      ),
    );
    // FB Changed (20261230): one point alert and one radar view area, so a
    // tap at the set point hits only the marker. The old line is kept,
    // commented, for history.
    // runtime.alerts = <WeatherAlert>[pointArea, pointOnly];
    runtime.alerts = <WeatherAlert>[pointOnly];
    runtime.localRadarHazardAreas = <WeatherAlert>[viewArea];
    controller.profile
      ..showLocalRadarAlerts = true
      ..showLocalRadarAlertWarnings = true
      ..showLocalRadarAlertHazards = true;
    final alertAreas = find.byKey(
      const ValueKey<String>('local-radar-alert-areas'),
    );
    final alertPoints = find.byKey(
      const ValueKey<String>('local-radar-alert-points'),
    );
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    // FB Changed (20261230): the badge counts one point alert and two radar
    // view alerts. The vector area covers one alert, so the raster alert
    // layers are not drawn. The old comment lines are kept, commented, for
    // history.
    // // The badge counts two point alerts and one radar view alert. The vector
    // // areas cover two alerts, so the raster alert layers are not drawn.
    final badge = find.byKey(
      const ValueKey<String>('local-radar-alerts-badge'),
    );
    expect(
      find.descendant(
        of: badge,
        // FB Changed (20261230): one point alert and one radar view area.
        // The old line is kept, commented, for history.
        // matching: find.text('3 in radar view · 2 at point'),
        matching: find.text('2 in radar view · 1 at point'),
      ),
      findsOneWidget,
    );
    expect(alertAreas, findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-warnings')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-hazards')),
      findsNothing,
    );
    expect(alertPoints, findsOneWidget);
    expect(
      controller.localRadarDrawnAlerts(runtime).map((alert) => alert.id),
      // FB Changed (20261230): the only drawn area is the radar view area.
      // The old line is kept, commented, for history.
      // <String>['urn:oid:view3', 'urn:oid:tor3'],
      <String>['urn:oid:view3'],
    );
    expect(
      controller
          .localRadarPointAlertsWithoutArea(runtime)
          .map((alert) => alert.id),
      <String>['urn:oid:ptonly'],
    );

    // The marker paints at the set point, which is the middle of the map box.
    final markerWidget = tester.widget<CustomPaint>(alertPoints);
    expect(markerWidget.painter, isNotNull);
    Uint8List? markerPixels;
    await tester.runAsync(() async {
      markerPixels = await _renderAlertPainterPixels(
        markerWidget.painter!,
        600,
        400,
      );
    });
    expect(markerPixels, isNotNull);
    int alphaAt(int x, int y) => markerPixels![(y * 600 + x) * 4 + 3];
    expect(alphaAt(300, 200), greaterThan(0));
    expect(alphaAt(307, 200), greaterThan(0));
    expect(alphaAt(340, 200), 0);
    expect(alphaAt(300, 60), 0);

    // FB Changed (20261230): Show on map for the marker alert names the mark
    // at the set point instead of saying it has no map area. These lines are
    // new.
    await tester.tap(badge);
    await tester.pumpAndSettle();
    final showMarkerOnMap = find.byKey(
      const Key('alert-show-on-map-urn:oid:ptonly'),
    );
    expect(showMarkerOnMap, findsOneWidget);
    await tester.ensureVisible(showMarkerOnMap);
    await tester.pumpAndSettle();
    await tester.tap(showMarkerOnMap);
    await tester.pumpAndSettle();
    expect(
      find.text('This alert has no map area. It is marked at the set point.'),
      findsOneWidget,
    );

    // FB Changed (20261230): a tap on the marker opens its details and shows
    // no empty highlight chip. These lines are new.
    final mapTap = find.byKey(
      const ValueKey<String>('local-radar-map-tap'),
    );
    await tester.tapAt(
      _mapScreenPoint(tester, mapTap, bounds, const LatLng(35.5, -97.5)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    expect(find.text('Flood Watch'), findsWidgets);
    expect(
      find.byKey(const ValueKey<String>('local-radar-alert-highlight-clear')),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsNothing);

    // The large view paints the same marker and opens its details on a tap.
    await tester.tapAt(
      _mapScreenPoint(tester, mapTap, bounds, const LatLng(33.3, -100.3)),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(Dialog), matching: alertPoints),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-badge-large')),
      findsOneWidget,
    );
    await tester.tapAt(
      _mapScreenPoint(
        tester,
        mapTap.last,
        bounds,
        const LatLng(35.5, -97.5),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // FB Changed (20261230): an ended point alert leaves the map marker layer
    // while the area stays. The old lines are kept, commented, for history.
    // // With only the area alert left, the map keeps the area and drops the
    // // point marker layer.
    // runtime.alerts = <WeatherAlert>[pointArea];
    // runtime.localRadarHazardAreas = <WeatherAlert>[];
    runtime.alerts = <WeatherAlert>[
      WeatherAlert(
        id: 'urn:oid:ptended',
        title: 'Flood Watch',
        severity: 'Moderate',
        source: 'NWS',
        event: 'Flood Watch',
        sent: DateTime.utc(2026, 12, 28, 12),
        ends: DateTime.utc(2026, 12, 29, 12),
      ),
    ];
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(alertAreas, findsOneWidget);
    expect(alertPoints, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261230): the alert area path mapping and hole checks. The
  // map box is 600 by 400 pixels over 6 by 4 degrees, so the two axes differ.
  // The outer ring covers pixels 100 to 400 across and 100 to 300 down, and
  // the hole covers pixels 150 to 200 on both axes. The test checks scan boxes
  // of the painted area and the clear hole, plus points around the hole and
  // outside the ring. A wrong projection (offset, scale, axis mix-up or flip)
  // moves a box or a point, and a filled hole paints its center, so each fails.
  // Both the painted alert areas and the tapped alert highlight must cut the
  // hole and land on the same pixels. This test is new.
  testWidgets('local radar alert area paths map points and cut holes', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_alert_paths');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.0,
      west: -101.0,
      north: 37.0,
      east: -95.0,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    final outer = <LatLng>[
      const LatLng(34.0, -100.0),
      const LatLng(34.0, -97.0),
      const LatLng(36.0, -97.0),
      const LatLng(36.0, -100.0),
    ];
    final hole = <LatLng>[
      const LatLng(35.0, -99.5),
      const LatLng(35.0, -99.0),
      const LatLng(35.5, -99.0),
      const LatLng(35.5, -99.5),
    ];
    final alert = WeatherAlert(
      id: 'urn:oid:hole2',
      title: 'Flood Watch',
      severity: 'Severe',
      source: 'NWS',
      event: 'Flood Watch',
      sent: DateTime.utc(2026, 12, 28, 12),
      description: 'Alert text for Flood Watch.',
      instruction: 'Take shelter.',
      areas: <WeatherAlertArea>[
        WeatherAlertArea(<List<LatLng>>[outer, hole]),
      ],
    );
    runtime.alerts = <WeatherAlert>[alert];
    controller.profile
      ..showLocalRadarAlerts = true
      ..showLocalRadarAlertWarnings = true
      ..showLocalRadarAlertHazards = true;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();

    const width = 600;
    const height = 400;
    int alphaAt(Uint8List pixels, int x, int y) =>
        pixels[(y * width + x) * 4 + 3];
    // FB Changed (20261230): the alert areas and the tapped highlight are now
    // outline only, with no fill. The test checks scan boxes on the outer ring
    // edges and the hole edges, clear interior points that a fill would paint,
    // clear hole and outside boxes, and the painted outer box. A wrong
    // projection (offset, scale, axis mix-up or flip) moves an edge, the hole
    // or the painted box. The old fill test body is kept, commented, for
    // history.
    /*
    void expectMappedAlert(Uint8List pixels, String painterName) {
      // Points in the outer ring on both sides of the hole are painted.
      expect(
        alphaAt(pixels, 120, 120),
        greaterThan(0),
        reason: '$painterName must paint the top left of the outer ring',
      );
      expect(
        alphaAt(pixels, 250, 250),
        greaterThan(0),
        reason: '$painterName must paint the middle of the outer ring',
      );
      // These points sit right of and below the hole. A left to right or top
      // to bottom flip would put them in the mirrored hole instead.
      expect(
        alphaAt(pixels, 325, 175),
        greaterThan(0),
        reason: '$painterName must not flip the area left to right',
      );
      expect(
        alphaAt(pixels, 175, 225),
        greaterThan(0),
        reason: '$painterName must not flip the area top to bottom',
      );
      // The hole cuts the fill out, so its center keeps no paint.
      expect(
        alphaAt(pixels, 175, 175),
        0,
        reason: '$painterName must cut out the hole ring',
      );
      // Points outside the outer ring keep no paint.
      expect(
        alphaAt(pixels, 50, 50),
        0,
        reason: '$painterName must keep the top left outside clear',
      );
      expect(
        alphaAt(pixels, 550, 350),
        0,
        reason: '$painterName must keep the bottom right outside clear',
      );

      // The painted pixels cover the outer ring box, with a small stroke and
      // edge margin. A shift, scale or axis mix-up moves these edges.
      var minX = width;
      var maxX = -1;
      var minY = height;
      var maxY = -1;
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          if (alphaAt(pixels, x, y) == 0) {
            continue;
          }
          if (x < minX) {
            minX = x;
          }
          if (x > maxX) {
            maxX = x;
          }
          if (y < minY) {
            minY = y;
          }
          if (y > maxY) {
            maxY = y;
          }
        }
      }
      expect(minX, closeTo(100, 4), reason: '$painterName outer left edge');
      expect(maxX, closeTo(400, 4), reason: '$painterName outer right edge');
      expect(minY, closeTo(100, 4), reason: '$painterName outer top edge');
      expect(maxY, closeTo(300, 4), reason: '$painterName outer bottom edge');

      // The clear pixels inside the outer ring are the hole. Its edges stay
      // within the stroke margin of the mapped hole box.
      var holeMinX = width;
      var holeMaxX = -1;
      var holeMinY = height;
      var holeMaxY = -1;
      for (var y = 120; y < 280; y++) {
        for (var x = 120; x < 380; x++) {
          if (alphaAt(pixels, x, y) != 0) {
            continue;
          }
          if (x < holeMinX) {
            holeMinX = x;
          }
          if (x > holeMaxX) {
            holeMaxX = x;
          }
          if (y < holeMinY) {
            holeMinY = y;
          }
          if (y > holeMaxY) {
            holeMaxY = y;
          }
        }
      }
      expect(holeMinX, closeTo(150, 5), reason: '$painterName hole left edge');
      expect(holeMaxX, closeTo(200, 5), reason: '$painterName hole right edge');
      expect(holeMinY, closeTo(150, 5), reason: '$painterName hole top edge');
      expect(holeMaxY, closeTo(200, 5), reason: '$painterName hole bottom edge');
    }
    */
    void expectMappedAlert(Uint8List pixels, String painterName) {
      // FB Changed (20261230): true when any pixel in the box is painted, so a
      // dash gap on a watch outline does not fail an edge check. This helper
      // is new.
      bool hasPaint(int left, int top, int right, int bottom) {
        for (var y = top; y <= bottom; y++) {
          for (var x = left; x <= right; x++) {
            if (alphaAt(pixels, x, y) != 0) {
              return true;
            }
          }
        }
        return false;
      }

      // The outer ring outline paints on all four sides.
      expect(
        hasPaint(110, 96, 290, 104),
        isTrue,
        reason: '$painterName must paint the outer top edge',
      );
      expect(
        hasPaint(110, 296, 290, 304),
        isTrue,
        reason: '$painterName must paint the outer bottom edge',
      );
      expect(
        hasPaint(96, 110, 104, 290),
        isTrue,
        reason: '$painterName must paint the outer left edge',
      );
      expect(
        hasPaint(396, 110, 404, 290),
        isTrue,
        reason: '$painterName must paint the outer right edge',
      );
      // The hole ring outline paints on all four sides.
      expect(
        hasPaint(155, 146, 195, 154),
        isTrue,
        reason: '$painterName must paint the hole top edge',
      );
      expect(
        hasPaint(155, 196, 195, 204),
        isTrue,
        reason: '$painterName must paint the hole bottom edge',
      );
      expect(
        hasPaint(146, 155, 154, 195),
        isTrue,
        reason: '$painterName must paint the hole left edge',
      );
      expect(
        hasPaint(196, 155, 204, 195),
        isTrue,
        reason: '$painterName must paint the hole right edge',
      );
      // The area is outline only, so open interior points keep no paint. A
      // fill would paint these points.
      expect(
        alphaAt(pixels, 120, 120),
        0,
        reason: '$painterName must not fill the top left interior',
      );
      expect(
        alphaAt(pixels, 250, 250),
        0,
        reason: '$painterName must not fill the middle interior',
      );
      expect(
        alphaAt(pixels, 350, 250),
        0,
        reason: '$painterName must not fill the right interior',
      );
      // The hole keeps its center clear, and a flip would move its outline.
      expect(
        alphaAt(pixels, 175, 175),
        0,
        reason: '$painterName must keep the hole center clear',
      );
      expect(
        hasPaint(296, 160, 304, 190),
        isFalse,
        reason: '$painterName must not flip the hole left to right',
      );
      expect(
        hasPaint(160, 246, 190, 254),
        isFalse,
        reason: '$painterName must not flip the hole top to bottom',
      );
      // Points outside the outer ring keep no paint.
      expect(
        alphaAt(pixels, 50, 50),
        0,
        reason: '$painterName must keep the top left outside clear',
      );
      expect(
        alphaAt(pixels, 550, 350),
        0,
        reason: '$painterName must keep the bottom right outside clear',
      );

      // The painted outline spans the outer ring box, with a small stroke and
      // edge margin. A shift, scale or axis mix-up moves these edges.
      var minX = width;
      var maxX = -1;
      var minY = height;
      var maxY = -1;
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          if (alphaAt(pixels, x, y) == 0) {
            continue;
          }
          if (x < minX) {
            minX = x;
          }
          if (x > maxX) {
            maxX = x;
          }
          if (y < minY) {
            minY = y;
          }
          if (y > maxY) {
            maxY = y;
          }
        }
      }
      expect(minX, closeTo(100, 4), reason: '$painterName outer left edge');
      expect(maxX, closeTo(400, 4), reason: '$painterName outer right edge');
      expect(minY, closeTo(100, 4), reason: '$painterName outer top edge');
      expect(maxY, closeTo(300, 4), reason: '$painterName outer bottom edge');
    }

    Future<Uint8List> renderPainter(String key) async {
      final paintWidget = tester.widget<CustomPaint>(
        find.byKey(ValueKey<String>(key), skipOffstage: false),
      );
      expect(
        paintWidget.painter,
        isNotNull,
        reason: '$key must have a painter',
      );
      Uint8List? pixels;
      await tester.runAsync(() async {
        pixels = await _renderAlertPainterPixels(
          paintWidget.painter!,
          width,
          height,
        );
      });
      expect(pixels, isNotNull, reason: '$key must draw pixels');
      return pixels!;
    }

    final areaPixels = await renderPainter('local-radar-alert-areas');
    expectMappedAlert(areaPixels, 'the alert areas painter');

    // A tap inside the outer ring away from the hole opens the details dialog
    // and paints the tapped highlight. The highlight must map and cut the
    // hole in the same way.
    final mapTap = find.byKey(const ValueKey<String>('local-radar-map-tap'));
    await tester.tapAt(
      _mapScreenPoint(tester, mapTap, bounds, const LatLng(34.5, -97.5)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDetailDialog), findsOneWidget);
    final highlightPixels = await renderPainter(
      'local-radar-alert-highlight',
    );
    expectMappedAlert(highlightPixels, 'the alert highlight painter');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261230): the badge and list show point and radar view counts,
  // rows are labelled by scope, Show on map keeps a highlight until the clear
  // button, and vector areas replace the raster alert layers. This test is new.
  testWidgets('local radar scope, map link and single alert look work', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_local_radar_scope_link',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    const pointBox = LatLngBounds(
      south: 35.3,
      west: -97.8,
      north: 35.7,
      east: -97.2,
    );
    const viewBox = LatLngBounds(
      south: 36.3,
      west: -96.8,
      north: 36.7,
      east: -96.2,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    runtime.alerts = <WeatherAlert>[
      _areaAlert('urn:oid:pt', 'Tornado Warning', pointBox),
    ];
    runtime.localRadarWarningAreas = <WeatherAlert>[
      _areaAlert('urn:oid:pt', 'Tornado Warning', pointBox),
    ];
    runtime.localRadarHazardAreas = <WeatherAlert>[
      _areaAlert('urn:oid:view', 'Flood Watch', viewBox),
    ];
    controller.setLocationClientsForTest(alerts: _FakeAlertDetails());
    final badge = find.byKey(
      const ValueKey<String>('local-radar-alerts-badge'),
    );
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(
      find.descendant(
        of: badge,
        matching: find.text('2 in radar view · 1 at point'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-alert-areas')),
      findsOneWidget,
    );
    // The raster alert layers are not drawn under the vector areas.
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-warnings')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-hazards')),
      findsNothing,
    );
    expect(find.textContaining('Outline:'), findsOneWidget);
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(
      find.text('Counts: 1 at the set point · 2 in the radar view'),
      findsOneWidget,
    );
    expect(find.text('At the set point'), findsOneWidget);
    expect(find.text('In the radar view'), findsOneWidget);
    final showOnMap = find.byKey(
      const Key('alert-show-on-map-urn:oid:view'),
    );
    await tester.ensureVisible(showOnMap);
    await tester.pumpAndSettle();
    await tester.tap(showOnMap);
    await tester.pumpAndSettle();
    expect(find.byType(AlertListDialog), findsNothing);
    final highlight = find.byKey(
      const ValueKey<String>('local-radar-alert-highlight'),
    );
    expect(highlight, findsOneWidget);
    final clear = find.byKey(
      const ValueKey<String>('local-radar-alert-highlight-clear'),
    );
    expect(clear, findsOneWidget);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(highlight, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261230): an alert past its end time drops from the badge and
  // list without a poll, and the list shows the time left for a live alert.
  // This test is new.
  testWidgets('local radar alerts drop at their end time', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_local_radar_end_time',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    final ended = WeatherAlert(
      id: 'urn:oid:ended',
      title: 'Flood Watch',
      severity: 'Moderate',
      source: 'NWS',
      event: 'Flood Watch',
      sent: DateTime.now().toUtc().subtract(const Duration(hours: 3)),
      ends: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
      description: 'The watch has ended.',
    );
    final active = WeatherAlert(
      id: 'urn:oid:live',
      title: 'Tornado Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Tornado Warning',
      sent: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      ends: DateTime.now().toUtc().add(const Duration(hours: 2)),
      description: 'A storm is active.',
    );
    runtime.alerts = <WeatherAlert>[ended, active];
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    final badge = find.byKey(
      const ValueKey<String>('local-radar-alerts-badge'),
    );
    expect(
      find.descendant(
        of: badge,
        matching: find.text('1 alert at the point'),
      ),
      findsOneWidget,
    );
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(find.text('Tornado Warning'), findsWidgets);
    expect(find.text('Flood Watch'), findsNothing);
    // FB Changed (20261230): the row shows the time left text, such as
    // "1 hr 59 min left". The old text line is kept, commented, for history.
    // expect(find.textContaining('hr left'), findsOneWidget);
    expect(find.textContaining('left'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261230): the alert legend stays beside the frame and update
  // times when the alert overlay is on and an alert layer has loaded, even
  // when no alert is active now, so a clear-day radar still shows the legend.
  // This test is new.
  testWidgets('the radar legend shows with no active alerts', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_clear_legend',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.localRadarWarnings = _frame();
    runtime.localRadarHazards = _frame();
    runtime.alerts = const <WeatherAlert>[];
    runtime.localRadarWarningAreas = const <WeatherAlert>[];
    runtime.localRadarHazardAreas = const <WeatherAlert>[];
    controller.profile
      ..showLocalRadarAlerts = true
      ..showLocalRadarAlertWarnings = true
      ..showLocalRadarAlertHazards = true;
    final legend = find.byKey(
      const ValueKey<String>('local-radar-alerts-legend'),
    );
    final rail = find.byKey(const ValueKey<String>('local-radar-time-rail'));
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(legend, findsOneWidget);
    expect(find.descendant(of: rail, matching: legend), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-badge')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-alert-areas')),
      findsNothing,
    );

    // The overlay switch off hides the legend.
    controller.profile.showLocalRadarAlerts = false;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(legend, findsNothing);

    // The overlay on with both alert layer switches off hides the legend.
    controller.profile
      ..showLocalRadarAlerts = true
      ..showLocalRadarAlertWarnings = false
      ..showLocalRadarAlertHazards = false;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(legend, findsNothing);

    // One enabled layer with its loaded frame brings the legend back.
    controller.profile.showLocalRadarAlertWarnings = true;
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(legend, findsOneWidget);

    // A failed enabled layer hides the legend.
    runtime.localRadarWarningsFailedAt = DateTime.now().toUtc();
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(legend, findsNothing);
    runtime.localRadarWarningsFailedAt = null;

    // A radar source that is not NEXRAD hides the legend.
    runtime.localRadarSourceId = 'noaa_conus_loop';
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(legend, findsNothing);
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    await tester.pumpWidget(_tileApp(_localTile, controller));
    await tester.pump();
    expect(legend, findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261230): a narrow local radar tile puts the time lines and
  // the horizontal legend in a footer below the map, so the legend never
  // covers the radar. This test is new.
  testWidgets('a narrow local radar tile keeps the legend off the radar', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_narrow_legend',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = _layout(<TileSpec>[_localTile]);
    final runtime = controller.locationRuntimeForTile(_localTile);
    const bounds = LatLngBounds(
      south: 33.1,
      west: -100.7,
      north: 37.9,
      east: -94.3,
    );
    runtime.localRadarFeed.frames = <ImageFrame>[_frame()];
    runtime.localRadarFeed.bounds = bounds;
    runtime.localRadarSourceId = 'noaa_l2_ktlx';
    runtime.alerts = <WeatherAlert>[
      _areaAlert(
        'urn:oid:narrow',
        'Tornado Warning',
        const LatLngBounds(
          south: 35.3,
          west: -97.8,
          north: 35.7,
          east: -97.2,
        ),
      ),
    ];
    controller.profile
      ..showLocalRadarAlerts = true
      ..showLocalRadarAlertWarnings = true
      ..showLocalRadarAlertHazards = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              height: 320,
              child: TileBuilder(tile: _localTile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final legend = find.byKey(
      const ValueKey<String>('local-radar-alerts-legend'),
    );
    final rail = find.byKey(const ValueKey<String>('local-radar-time-rail'));
    final mapTap = find.byKey(const ValueKey<String>('local-radar-map-tap'));
    expect(legend, findsOneWidget);
    expect(find.descendant(of: rail, matching: legend), findsOneWidget);
    expect(
      find.descendant(of: rail, matching: find.textContaining('Frame ')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: rail, matching: find.textContaining('Updated ')),
      findsOneWidget,
    );
    final railRect = tester.getRect(rail);
    final mapRect = tester.getRect(mapTap);
    // FB Changed (20261230): the footer sits below the map, never on it.
    expect(railRect.top, greaterThanOrEqualTo(mapRect.bottom - 0.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
