// Tempest Console
// FB Changed (20261214): the pressure tile shows the chosen unit and prints a
// scale on the gauge and the line graph. This test renders both styles, so a
// bad painter or a clipped scale fails here.

import 'dart:io';
// FB Changed (20261221): the painted gauge test reads the pixels of a
// RepaintBoundary, so it needs the UI image format.
import 'dart:ui' as ui;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
// FB Changed (20261221): the painted gauge test needs the repaint boundary.
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/paths.dart';
import 'package:tempest_dashboard/core/paths.dart';
// import 'package:tempest_console/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// import 'package:tempest_console/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// import 'package:tempest_console/ui/tiles/tiles.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

void main() {
  testWidgets('the pressure tile shows its unit in both styles', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_pressure');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final now = DateTime.now().toUtc();
    controller.observation = Observation(
      time: now,
      windLull: 0,
      windAvg: 0,
      windGust: 0,
      windDirection: 0,
      pressure: 1013.2,
      temperature: 5,
      humidity: 60,
      illuminance: 0,
      uv: 0,
      solarRadiation: 0,
      rainAccumulated: 0,
      precipType: 0,
      strikeDistance: 0,
      strikeCount: 0,
      battery: 2.6,
      reportIntervalMinutes: 1,
      dayRain: 0,
      rainFinal: null,
      dayRainFinal: 0,
    );
    // A three hour history gives the line graph and the trend real data.
    controller.pressureHistory
      ..clear()
      ..addAll(<PressurePoint>[
        // Oldest first, then a steady rise of 1.5 mbar over three hours.
        for (var i = 6; i >= 0; i--)
          PressurePoint(
            now.subtract(Duration(minutes: i * 30)),
            1011.6 + (6 - i) * 0.25,
          ),
      ]);
    // FB Changed (20261214): the day's high and low with their times.
    controller.pressureDayHistory
      ..clear()
      ..addAll(<PressurePoint>[
        PressurePoint(now.subtract(const Duration(hours: 5)), 1009.8),
        PressurePoint(now.subtract(const Duration(hours: 2)), 1014.6),
      ]);
    const gaugeTile = TileSpec(
      id: 'pressure-gauge',
      type: 'pressure',
      title: 'Pressure',
      x: 0,
      y: 0,
      w: 3,
      h: 2,
      options: <String, dynamic>{'style': 'gauge', 'pressureUnit': 'inhg'},
    );
    const lineTile = TileSpec(
      id: 'pressure-line',
      type: 'pressure',
      title: 'Pressure',
      x: 0,
      y: 0,
      w: 3,
      h: 2,
      options: <String, dynamic>{'style': 'line', 'pressureUnit': 'mmhg'},
    );

    Future<void> show(TileSpec tile) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 250,
                height: 170,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await show(gaugeTile);
    expect(tester.takeException(), isNull);
    // 1013.2 mbar is 29.92 inches of mercury.
    // FB Changed (20261216): inHg keeps three decimal places. The old line is
    // kept, commented, for history.
    // expect(find.text('29.92'), findsOneWidget);
    expect(find.text('29.920'), findsOneWidget);
    expect(find.text('inHg'), findsOneWidget);
    expect(find.textContaining('hPa'), findsNothing);
    // FB Changed (20261214): both trends sit under the current value, above
    // the picture, and the day high and low follow them.
    final graph = find.byKey(const ValueKey('pressure-graph'));
    expect(graph, findsOneWidget);
    // FB Changed (20261214): the graph reaches the right edge of the tile.
    final tileRight = tester.getTopRight(find.byType(TileBuilder)).dx;
    expect(tester.getTopRight(graph).dx, greaterThan(tileRight - 20));
    // FB Changed (20261221): the gauge box fills the tile height like the
    // line graph. The old fixed 58 px gauge height is kept in this note for
    // history.
    final gaugeBox = tester.getSize(graph);
    expect(
      gaugeBox.height,
      closeTo(tester.getSize(find.byType(TileBuilder)).height, 0.5),
    );
    // FB Changed (20261215): three characters (24 px) of empty space sit
    // between the value text and the graph or gauge.
    final gap = find.byKey(const ValueKey('pressure-gap'));
    expect(gap, findsOneWidget);
    expect(tester.getSize(gap).width, 24);
    expect(
      tester.getTopRight(gap).dx,
      lessThanOrEqualTo(tester.getTopLeft(graph).dx + 0.01),
    );
    expect(find.text('1h'), findsOneWidget);
    expect(find.text('3h'), findsOneWidget);
    expect(find.text('Rising'), findsNWidgets(2));
    // FB Changed (20261216): the value text now reads 29.920 and the high,
    // low and trend rows keep three decimal places. The old lines are kept,
    // commented, for history.
    /*
    expect(
      tester.getTopLeft(find.text('1h')).dy,
      greaterThan(tester.getTopLeft(find.text('29.92')).dy),
    );
    // 1014.6 mbar is 29.96 inches, 1009.8 mbar is 29.82.
    expect(find.textContaining('H 29.96 '), findsOneWidget);
    expect(find.textContaining('L 29.82 '), findsOneWidget);
    // The one hour row shows a one hour change: 0.5 mbar in the hour, and the
    // three hour row 1.5 mbar.
    expect(find.textContaining('+0.01 inHg'), findsOneWidget);
    expect(find.textContaining('+0.04 inHg'), findsOneWidget);
    */
    expect(
      tester.getTopLeft(find.text('1h')).dy,
      greaterThan(tester.getTopLeft(find.text('29.920')).dy),
    );
    // 1014.6 mbar is 29.961 inches, 1009.8 mbar is 29.819.
    expect(find.textContaining('H 29.961 '), findsOneWidget);
    expect(find.textContaining('L 29.819 '), findsOneWidget);
    // The one hour row shows a one hour change: 0.5 mbar is 0.015 inHg in the
    // hour, and 1.5 mbar is 0.044 inHg over three hours.
    expect(find.textContaining('+0.015 inHg'), findsOneWidget);
    expect(find.textContaining('+0.044 inHg'), findsOneWidget);

    await show(lineTile);
    expect(tester.takeException(), isNull);
    expect(find.text('760.0'), findsOneWidget);
    expect(find.text('mmHg'), findsOneWidget);
    expect(find.text('Rising'), findsNWidgets(2));
    // FB Changed (20261214): the line reaches the right edge too.
    expect(
      tester.getTopRight(graph).dx,
      greaterThan(tester.getTopRight(find.byType(TileBuilder)).dx - 20),
    );
    // FB Changed (20261215): the line graph fills the tile height. The old
    // fixed 52 px height is kept in this note for history.
    expect(
      tester.getSize(graph).height,
      closeTo(tester.getSize(find.byType(TileBuilder)).height, 0.5),
    );
    // FB Changed (20261221): the gauge and the line graph take the same box.
    expect(tester.getSize(graph).width, closeTo(gaugeBox.width, 0.5));
    expect(tester.getSize(graph).height, closeTo(gaugeBox.height, 0.5));
    expect(find.textContaining('H 761.0 '), findsOneWidget);

    // FB Changed (20261214): a one row tile must scale the block, not overflow
    // it.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 150,
              height: 70,
              child: TileBuilder(tile: gaugeTile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  // FB Changed (20261214): the tile text size is a per tile setting.
  testWidgets('a tile text size makes the small text bigger', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_text');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.observation = Observation(
      time: DateTime.now().toUtc(),
      windLull: 0,
      windAvg: 0,
      windGust: 0,
      windDirection: 0,
      pressure: 1013.2,
      temperature: 5,
      humidity: 60,
      illuminance: 0,
      uv: 0,
      solarRadiation: 0,
      rainAccumulated: 0,
      precipType: 0,
      strikeDistance: 0,
      strikeCount: 0,
      battery: 2.6,
      reportIntervalMinutes: 1,
      dayRain: 0,
      rainFinal: null,
      dayRainFinal: 0,
    );

    Future<double?> sizeFor(
      Map<String, dynamic> options,
      String text,
    ) async {
      final tile = TileSpec(
        id: 'p-${options.hashCode}',
        type: 'pressure',
        title: 'Pressure',
        x: 0,
        y: 0,
        w: 2,
        h: 2,
        options: options,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 250,
                height: 170,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final widget = tester.widget<Text>(find.text(text));
      return widget.style?.fontSize;
    }

    // FB Changed (20261214): step 4 is normal, step 8 doubles the size. The
    // value stepper is separate from the label stepper.
    expect(
      await sizeFor(<String, dynamic>{'style': 'gauge', 'textSize': 4}, 'mbar'),
      closeTo(13, 0.01),
    );
    expect(
      await sizeFor(<String, dynamic>{'style': 'gauge', 'textSize': 8}, 'mbar'),
      closeTo(26, 0.01),
    );
    expect(
      await sizeFor(
        <String, dynamic>{'style': 'gauge', 'valueSize': 8},
        '1013.2',
      ),
      closeTo(76, 0.01),
    );
  });

  // FB Changed (20261215): a larger Value size grows the big number and leaves
  // the label size alone when the tile has room.
  testWidgets('a value size does not shrink the labels', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_value');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final now = DateTime.now().toUtc();
    controller.observation = Observation(
      time: now,
      windLull: 0,
      windAvg: 0,
      windGust: 0,
      windDirection: 0,
      pressure: 1013.2,
      temperature: 5,
      humidity: 60,
      illuminance: 0,
      uv: 0,
      solarRadiation: 0,
      rainAccumulated: 0,
      precipType: 0,
      strikeDistance: 0,
      strikeCount: 0,
      battery: 2.6,
      reportIntervalMinutes: 1,
      dayRain: 0,
      rainFinal: null,
      dayRainFinal: 0,
    );
    controller.pressureHistory
      ..clear()
      ..addAll(<PressurePoint>[
        for (var i = 6; i >= 0; i--)
          PressurePoint(
            now.subtract(Duration(minutes: i * 30)),
            1011.6 + (6 - i) * 0.25,
          ),
      ]);

    Future<List<double>> measure(int valueSize) async {
      final tile = TileSpec(
        id: 'p-value-$valueSize',
        type: 'pressure',
        title: 'Pressure',
        x: 0,
        y: 0,
        w: 3,
        h: 3,
        options: <String, dynamic>{
          'style': 'gauge',
          'valueSize': valueSize,
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                height: 300,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final label = tester.getRect(find.text('1h')).height;
      final number = tester
          .widget<Text>(find.text('1013.2'))
          .style!
          .fontSize!;
      return <double>[label, number];
    }

    final normal = await measure(4);
    final big = await measure(8);
    expect(big[0], closeTo(normal[0], 0.5));
    expect(big[1], greaterThan(normal[1]));
  });

  // FB Changed (20261221): the gauge dial is the largest round dial that fits
  // the box above the scale numbers, so a tall box gives a big dial and a
  // tiny box gives no dial and no crash.
  test('the pressure gauge dial fills its box', () {
    final tall = pressureGaugeGeometry(const Size(160, 140), 1.0);
    expect(tall.radius, greaterThan(60));
    // The arc top and its two ends stay inside the box, and the numbers keep
    // their strip at the bottom.
    expect(tall.centre.dy - tall.radius, greaterThanOrEqualTo(0));
    expect(
      tall.centre.dy + tall.radius * 0.588,
      lessThanOrEqualTo(140 - tall.labelSize * 1.3),
    );
    expect(tall.centre.dx - tall.radius, greaterThanOrEqualTo(0));
    expect(tall.centre.dx + tall.radius, lessThanOrEqualTo(160));
    // A narrow box limits the dial by its width.
    final narrow = pressureGaugeGeometry(const Size(80, 140), 1.0);
    expect(narrow.radius, closeTo(34, 0.01));
    // A bigger text size makes the numbers bigger, and a tiny box draws no
    // dial at all.
    final scaled = pressureGaugeGeometry(const Size(160, 140), 2.0);
    expect(scaled.labelSize, greaterThan(tall.labelSize));
    expect(pressureGaugeGeometry(const Size(20, 12), 1.0).radius, 0);
    expect(pressureGaugeGeometry(Size.zero, 1.0).radius, 0);
    expect(pressureGaugeGeometry(const Size(160, 140), double.nan).radius,
        greaterThan(0));
    // FB Changed (20261221): the edge gap grows with the box, so the ring and
    // ticks of a very large dial stay inside the box.
    final square = pressureGaugeGeometry(const Size(300, 300), 1.0);
    expect(square.centre.dx - square.radius, greaterThanOrEqualTo(10));
    expect(square.radius * 1.05, lessThanOrEqualTo(150));
    final huge = pressureGaugeGeometry(const Size(1300, 600), 1.0);
    expect(
      huge.centre.dy - huge.radius - huge.radius * 0.09 * 0.5,
      greaterThanOrEqualTo(0),
    );
    expect(huge.centre.dx - huge.radius, greaterThanOrEqualTo(0));
  });

  // FB Changed (20261221): the painted gauge shows a big dial that fills its
  // box like the line graph, and nothing is drawn outside the box.
  testWidgets('the painted pressure gauge fills its box with a large dial', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_gauge_px');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final now = DateTime.now().toUtc();
    controller.observation = Observation(
      time: now,
      windLull: 0,
      windAvg: 0,
      windGust: 0,
      windDirection: 0,
      pressure: 1013.2,
      temperature: 5,
      humidity: 60,
      illuminance: 0,
      uv: 0,
      solarRadiation: 0,
      rainAccumulated: 0,
      precipType: 0,
      strikeDistance: 0,
      strikeCount: 0,
      battery: 2.6,
      reportIntervalMinutes: 1,
      dayRain: 0,
      rainFinal: null,
      dayRainFinal: 0,
    );
    controller.pressureHistory
      ..clear()
      ..addAll(<PressurePoint>[
        for (var i = 6; i >= 0; i--)
          PressurePoint(
            now.subtract(Duration(minutes: i * 30)),
            1011.6 + (6 - i) * 0.25,
          ),
      ]);
    const gaugeTile = TileSpec(
      id: 'p-gauge-px',
      type: 'pressure',
      title: 'PRESSURE',
      x: 0,
      y: 0,
      w: 12,
      h: 1,
      options: <String, dynamic>{'style': 'gauge', 'pressureUnit': 'inhg'},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFF000000),
          body: Center(
            child: RepaintBoundary(
              key: const ValueKey('gauge-shot'),
              child: SizedBox(
                width: 380,
                height: 170,
                child: TileBuilder(tile: gaugeTile, controller: controller),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final graph = find.byKey(const ValueKey('pressure-graph'));
    expect(graph, findsOneWidget);
    final shot = find.byKey(const ValueKey('gauge-shot'));
    final origin = tester.getTopLeft(shot);
    final box = tester.getRect(graph).shift(-origin);
    final boundary = tester.renderObject<RenderRepaintBoundary>(shot);
    var imageWidth = 0;
    var imageHeight = 0;
    late List<int> pixels;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      imageWidth = image.width;
      imageHeight = image.height;
      image.dispose();
      if (data == null) {
        throw StateError('The gauge shot has no pixels.');
      }
      pixels = data.buffer.asUint8List();
    });
    final left = box.left.floor();
    final top = box.top.floor();
    final right = box.right.ceil();
    final bottom = box.bottom.ceil();
    // The corner of the gauge area has no drawing, so it is the background
    // to compare every other pixel with.
    final bgIndex = ((top + 1) * imageWidth + (left + 1)) * 4;
    final bgR = pixels[bgIndex];
    final bgG = pixels[bgIndex + 1];
    final bgB = pixels[bgIndex + 2];
    var painted = 0;
    var outside = 0;
    var minX = imageWidth;
    var maxX = -1;
    var minY = imageHeight;
    var maxY = -1;
    for (var y = top - 2; y < bottom + 2; y++) {
      if (y < 0 || y >= imageHeight) {
        continue;
      }
      for (var x = left - 2; x < right + 2; x++) {
        if (x < 0 || x >= imageWidth) {
          continue;
        }
        final i = (y * imageWidth + x) * 4;
        final diff =
            (pixels[i] - bgR).abs() +
            (pixels[i + 1] - bgG).abs() +
            (pixels[i + 2] - bgB).abs();
        if (diff <= 30) {
          continue;
        }
        if (x < left || x >= right || y < top || y >= bottom) {
          outside++;
          continue;
        }
        painted++;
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
    // A big dial: the paint spans most of the gauge box height and width.
    expect(painted, greaterThan(500));
    expect(maxX - minX + 1, greaterThan(((right - left) * 0.8).round()));
    expect(maxY - minY + 1, greaterThan(((bottom - top) * 0.75).round()));
    // Nothing is drawn outside the gauge box.
    expect(outside, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
