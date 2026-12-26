// Tempest Dashboard
// FB Changed (20261226): focused tests for the per-location radar, local radar
// and satellite feeds.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
// FB Changed (20261226): Uint8List comes from flutter/services.dart.
// import 'dart:typed_data';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/sources/image_source.dart';
import 'package:tempest_dashboard/data/sources/nws_radar.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// FB Changed (20261226): the test does not name LocationRuntime directly.
// import 'package:tempest_dashboard/state/location_state.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

// A 1 by 1 transparent PNG with extra bytes, so a frame decodes and passes
// the satellite blank frame floor.
final Uint8List _onePixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

Uint8List _frameBytes() {
  return Uint8List.fromList(<int>[
    ..._onePixel,
    ...List<int>.filled(20000, 0),
  ]);
}

class _FakeImageLoader extends ImageSourceLoader {
  _FakeImageLoader({this.gate, this.waitWhen});

  final Completer<void>? gate;
  final bool Function(LatLngBounds bounds)? waitWhen;
  final List<String> calls = <String>[];

  @override
  Future<ImageFrame> load({
    required SourceSpec source,
    required LatLngBounds bounds,
    required int width,
    required int height,
    DateTime? time,
    String? apiKey,
  }) async {
    calls.add(
      '${source.id}@${((bounds.north + bounds.south) / 2).toStringAsFixed(2)}',
    );
    if (gate != null && (waitWhen == null || waitWhen!(bounds))) {
      await gate!.future;
    }
    return ImageFrame(
      bytes: _frameBytes(),
      time: DateTime.now().toUtc(),
      sourceId: source.id,
      attribution: 'Test source',
      licence: 'Test licence',
    );
  }
}

class _FakeNwsRadar extends NwsRadarClient {
  @override
  Future<List<RadarSite>> fetchStations() async => const <RadarSite>[
    RadarSite(
      id: 'KTLX',
      name: 'Oklahoma City',
      latitude: 35.33,
      longitude: -97.28,
    ),
    RadarSite(
      id: 'KLOT',
      name: 'Chicago',
      latitude: 41.60,
      longitude: -88.08,
    ),
  ];
}

SourceRegistry _radarRegistry() {
  return SourceRegistry(
    kind: 'radar',
    sources: <SourceSpec>[
      SourceSpec(
        id: 'test_radar',
        kind: 'radar',
        name: 'Test radar',
        adapter: 'wms',
        enabled: true,
        urlTemplate: 'https://example.test/radar/{time}',
        refreshSeconds: 300,
      ),
      SourceSpec(
        id: 'other_radar',
        kind: 'radar',
        name: 'Other radar',
        adapter: 'wms',
        enabled: true,
        urlTemplate: 'https://example.test/other/{time}',
        refreshSeconds: 300,
      ),
      SourceSpec(
        id: 'local_image',
        kind: 'radar',
        name: 'Local image',
        adapter: 'image',
        enabled: true,
        urlTemplate: 'https://example.test/local.gif',
        refreshSeconds: 300,
      ),
    ],
  );
}

SourceRegistry _satelliteRegistry() {
  return SourceRegistry(
    kind: 'satellite',
    sources: <SourceSpec>[
      SourceSpec(
        id: 'test_sat',
        kind: 'satellite',
        name: 'Test satellite',
        adapter: 'wms',
        enabled: true,
        urlTemplate: 'https://example.test/sat/{time}',
        refreshSeconds: 600,
      ),
    ],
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
    title: id,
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

// FB Changed (20261226): the unused wait helper is kept, commented, for
// history.
/*
Future<void> _waitFor(bool Function() ready) async {
  final end = DateTime.now().add(const Duration(seconds: 5));
  while (!ready() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
*/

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

  testWidgets('two radar tiles with different points store and draw their own frames',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_img_radar');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.registries['radar'] = _radarRegistry();
    final loader = _FakeImageLoader();
    controller.setLocationClientsForTest(images: loader);
    final tileA = _tile(
      'a',
      'radar',
      options: <String, dynamic>{'latitude': 40.0, 'longitude': -89.0},
    );
    final tileB = _tile(
      'b',
      'radar',
      options: <String, dynamic>{'latitude': 35.67, 'longitude': -97.51},
    );
    controller.layout = _layout(<TileSpec>[tileA, tileB]);
    final runtimeA = controller.locationRuntimeForTile(tileA);
    final runtimeB = controller.locationRuntimeForTile(tileB);
    await controller.pollRadarFor(runtimeA, '', 'radar');
    await controller.pollRadarFor(runtimeB, '', 'radar');

    final feedA = controller.radarFeedForTile(tileA);
    final feedB = controller.radarFeedForTile(tileB);
    expect(feedA, isNot(same(feedB)));
    expect(feedA.frames, hasLength(1));
    expect(feedB.frames, hasLength(1));
    final centerA = (feedA.bounds!.north + feedA.bounds!.south) / 2;
    final centerB = (feedB.bounds!.north + feedB.bounds!.south) / 2;
    expect(centerA, closeTo(40.0, 0.01));
    expect(centerB, closeTo(35.67, 0.01));

    await _pumpTile(tester, controller, tileA);
    expect(find.byType(Image), findsWidgets);
    expect(tester.takeException(), isNull);
    await _pumpTile(tester, controller, tileB);
    expect(find.byType(Image), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('a late radar reply for an old point does not overwrite the new point',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_img_late');
    addTearDown(() => support.deleteSync(recursive: true));
    Directory('${support.path}/layouts').createSync(recursive: true);
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.registries['radar'] = _radarRegistry();
    final gate = Completer<void>();
    final loader = _FakeImageLoader(
      gate: gate,
      waitWhen: (bounds) => (bounds.north + bounds.south) / 2 > 39,
    );
    controller.setLocationClientsForTest(images: loader);
    final tileA = _tile(
      'a',
      'radar',
      options: <String, dynamic>{'latitude': 40.0, 'longitude': -89.0},
    );
    final tileB = _tile(
      'a',
      'radar',
      options: <String, dynamic>{'latitude': 35.67, 'longitude': -97.51},
    );
    final runtimeA = controller.locationRuntimeForTile(tileA);
    final pending = controller.pollRadarFor(runtimeA, '', 'radar');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    controller.layout = _layout(<TileSpec>[tileB]);
    await controller.saveLayout(controller.layout!);
    final runtimeB = controller.locationRuntimeForTile(tileB);
    await controller.pollRadarFor(runtimeB, '', 'radar');
    gate.complete();
    await pending;

    expect(runtimeA.radarFeeds.values.every((feed) => feed.frames.isEmpty),
        isTrue);
    expect(controller.radarFeedForTile(tileB).frames, hasLength(1));
  });

  testWidgets('two local radar tiles use their own nearest station and overlays',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_img_local');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.registries['radar'] = _radarRegistry();
    final loader = _FakeImageLoader();
    controller.setLocationClientsForTest(
      images: loader,
      nwsRadar: _FakeNwsRadar(),
    );
    final tileA = _tile(
      'a',
      'localRadar',
      options: <String, dynamic>{'latitude': 35.5, 'longitude': -97.5},
    );
    final tileB = _tile(
      'b',
      'localRadar',
      options: <String, dynamic>{'latitude': 41.8, 'longitude': -87.7},
    );
    controller.layout = _layout(<TileSpec>[tileA, tileB]);
    final runtimeA = controller.locationRuntimeForTile(tileA);
    final runtimeB = controller.locationRuntimeForTile(tileB);
    await controller.pollLocalRadarFor(runtimeA);
    await controller.pollLocalRadarFor(runtimeB);

    expect(controller.localRadarFeedForTile(tileA), same(runtimeA.localRadarFeed));
    expect(controller.localRadarFeedForTile(tileB), same(runtimeB.localRadarFeed));
    expect(runtimeA.localRadarFeed.frames, hasLength(1));
    expect(runtimeB.localRadarFeed.frames, hasLength(1));
    expect(runtimeA.localRadarLabel, contains('KTLX'));
    expect(runtimeB.localRadarLabel, contains('KLOT'));
    runtimeA.localRadarBorder = ImageFrame(
      bytes: _onePixel,
      time: DateTime.now(),
      sourceId: 'a',
      attribution: 'Test',
      licence: 'Test',
    );
    runtimeB.localRadarBorder = ImageFrame(
      bytes: _onePixel,
      time: DateTime.now(),
      sourceId: 'b',
      attribution: 'Test',
      licence: 'Test',
    );
    expect(
      identical(runtimeA.localRadarBorder, runtimeB.localRadarBorder),
      isFalse,
    );

    await _pumpTile(tester, controller, tileA);
    expect(tester.takeException(), isNull);
    await _pumpTile(tester, controller, tileB);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('two satellite tiles keep separate frames', () async {
    final support = Directory.systemTemp.createTempSync('tempest_img_sat');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.registries['satellite'] = _satelliteRegistry();
    controller.setLocationClientsForTest(images: _FakeImageLoader());
    final tileA = _tile(
      'a',
      'satellite',
      options: <String, dynamic>{'latitude': 40.0, 'longitude': -89.0},
    );
    final tileB = _tile(
      'b',
      'satellite',
      options: <String, dynamic>{'latitude': 35.67, 'longitude': -97.51},
    );
    controller.layout = _layout(<TileSpec>[tileA, tileB]);
    final runtimeA = controller.locationRuntimeForTile(tileA);
    final runtimeB = controller.locationRuntimeForTile(tileB);
    await controller.pollSatelliteFor(runtimeA, '');
    await controller.pollSatelliteFor(runtimeB, '');

    final feedA = controller.satelliteFeedForTile(tileA);
    final feedB = controller.satelliteFeedForTile(tileB);
    expect(feedA, isNot(same(feedB)));
    expect(feedA.frames, hasLength(1));
    expect(feedB.frames, hasLength(1));
    expect(feedA.frames.single, isNot(same(feedB.frames.single)));
    expect(feedA.bounds!.north, closeTo(49.0, 0.01));
    expect(feedB.bounds!.north, closeTo(44.67, 0.01));
  });

  test('a radar tile with a source option uses that source feed', () async {
    final support = Directory.systemTemp.createTempSync('tempest_img_source');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.registries['radar'] = _radarRegistry();
    controller.setLocationClientsForTest(images: _FakeImageLoader());
    final tileDefault = _tile(
      'a',
      'radar',
      options: <String, dynamic>{'latitude': 40.0, 'longitude': -89.0},
    );
    final tileOther = _tile(
      'b',
      'radar',
      options: <String, dynamic>{
        'latitude': 40.0,
        'longitude': -89.0,
        'source': 'other_radar',
      },
    );
    controller.layout = _layout(<TileSpec>[tileDefault, tileOther]);
    final runtime = controller.locationRuntimeForTile(tileDefault);
    await controller.pollRadarFor(runtime, '', 'radar');
    await controller.pollRadarFor(runtime, 'other_radar', 'radar');

    final feedDefault = controller.radarFeedForTile(tileDefault);
    final feedOther = controller.radarFeedForTile(tileOther);
    expect(feedDefault, isNot(same(feedOther)));
    expect(feedDefault.frames.single.sourceId, 'test_radar');
    expect(feedOther.frames.single.sourceId, 'other_radar');
  });

  testWidgets('the legacy controller radar fields still serve a tile with no options',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_img_legacy');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -89.0;
    controller.radarFrames = <ImageFrame>[
      ImageFrame(
        bytes: _onePixel,
        time: DateTime.now(),
        sourceId: 'legacy',
        attribution: 'Test',
        licence: 'Test',
      ),
    ];
    final tile = _tile('radar', 'radar');
    expect(controller.radarFeedForTile(tile).frames, hasLength(1));
    expect(controller.defaultLocationRuntime.radarFeeds, isNotEmpty);
    await _pumpTile(tester, controller, tile);
    expect(find.byType(Image), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
