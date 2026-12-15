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
}
