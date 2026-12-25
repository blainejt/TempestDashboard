// Tempest Dashboard
// FB Changed (20261225): created this file. It checks that the shared map data
// cache loads each bundled map file one time and that two globe widgets use the
// same cache load instead of loading the files again.

import 'dart:convert';
// FB Changed (20261225): the controller and globe integration tests need a
// temp folder, the mock update client and the app controller. The old
// dart:typed_data note and import line are kept, commented, for history.
// FB Changed (20261225): Uint8List and ByteData come from flutter/services.dart
// too, so the dart:typed_data import is not needed. The old import line is
// kept, commented, for history.
// import 'dart:typed_data';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/map/borders.dart';
import 'package:tempest_dashboard/data/map/land.dart';
import 'package:tempest_dashboard/data/map/map_data_cache.dart';
import 'package:tempest_dashboard/data/update/update_cache.dart';
import 'package:tempest_dashboard/data/update/update_client.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/ui/earth/globe_map.dart';

// FB Changed (20261225): the land file now has a public asset name in
// LandOutline, so the test uses that name. The old local path constant is
// kept, commented, for history.
// // FB Changed (20261225): the land asset key is private inside LandOutline.load,
// // so the test uses the same bundled path.
// const String _landAsset = 'assets/map/ne_110m_land.geojson';

const String _landJson =
    '{"type":"FeatureCollection","features":[{"type":"Feature",'
    '"geometry":{"type":"Polygon","coordinates":[[[0,0],[10,0],[10,10],'
    '[0,10],[0,0]]]}}]}';

const String _countryJson =
    '{"type":"FeatureCollection","features":[{"type":"Feature",'
    '"geometry":{"type":"LineString","coordinates":[[0,0],[10,10]]}}]}';

const String _stateJson =
    '{"type":"FeatureCollection","features":[{"type":"Feature",'
    '"geometry":{"type":"LineString","coordinates":[[0,0],[5,5]]}}]}';

// FB Changed (20261225): a small asset bundle that counts every file load, so
// the test can prove the cache and the globes load each file one time.
class _CountingBundle extends AssetBundle {
  // FB Changed (20261225): the bundle can fall back to the real root bundle
  // for the controller startup files, and it uses the public land asset name.
  // The old constructor is kept, commented, for history.
  /*
  _CountingBundle({Map<String, String>? assets})
    : _assets = assets ??
          <String, String>{
            _landAsset: _landJson,
            CountryBorders.assetName: _countryJson,
            StateBorders.assetName: _stateJson,
          };
  */
  // FB Changed (20261225): the fallback is an initializing formal now. The old
  // constructor line and field assignment are kept, commented, for history.
  // _CountingBundle({Map<String, String>? assets, AssetBundle? fallback})
  _CountingBundle({Map<String, String>? assets, this.fallback})
    : _assets = assets ??
          <String, String>{
            LandOutline.assetName: _landJson,
            CountryBorders.assetName: _countryJson,
            StateBorders.assetName: _stateJson,
          };

  final Map<String, String> _assets;
  // FB Changed (20261225): the fallback bundle serves the app startup files
  // that are not map files. The old private field is kept, commented, for
  // history.
  // final AssetBundle? _fallback;
  final AssetBundle? fallback;
  final Map<String, int> loadCounts = <String, int>{};

  // FB Changed (20261225): unknown keys come from the fallback bundle when one
  // is given. The old load method is kept, commented, for history.
  /*
  @override
  Future<ByteData> load(String key) async {
    final String? text = _assets[key];
    if (text == null) {
      throw FlutterError('Missing test asset: $key');
    }
    final Uint8List bytes = Uint8List.fromList(utf8.encode(text));
    return ByteData.sublistView(bytes);
  }
  */
  @override
  Future<ByteData> load(String key) async {
    final String? text = _assets[key];
    if (text != null) {
      final Uint8List bytes = Uint8List.fromList(utf8.encode(text));
      return ByteData.sublistView(bytes);
    }
    // FB Changed (20261225): the fallback field is public now. The old local
    // line is kept, commented, for history.
    // final AssetBundle? fallback = _fallback;
    final AssetBundle? fallbackBundle = fallback;
    if (fallbackBundle != null) {
      return fallbackBundle.load(key);
    }
    throw FlutterError('Missing test asset: $key');
  }

  // FB Changed (20261225): the test counts every map file read, whatever the
  // cache flag says, and unknown keys come from the fallback bundle. The old
  // loadString method is kept, commented, for history.
  /*
  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final String? text = _assets[key];
    if (text == null) {
      throw FlutterError('Missing test asset: $key');
    }
    if (cache) {
      loadCounts[key] = (loadCounts[key] ?? 0) + 1;
    }
    return text;
  }
  */
  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final String? text = _assets[key];
    if (text != null) {
      loadCounts[key] = (loadCounts[key] ?? 0) + 1;
      return text;
    }
    // FB Changed (20261225): the fallback field is public now. The old local
    // line is kept, commented, for history.
    // final AssetBundle? fallback = _fallback;
    final AssetBundle? fallbackBundle = fallback;
    if (fallbackBundle != null) {
      return fallbackBundle.loadString(key, cache: cache);
    }
    throw FlutterError('Missing test asset: $key');
  }
}

// FB Changed (20261225): counts how many times each map file is read by the
// file loaders. The old wording is kept, commented, for history.
// // FB Changed (20261225): counts how many times each map file is parsed, not
// // only loaded. The loaders call loadString one time per parse, so the load
// // counts prove the single parse too.
void _expectOneLoad(_CountingBundle bundle) {
  expect(bundle.loadCounts[LandOutline.assetName], 1);
  expect(bundle.loadCounts[CountryBorders.assetName], 1);
  expect(bundle.loadCounts[StateBorders.assetName], 1);
}

// FB Changed (20261225): a memory update cache for the controller startup test,
// so no update file is written. It follows the test helper in settings_test.
class _MemoryUpdateCache extends UpdateCache {
  _MemoryUpdateCache() : super(File('tempest_map_cache_memory.json'));

  UpdateSnapshot? saved;

  @override
  Future<UpdateSnapshot?> read() async => saved;

  @override
  Future<void> write(UpdateSnapshot snapshot) async {
    saved = snapshot;
  }
}

void main() {
  // FB Changed (20261225): the controller startup test reads the real asset
  // manifest, so the test binding starts first.
  TestWidgetsFlutterBinding.ensureInitialized();
  test('map data cache loads each bundled map file one time', () async {
    final _CountingBundle bundle = _CountingBundle();
    final MapDataCache cache = MapDataCache();
    final Future<MapData> firstLoad = cache.load(bundle);
    final Future<MapData> secondLoad = cache.load(bundle);
    final MapData first = await firstLoad;
    final MapData second = await secondLoad;
    expect(identical(first, second), isTrue);
    expect(identical(cache.data, first), isTrue);
    expect(cache.isLoaded, isTrue);
    _expectOneLoad(bundle);
    expect(first.land.rings, hasLength(1));
    expect(first.land.polygons, hasLength(1));
    expect(first.borders, hasLength(1));
    expect(first.stateBorders, hasLength(1));
    final MapData again = await cache.load(bundle);
    expect(identical(again, first), isTrue);
    _expectOneLoad(bundle);
  });

  test('map data cache keeps empty data when the files are missing', () async {
    final _CountingBundle bundle = _CountingBundle(assets: <String, String>{});
    final MapDataCache cache = MapDataCache();
    final MapData data = await cache.load(bundle);
    expect(data.land.rings, isEmpty);
    expect(data.land.polygons, isEmpty);
    expect(data.borders, isEmpty);
    expect(data.stateBorders, isEmpty);
    expect(identical(cache.data, data), isTrue);
  });

  test('the controller fills the shared map cache with one load', () async {
    // FB Changed (20261225): start the real controller with a temp folder, a
    // counting bundle and its own cache, then check that the controller map
    // fields are the same objects held by the cache and each file loaded one
    // time.
    final Directory support = Directory.systemTemp.createTempSync(
      'tempest_map_cache_controller',
    );
    for (final String name in <String>[
      'layouts',
      'themes',
      'sources',
      'secrets',
      'logs',
    ]) {
      Directory('${support.path}/$name').createSync(recursive: true);
    }
    final _CountingBundle bundle = _CountingBundle(fallback: rootBundle);
    final MapDataCache cache = MapDataCache();
    final AppController controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: bundle,
      mapCache: cache,
      updateClient: UpdateClient(
        httpClient: MockClient((request) async => http.Response('{}', 500)),
        currentVersion: '0.5.1',
        platformKey: 'windows-x64',
      ),
      updateCache: _MemoryUpdateCache(),
      now: () => DateTime.utc(2026, 12, 25, 12),
    );
    addTearDown(() async {
      controller.dispose();
      await pumpEventQueue(times: 10);
      for (int attempt = 0; attempt < 10; attempt++) {
        try {
          if (support.existsSync()) {
            support.deleteSync(recursive: true);
          }
          return;
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
    });
    await controller.bootstrap();
    expect(cache.isLoaded, isTrue);
    _expectOneLoad(bundle);
    final MapData? cached = cache.data;
    expect(cached, isNotNull);
    expect(identical(controller.land, cached!.land), isTrue);
    expect(identical(controller.borders, cached.borders), isTrue);
    expect(identical(controller.stateBorders, cached.stateBorders), isTrue);
  });

  testWidgets('globes reuse map data already loaded in the shared cache', (
    WidgetTester tester,
  ) async {
    // FB Changed (20261225): fill a fresh cache first, as the controller does,
    // then pump two globes with the same cache. The file read counts must not
    // grow, so the globes use the cached data without loading it again.
    final _CountingBundle bundle = _CountingBundle();
    final MapDataCache cache = MapDataCache();
    await tester.runAsync(() async {
      await cache.load(bundle);
    });
    expect(cache.isLoaded, isTrue);
    _expectOneLoad(bundle);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DefaultAssetBundle(
            bundle: bundle,
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 120,
                  height: 120,
                  child: GlobeMap(
                    centerLatitude: 35.0,
                    centerLongitude: -97.0,
                    timeUtc: DateTime.utc(2026, 12, 25, 19, 31),
                    mapCache: cache,
                  ),
                ),
                SizedBox(
                  width: 120,
                  height: 120,
                  child: GlobeMap(
                    centerLatitude: 90.0,
                    centerLongitude: 0.0,
                    timeUtc: DateTime.utc(2026, 12, 25, 19, 31),
                    mapCache: cache,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    _expectOneLoad(bundle);
    expect(find.byType(GlobeMap), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('two globes share one cached map data load', (
    WidgetTester tester,
  ) async {
    // FB Changed (20261225): the test uses its own fresh cache, so the test
    // does not depend on the app-wide cache state or test order. The old
    // app-cache check is kept, commented, for history.
    // // FB Changed (20261225): the app cache starts empty in this test file.
    // expect(MapDataCache.instance.isLoaded, isFalse);
    final MapDataCache cache = MapDataCache();
    final _CountingBundle bundle = _CountingBundle();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DefaultAssetBundle(
            bundle: bundle,
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 120,
                  height: 120,
                  // FB Changed (20261225): both globes take the fresh cache.
                  child: GlobeMap(
                    centerLatitude: 35.0,
                    centerLongitude: -97.0,
                    timeUtc: DateTime.utc(2026, 12, 25, 19, 31),
                    mapCache: cache,
                  ),
                ),
                SizedBox(
                  width: 120,
                  height: 120,
                  child: GlobeMap(
                    centerLatitude: 90.0,
                    centerLongitude: 0.0,
                    timeUtc: DateTime.utc(2026, 12, 25, 19, 31),
                    mapCache: cache,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    for (int attempt = 0; attempt < 30; attempt++) {
      // FB Changed (20261225): the fresh cache replaces the app-wide cache.
      // The old check is kept, commented, for history.
      // if (MapDataCache.instance.isLoaded) {
      if (cache.data != null) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    // FB Changed (20261225): the fresh cache replaces the app-wide cache.
    // The old checks are kept, commented, for history.
    // expect(MapDataCache.instance.isLoaded, isTrue);
    expect(cache.data, isNotNull);
    _expectOneLoad(bundle);
    // final MapData? cached = MapDataCache.instance.data;
    final MapData? cached = cache.data;
    expect(cached, isNotNull);
    // final MapData again = await MapDataCache.instance.load(bundle);
    final MapData again = await cache.load(bundle);
    expect(identical(again, cached), isTrue);
    _expectOneLoad(bundle);
    expect(find.byType(GlobeMap), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
