// Tempest Console
// FB Changed (20261215): the lightning tile now has a bolt icon and flashes
// when a new strike is detected. This test drives that animation.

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

void main() {
  testWidgets('the lightning bolt flashes when a strike is detected', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_lightning_tile',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    // FB Changed (20261222): a station is set with no data yet, so the tile
    // shows its placeholder layout. With no station it says it needs one.
    controller.token = 'test-token';
    controller.profile.stationId = '123';
    const tile = TileSpec(
      id: 'lightning',
      type: 'lightning',
      title: 'Lightning',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );
    Future<void> show() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 220,
                height: 170,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
    }

    await show();
    await tester.pump();
    expect(tester.takeException(), isNull);
    final icon = find.byKey(const ValueKey('lightning-icon'));
    expect(icon, findsOneWidget);
    // FB Changed (20261215): the drawn bolt is bigger than the old 44 px icon.
    final iconSize = tester.getSize(icon);
    expect(iconSize.width, greaterThan(60));
    expect(iconSize.height, greaterThan(100));
    // FB Changed (20261215): the clip is the full icon area, not only the
    // fitted icon box, so the whole bolt can grow on a normal tile.
    final iconArea = find.byKey(const ValueKey('lightning-icon-area'));
    expect(iconArea, findsOneWidget);
    final areaSize = tester.getSize(iconArea);
    expect(areaSize.width, greaterThan(80));
    expect(areaSize.height, greaterThan(150));
    // FB Changed (20261215): the 14% pulse fits inside the full icon area on
    // a normal tile, so the top and bottom are not clipped.
    expect(areaSize.width, greaterThan(iconSize.width * 1.14));
    expect(areaSize.height, greaterThan(iconSize.height * 1.14));
    // The idle tile has no warm flash background, so it matches the others.
    final flash = find.byKey(const ValueKey('lightning-flash'));
    final idleBox = tester.widget<Container>(flash);
    final idleColour = (idleBox.decoration! as BoxDecoration).color;
    expect(idleColour, isNull);

    // A new strike starts the flash and the bolt pulse.
    controller.lastStrike = Strike(
      time: DateTime.now().toUtc(),
      distanceKm: 5,
    );
    await show();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 325));
    expect(tester.takeException(), isNull);
    final flashBox = tester.widget<Container>(flash);
    final flashColour = (flashBox.decoration! as BoxDecoration).color;
    expect(flashColour, isNotNull);
    expect(flashColour!.a, greaterThan(0.0));
    final pulse = tester.widget<Transform>(
      find.byKey(const ValueKey('lightning-bolt-pulse')),
    );
    expect(pulse.transform.getMaxScaleOnAxis(), greaterThan(1.0));

    // After the flash ends, the tile returns to its normal background.
    await tester.pump(const Duration(milliseconds: 400));
    final doneBox = tester.widget<Container>(flash);
    expect((doneBox.decoration! as BoxDecoration).color, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  // FB Changed (20261215): a one-column or short lightning tile must keep the
  // bigger icon without an overflow.
  testWidgets('narrow and short lightning tiles keep the icon', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_lightning_narrow',
    );
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    // FB Changed (20261222): a station is set with no data yet, so the tile
    // shows its placeholder layout. With no station it says it needs one.
    controller.token = 'test-token';
    controller.profile.stationId = '123';
    const tile = TileSpec(
      id: 'lightning',
      type: 'lightning',
      title: 'Lightning',
      x: 0,
      y: 0,
      w: 1,
      h: 2,
    );
    for (final size in <Size>[
      const Size(86, 150),
      const Size(86, 70),
      const Size(420, 70),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('lightning-icon')), findsOneWidget);
      // FB Changed (20261215): the clip is the full content height, so a
      // short tile clips at its edge and a normal tile lets the bolt grow.
      final area = tester.getSize(
        find.byKey(const ValueKey('lightning-icon-area')),
      );
      expect(area.height, closeTo(size.height, 1.0));
    }
    await tester.pumpWidget(const SizedBox());
  });
}
