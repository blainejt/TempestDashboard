// Tempest Dashboard
// FB Changed (20261220): widget tests for the ISS spotting tile and its pass
// list dialog. No network call is made; sample passes are put on the
// controller.

import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// FB Changed (20261220): the layout editor ISS button test needs Riverpod and
// the editor screen.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/iss_orbit.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/iss/iss_dialog.dart';
import 'package:tempest_dashboard/ui/layout/layout_editor.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

void main() {
  // FB Changed (20261221): the ISS sightings tile no longer opens the pass
  // list on a tap. The old test name is kept, commented, for history.
  // testWidgets('the ISS tile shows the next pass and opens the full list', (
  testWidgets('the ISS tile shows the next pass and ignores a tap', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_tile');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    const tile = TileSpec(
      id: 'iss',
      type: 'iss',
      title: 'ISS spotting',
      x: 0,
      y: 0,
      w: 4,
      h: 2,
    );
    final now = DateTime.now();
    final first = IssPass(
      riseUtc: now.add(const Duration(hours: 3)),
      peakUtc: now.add(const Duration(hours: 3, minutes: 4)),
      setUtc: now.add(const Duration(hours: 3, minutes: 7)),
      maxElevationDeg: 42.4,
      riseAzimuthDeg: 315.0,
      setAzimuthDeg: 90.0,
    );
    final second = IssPass(
      riseUtc: now.add(const Duration(hours: 27)),
      peakUtc: now.add(const Duration(hours: 27, minutes: 5)),
      setUtc: now.add(const Duration(hours: 27, minutes: 10)),
      maxElevationDeg: 63.0,
      riseAzimuthDeg: 225.0,
      setAzimuthDeg: 45.0,
    );
    controller.issPasses = <IssPass>[first, second];
    controller.issPassesAt = DateTime.now().toUtc();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 380,
              height: 170,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Next visible ISS pass'), findsOneWidget);
    expect(find.text('Max 42°'), findsOneWidget);
    expect(find.textContaining('NW → E'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // FB Changed (20261221): the tile still shows the next pass, and a tap no
    // longer opens the ISS dialog. The old dialog checks moved to the new
    // dialog test below and are kept, commented, for history.
    /*
    await tester.tap(find.text('Max 42°'));
    await tester.pumpAndSettle();
    expect(find.text('ISS spotting'), findsOneWidget);
    expect(find.text('Days ahead'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.byKey(const Key('iss-lat')), findsOneWidget);
    expect(find.byKey(const Key('iss-lon')), findsOneWidget);
    expect(find.textContaining('Appears NW · Disappears E'), findsOneWidget);
    // The tile behind the dialog and the first list row both show 42°.
    expect(find.textContaining('Max 42°'), findsWidgets);
    expect(find.textContaining('Max 63°'), findsOneWidget);
    expect(
      find.textContaining('Calculated on this device from CelesTrak'),
      findsOneWidget,
    );

    // The day stepper changes the day count, 1 to 14.
    await tester.tap(find.byTooltip('More days'));
    await tester.pump();
    expect(find.text('8'), findsOneWidget);

    // A latitude outside the valid range is rejected before it is saved.
    await tester.runAsync(() async {
      await expectLater(
        controller.updateIssSettings(days: 8, latitude: 91.0, longitude: 0.0),
        throwsFormatException,
      );
    });
    expect(controller.profile.issLatitude, isNull);
    expect(controller.profile.issLongitude, isNull);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('ISS spotting'), findsNothing);
    */
    await tester.tap(find.text('Max 42°'));
    await tester.pumpAndSettle();
    expect(find.byType(IssDialog), findsNothing);
    expect(find.text('Days ahead'), findsNothing);
    expect(find.text('Next visible ISS pass'), findsOneWidget);
    expect(find.text('Max 42°'), findsOneWidget);
    expect(find.textContaining('NW → E'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // FB Changed (20261221): the ISS settings dialog is still opened by the
  // layout editor, so its pass list, day stepper and validation keep their
  // checks. The tile no longer opens it; a test button does.
  testWidgets('the ISS settings dialog lists passes and validates its fields', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_dialog');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final now = DateTime.now();
    final first = IssPass(
      riseUtc: now.add(const Duration(hours: 3)),
      peakUtc: now.add(const Duration(hours: 3, minutes: 4)),
      setUtc: now.add(const Duration(hours: 3, minutes: 7)),
      maxElevationDeg: 42.4,
      riseAzimuthDeg: 315.0,
      setAzimuthDeg: 90.0,
    );
    final second = IssPass(
      riseUtc: now.add(const Duration(hours: 27)),
      peakUtc: now.add(const Duration(hours: 27, minutes: 5)),
      setUtc: now.add(const Duration(hours: 27, minutes: 10)),
      maxElevationDeg: 63.0,
      riseAzimuthDeg: 225.0,
      setAzimuthDeg: 45.0,
    );
    controller.issPasses = <IssPass>[first, second];
    controller.issPassesAt = DateTime.now().toUtc();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => IssDialog(controller: controller),
                ),
                child: const Text('open ISS'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open ISS'));
    await tester.pumpAndSettle();
    expect(find.byType(IssDialog), findsOneWidget);
    expect(find.text('ISS spotting'), findsOneWidget);
    expect(find.text('Days ahead'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.byKey(const Key('iss-lat')), findsOneWidget);
    expect(find.byKey(const Key('iss-lon')), findsOneWidget);
    expect(find.textContaining('Appears NW · Disappears E'), findsOneWidget);
    expect(find.textContaining('Max 42°'), findsOneWidget);
    expect(find.textContaining('Max 63°'), findsOneWidget);
    expect(
      find.textContaining('Calculated on this device from CelesTrak'),
      findsOneWidget,
    );

    // The day stepper changes the day count, 1 to 14.
    await tester.tap(find.byTooltip('More days'));
    await tester.pump();
    expect(find.text('8'), findsOneWidget);

    // A latitude outside the valid range is rejected before it is saved.
    await tester.runAsync(() async {
      await expectLater(
        controller.updateIssSettings(days: 8, latitude: 91.0, longitude: 0.0),
        throwsFormatException,
      );
    });
    expect(controller.profile.issLatitude, isNull);
    expect(controller.profile.issLongitude, isNull);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(IssDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an ended pass is not shown as the next pass', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_ended');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    const tile = TileSpec(
      id: 'iss',
      type: 'iss',
      title: 'ISS spotting',
      x: 0,
      y: 0,
      w: 4,
      h: 2,
    );
    final now = DateTime.now().toUtc();
    final ended = IssPass(
      riseUtc: now.subtract(const Duration(hours: 2)),
      peakUtc: now
          .subtract(const Duration(hours: 2))
          .add(const Duration(minutes: 3)),
      setUtc: now.subtract(const Duration(hours: 1)),
      maxElevationDeg: 10.0,
      riseAzimuthDeg: 0.0,
      setAzimuthDeg: 180.0,
    );
    final future = IssPass(
      riseUtc: now.add(const Duration(hours: 3)),
      peakUtc: now.add(const Duration(hours: 3, minutes: 4)),
      setUtc: now.add(const Duration(hours: 3, minutes: 7)),
      maxElevationDeg: 42.4,
      riseAzimuthDeg: 315.0,
      setAzimuthDeg: 90.0,
    );
    controller.issPasses = <IssPass>[ended, future];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 380,
              height: 170,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Next visible ISS pass'), findsOneWidget);
    expect(find.text('Max 42°'), findsOneWidget);
    expect(find.text('Max 10°'), findsNothing);
    expect(controller.issNextPass?.maxElevationDeg, 42.4);
    expect(controller.issUpcomingPasses.length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the ISS tile shows a plain message when there is no pass', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_empty');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    const tile = TileSpec(
      id: 'iss',
      type: 'iss',
      title: 'ISS spotting',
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
              width: 380,
              height: 170,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('No visible ISS passes in the next days'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // FB Changed (20261221): the no-pass tile also ignores a tap and opens
    // nothing.
    await tester.tap(find.text('No visible ISS passes in the next days'));
    await tester.pumpAndSettle();
    expect(find.byType(IssDialog), findsNothing);
    expect(find.text('No visible ISS passes in the next days'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // FB Changed (20261220): the ISS tile row in the layout editor has a button
  // that opens the ISS settings dialog for the location override and days.
  testWidgets('the layout editor ISS row opens the ISS settings dialog', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_editor');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    // FB Changed (20261220): the ProviderScope owns the controller here, so the
    // test must not dispose it a second time. The old line is kept, commented,
    // for history.
    // addTearDown(controller.dispose);
    controller.layout = const LayoutSpec(
      id: 'test',
      name: 'Test layout',
      grid: GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
      pages: <PageSpec>[
        PageSpec(
          id: 'main',
          name: 'Main',
          tiles: <TileSpec>[
            TileSpec(
              id: 'iss',
              type: 'iss',
              title: 'ISS spotting',
              x: 0,
              y: 0,
              w: 4,
              h: 2,
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const LayoutEditorScreen(),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Layout editor'), findsOneWidget);
    final button = find.byKey(const Key('iss-open-settings'));
    expect(button, findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(IssDialog), findsOneWidget);
    expect(find.text('Days ahead'), findsOneWidget);
    expect(find.byKey(const Key('iss-lat')), findsOneWidget);
    expect(find.byKey(const Key('iss-lon')), findsOneWidget);

    // Closing the ISS dialog returns to the layout editor.
    await tester.tap(
      find.descendant(
        of: find.byType(IssDialog),
        matching: find.byTooltip('Close'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(IssDialog), findsNothing);
    expect(find.text('Layout editor'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
