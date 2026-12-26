// Tempest Dashboard
// FB Changed (20261226): focused widget tests for the location tiles that use
// their own point (Sun, Moon, Cyclone, Santa) and the no-point message.

import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/paths.dart';
// FB Changed (20261226): these tests check Alerts and Air tiles with no point
// and legacy default runtime data.
import 'package:tempest_dashboard/data/sources/air.dart';
import 'package:tempest_dashboard/data/sources/alerts.dart';
import 'package:tempest_dashboard/data/sources/cyclone.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/moon/moon_disc.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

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

AppController _controller(Directory support, {DateTime Function()? now}) {
  return AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
    now: now,
  );
}

Future<void> _pumpTiles(
  WidgetTester tester,
  AppController controller,
  List<TileSpec> tiles, {
  double width = 360,
  double height = 230,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: tiles
                .map(
                  (tile) => SizedBox(
                    width: width,
                    height: height,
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
  testWidgets('two Sun tiles at different latitudes show different sunrises',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_sun');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.layout = const LayoutSpec(
      id: 'main',
      name: 'Main',
      grid: GridSpec(columns: 12, rowHeight: 96, gap: 8, padding: 12),
      pages: <PageSpec>[
        PageSpec(
          id: 'page1',
          name: 'Page 1',
          tiles: <TileSpec>[
            TileSpec(
              id: 'north',
              type: 'sun',
              title: 'Sun',
              x: 0,
              y: 0,
              w: 4,
              h: 3,
              options: <String, dynamic>{
                'latitude': 60.0,
                'longitude': -89.0,
              },
            ),
            TileSpec(
              id: 'south',
              type: 'sun',
              title: 'Sun',
              x: 4,
              y: 0,
              w: 4,
              h: 3,
              options: <String, dynamic>{
                'latitude': 10.0,
                'longitude': -89.0,
              },
            ),
          ],
        ),
      ],
    );
    await _pumpTiles(
      tester,
      controller,
      controller.layout!.pages.first.tiles,
      height: 260,
    );
    expect(tester.takeException(), isNull);
    final rises = tester
        .widgetList<Text>(find.textContaining('Rise '))
        .map((text) => text.data)
        .whereType<String>()
        .toSet();
    expect(rises.length, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('the Moon tile turns the disc for its own southern point',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_moon');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final north = _tile(
      'north',
      'moon',
      options: <String, dynamic>{'latitude': 40.0, 'longitude': -75.0},
    );
    final south = _tile(
      'south',
      'moon',
      options: <String, dynamic>{'latitude': -33.86, 'longitude': 151.21},
    );
    await _pumpTiles(tester, controller, <TileSpec>[north, south]);
    expect(tester.takeException(), isNull);
    final southern = <bool>[];
    for (final paint in tester.widgetList<CustomPaint>(
      find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is MoonDiscPainter,
      ),
    )) {
      southern.add((paint.painter! as MoonDiscPainter).southern);
    }
    expect(southern.contains(true), isTrue);
    expect(southern.contains(false), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('two Cyclone tiles filter storms by their own point',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_cyclone');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.storms = <Storm>[
      Storm(
        id: 's1',
        name: 'Near Storm',
        source: 'NHC',
        latitude: 41.0,
        longitude: -89.0,
        windKph: 100,
        alertLevel: 'Orange',
      ),
    ];
    final near = _tile(
      'near',
      'cyclone',
      options: <String, dynamic>{'latitude': 40.0, 'longitude': -89.0},
    );
    final far = _tile(
      'far',
      'cyclone',
      options: <String, dynamic>{'latitude': 10.0, 'longitude': 100.0},
    );
    await _pumpTiles(tester, controller, <TileSpec>[near, far]);
    expect(tester.takeException(), isNull);
    expect(find.text('Near Storm'), findsOneWidget);
    expect(find.text('No tropical storms nearby'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Santa uses the tile point for the arrival text',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_santa');
    addTearDown(() => support.deleteSync(recursive: true));
    final now = DateTime.utc(2026, 12, 24, 11, 20);
    final controller = _controller(support, now: () => now);
    addTearDown(controller.dispose);
    final first = _tile(
      'first',
      'santa',
      options: <String, dynamic>{'latitude': 40.0, 'longitude': -89.0},
    );
    final second = _tile(
      'second',
      'santa',
      options: <String, dynamic>{'latitude': 35.67, 'longitude': -97.51},
    );
    await _pumpTiles(tester, controller, <TileSpec>[first, second]);
    expect(tester.takeException(), isNull);
    final arrivals = tester
        .widgetList<Text>(
          find.byKey(const ValueKey('santa-arrival')),
        )
        .map((text) => text.data ?? '')
        .toList();
    expect(arrivals, hasLength(2));
    expect(arrivals[0], isNot(arrivals[1]));
    expect(arrivals[0], contains('40.00, -89.00'));
    expect(arrivals[1], contains('35.67, -97.51'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('a location tile without any point asks for a location on the tile',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_none');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final sun = _tile('sun', 'sun');
    await _pumpTiles(tester, controller, <TileSpec>[sun]);
    expect(find.text('Set a location on this tile'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261226): a Cyclone tile needs its own point. With no point
  // it asks for a location on the tile instead of showing every storm.
  testWidgets('a Cyclone tile without any point asks for a location on the tile',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_cyclone_none');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.storms = <Storm>[
      Storm(
        id: 's1',
        name: 'Near Storm',
        source: 'NHC',
        latitude: 41.0,
        longitude: -89.0,
        windKph: 100,
        alertLevel: 'Orange',
      ),
    ];
    final cyclone = _tile('cyclone', 'cyclone');
    await _pumpTiles(tester, controller, <TileSpec>[cyclone]);
    expect(tester.takeException(), isNull);
    expect(find.text('Set a location on this tile'), findsOneWidget);
    expect(find.text('Near Storm'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261226): the Santa tile needs a point only for the arrival
  // line. With no point it asks for a location on the tile and does not show
  // the map.
  testWidgets('a Santa tile without any point asks for a location on the tile',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_loc_santa_none');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    final santa = _tile('santa', 'santa');
    await _pumpTiles(tester, controller, <TileSpec>[santa]);
    expect(tester.takeException(), isNull);
    expect(find.text('Set a location on this tile'), findsOneWidget);
    expect(find.byKey(const ValueKey('santa-map')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261226): Alerts and Air tiles with no point hide legacy
  // default runtime data and ask for a location on the tile.
  testWidgets('Alerts and Air tiles without a point hide default data',
      (WidgetTester tester) async {
    final support =
        Directory.systemTemp.createTempSync('tempest_loc_alerts_air_none');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.alerts = <WeatherAlert>[
      WeatherAlert(
        id: 'legacy',
        title: 'Legacy Alert',
        severity: 'Moderate',
        source: 'NWS',
      ),
    ];
    controller.air = AirQuality(
      stationName: 'Legacy Air',
      distanceKm: 2.0,
      pm25: 5.0,
      pm10: 10.0,
      updated: DateTime.utc(2026, 12, 26, 12),
      licence: 'Test',
    );
    final alerts = _tile('alerts', 'alerts');
    await _pumpTiles(tester, controller, <TileSpec>[alerts]);
    expect(tester.takeException(), isNull);
    expect(find.text('Set a location on this tile'), findsOneWidget);
    expect(find.text('Legacy Alert'), findsNothing);
    final air = _tile('air', 'air');
    await _pumpTiles(tester, controller, <TileSpec>[air]);
    expect(tester.takeException(), isNull);
    expect(find.text('Set a location on this tile'), findsOneWidget);
    expect(find.textContaining('Legacy Air'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
