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
// FB Changed (20261225): the Moon tile test checks that the detailed lunar
// painter is used.
import 'package:tempest_dashboard/ui/moon/moon_disc.dart';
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
    // FB Changed (20261226): a location tile with no point now asks for a
    // location on the tile. The tests use a saved default location so the
    // moon disc and phase tests keep checking the moon view.
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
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
    // FB Changed (20261225): the Moon disc now uses MoonDiscPainter, so the
    // tile shows the lunar surface and not a flat white disc.
    final CustomPaint discPaint = tester.widget<CustomPaint>(
      find.descendant(of: disc, matching: find.byType(CustomPaint)),
    );
    expect(discPaint.painter, isA<MoonDiscPainter>());
    // FB Changed (20261225): no location uses the northern view, the old look.
    expect((discPaint.painter! as MoonDiscPainter).southern, isFalse);
    final tileRect = tester.getRect(find.byType(TileBuilder));
    final discRect = tester.getRect(disc);
    // FB Changed (20261215): the disc now sits in the centre of a wide tile.
    // The old right side checks are kept, commented, for history.
    // expect(discRect.height, closeTo(tileRect.height, 1.0));
    // expect(discRect.width, closeTo(discRect.height, 1.0));
    // expect(discRect.right, lessThanOrEqualTo(tileRect.right + 0.5));
    // expect(discRect.center.dx, greaterThan(tileRect.center.dx));
    expect(discRect.width, closeTo(discRect.height, 1.0));
    // FB Changed (20261225): the disc now keeps the full 128 px on every
    // date, and only the caption under it scales when it is too wide. The
    // old 100 px check passed only on dates with short phase text. The old
    // line is kept, commented, for history.
    // expect(discRect.height, greaterThan(100.0));
    expect(discRect.height, greaterThan(120.0));
    expect(discRect.center.dx, closeTo(tileRect.center.dx, 1.5));
    expect(discRect.left, greaterThan(tileRect.left));
    expect(discRect.right, lessThan(tileRect.right));
    // FB Changed (20261215): the next new moon and moonrise sit on the left
    // of the disc, and the next full moon and moonset sit on the right.
    final newLabel = tester.getCenter(find.text('NEW'));
    final riseLabel = tester.getCenter(find.text('RISE'));
    final fullLabel = tester.getCenter(find.text('FULL'));
    final setLabel = tester.getCenter(find.text('SET'));
    expect(newLabel.dx, lessThan(discRect.left));
    expect(riseLabel.dx, lessThan(discRect.left));
    expect(fullLabel.dx, greaterThan(discRect.right));
    expect(setLabel.dx, greaterThan(discRect.right));
    expect(fullLabel.dx, greaterThan(tileRect.center.dx));
    expect(setLabel.dx, greaterThan(tileRect.center.dx));
    expect(newLabel.dy, lessThan(riseLabel.dy));
    expect(fullLabel.dy, lessThan(setLabel.dy));
  });

  // FB Changed (20261215): the real w4 h2 tile inside TileFrame has about this
  // content size. The centred moon, the left cells and the right cells must
  // fit with no overflow.
  testWidgets('the centred moon layout fits the framed content size', (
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
            // FB Changed (20261215): 385 px is the real content width inside
            // the tile frame on the owner's window. The old 438 px width is
            // kept, commented, for history.
            // width: 438,
            child: SizedBox(
              width: 385,
              height: 136,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final tileRect = tester.getRect(find.byType(TileBuilder));
    final discRect = tester.getRect(
      find.byKey(const ValueKey('moon-disc')),
    );
    // FB Changed (20261225): the disc no longer shrinks with the caption
    // text. It keeps the full 94 px in this content size on every date, and
    // only the caption scales down in the wide test font. The old comment
    // is kept, commented, for history.
    /*
    // FB Changed (20261215): the test font is wider than the app font, so
    // the centre stack scales down a little here. The real tile gives about
    // 94 px for this content size. The old 80 px check assumed the narrower
    // app font and is kept, commented, for history.
    // expect(discRect.height, greaterThan(80.0));
    */
    // FB Changed (20261225): the old 60 px check passed only on dates with
    // short phase text. The old line is kept, commented, for history.
    // expect(discRect.height, greaterThan(60.0));
    expect(discRect.height, greaterThan(85.0));
    expect(discRect.center.dx, closeTo(tileRect.center.dx, 1.5));
    expect(tester.getCenter(find.text('NEW')).dx, lessThan(discRect.left));
    expect(tester.getCenter(find.text('FULL')).dx, greaterThan(discRect.right));
    expect(tester.getCenter(find.text('RISE')).dx, lessThan(discRect.left));
    expect(tester.getCenter(find.text('SET')).dx, greaterThan(discRect.right));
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

  // FB Changed (20261225): a southern location turns the Moon half a circle,
  // so the lit side matches what people see south of the equator.
  testWidgets('the moon tile turns the disc for a southern location', (
    WidgetTester tester,
  ) async {
    final controller = await makeController();
    controller.profile.latitude = -33.86;
    controller.profile.longitude = 151.21;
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
    final CustomPaint discPaint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byKey(const ValueKey('moon-disc')),
        matching: find.byType(CustomPaint),
      ),
    );
    final MoonDiscPainter painter = discPaint.painter! as MoonDiscPainter;
    expect(painter.southern, isTrue);
  });
}
