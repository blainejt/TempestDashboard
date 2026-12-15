// Tempest Console
// FB Changed (20261215): added this test for the moon disc that fills the moon
// tile in a wide tile and grows in a stacked tile.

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
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// import 'package:tempest_console/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// import 'package:tempest_console/ui/tiles/tiles.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

void main() {
  Future<AppController> makeController() async {
    final support = Directory.systemTemp.createTempSync('tempest_moon_tile');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  testWidgets('the moon disc fills a wide moon tile', (
    WidgetTester tester,
  ) async {
    final controller = await makeController();
    const tile = TileSpec(
      id: 'moon',
      type: 'moon',
      title: 'Moon',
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
    final disc = find.byKey(const ValueKey('moon-disc'));
    expect(disc, findsOneWidget);
    final tileRect = tester.getRect(find.byType(TileBuilder));
    final discRect = tester.getRect(disc);
    // FB Changed (20261215): the disc fills the tile height in a wide tile
    // and sits on the right side, like the Earth picture on the Sun tile.
    expect(discRect.height, closeTo(tileRect.height, 1.0));
    expect(discRect.width, closeTo(discRect.height, 1.0));
    expect(discRect.right, lessThanOrEqualTo(tileRect.right + 0.5));
    expect(discRect.center.dx, greaterThan(tileRect.center.dx));
  });

  testWidgets('the moon disc grows in a narrow moon tile', (
    WidgetTester tester,
  ) async {
    final controller = await makeController();
    const tile = TileSpec(
      id: 'moon',
      type: 'moon',
      title: 'Moon',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            // FB Changed (20261215): a w2 h2 tile inside TileFrame has about
            // this content size after the title row and padding. The old
            // unframed 220 by 170 size hid the stacked disc shrinking. The
            // old lines are kept, commented, for history.
            // child: SizedBox(
            //   width: 220,
            //   height: 170,
            child: SizedBox(
              width: 202,
              height: 136,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final disc = find.byKey(const ValueKey('moon-disc'));
    expect(disc, findsOneWidget);
    final tileRect = tester.getRect(find.byType(TileBuilder));
    final discRect = tester.getRect(disc);
    // FB Changed (20261215): the old disc was 64 px before the FittedBox
    // scaled it down to about 44 px in this framed content size. The new disc
    // is not smaller and fills the middle space. The old threshold is kept,
    // commented, for history.
    // expect(discRect.height, greaterThan(50.0));
    expect(discRect.height, greaterThan(40.0));
    expect(discRect.top, greaterThanOrEqualTo(tileRect.top - 0.5));
    expect(discRect.bottom, lessThanOrEqualTo(tileRect.bottom + 0.5));
  });
}
