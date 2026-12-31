// Tempest Dashboard
// FB Changed (20261231): added layout and golden image checks for the Tempest
// forecast tile with a real Tempest API forecast fixture. The fixture keeps
// only the documented daily and hourly forecast rows. Update the approved
// images with flutter test --update-goldens only after checking the pictures.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

// FB Changed (20261231): use the shared comparator that allows a small pixel
// difference between operating systems.
import 'golden_support.dart';

// FB Changed (20261231): the dark tile colour behind the forecast tile in the
// approved images, like the dark dashboard theme.
const Color _forecastGoldenBackground = Color(0xFF07131F);

// FB Changed (20261231): the approved image boundary key.
const Key _forecastGoldenBoundary = ValueKey<String>(
  'forecast-golden-image',
);

// FB Changed (20261231): the forecast tile is text heavy, and Flutter draws the
// test text a few percent differently on Windows and Linux. Allow 5 percent of
// pixels to differ so one approved image works on both systems, while a layout
// or content change still fails. This constant is new.
const double _forecastGoldenMaxDiffPercent = 0.05;

// FB Changed (20261231): parse the real Tempest forecast fixture once per test.
Forecast _loadForecastFixture() {
  final raw = jsonDecode(
    File('test/fixtures/tempest_forecast_real.json').readAsStringSync(),
  );
  expect(raw, isA<Map<String, dynamic>>());
  return Forecast.fromJson(raw as Map<String, dynamic>);
}

// FB Changed (20261231): pump the Tempest forecast tile in a fixed size box on
// the dark background, inside a RepaintBoundary for the golden image.
Future<void> _pumpForecastTile(
  WidgetTester tester, {
  required AppController controller,
  required int columns,
  required double width,
  required double height,
}) async {
  final tile = TileSpec(
    id: 'forecast',
    type: 'forecast',
    title: 'Forecast',
    x: 0,
    y: 0,
    // FB Changed (20261231): the tile width is a double so half steps work.
    // The old line is kept, commented, for history.
    // w: columns,
    w: columns.toDouble(),
    h: 3,
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(
        backgroundColor: _forecastGoldenBackground,
        body: Center(
          child: RepaintBoundary(
            key: _forecastGoldenBoundary,
            child: ColoredBox(
              color: _forecastGoldenBackground,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: SizedBox(
                  width: width,
                  height: height,
                  child: TileBuilder(tile: tile, controller: controller),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

// FB Changed (20261231): check the first four fixture days and the heading row
// are present, then compare the boundary with its approved image.
Future<void> _expectForecastGolden(
  WidgetTester tester, {
  required AppController controller,
  required Forecast forecast,
  required int columns,
  required double width,
  required double height,
  required String goldenPath,
}) async {
  await _pumpForecastTile(
    tester,
    controller: controller,
    columns: columns,
    width: width,
    height: height,
  );
  expect(tester.takeException(), isNull);
  expect(
    find.byKey(const ValueKey<String>('forecast-heading-day')),
    findsOneWidget,
  );
  expect(
    find.byTooltip('Average wind speed and direction'),
    findsOneWidget,
  );
  for (final day in forecast.days.take(4)) {
    expect(
      find.byKey(
        ValueKey<String>('forecast-day-${day.time.millisecondsSinceEpoch}'),
      ),
      findsOneWidget,
      reason: 'day ${day.localDay}',
    );
  }
  // FB Changed (20261231): the forecast tile is text heavy, so allow 5 percent
  // of pixels to differ between Windows and Linux. The old call is kept,
  // commented, for history.
  // useTempestGoldenComparator(
  //   Uri.parse('test/forecast_golden_test.dart'),
  // );
  useTempestGoldenComparator(
    Uri.parse('test/forecast_golden_test.dart'),
    maxDiffPercent: _forecastGoldenMaxDiffPercent,
  );
  await expectLater(
    find.byKey(_forecastGoldenBoundary),
    matchesGoldenFile(goldenPath),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

void main() {
  // FB Changed (20261231): a normal 4 by 3 Tempest tile with the real forecast
  // fixture matches its approved image.
  testWidgets('the real Tempest forecast matches the approved 4 by 3 image', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_forecast_golden_4x3',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final forecast = _loadForecastFixture();
    controller.forecast = forecast;
    await _expectForecastGolden(
      tester,
      controller: controller,
      forecast: forecast,
      columns: 4,
      width: 452,
      height: 263,
      goldenPath: 'goldens/forecast_real_4x3.png',
    );
  });

  // FB Changed (20261231): a wider 6 by 3 Tempest tile with the real forecast
  // fixture matches its approved image.
  testWidgets('the real Tempest forecast matches the approved 6 by 3 image', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_forecast_golden_6x3',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final forecast = _loadForecastFixture();
    controller.forecast = forecast;
    await _expectForecastGolden(
      tester,
      controller: controller,
      forecast: forecast,
      columns: 6,
      width: 680,
      height: 263,
      goldenPath: 'goldens/forecast_real_6x3.png',
    );
  });

  // FB Changed (20261231): a narrow Tempest tile keeps its columns and does not
  // overflow with the real forecast fixture.
  testWidgets('the real Tempest forecast fits a narrow tile', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_forecast_golden_narrow',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final forecast = _loadForecastFixture();
    controller.forecast = forecast;
    await _expectForecastGolden(
      tester,
      controller: controller,
      forecast: forecast,
      columns: 2,
      width: 190,
      height: 170,
      goldenPath: 'goldens/forecast_real_narrow.png',
    );
  });
}
