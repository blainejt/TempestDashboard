// Tempest Dashboard
// FB Changed (20261215): tests for the Sun tile's Earth daylight picture. This
// test renders the tile and checks the picture and the sun data show together.

import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

void main() {
  testWidgets('the sun tile shows the Earth daylight picture beside the data', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_sun_tile');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    const tile = TileSpec(
      id: 'sun',
      type: 'sun',
      title: 'Sun',
      x: 0,
      y: 0,
      w: 4,
      h: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 460,
              height: 170,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // FB Changed (20261215): the sun data is still there.
    expect(find.text('Daylight'), findsOneWidget);
    // FB Changed (20261215): the Earth picture sits to the right of the data
    // in a wide tile and keeps the 2 to 1 map shape.
    final earth = find.byKey(const ValueKey('sun-earth'));
    expect(earth, findsOneWidget);
    final earthSize = tester.getSize(earth);
    expect(earthSize.width / earthSize.height, closeTo(2, 0.05));
    expect(tester.getTopLeft(earth).dx, greaterThan(160));
    // FB Changed (20261215): stop the minute timer and image work when the
    // tile goes away.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261215): a standard two column tile keeps the data and shows
  // the Earth picture beside it without an overflow.
  testWidgets('the sun tile works in a two column size', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_sun_small');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    const tile = TileSpec(
      id: 'sun',
      type: 'sun',
      title: 'Sun',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 205,
              height: 132,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Daylight'), findsOneWidget);
    final earth = find.byKey(const ValueKey('sun-earth'));
    expect(earth, findsOneWidget);
    final earthSize = tester.getSize(earth);
    expect(earthSize.width / earthSize.height, closeTo(2, 0.05));
    expect(earthSize.width, greaterThan(40));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
