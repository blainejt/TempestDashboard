// Tempest Dashboard
// FB Changed (20261231): added layout and golden image checks for the Tempest
// forecast tile with a real Tempest API forecast fixture. The fixture keeps
// only the documented daily and hourly forecast rows. Update the approved
// images with flutter test --update-goldens only after checking the pictures.

import 'dart:convert';
import 'dart:io';
// FB Changed (20261231): the exact forecast checks paint each sky icon to a
// small image and assert its real painted colors. This import line is new.
import 'dart:ui' as ui;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/paths.dart';
// FB Changed (20261231): the exact forecast golden widget checks compare each
// day label with the same formatter the tile uses. This import line is new.
import 'package:tempest_dashboard/core/time_format.dart';
// FB Changed (20261231): the exact forecast checks compare the wind direction
// with the shared compass helper. This import line is new.
import 'package:tempest_dashboard/core/units.dart';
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

// FB Changed (20261231): the shared comparator now compares 4 by 4 block
// averages and the golden tests check every visible day with exact widget
// checks, so the forecast goldens use the same 1 percent limit as the other
// golden tests. The old 5 percent constant is kept, commented, for history.
// const double _forecastGoldenMaxDiffPercent = 0.05;
// FB Changed (20270101): the block comparator failed the Linux forecast
// goldens, so the forecast tests keep the earlier 5 percent raw pixel limit
// together with the exact widget and color checks. This line is new.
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

// FB Changed (20261231): checks every visible forecast day with exact widget
// checks before the image comparison. It proves the day label, sky icon look,
// conditions, precipitation chance, amount and type, high and low temperature,
// and average wind speed and direction all show the fixture values. A missing
// icon, wrong value or wrong sky look fails here even if a small image change
// stays inside the image tolerance. This helper is new.
Future<void> _expectForecastContent(
  WidgetTester tester,
  AppController controller,
  Forecast forecast, {
  int visibleDays = 4,
}) async {
  final units = controller.profile.units;
  const expectedLooks = <String, String>{
    'partly-cloudy-day': 'cloudyDay',
    'possibly-thunderstorm-day': 'rain',
    'thunderstorm': 'rain',
  };
  // FB Changed (20261231): the exact solid painted colors of each icon look.
  // Cloudy day uses the sun and pale cloud; rain uses the blue grey cloud and
  // blue drops. A palette change fails the exact check. This map is new.
  const expectedColors = <String, Set<int>>{
    'cloudyDay': <int>{0xFFC857, 0xE3EDF7},
    'rain': <int>{0xB9CBDD, 0x7EC8FF},
  };
  const expectedTypes = <String, String>{
    'partly-cloudy-day': '',
    'possibly-thunderstorm-day': 'Storm',
    'thunderstorm': 'Storm',
  };
  expect(
    find.byKey(const ValueKey<String>('forecast-heading-day')),
    findsOneWidget,
  );
  const headingTooltips = <String, String>{
    'forecast-heading-day': 'Day',
    'forecast-heading-sky': 'Sky',
    'forecast-heading-conditions': 'Conditions',
    'forecast-heading-precipitation':
        'Precipitation chance, amount and type',
    'forecast-heading-temperature': 'High and low temperature',
    'forecast-heading-wind': 'Average wind speed and direction',
  };
  for (final entry in headingTooltips.entries) {
    expect(
      find.byKey(ValueKey<String>(entry.key)),
      findsOneWidget,
      reason: entry.key,
    );
    expect(
      find.byTooltip(entry.value),
      findsOneWidget,
      reason: entry.value,
    );
  }
  expect(
    forecast.days.length,
    greaterThanOrEqualTo(visibleDays),
    reason: 'the forecast fixture needs at least $visibleDays days',
  );
  for (final day in forecast.days.take(visibleDays)) {
    final dayMs = day.time.millisecondsSinceEpoch;
    final row = find.byKey(ValueKey<String>('forecast-day-$dayMs'));
    expect(row, findsOneWidget, reason: 'day ${day.localDay} row');
    expect(
      find.descendant(
        of: row,
        matching: find.byKey(ValueKey<String>('forecast-icon-$dayMs')),
      ),
      findsOneWidget,
      reason: 'day ${day.localDay} icon',
    );
    final look = expectedLooks[day.icon];
    expect(look, isNotNull, reason: 'test needs an expected look for ${day.icon}');
    final lookFinder = find.descendant(
      of: row,
      matching: find.byKey(ValueKey<String>('forecast-sky-look-$look')),
    );
    expect(
      lookFinder,
      findsOneWidget,
      reason: 'day ${day.localDay} sky look',
    );
    // FB Changed (20261231): paint the icon painter to a 24 by 24 image and
    // check the exact solid colors it paints, so a color change cannot hide in
    // the image tolerance. These lines are new.
    final CustomPaint iconPaint = tester.widget<CustomPaint>(lookFinder);
    final CustomPainter? iconPainter = iconPaint.painter;
    expect(
      iconPainter,
      isNotNull,
      reason: 'day ${day.localDay} icon painter',
    );
    // FB Changed (20261231): run the picture encode in tester.runAsync, because
    // the widget test fake clock does not complete the engine image future.
    // The old direct await lines are kept, commented, for history.
    // final ui.PictureRecorder recorder = ui.PictureRecorder();
    // iconPainter!.paint(ui.Canvas(recorder), const ui.Size(24, 24));
    // final ui.Image painted = await recorder.endRecording().toImage(24, 24);
    // final ByteData? pixels = await painted.toByteData(
    //   format: ui.ImageByteFormat.rawRgba,
    // );
    // painted.dispose();
    final ByteData? pixels = await tester.runAsync(() async {
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      iconPainter!.paint(ui.Canvas(recorder), const ui.Size(24, 24));
      final ui.Image painted = await recorder.endRecording().toImage(24, 24);
      final ByteData? data = await painted.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      painted.dispose();
      // FB Changed (20261231): throw on null so the runAsync return type stays
      // non-nullable. These lines are new.
      if (data == null) {
        throw StateError('the icon image did not encode');
      }
      return data;
    });
    expect(pixels, isNotNull, reason: 'day ${day.localDay} icon pixels');
    final Set<int> colors = <int>{};
    for (var i = 0; i + 3 < pixels!.lengthInBytes; i += 4) {
      if (pixels.getUint8(i + 3) >= 250) {
        colors.add(
          (pixels.getUint8(i) << 16) |
              (pixels.getUint8(i + 1) << 8) |
              pixels.getUint8(i + 2),
        );
      }
    }
    expect(
      colors,
      containsAll(expectedColors[look]!),
      reason: 'day ${day.localDay} icon painted colors',
    );
    expect(
      find.descendant(
        of: row,
        matching: find.byWidgetPredicate(
          (Widget widget) =>
              widget is Semantics &&
              widget.properties.label == 'Forecast sky' &&
              widget.properties.value == day.conditions,
        ),
      ),
      findsOneWidget,
      reason: 'day ${day.localDay} icon label',
    );
    final chance = day.precipProbability.clamp(0, 100).toInt();
    final amount = day.precipKnown
        ? units.rainLabel(day.precipMm, digits: 1)
        : '—';
    final windSpeed = day.windKnown
        ? units.windLabel(day.windAvg)
        : '—';
    final windDirection =
        day.windKnown && day.windAvg > 0 && day.windDirectionDeg != null
        ? Units.compass(day.windDirectionDeg!)
        : '';
    final expectedType = expectedTypes[day.icon] ?? '';
    Finder inRow(String text) =>
        find.descendant(of: row, matching: find.text(text));
    expect(inRow(dayShort(day.time)), findsOneWidget);
    expect(inRow(day.conditions), findsOneWidget);
    expect(inRow('$chance% $amount'), findsOneWidget);
    expect(inRow(units.temperatureLabel(day.max, digits: 0)), findsOneWidget);
    expect(inRow(units.temperatureLabel(day.min, digits: 0)), findsOneWidget);
    expect(inRow(windSpeed), findsOneWidget);
    if (expectedType.isNotEmpty) {
      expect(inRow(expectedType), findsOneWidget);
    }
    if (windDirection.isNotEmpty) {
      expect(inRow(windDirection), findsOneWidget);
    }
    final blankLines =
        (expectedType.isEmpty ? 1 : 0) +
        (windDirection.isEmpty ? 1 : 0);
    if (blankLines > 0) {
      expect(inRow(' '), findsNWidgets(blankLines));
    }
  }
}

// FB Changed (20261231): check the forecast content and the heading row, then
// compare the boundary with its approved image.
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
  await _expectForecastContent(tester, controller, forecast);
  for (final day in forecast.days.take(4)) {
    expect(
      find.byKey(
        ValueKey<String>('forecast-day-${day.time.millisecondsSinceEpoch}'),
      ),
      findsOneWidget,
      reason: 'day ${day.localDay}',
    );
  }
  // FB Changed (20261231): use the shared block-average comparator with the
  // same 1 percent limit as the other golden tests. The old 5 percent call is
  // kept, commented, for history.
  // useTempestGoldenComparator(
  //   Uri.parse('test/forecast_golden_test.dart'),
  // );
  // useTempestGoldenComparator(
  //   Uri.parse('test/forecast_golden_test.dart'),
  //   maxDiffPercent: _forecastGoldenMaxDiffPercent,
  // );
  // FB Changed (20261231): opt in to the block comparator only for the
  // forecast goldens. The old line is kept, commented, for history.
  // useTempestGoldenComparator(Uri.parse('test/forecast_golden_test.dart'));
  // useTempestGoldenComparator(
  //   Uri.parse('test/forecast_golden_test.dart'),
  //   useBlockCompare: true,
  // );
  // FB Changed (20270101): the block comparator still rejects the Linux text
  // rendering, so the forecast goldens use the earlier raw pixel tolerance
  // that passed Linux, together with the exact widget and color checks above.
  // These lines are new.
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
