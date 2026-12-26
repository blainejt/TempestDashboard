// Tempest Dashboard
// FB Changed (20261226): added golden image tests for the globe views. The
// tests draw the North Pole view and a normal globe view with the bundled map
// data, then compare each drawn image with its approved PNG image in
// test/goldens/. Update the approved images with flutter test --update-goldens
// only after checking the new pictures.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/data/map/map_data_cache.dart';
import 'package:tempest_dashboard/ui/earth/globe_map.dart';

// FB Changed (20261226): the dark tile colour behind the globe in the approved
// images.
const Color _globeGoldenBackground = Color(0xFF07131F);

// FB Changed (20261226): loads the real bundled land and border files into a
// fresh cache, so the golden image shows the real map data and does not depend
// on the app-wide cache state or test order.
Future<MapDataCache> _loadedMapCache(WidgetTester tester) async {
  final MapDataCache cache = MapDataCache();
  await tester.runAsync(() async {
    await cache.load(rootBundle);
  });
  expect(cache.isLoaded, isTrue);
  final MapData? data = cache.data;
  expect(data, isNotNull);
  expect(
    data!.land.polygons,
    isNotEmpty,
    reason: 'the bundled land file must load for the golden tests',
  );
  expect(
    data.borders,
    isNotEmpty,
    reason: 'the bundled country border file must load for the golden tests',
  );
  return cache;
}

// FB Changed (20261226): pumps one GlobeMap inside a RepaintBoundary and
// compares the captured pixels with its approved PNG image.
Future<void> _expectGlobeGolden(
  WidgetTester tester, {
  required MapDataCache cache,
  required double centerLatitude,
  required double centerLongitude,
  required double zoom,
  required DateTime timeUtc,
  required String goldenPath,
}) async {
  const Key boundaryKey = ValueKey<String>('globe-golden-image');
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: Scaffold(
        backgroundColor: _globeGoldenBackground,
        body: Center(
          child: RepaintBoundary(
            key: boundaryKey,
            child: ColoredBox(
              color: _globeGoldenBackground,
              child: SizedBox(
                width: 240,
                height: 240,
                child: GlobeMap(
                  centerLatitude: centerLatitude,
                  centerLongitude: centerLongitude,
                  timeUtc: timeUtc,
                  zoom: zoom,
                  mapCache: cache,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  expect(tester.takeException(), isNull);
  await expectLater(
    find.byKey(boundaryKey),
    matchesGoldenFile(goldenPath),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

void main() {
  // FB Changed (20261226): compare a normal globe view with the approved
  // image. The December date puts a day and night edge across the view.
  testWidgets('the globe matches the approved image', (
    WidgetTester tester,
  ) async {
    final MapDataCache cache = await _loadedMapCache(tester);
    await _expectGlobeGolden(
      tester,
      cache: cache,
      centerLatitude: 20.0,
      centerLongitude: -30.0,
      zoom: 1.0,
      timeUtc: DateTime.utc(2026, 12, 25, 12),
      goldenPath: 'goldens/globe.png',
    );
  });

  // FB Changed (20261226): compare the North Pole bird's-eye view with the
  // approved image. The zoom and the June date show the Arctic land shapes in
  // daylight around the pole.
  testWidgets('the North Pole globe view matches the approved image', (
    WidgetTester tester,
  ) async {
    final MapDataCache cache = await _loadedMapCache(tester);
    await _expectGlobeGolden(
      tester,
      cache: cache,
      centerLatitude: 90.0,
      centerLongitude: 0.0,
      zoom: 2.0,
      timeUtc: DateTime.utc(2026, 6, 21, 12),
      goldenPath: 'goldens/globe_north_pole.png',
    );
  });
}
