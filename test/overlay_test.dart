// Tempest Console
// FB Changed (20261213): proves that a radar tile opens the large live view on
// a click, and that the close button removes it. The window itself cannot be
// clicked in a headless check, so this test stands in for that click.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/paths.dart';
import 'package:tempest_dashboard/core/paths.dart';
// import 'package:tempest_console/data/sources/image_source.dart';
import 'package:tempest_dashboard/data/sources/image_source.dart';
// FB Changed (20261221): the city labels were removed on request, so this
// import is no longer used. The old import line is kept, commented, for
// history.
// import 'package:tempest_dashboard/data/map/us_cities.dart';
// FB Changed (20261213): the new tests set map boxes and line points.
// import 'package:tempest_console/data/sources/registry.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// import 'package:tempest_console/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// import 'package:tempest_console/ui/tiles/tiles.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

// A 1 by 1 transparent PNG. The test only needs bytes that decode.
final Uint8List _onePixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

void main() {
  testWidgets('a radar tile opens and closes the large live view', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_overlay');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.radarFrames = <ImageFrame>[
      ImageFrame(
        bytes: _onePixel,
        time: DateTime.now(),
        sourceId: 'test',
        attribution: 'Test source',
        licence: 'Test licence',
      ),
    ];
    const tile = TileSpec(
      id: 'radar',
      type: 'radar',
      title: 'Radar',
      x: 0,
      y: 0,
      w: 4,
      h: 3,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              height: 300,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(Dialog), findsNothing);
    await tester.tap(find.byTooltip('Open large Radar view'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(Dialog), findsOneWidget);
    expect(
      find.text('Live view. Press Esc or click outside to close.'),
      findsOneWidget,
    );

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(Dialog), findsNothing);
  });

  // FB Changed (20261213): prove the satellite tile draws the bundled country
  // and state lines, not only that the files parse.
  testWidgets('the satellite tile draws country and state lines', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_sat');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.satelliteFrames = <ImageFrame>[_frame()];
    controller.satelliteBounds = const LatLngBounds(
      south: 30,
      west: -104,
      north: 40,
      east: -94,
    );
    controller.borders = const <List<LatLng>>[
      <LatLng>[LatLng(36, -100), LatLng(36, -99)],
    ];
    controller.stateBorders = const <List<LatLng>>[
      <LatLng>[LatLng(35, -100), LatLng(35, -99)],
    ];
    await tester.pumpWidget(
      _app(
        const TileSpec(
          id: 'sat',
          type: 'satellite',
          title: 'Satellite',
          x: 0,
          y: 0,
          w: 4,
          h: 3,
        ),
        controller,
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('country-lines')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('state-lines')),
      findsOneWidget,
    );
  });

  // FB Changed (20261213): prove the local radar tile draws the road image.
  testWidgets('the local radar tile draws the road overlay', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_roads');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.localRadarFrames = <ImageFrame>[_frame()];
    controller.localRadarBounds = const LatLngBounds(
      south: 32.5,
      west: -100.5,
      north: 38.0,
      east: -94.1,
    );
    controller.localRadarRoads = _frame();
    await tester.pumpWidget(
      _app(
        const TileSpec(
          id: 'local',
          type: 'localRadar',
          title: 'Local radar',
          x: 0,
          y: 0,
          w: 4,
          h: 3,
        ),
        controller,
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('local-radar-roads')),
      findsOneWidget,
    );
  });

  // FB Changed (20261221): the city labels were removed on request, so the
  // local radar tile now draws only the county lines. The old test is kept,
  // commented, for history.
  /*
  testWidgets('the local radar tile draws county lines and city labels', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_counties');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.localRadarFrames = <ImageFrame>[_frame()];
    controller.localRadarBounds = const LatLngBounds(
      south: 32.5,
      west: -100.5,
      north: 38.0,
      east: -94.1,
    );
    controller.localRadarCounties = _frame();
    controller.usCities = const <CityReference>[
      CityReference(
        name: 'Oklahoma City',
        state: 'OK',
        latitude: 35.4676,
        longitude: -97.5164,
        population: 700000,
      ),
      CityReference(
        name: 'Tulsa',
        state: 'OK',
        latitude: 36.154,
        longitude: -95.9928,
        population: 400000,
      ),
    ];
    await tester.pumpWidget(
      _app(
        const TileSpec(
          id: 'local',
          type: 'localRadar',
          title: 'Local radar',
          x: 0,
          y: 0,
          w: 4,
          h: 3,
        ),
        controller,
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('local-radar-counties')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-cities')),
      findsOneWidget,
    );
  });
  */
  // FB Changed (20261221): prove the local radar tile draws the county line
  // overlay and no city labels.
  testWidgets('the local radar tile draws county lines', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_counties');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.localRadarFrames = <ImageFrame>[_frame()];
    controller.localRadarBounds = const LatLngBounds(
      south: 32.5,
      west: -100.5,
      north: 38.0,
      east: -94.1,
    );
    controller.localRadarCounties = _frame();
    await tester.pumpWidget(
      _app(
        const TileSpec(
          id: 'local',
          type: 'localRadar',
          title: 'Local radar',
          x: 0,
          y: 0,
          w: 4,
          h: 3,
        ),
        controller,
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('local-radar-counties')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('local-radar-cities')),
      findsNothing,
    );
  });
}

// FB Changed (20261213): the same one-pixel frame for every new test.
ImageFrame _frame() => ImageFrame(
  bytes: _onePixel,
  time: DateTime.now(),
  sourceId: 'test',
  attribution: 'Test source',
  licence: 'Test licence',
);

// FB Changed (20261213): one tile in a fixed box, so the layout is stable.
Widget _app(TileSpec tile, AppController controller) => MaterialApp(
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
