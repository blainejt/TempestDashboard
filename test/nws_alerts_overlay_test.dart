// Tempest Dashboard
// FB Changed (20261228): added this test file. It checks the NWS warning and
// hazard overlay sources, the saved local radar alert overlay setting, the
// Settings switch and the local radar tile overlay. No network call is made.

// FB Changed (20261228): Completer holds the late-reply alert layer.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/profile.dart';
// FB Changed (20261228): the retry pause test needs the RateLimited error.
import 'package:tempest_dashboard/core/rate_limit.dart';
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
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';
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
// loop and never downloads or decodes a volume file.
class _FakeNexrad extends NexradLevel2Client {
  @override
  Future<NexradVolumeRef?> latestVolumeRef(String stationCode) async =>
      NexradVolumeRef(
        key: _nexradKey,
        station: 'KTLX',
        timeUtc: DateTime.utc(2026, 12, 28, 12),
      );
}

// FB Changed (20261228): records each source load and can fail or hold one
// alert layer, so the tests check clearing, retry pauses and late replies.
class _FakeAlertLoader extends ImageSourceLoader {
  _FakeAlertLoader({this.warningGate});

  final Completer<void>? warningGate;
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

// FB Changed (20261228): a USA local radar runtime with a saved NEXRAD loop.
// The poll then reaches the NWS alert overlay loading with no network call.
LocationRuntime _nexradRuntime(AppController controller) {
  const tile = TileSpec(
    id: 'local',
    type: 'localRadar',
    title: 'Local radar',
    x: 0,
    y: 0,
    w: 4,
    h: 3,
    options: <String, dynamic>{'latitude': 35.5, 'longitude': -97.5},
  );
  final runtime = controller.locationRuntimeForTile(tile);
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
    expect(warnings.refreshSeconds, 120);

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
    expect(hazards.refreshSeconds, 120);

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
  testWidgets('the local radar tile draws and hides NWS alert overlays', (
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
    const tile = TileSpec(
      id: 'local',
      type: 'localRadar',
      title: 'Local radar',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
    );
    await tester.pumpWidget(_tileApp(tile, controller));
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-warnings')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-alerts-hazards')),
      findsOneWidget,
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
  testWidgets('the open large local radar view follows live alert overlays', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_alerts_large');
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
    const tile = TileSpec(
      id: 'local',
      type: 'localRadar',
      title: 'Local radar',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
    );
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
    expect(
      find.descendant(of: find.byType(Dialog), matching: warningFinder),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(Dialog), matching: hazardFinder),
      findsOneWidget,
    );
    controller.localRadarWarnings = null;
    controller.localRadarHazards = null;
    await tester.runAsync(
      () => controller.updateProfile(showAlertTicker: false),
    );
    await tester.pump();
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
}
