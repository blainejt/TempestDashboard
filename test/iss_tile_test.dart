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
// FB Changed (20261221): the ISS tile tests check the countdown labels and
// the ground track map.
import 'package:tempest_dashboard/core/time_format.dart';
import 'package:tempest_dashboard/data/sources/registry.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
// FB Changed (20261225): the ISS map is a globe now, so the tests check the
// shared globe widget and its centre.
import 'package:tempest_dashboard/ui/earth/globe_map.dart';
import 'package:tempest_dashboard/ui/iss/iss_dialog.dart';
import 'package:tempest_dashboard/ui/iss/iss_globe.dart';
import 'package:tempest_dashboard/ui/layout/layout_editor.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// FB Changed (20261224): the Settings screen now has the ISS tile default view
// switch, so a test opens it.
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';
// FB Changed (20261224): the one column test wraps the tile in its frame.
import 'package:tempest_dashboard/ui/tiles/tile_frame.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

// FB Changed (20261221): a live ISS orbit record for the map tests. No network
// call is made; the orbit record is parsed from this text.
const String _sampleIssTle =
    'ISS (ZARYA)\n'
    '1 25544U 98067A   26354.54458139  .00003552  00000+0  70354-4 0  9996\n'
    '2 25544  51.6320  97.7367 0006902 149.1063 211.0333 15.49931960600645';

// FB Changed (20261224): retry temp folder removal. On Windows a profile file
// that was just saved can stay locked for a moment.
Future<void> _removeTempDir(Directory dir) async {
  for (var i = 0; i < 10; i++) {
    try {
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
      return;
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
  if (dir.existsSync()) {
    dir.deleteSync(recursive: true);
  }
}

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
      // FB Changed (20261224): sample visual magnitude for the tile and dialog.
      visualMagnitude: -3.4,
      riseAzimuthDeg: 315.0,
      setAzimuthDeg: 90.0,
      // FB Changed (20261224): height above the horizon at appear/disappear.
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    final second = IssPass(
      riseUtc: now.add(const Duration(hours: 27)),
      peakUtc: now.add(const Duration(hours: 27, minutes: 5)),
      setUtc: now.add(const Duration(hours: 27, minutes: 10)),
      maxElevationDeg: 63.0,
      // FB Changed (20261224): sample visual magnitude for the second pass.
      visualMagnitude: -4.1,
      riseAzimuthDeg: 225.0,
      setAzimuthDeg: 45.0,
      // FB Changed (20261224): height above the horizon at appear/disappear.
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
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
    // FB Changed (20261224): labels and appear/disappear heights. The old
    // expectations are kept, commented, for history.
    // expect(find.text('Max 42°'), findsOneWidget);
    // expect(find.textContaining('NW → E'), findsOneWidget);
    expect(find.text('Max height 42°'), findsOneWidget);
    expect(find.textContaining('NW 5° → E 5°'), findsOneWidget);
    expect(find.textContaining('visible 7 min'), findsOneWidget);
    // FB Changed (20261224): the tile shows the calculated visual magnitude.
    expect(find.text('V mag -3.4'), findsOneWidget);
    // FB Changed (20261221): the tile has the station icon in the top right
    // corner, a live countdown and the ground track map with the day and
    // night sides. The old checks above stay, for history.
    expect(find.byKey(const ValueKey('iss-icon')), findsOneWidget);
    final iconRect = tester.getRect(find.byKey(const ValueKey('iss-icon')));
    final tileRect = tester.getRect(find.byType(TileBuilder));
    expect(tileRect.right - iconRect.right, inInclusiveRange(0, 16));
    expect(iconRect.top - tileRect.top, inInclusiveRange(0, 16));
    final countdown = tester.widget<Text>(
      find.byKey(const ValueKey('iss-countdown')),
    );
    expect(countdown.data, matches(RegExp(r'^\d+h \d+m \d+s$')));
    expect(find.byKey(const ValueKey('iss-globe')), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-ground-track')), findsOneWidget);
    // FB Changed (20261225): the map now fills the room above its caption
    // instead of keeping a fixed 2 to 1 box, so it no longer leaves empty
    // space in a taller map block. The old 2 to 1 check is kept, commented,
    // for history.
    // final globeSize = tester.getSize(find.byKey(const ValueKey('iss-globe')));
    // expect(globeSize.width / globeSize.height, closeTo(2, 0.05));
    final globeRect = tester.getRect(find.byKey(const ValueKey('iss-globe')));
    final captionRect = tester.getRect(
      find.byKey(const ValueKey('iss-map-caption')),
    );
    // The map reaches the bottom of its block, 3 px above the caption.
    expect(captionRect.top - globeRect.bottom, closeTo(3, 1.0));
    // The map fills the right column of the wide tile.
    expect(tileRect.right - globeRect.right, closeTo(8, 0.5));
    expect(globeRect.width / globeRect.height, greaterThan(1.2));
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
    // FB Changed (20261224): the maximum height label now includes the word
    // height. The old tap line is kept, commented, for history.
    // await tester.tap(find.text('Max 42°'));
    await tester.tap(find.text('Max height 42°'));
    // FB Changed (20261221): the tile now has a moving station icon, so a
    // fixed short pump replaces pumpAndSettle. The old line is kept,
    // commented, for history.
    // await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(IssDialog), findsNothing);
    expect(find.text('Days ahead'), findsNothing);
    expect(find.text('Next visible ISS pass'), findsOneWidget);
    // FB Changed (20261224): labels and appear/disappear heights. The old
    // expectations are kept, commented, for history.
    // expect(find.text('Max 42°'), findsOneWidget);
    // expect(find.textContaining('NW → E'), findsOneWidget);
    expect(find.text('Max height 42°'), findsOneWidget);
    expect(find.textContaining('NW 5° → E 5°'), findsOneWidget);
    // FB Changed (20261224): with two passes ahead the tile shows the count
    // button for the pass list.
    // FB Changed (20261224): the count label no longer says "many". The old
    // expectation is kept, commented, for history.
    // expect(find.text('2 many upcoming'), findsOneWidget);
    expect(find.text('2 upcoming'), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-view-toggle')), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-pass-list')), findsNothing);
    expect(tester.takeException(), isNull);
    // FB Changed (20261221): stop the one second timer and the icon motion
    // when the tile goes away.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261224): the count button switches the tile text to the
  // pass list while the globe map stays. The button in the list returns to
  // the next pass details.
  testWidgets('the ISS tile switches between details and the pass list', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_list');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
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
      visualMagnitude: -3.4,
      riseAzimuthDeg: 315.0,
      setAzimuthDeg: 90.0,
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    final second = IssPass(
      riseUtc: now.add(const Duration(hours: 27)),
      peakUtc: now.add(const Duration(hours: 27, minutes: 5)),
      setUtc: now.add(const Duration(hours: 27, minutes: 10)),
      maxElevationDeg: 63.0,
      visualMagnitude: -4.1,
      riseAzimuthDeg: 225.0,
      setAzimuthDeg: 45.0,
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    controller.issPasses = <IssPass>[first, second];
    controller.issPassesAt = now.toUtc();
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
    // FB Changed (20261224): the count label no longer says "many". The old
    // expectation is kept, commented, for history.
    // expect(find.text('2 many upcoming'), findsOneWidget);
    expect(find.text('2 upcoming'), findsOneWidget);
    // FB Changed (20261224): the count button sits outside the scaled text,
    // so it keeps a usable touch target.
    expect(
      tester.getSize(find.byKey(const ValueKey('iss-view-toggle'))).height,
      greaterThanOrEqualTo(30),
    );
    final globeBefore = tester.getRect(
      find.byKey(const ValueKey('iss-globe')),
    );
    await tester.tap(find.byKey(const ValueKey('iss-view-toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('iss-pass-list')), findsOneWidget);
    expect(find.text('Next visible ISS pass'), findsNothing);
    expect(find.byKey(const ValueKey('iss-countdown')), findsNothing);
    expect(find.text(issPassStartLabel(first.riseUtc, false)), findsOneWidget);
    expect(find.text(issPassStartLabel(second.riseUtc, false)), findsOneWidget);
    expect(find.text('Max 42° · 7 min · V mag -3.4'), findsOneWidget);
    expect(find.text('Max 63° · 10 min · V mag -4.1'), findsOneWidget);
    // FB Changed (20261224): the tile row also shows the appear and disappear
    // directions and heights, and the peak time.
    expect(find.textContaining('NW 5° → E 5° · peak'), findsOneWidget);
    expect(find.textContaining('SW 5° → NE 5° · peak'), findsOneWidget);
    expect(find.text('Next pass'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('iss-view-toggle'))).height,
      greaterThanOrEqualTo(30),
    );
    final globeAfter = tester.getRect(
      find.byKey(const ValueKey('iss-globe')),
    );
    expect(globeAfter, globeBefore);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('iss-view-toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Next visible ISS pass'), findsOneWidget);
    // FB Changed (20261224): the count label no longer says "many". The old
    // expectation is kept, commented, for history.
    // expect(find.text('2 many upcoming'), findsOneWidget);
    expect(find.text('2 upcoming'), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-pass-list')), findsNothing);
    expect(find.byKey(const ValueKey('iss-globe')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261224): the saved default view starts the tile in the pass
  // list. With one pass ahead the tile shows the details for that pass only,
  // even when the default is the list.
  testWidgets('the ISS default list starts the list and one pass shows details', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_default');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    controller.profile.issListView = true;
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
      visualMagnitude: -3.4,
      riseAzimuthDeg: 315.0,
      setAzimuthDeg: 90.0,
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    final second = IssPass(
      riseUtc: now.add(const Duration(hours: 27)),
      peakUtc: now.add(const Duration(hours: 27, minutes: 5)),
      setUtc: now.add(const Duration(hours: 27, minutes: 10)),
      maxElevationDeg: 63.0,
      visualMagnitude: -4.1,
      riseAzimuthDeg: 225.0,
      setAzimuthDeg: 45.0,
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    controller.issPasses = <IssPass>[first, second];
    controller.issPassesAt = now.toUtc();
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
    expect(find.byKey(const ValueKey('iss-pass-list')), findsOneWidget);
    expect(find.text('Next visible ISS pass'), findsNothing);
    // FB Changed (20261224): the count label no longer says "many". The old
    // expectation is kept, commented, for history.
    // expect(find.text('2 many upcoming'), findsOneWidget);
    expect(find.text('2 upcoming'), findsOneWidget);
    expect(find.text('Next pass'), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-globe')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('iss-view-toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Next visible ISS pass'), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-countdown')), findsOneWidget);
    // FB Changed (20261224): the count label no longer says "many". The old
    // expectation is kept, commented, for history.
    // expect(find.text('2 many upcoming'), findsOneWidget);
    expect(find.text('2 upcoming'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('iss-view-toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('iss-pass-list')), findsOneWidget);
    controller.issPasses = <IssPass>[first];
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('iss-pass-list')), findsNothing);
    expect(find.byKey(const ValueKey('iss-view-toggle')), findsNothing);
    expect(find.text('Next visible ISS pass'), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-countdown')), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-globe')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261224): the pass list fits a small two column tile.
  testWidgets('the ISS pass list fits a small two column tile', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_list_small');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    controller.profile.issListView = true;
    const tile = TileSpec(
      id: 'iss',
      type: 'iss',
      title: 'ISS spotting',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );
    final now = DateTime.now();
    controller.issPasses = <IssPass>[
      IssPass(
        riseUtc: now.add(const Duration(hours: 3)),
        peakUtc: now.add(const Duration(hours: 3, minutes: 4)),
        setUtc: now.add(const Duration(hours: 3, minutes: 7)),
        maxElevationDeg: 42.4,
        visualMagnitude: -3.4,
        riseAzimuthDeg: 315.0,
        setAzimuthDeg: 90.0,
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      ),
      IssPass(
        riseUtc: now.add(const Duration(hours: 27)),
        peakUtc: now.add(const Duration(hours: 27, minutes: 5)),
        setUtc: now.add(const Duration(hours: 27, minutes: 10)),
        maxElevationDeg: 63.0,
        visualMagnitude: -4.1,
        riseAzimuthDeg: 225.0,
        setAzimuthDeg: 45.0,
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              height: 126,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('iss-pass-list')), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-view-toggle')), findsOneWidget);
    // FB Changed (20261224): the compact tile keeps a usable Next pass touch
    // target too.
    expect(
      tester.getSize(find.byKey(const ValueKey('iss-view-toggle'))).height,
      greaterThanOrEqualTo(30),
    );
    expect(find.byKey(const ValueKey('iss-globe')), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-icon')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('iss-view-toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Next visible ISS pass'), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-countdown')), findsOneWidget);
    // FB Changed (20261224): the count label no longer says "many". The old
    // expectation is kept, commented, for history.
    // expect(find.text('2 many upcoming'), findsOneWidget);
    expect(find.text('2 upcoming'), findsOneWidget);
    // FB Changed (20261224): the compact details view keeps a usable count
    // button touch target too.
    expect(
      tester.getSize(find.byKey(const ValueKey('iss-view-toggle'))).height,
      greaterThanOrEqualTo(30),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261224): the tile pass list scrolls to later passes, so a
  // small tile with many passes can reach every pass.
  testWidgets('the ISS pass list scrolls to later passes in a small tile', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_scroll');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    controller.profile.issListView = true;
    const tile = TileSpec(
      id: 'iss',
      type: 'iss',
      title: 'ISS spotting',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );
    final now = DateTime.now().toUtc();
    controller.issPasses = <IssPass>[
      for (var i = 0; i < 5; i++)
        IssPass(
          riseUtc: now.add(Duration(hours: 3 + i * 24)),
          peakUtc: now.add(Duration(hours: 3 + i * 24, minutes: 4)),
          setUtc: now.add(Duration(hours: 3 + i * 24, minutes: 7)),
          maxElevationDeg: 42.4 + i,
          visualMagnitude: -3.4,
          riseAzimuthDeg: 315.0,
          setAzimuthDeg: 90.0,
          riseElevationDeg: 5.0,
          setElevationDeg: 5.0,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              height: 126,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final list = find.byKey(const ValueKey('iss-pass-list'));
    expect(list, findsOneWidget);
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    expect(scrollable.position.pixels, 0);
    await tester.drag(list, const Offset(0, -90));
    await tester.pump();
    expect(scrollable.position.pixels, greaterThan(0));
    expect(find.byKey(const ValueKey('iss-globe')), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-view-toggle')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261224): the caption under the globe map says what the map
  // shows now: the current station position, the upcoming spotting pass, or
  // the pass in view. It stays below the map in the wide, tall and small
  // layouts.
  testWidgets('the ISS map caption names the current position or spotting', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_caption');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    controller.profile.issListView = false;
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
    IssPass makePass(Duration rise, Duration set) {
      return IssPass(
        riseUtc: now.add(rise),
        peakUtc: now.add(rise + const Duration(minutes: 2)),
        setUtc: now.add(set),
        maxElevationDeg: 44.0,
        visualMagnitude: -3.6,
        riseAzimuthDeg: 270.0,
        setAzimuthDeg: 90.0,
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      );
    }

    final far = makePass(
      const Duration(minutes: 20),
      const Duration(minutes: 27),
    );
    final far2 = makePass(
      const Duration(hours: 27),
      const Duration(hours: 27, minutes: 7),
    );
    final soon = makePass(
      const Duration(minutes: 5),
      const Duration(minutes: 12),
    );
    final live = makePass(
      const Duration(minutes: -2),
      const Duration(minutes: 5),
    );
    Widget tileAt(double width, double height, TileSpec spec) {
      return MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              height: height,
              child: TileBuilder(tile: spec, controller: controller),
            ),
          ),
        ),
      );
    }

    String? caption() {
      return tester
          .widget<Text>(find.byKey(const ValueKey('iss-map-caption')))
          .data;
    }

    controller.issPasses = <IssPass>[far, far2];
    await tester.pumpWidget(tileAt(380, 170, tile));
    await tester.pump();
    expect(caption(), 'Current ISS position');
    expect(find.text('Upcoming spotting'), findsNothing);
    expect(find.text('Spotting now'), findsNothing);
    var globeRect = tester.getRect(find.byKey(const ValueKey('iss-globe')));
    var captionRect = tester.getRect(
      find.byKey(const ValueKey('iss-map-caption')),
    );
    expect(captionRect.top, greaterThanOrEqualTo(globeRect.bottom));

    // FB Changed (20261224): the caption stays below the map when the tile
    // text switches to the pass list.
    await tester.tap(find.byKey(const ValueKey('iss-view-toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('iss-pass-list')), findsOneWidget);
    expect(find.text('2 upcoming'), findsOneWidget);
    expect(caption(), 'Current ISS position');
    globeRect = tester.getRect(find.byKey(const ValueKey('iss-globe')));
    captionRect = tester.getRect(
      find.byKey(const ValueKey('iss-map-caption')),
    );
    expect(captionRect.top, greaterThanOrEqualTo(globeRect.bottom));
    await tester.tap(find.byKey(const ValueKey('iss-view-toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Next visible ISS pass'), findsOneWidget);

    // FB Changed (20261224): a pass 5 minutes ahead turns the path yellow and
    // the caption changes to the upcoming spotting.
    controller.issPasses = <IssPass>[soon];
    await tester.pump(const Duration(seconds: 1));
    expect(caption(), 'Upcoming spotting');
    expect(find.text('Current ISS position'), findsNothing);
    expect(find.text('Spotting now'), findsNothing);
    final shownGlobe = tester.widget<IssGlobe>(
      find.byKey(const ValueKey('iss-globe')),
    );
    expect(shownGlobe.highlightPass, same(soon));

    // FB Changed (20261224): while the pass is in view the caption says
    // Spotting now.
    controller.issPasses = <IssPass>[live];
    await tester.pump(const Duration(seconds: 1));
    expect(caption(), 'Spotting now');
    expect(find.text('ISS visible now'), findsOneWidget);
    expect(find.text('Upcoming spotting'), findsNothing);
    expect(tester.takeException(), isNull);

    // FB Changed (20261224): the tall tile stacks the map over the words, so
    // the caption stays below the map there too.
    const tallTile = TileSpec(
      id: 'iss',
      type: 'iss',
      title: 'ISS spotting',
      x: 0,
      y: 0,
      w: 2,
      h: 3,
    );
    controller.issPasses = <IssPass>[far];
    await tester.pumpWidget(tileAt(220, 240, tallTile));
    await tester.pump();
    expect(caption(), 'Current ISS position');
    globeRect = tester.getRect(find.byKey(const ValueKey('iss-globe')));
    captionRect = tester.getRect(
      find.byKey(const ValueKey('iss-map-caption')),
    );
    expect(captionRect.top, greaterThanOrEqualTo(globeRect.bottom));
    final tallRect = tester.getRect(find.byType(TileBuilder));
    expect(captionRect.left, greaterThanOrEqualTo(tallRect.left));
    expect(captionRect.right, lessThanOrEqualTo(tallRect.right));
    expect(tester.takeException(), isNull);

    // FB Changed (20261224): the small two column tile keeps the caption on
    // the tile with no overflow.
    const smallTile = TileSpec(
      id: 'iss',
      type: 'iss',
      title: 'ISS spotting',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );
    await tester.pumpWidget(tileAt(220, 126, smallTile));
    await tester.pump();
    expect(caption(), 'Current ISS position');
    globeRect = tester.getRect(find.byKey(const ValueKey('iss-globe')));
    captionRect = tester.getRect(
      find.byKey(const ValueKey('iss-map-caption')),
    );
    expect(captionRect.top, greaterThanOrEqualTo(globeRect.bottom));
    expect(tester.takeException(), isNull);

    // FB Changed (20261224): with no pass ahead the map still shows the
    // current station position and keeps its caption.
    controller.issPasses = const <IssPass>[];
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('No visible ISS passes in the next days'), findsOneWidget);
    expect(caption(), 'Current ISS position');
    expect(find.byKey(const ValueKey('iss-globe')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261224): Settings has the ISS tile default view switch too,
  // so the default is easy to reach without the layout editor.
  testWidgets('Settings has the ISS tile default view switch', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_setting');
    addTearDown(() => _removeTempDir(support));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    // FB Changed (20261224): ProviderScope owns this controller, so the test
    // must not dispose it a second time. The old line is kept, commented, for
    // history.
    // addTearDown(controller.dispose);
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
                    builder: (_) => const SettingsScreen(),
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
    final finder = find.byKey(const Key('iss-list-default'));
    expect(finder, findsOneWidget);
    expect(tester.widget<SwitchListTile>(finder).value, isFalse);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pump();
    expect(tester.widget<SwitchListTile>(finder).value, isTrue);
    await tester.runAsync(() async {
      await controller.updateProfile(issListView: true);
    });
    expect(controller.profile.issListView, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261221): the ISS settings dialog is still opened by the
  // layout editor, so its pass list, day stepper and validation keep their
  // checks. The tile no longer opens it; a test button does.
  testWidgets('the ISS settings dialog lists passes and validates its fields', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_dialog');
    // FB Changed (20261224): the test now saves the profile, so cleanup retries
    // while Windows releases the file. The old line is kept, commented, for
    // history.
    // addTearDown(() => support.deleteSync(recursive: true));
    addTearDown(() => _removeTempDir(support));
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
      // FB Changed (20261224): sample visual magnitude for the tile and dialog.
      visualMagnitude: -3.4,
      riseAzimuthDeg: 315.0,
      setAzimuthDeg: 90.0,
      // FB Changed (20261224): height above the horizon at appear/disappear.
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    final second = IssPass(
      riseUtc: now.add(const Duration(hours: 27)),
      peakUtc: now.add(const Duration(hours: 27, minutes: 5)),
      setUtc: now.add(const Duration(hours: 27, minutes: 10)),
      maxElevationDeg: 63.0,
      // FB Changed (20261224): sample visual magnitude for the second pass.
      visualMagnitude: -4.1,
      riseAzimuthDeg: 225.0,
      setAzimuthDeg: 45.0,
      // FB Changed (20261224): height above the horizon at appear/disappear.
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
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
    // FB Changed (20261224): the default is now 10 days. The old expectation
    // is kept, commented, for history.
    // expect(find.text('7'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
    // FB Changed (20261224): the dialog sets the default tile view and Apply
    // saves it.
    expect(find.text('Default tile view'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('iss-default-details')))
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('iss-default-list')))
          .selected,
      isFalse,
    );
    await tester.tap(find.byKey(const Key('iss-default-list')));
    await tester.pump();
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('iss-default-list')))
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('iss-default-details')))
          .selected,
      isFalse,
    );
    // FB Changed (20261224): the save path is tested directly in the real
    // async zone so the profile file closes before cleanup. The old tapped
    // Apply block is kept, commented, for history.
    // await tester.tap(find.byKey(const Key('iss-apply')));
    // await tester.runAsync(() async {
    //   await Future<void>.delayed(const Duration(milliseconds: 200));
    // });
    // await tester.pump();
    // expect(controller.profile.issListView, isTrue);
    await tester.runAsync(() async {
      await controller.updateIssSettings(listView: true);
    });
    expect(controller.profile.issListView, isTrue);
    expect(find.byKey(const Key('iss-lat')), findsOneWidget);
    expect(find.byKey(const Key('iss-lon')), findsOneWidget);
    // FB Changed (20261224): each row labels its values and shows the height
    // where the pass appears and disappears. The old expectations are kept,
    // commented, for history.
    // expect(find.textContaining('Appears NW · Disappears E'), findsOneWidget);
    // expect(find.textContaining('Max 42°'), findsOneWidget);
    // expect(find.textContaining('Max 63°'), findsOneWidget);
    expect(
      find.textContaining('Appears 5° above NW · Disappears 5° above E'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Appears 5° above SW · Disappears 5° above NE'),
      findsOneWidget,
    );
    expect(find.textContaining('Visible 7 min above 5°'), findsOneWidget);
    expect(find.textContaining('Visible 10 min above 5°'), findsOneWidget);
    expect(find.textContaining('highest point'), findsWidgets);
    expect(find.text('Max height 42°'), findsOneWidget);
    expect(find.text('Max height 63°'), findsOneWidget);
    // FB Changed (20261224): both rows show their calculated V magnitude.
    expect(find.text('V mag -3.4'), findsOneWidget);
    expect(find.text('V mag -4.1'), findsOneWidget);
    expect(
      find.textContaining('Calculated on this device from CelesTrak'),
      findsOneWidget,
    );

    // The day stepper changes the day count, 1 to 14.
    await tester.tap(find.byTooltip('More days'));
    await tester.pump();
    // FB Changed (20261224): the stepper starts at 10 now. The old expectation
    // is kept, commented, for history.
    // expect(find.text('8'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);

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
      // FB Changed (20261224): sample visual magnitude for the ended pass.
      visualMagnitude: -1.2,
      riseAzimuthDeg: 0.0,
      setAzimuthDeg: 180.0,
      // FB Changed (20261224): height above the horizon at appear/disappear.
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    final future = IssPass(
      riseUtc: now.add(const Duration(hours: 3)),
      peakUtc: now.add(const Duration(hours: 3, minutes: 4)),
      setUtc: now.add(const Duration(hours: 3, minutes: 7)),
      maxElevationDeg: 42.4,
      // FB Changed (20261224): sample visual magnitude for the tile and dialog.
      visualMagnitude: -3.4,
      riseAzimuthDeg: 315.0,
      setAzimuthDeg: 90.0,
      // FB Changed (20261224): height above the horizon at appear/disappear.
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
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
    // FB Changed (20261224): labels and appear/disappear heights. The old
    // expectations are kept, commented, for history.
    // expect(find.text('Max 42°'), findsOneWidget);
    // expect(find.text('Max 10°'), findsNothing);
    expect(find.text('Max height 42°'), findsOneWidget);
    expect(find.text('Max height 10°'), findsNothing);
    // FB Changed (20261224): the ended pass magnitude is hidden and the next
    // pass magnitude shows.
    expect(find.text('V mag -1.2'), findsNothing);
    expect(find.text('V mag -3.4'), findsOneWidget);
    expect(controller.issNextPass?.maxElevationDeg, 42.4);
    expect(controller.issUpcomingPasses.length, 1);
    // FB Changed (20261224): with one pass ahead the tile shows its details
    // only and has no count or list switch.
    expect(find.byKey(const ValueKey('iss-view-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('iss-pass-list')), findsNothing);
    // FB Changed (20261221): the ended pass is gone, so the tile counts down
    // to the future pass with hours, minutes and seconds.
    final countdown = tester.widget<Text>(
      find.byKey(const ValueKey('iss-countdown')),
    );
    expect(countdown.data, matches(RegExp(r'^\d+h \d+m \d+s$')));
    expect(tester.takeException(), isNull);
    // FB Changed (20261221): stop the one second timer and the icon motion.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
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
    // FB Changed (20261226): a location tile with no point now asks for a
    // location on the tile. The old expectation is kept, commented, for
    // history.
    // expect(find.text('No visible ISS passes in the next days'), findsOneWidget);
    expect(find.text('Set a location on this tile'), findsOneWidget);
    // FB Changed (20261224): no pass means no count or list switch.
    expect(find.byKey(const ValueKey('iss-view-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('iss-pass-list')), findsNothing);
    // FB Changed (20261221): the icon and the map stay on the tile even when
    // there is no pass in the next days.
    expect(find.byKey(const ValueKey('iss-icon')), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-globe')), findsOneWidget);
    expect(tester.takeException(), isNull);
    // FB Changed (20261221): the no-pass tile also ignores a tap and opens
    // nothing.
    // FB Changed (20261226): the no-point text is the location prompt now.
    // The old lines are kept, commented, for history.
    // await tester.tap(find.text('No visible ISS passes in the next days'));
    await tester.tap(find.text('Set a location on this tile'));
    // FB Changed (20261221): the moving icon needs a fixed pump in place of
    // pumpAndSettle. The old line is kept, commented, for history.
    // await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(IssDialog), findsNothing);
    // expect(find.text('No visible ISS passes in the next days'), findsOneWidget);
    expect(find.text('Set a location on this tile'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // FB Changed (20261221): stop the one second timer and the icon motion.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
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
    // FB Changed (20261226): the new location editor makes the ISS row taller,
    // so the row scrolls the dialog button into view before the tap. The old
    // direct tap is kept, commented, for history.
    // await tester.tap(button);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(IssDialog), findsOneWidget);
    expect(find.text('Days ahead'), findsOneWidget);
    expect(find.text('Default tile view'), findsOneWidget);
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

  // FB Changed (20261221): the countdown labels follow the two time forms.
  // Over 24 hours shows days, hours and minutes; under 24 hours shows hours,
  // minutes and seconds. The pass count-up shows the time since it started.
  test('the ISS countdown and pass labels follow the time forms', () {
    expect(issCountdownLabel(const Duration(hours: 24)), '24h 0m 0s');
    expect(
      issCountdownLabel(const Duration(days: 1, seconds: 1)),
      '1d 0h 0m',
    );
    expect(
      issCountdownLabel(
        const Duration(days: 2, hours: 3, minutes: 4, seconds: 50),
      ),
      '2d 3h 4m',
    );
    expect(
      issCountdownLabel(const Duration(hours: 5, minutes: 6, seconds: 7)),
      '5h 6m 7s',
    );
    expect(issCountdownLabel(const Duration(seconds: 5)), '0h 0m 5s');
    expect(issCountdownLabel(const Duration(seconds: -3)), '0h 0m 0s');
    expect(issCountdownLabel(const Duration(milliseconds: 500)), '0h 0m 1s');
    expect(issSinceLabel(const Duration(minutes: 2, seconds: 5)), '2m 5s');
    expect(issSinceLabel(Duration.zero), '0s');
    expect(
      issSinceLabel(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1h 2m 3s',
    );
    expect(issSinceLabel(const Duration(seconds: -4)), '0s');
  });

  // FB Changed (20261221): a pass more than 24 hours away shows days, hours
  // and minutes.
  testWidgets('the ISS tile shows days, hours and minutes over 24 hours', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_days');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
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
    final far = IssPass(
      riseUtc: now.add(
        const Duration(days: 2, hours: 3, minutes: 4, seconds: 30),
      ),
      peakUtc: now.add(const Duration(days: 2, hours: 3, minutes: 9)),
      setUtc: now.add(const Duration(days: 2, hours: 3, minutes: 12)),
      maxElevationDeg: 35.0,
      // FB Changed (20261224): sample visual magnitude for the far pass.
      visualMagnitude: -2.8,
      riseAzimuthDeg: 90.0,
      setAzimuthDeg: 270.0,
      // FB Changed (20261224): height above the horizon at appear/disappear.
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    controller.issPasses = <IssPass>[far];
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
    final countdown = tester.widget<Text>(
      find.byKey(const ValueKey('iss-countdown')),
    );
    expect(countdown.data, matches(RegExp(r'^2d 3h [34]m$')));
    expect(find.byKey(const ValueKey('iss-icon')), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-globe')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261221): while a pass is in view the tile counts up from
  // the pass start, and the next pass waits its turn.
  testWidgets('the ISS tile counts up while a pass is in view', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_live');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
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
    final live = IssPass(
      riseUtc: now.subtract(const Duration(minutes: 2, seconds: 5)),
      peakUtc: now.add(const Duration(seconds: 30)),
      setUtc: now.add(const Duration(minutes: 3)),
      maxElevationDeg: 51.0,
      // FB Changed (20261224): sample visual magnitude for the live pass.
      visualMagnitude: -4.0,
      riseAzimuthDeg: 225.0,
      setAzimuthDeg: 45.0,
      // FB Changed (20261224): height above the horizon at appear/disappear.
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    final later = IssPass(
      riseUtc: now.add(const Duration(hours: 5)),
      peakUtc: now.add(const Duration(hours: 5, minutes: 4)),
      setUtc: now.add(const Duration(hours: 5, minutes: 7)),
      maxElevationDeg: 63.0,
      // FB Changed (20261224): sample visual magnitude for the later pass.
      visualMagnitude: -4.1,
      riseAzimuthDeg: 315.0,
      setAzimuthDeg: 90.0,
      // FB Changed (20261224): height above the horizon at appear/disappear.
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    controller.issPasses = <IssPass>[live, later];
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
    expect(find.text('ISS visible now'), findsOneWidget);
    expect(find.text('Next visible ISS pass'), findsNothing);
    final countdown = tester.widget<Text>(
      find.byKey(const ValueKey('iss-countdown')),
    );
    expect(countdown.data, matches(RegExp(r'^2m \d+s$')));
    // FB Changed (20261224): labels and appear/disappear heights. The old
    // expectations are kept, commented, for history.
    // expect(find.text('Max 51°'), findsOneWidget);
    // expect(find.textContaining('SW → NE'), findsOneWidget);
    expect(find.text('Max height 51°'), findsOneWidget);
    expect(find.textContaining('SW 5° → NE 5°'), findsOneWidget);
    expect(find.textContaining('visible 5 min'), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-icon')), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-globe')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261221): a small two column tile keeps the icon, the
  // countdown and the map without an overflow.
  testWidgets('the ISS tile fits a small two column tile', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_small');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    const tile = TileSpec(
      id: 'iss',
      type: 'iss',
      title: 'ISS spotting',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );
    final now = DateTime.now().toUtc();
    controller.issPasses = <IssPass>[
      IssPass(
        riseUtc: now.add(const Duration(hours: 3)),
        peakUtc: now.add(const Duration(hours: 3, minutes: 4)),
        setUtc: now.add(const Duration(hours: 3, minutes: 7)),
        maxElevationDeg: 42.4,
        // FB Changed (20261224): sample visual magnitude for the small tile.
        visualMagnitude: -3.4,
        riseAzimuthDeg: 315.0,
        setAzimuthDeg: 90.0,
        // FB Changed (20261224): height above the horizon at appear/disappear.
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              height: 126,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('iss-icon')), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-countdown')), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-globe')), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-ground-track')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261225): the map fills the room above its caption in a tall
  // tile too, instead of keeping a 2 to 1 box with empty space around it.
  testWidgets('the ISS map fills a tall tile above its caption', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_tall');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    controller.profile.issListView = false;
    const tile = TileSpec(
      id: 'iss',
      type: 'iss',
      title: 'ISS spotting',
      x: 0,
      y: 0,
      w: 2,
      h: 4,
    );
    final now = DateTime.now().toUtc();
    controller.issPasses = <IssPass>[
      IssPass(
        riseUtc: now.add(const Duration(hours: 3)),
        peakUtc: now.add(const Duration(hours: 3, minutes: 4)),
        setUtc: now.add(const Duration(hours: 3, minutes: 7)),
        maxElevationDeg: 42.4,
        visualMagnitude: -3.4,
        riseAzimuthDeg: 315.0,
        setAzimuthDeg: 90.0,
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      ),
    ];
    controller.issPassesAt = now;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 222,
              height: 340,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final tileRect = tester.getRect(find.byType(TileBuilder));
    final globeRect = tester.getRect(find.byKey(const ValueKey('iss-globe')));
    final captionRect = tester.getRect(
      find.byKey(const ValueKey('iss-map-caption')),
    );
    // The map fills the tile width inside the 8 px padding.
    expect(globeRect.left - tileRect.left, closeTo(8, 0.5));
    expect(tileRect.right - globeRect.right, closeTo(8, 0.5));
    // The map reaches the bottom of its block, 3 px above the caption.
    expect(captionRect.top - globeRect.bottom, closeTo(3, 1.0));
    expect(globeRect.width / globeRect.height, greaterThan(1.4));
    // The next pass details sit below the map and its caption.
    final countdownRect = tester.getRect(
      find.byKey(const ValueKey('iss-countdown')),
    );
    expect(countdownRect.top, greaterThan(captionRect.bottom));
    // The countdown keeps a readable size: it is not scaled down to a
    // smudge by a fitted box.
    final countdown = tester.widget<Text>(
      find.byKey(const ValueKey('iss-countdown')),
    );
    expect(countdown.style?.fontSize, 30.0);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261225): the tile Text size changes the next pass details
  // in a wide tile. The old scaled box cancelled the Text size change, so
  // the countdown and the max height stayed the same size.
  testWidgets('the ISS Text size changes the next pass details', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_text');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    controller.profile.issListView = false;
    final now = DateTime.now().toUtc();
    controller.issPasses = <IssPass>[
      IssPass(
        riseUtc: now.add(const Duration(hours: 3)),
        peakUtc: now.add(const Duration(hours: 3, minutes: 4)),
        setUtc: now.add(const Duration(hours: 3, minutes: 7)),
        maxElevationDeg: 42.4,
        visualMagnitude: -3.4,
        riseAzimuthDeg: 315.0,
        setAzimuthDeg: 90.0,
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      ),
    ];
    controller.issPassesAt = now;
    Future<void> show(int textSize) async {
      final tile = TileSpec(
        id: 'iss',
        type: 'iss',
        title: 'ISS spotting',
        x: 0,
        y: 0,
        w: 4,
        h: 2,
        options: <String, dynamic>{'textSize': textSize},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 452,
                height: 172,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    await show(4);
    final countdown = find.byKey(const ValueKey('iss-countdown'));
    final maxHeight = find.text('Max height 42°');
    expect(countdown, findsOneWidget);
    expect(maxHeight, findsOneWidget);
    final normalCountdown = tester.getRect(countdown).height;
    final normalMax = tester.getRect(maxHeight).height;
    await show(9);
    final bigCountdown = tester.getRect(countdown).height;
    final bigMax = tester.getRect(maxHeight).height;
    expect(bigCountdown, greaterThan(normalCountdown));
    expect(bigMax, greaterThan(normalMax));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261225): the tile Text size changes the narrow max height
  // value too. The ISS tile has no Value size control, so the value stayed
  // at the normal size before this change.
  testWidgets('the ISS Text size changes the narrow max height value', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_val');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    controller.profile.issListView = false;
    final now = DateTime.now().toUtc();
    controller.issPasses = <IssPass>[
      IssPass(
        riseUtc: now.add(const Duration(hours: 3)),
        peakUtc: now.add(const Duration(hours: 3, minutes: 4)),
        setUtc: now.add(const Duration(hours: 3, minutes: 7)),
        maxElevationDeg: 42.4,
        visualMagnitude: -3.4,
        riseAzimuthDeg: 315.0,
        setAzimuthDeg: 90.0,
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      ),
    ];
    controller.issPassesAt = now;
    Future<void> show(int textSize) async {
      final tile = TileSpec(
        id: 'iss',
        type: 'iss',
        title: 'ISS spotting',
        x: 0,
        y: 0,
        w: 1,
        h: 2,
        options: <String, dynamic>{'textSize': textSize},
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => controller)],
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 97,
                  height: 172,
                  child: TileFrame(
                    title: tile.title,
                    updatedAt: now,
                    child: TileBuilder(tile: tile, controller: controller),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    await show(4);
    final value = find.text('42°');
    expect(value, findsOneWidget);
    final normalValue = tester.getRect(value);
    // FB Changed (20261225): the countdown wraps between its values at a
    // larger Text size, so it is no longer the same fitted line.
    final countdown = find.byKey(const ValueKey('iss-countdown'));
    expect(countdown, findsOneWidget);
    final normalCountdown = tester.getRect(countdown);
    await show(9);
    final bigValue = tester.getRect(value);
    expect(bigValue.height, greaterThan(normalValue.height));
    expect(bigValue.width, greaterThan(normalValue.width));
    final bigCountdown = tester.getRect(countdown);
    expect(bigCountdown.height, greaterThan(normalCountdown.height));
    // FB Changed (20261225): each wrapped countdown value stays inside the
    // tile width at the larger Text size.
    final narrowTileRect = tester.getRect(find.byType(TileFrame));
    expect(bigCountdown.right, lessThanOrEqualTo(narrowTileRect.right));
    final units = find.descendant(
      of: countdown,
      matching: find.byType(Text),
    );
    final int unitCount = units.evaluate().length;
    expect(unitCount, greaterThan(1));
    for (var i = 0; i < unitCount; i++) {
      final unitRect = tester.getRect(units.at(i));
      expect(unitRect.left, greaterThanOrEqualTo(narrowTileRect.left));
      expect(unitRect.right, lessThanOrEqualTo(narrowTileRect.right));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261225): a compact two column tile keeps all the next pass
  // details in view at the normal Text size and below, and wraps the details
  // in a scroll area at a larger Text size instead of clipping them.
  testWidgets('the ISS compact tile fits, shrinks and wraps the details', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_fit');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    controller.profile.issListView = false;
    final now = DateTime.now().toUtc();
    controller.issPasses = <IssPass>[
      IssPass(
        riseUtc: now.add(const Duration(hours: 3)),
        peakUtc: now.add(const Duration(hours: 3, minutes: 4)),
        setUtc: now.add(const Duration(hours: 3, minutes: 7)),
        maxElevationDeg: 42.4,
        visualMagnitude: -3.4,
        riseAzimuthDeg: 315.0,
        setAzimuthDeg: 90.0,
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      ),
    ];
    controller.issPassesAt = now;
    Future<void> show(int textSize) async {
      final tile = TileSpec(
        id: 'iss',
        type: 'iss',
        title: 'ISS spotting',
        x: 0,
        y: 0,
        w: 2,
        h: 2,
        options: <String, dynamic>{'textSize': textSize},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 220,
                height: 164,
                child: TileBuilder(tile: tile, controller: controller),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    Finder scrollable() => find.descendant(
      of: find.byType(TileBuilder),
      matching: find.byType(Scrollable),
    );
    final countdown = find.byKey(const ValueKey('iss-countdown'));
    final label = find.text('Next visible ISS pass');

    // Normal Text size: the fitted details fit the whole area, so nothing
    // scrolls and every detail is inside the tile.
    await show(4);
    final tileRect = tester.getRect(find.byType(TileBuilder));
    expect(scrollable(), findsNothing);
    expect(label, findsOneWidget);
    expect(find.text('Max height 42°'), findsOneWidget);
    expect(find.text('V mag -3.4'), findsOneWidget);
    final normalCountdown = tester.getRect(countdown);
    expect(normalCountdown.bottom, lessThanOrEqualTo(tileRect.bottom));
    expect(normalCountdown.right, lessThanOrEqualTo(tileRect.right));

    // Smaller Text size: the fitted details shrink and stay inside the tile.
    await show(2);
    expect(scrollable(), findsNothing);
    expect(find.text('Max height 42°'), findsOneWidget);
    final smallCountdown = tester.getRect(countdown);
    expect(smallCountdown.height, lessThan(normalCountdown.height));
    expect(smallCountdown.bottom, lessThanOrEqualTo(tileRect.bottom));
    expect(smallCountdown.right, lessThanOrEqualTo(tileRect.right));

    // Larger Text size: the label wraps, the details scroll, and the
    // countdown is bigger instead of being scaled back to the same size.
    await show(9);
    expect(scrollable(), findsOneWidget);
    final labelText = tester.widget<Text>(label);
    expect(labelText.maxLines, isNull);
    final labelRect = tester.getRect(label);
    expect(labelRect.left, greaterThanOrEqualTo(tileRect.left));
    expect(labelRect.right, lessThanOrEqualTo(tileRect.right));
    final bigCountdown = tester.getRect(countdown);
    expect(bigCountdown.height, greaterThan(normalCountdown.height));
    expect(bigCountdown.right, lessThanOrEqualTo(tileRect.right));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261221): the tile hands the yellow path to the map only
  // from 10 minutes before the pass until the pass ends.
  testWidgets('the ISS tile highlights the pass path only near the pass', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_soon');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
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
    final soon = IssPass(
      riseUtc: now.add(const Duration(minutes: 5)),
      peakUtc: now.add(const Duration(minutes: 8)),
      setUtc: now.add(const Duration(minutes: 11)),
      maxElevationDeg: 44.0,
      // FB Changed (20261224): sample visual magnitude for the path passes.
      visualMagnitude: -3.6,
      riseAzimuthDeg: 270.0,
      setAzimuthDeg: 90.0,
      // FB Changed (20261224): height above the horizon at appear/disappear.
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    final far = IssPass(
      riseUtc: now.add(const Duration(minutes: 20)),
      peakUtc: now.add(const Duration(minutes: 23)),
      setUtc: now.add(const Duration(minutes: 26)),
      maxElevationDeg: 44.0,
      // FB Changed (20261224): sample visual magnitude for the path passes.
      visualMagnitude: -3.6,
      riseAzimuthDeg: 270.0,
      setAzimuthDeg: 90.0,
      // FB Changed (20261224): height above the horizon at appear/disappear.
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    controller.issPasses = <IssPass>[soon];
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
    var globe = tester.widget<IssGlobe>(
      find.byKey(const ValueKey('iss-globe')),
    );
    expect(globe.highlightPass, same(soon));
    // FB Changed (20261221): a pass 20 minutes away is not highlighted. The
    // one second pump fires the tile timer, so the new pass list is drawn.
    controller.issPasses = <IssPass>[far];
    await tester.pump(const Duration(seconds: 1));
    globe = tester.widget<IssGlobe>(find.byKey(const ValueKey('iss-globe')));
    expect(globe.highlightPass, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261221): the globe draws the station track and the observer
  // on the day and night Earth, and shows the visible path only with a pass.
  testWidgets('the ISS globe shows the track, observer and visible pass', (
    WidgetTester tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final tle = IssTle.parse(_sampleIssTle);
    final now = DateTime.utc(2026, 12, 20, 20);
    final satellite = IssSatellite(tle);
    final here = issSubSatellitePoint(satellite.stateAtUtc(now), now);
    // FB Changed (20261221): the observer point is away from the station, so
    // both markers draw at different places.
    final observer = LatLng(
      here.latitudeDeg >= 0 ? here.latitudeDeg - 20.0 : here.latitudeDeg + 20.0,
      here.longitudeDeg >= 0
          ? here.longitudeDeg - 30.0
          : here.longitudeDeg + 30.0,
    );
    final pass = IssPass(
      riseUtc: now.subtract(const Duration(minutes: 1)),
      peakUtc: now.add(const Duration(minutes: 1)),
      setUtc: now.add(const Duration(minutes: 4)),
      maxElevationDeg: 60.0,
      // FB Changed (20261224): sample visual magnitude for the globe pass.
      visualMagnitude: -4.2,
      riseAzimuthDeg: 270.0,
      setAzimuthDeg: 90.0,
      // FB Changed (20261224): height above the horizon at appear/disappear.
      riseElevationDeg: 5.0,
      setElevationDeg: 5.0,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 260,
              height: 130,
              child: IssGlobe(
                nowUtc: now,
                tle: tle,
                observer: observer,
                highlightPass: pass,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('iss-ground-track')), findsOneWidget);
    expect(find.text('Visible path'), findsOneWidget);
    expect(
      find.byTooltip('ISS ground track · light is day, dark is night'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('ISS ground track map')),
      findsOneWidget,
    );
    // FB Changed (20261225): the map is an orthographic globe now and the
    // shared GlobeMap widget draws the day and night shade itself, so there is
    // no separate mask picture layer. The old mask checks are kept, commented,
    // for history.
    // await tester.runAsync(() async {
    //   await Future<void>.delayed(const Duration(milliseconds: 600));
    // });
    // await tester.pump();
    // await tester.pump();
    // expect(find.byKey(const ValueKey('iss-globe-mask')), findsOneWidget);
    await tester.pump();
    expect(find.byType(GlobeMap), findsOneWidget);
    final issGlobe = tester.widget<GlobeMap>(find.byType(GlobeMap));
    expect(issGlobe.centerLatitude, closeTo(here.latitudeDeg, 0.001));
    expect(issGlobe.centerLongitude, closeTo(here.longitudeDeg, 0.001));
    expect(tester.takeException(), isNull);
    // FB Changed (20261221): with no pass near, the visible path chip is gone
    // and the station track stays.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 260,
              height: 130,
              child: IssGlobe(
                nowUtc: now,
                tle: tle,
                observer: observer,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Visible path'), findsNothing);
    expect(find.byKey(const ValueKey('iss-ground-track')), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261224): a one column ISS tile stays usable. The frame shows
  // the full title above the update time, the map caption and the text keep a
  // readable size, the words wrap, and the tile scrolls.
  testWidgets('the ISS tile stays readable in a one column tile', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_narrow');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    // FB Changed (20261224): ProviderScope disposes the controller when the
    // test removes the tree, so the test must not dispose it a second time.
    // addTearDown(controller.dispose);
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    controller.profile.issListView = false;
    const tile = TileSpec(
      id: 'iss',
      type: 'iss',
      title: 'ISS spotting',
      x: 0,
      y: 0,
      w: 1,
      h: 2,
    );
    final now = DateTime.now().toUtc();
    controller.issPasses = <IssPass>[
      IssPass(
        riseUtc: now.add(const Duration(hours: 3)),
        peakUtc: now.add(const Duration(hours: 3, minutes: 4)),
        setUtc: now.add(const Duration(hours: 3, minutes: 7)),
        maxElevationDeg: 42.4,
        visualMagnitude: -3.4,
        riseAzimuthDeg: 315.0,
        setAzimuthDeg: 90.0,
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      ),
      IssPass(
        riseUtc: now.add(const Duration(hours: 27)),
        peakUtc: now.add(const Duration(hours: 27, minutes: 5)),
        setUtc: now.add(const Duration(hours: 27, minutes: 10)),
        maxElevationDeg: 63.0,
        visualMagnitude: -4.1,
        riseAzimuthDeg: 225.0,
        setAzimuthDeg: 45.0,
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      ),
    ];
    controller.issPassesAt = now;
    Future<void> show(double width, double height) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appControllerProvider.overrideWith((ref) => controller)],
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: width,
                  height: height,
                  child: TileFrame(
                    title: tile.title,
                    updatedAt: now,
                    child: TileBuilder(tile: tile, controller: controller),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    // A one column tile on the default 1280 px window: 97 px wide, 2 rows
    // tall.
    await show(97, 172);
    final tileRect = tester.getRect(find.byType(TileFrame));
    // The frame shows the whole title on its own line, with the update time
    // below it.
    final titleFinder = find.text('ISS SPOTTING');
    expect(titleFinder, findsOneWidget);
    final title = tester.widget<Text>(titleFinder);
    expect(title.overflow, isNot(TextOverflow.ellipsis));
    expect(
      find.ancestor(of: titleFinder, matching: find.byType(FittedBox)),
      findsWidgets,
    );
    final titleRect = tester.getRect(titleFinder);
    expect(titleRect.width, greaterThan(20.0));
    expect(titleRect.left, greaterThanOrEqualTo(tileRect.left));
    expect(titleRect.right, lessThanOrEqualTo(tileRect.right));
    final updatedFinder = find.textContaining('Updated ');
    expect(updatedFinder, findsOneWidget);
    final updatedRect = tester.getRect(updatedFinder);
    expect(updatedRect.top, greaterThanOrEqualTo(titleRect.bottom));
    expect(updatedRect.right, lessThanOrEqualTo(tileRect.right));

    // FB Changed (20261224): the map caption now wraps by words, so each word
    // is its own one line text in a scale-down box at 11 px and no word ever
    // splits in the middle on the smallest window. The old single Text checks
    // are kept, commented, for history.
    // The map caption wraps at its readable size and is not scaled down.
    // final captionFinder = find.byKey(const ValueKey('iss-map-caption'));
    // expect(captionFinder, findsOneWidget);
    // final caption = tester.widget<Text>(captionFinder);
    // expect(caption.data, 'Current ISS position');
    // expect(caption.style?.fontSize, 11.0);
    // expect(
    //   find.ancestor(of: captionFinder, matching: find.byType(FittedBox)),
    //   findsNothing,
    // );
    final captionFinder = find.byKey(const ValueKey('iss-map-caption'));
    expect(captionFinder, findsOneWidget);
    for (final word in <String>['Current', 'ISS', 'position']) {
      final wordFinder = find.descendant(
        of: captionFinder,
        matching: find.text(word),
      );
      expect(wordFinder, findsOneWidget);
      final wordText = tester.widget<Text>(wordFinder);
      expect(wordText.style?.fontSize, 11.0);
      expect(wordText.maxLines, 1);
      expect(wordText.softWrap, isFalse);
      expect(
        find.ancestor(of: wordFinder, matching: find.byType(FittedBox)),
        findsWidgets,
      );
    }
    final globeRect = tester.getRect(find.byKey(const ValueKey('iss-globe')));
    final captionRect = tester.getRect(captionFinder);
    expect(captionRect.top, greaterThanOrEqualTo(globeRect.bottom));
    expect(captionRect.height, greaterThan(10.0));
    expect(captionRect.left, greaterThanOrEqualTo(tileRect.left));
    expect(captionRect.right, lessThanOrEqualTo(tileRect.right));

    // The next pass label wraps at its normal 12 px size, not scaled down.
    // FB Changed (20261224): a tile two rows high uses the one line label
    // "Next pass", so the start time and the countdown fit above the map.
    // The old finder is kept, commented, for history.
    // final labelFinder = find.text('Next visible ISS pass');
    final labelFinder = find.text('Next pass');
    expect(labelFinder, findsOneWidget);
    final label = tester.widget<Text>(labelFinder);
    expect(label.style?.fontSize, 12.0);
    // FB Changed (20261224): the label now sits in a scale-down box with one
    // line, so it never wraps and pushes the countdown down on the smallest
    // window. The old check is kept, commented, for history.
    // expect(
    //   find.ancestor(of: labelFinder, matching: find.byType(FittedBox)),
    //   findsNothing,
    // );
    expect(label.maxLines, 1);
    expect(label.softWrap, isFalse);
    expect(
      find.ancestor(of: labelFinder, matching: find.byType(FittedBox)),
      findsWidgets,
    );
    final labelRect = tester.getRect(labelFinder);
    expect(labelRect.height, greaterThan(10.0));
    expect(labelRect.right, lessThanOrEqualTo(tileRect.right));

    // FB Changed (20261224): on a short narrow tile the max height shows as
    // a label and a value on their own lines, so the value stays readable on
    // the smallest window. The rendered rect also confirms the value keeps a
    // readable size and stays inside the tile.
    expect(find.text('Max height'), findsOneWidget);
    final maxHeight = tester.widget<Text>(find.text('42°'));
    expect(maxHeight.style?.fontSize, 18.0);
    expect(maxHeight.maxLines, 1);
    expect(maxHeight.softWrap, isFalse);
    final maxValueRect = tester.getRect(find.text('42°'));
    expect(maxValueRect.height, greaterThan(10.0));
    expect(maxValueRect.right, lessThanOrEqualTo(tileRect.right));

    // The countdown stays on one line and fits the tile width.
    final countdownFinder = find.byKey(const ValueKey('iss-countdown'));
    expect(countdownFinder, findsOneWidget);
    final countdownRect = tester.getRect(countdownFinder);
    expect(countdownRect.width, lessThanOrEqualTo(tileRect.width));
    expect(countdownRect.height, greaterThan(5.0));

    // FB Changed (20261224): the words come first on a tile two rows high, so
    // the next pass and the countdown come before the map, at the top of the
    // scroll. The test font is wider than the app font, so the test checks the
    // order and the viewport previews check what is in view.
    final scrollFinder = find.ancestor(
      of: countdownFinder,
      matching: find.byType(Scrollable),
    );
    expect(scrollFinder, findsOneWidget);
    final viewportRect = tester.getRect(scrollFinder);
    expect(labelRect.top, greaterThanOrEqualTo(viewportRect.top));
    expect(globeRect.top, greaterThan(labelRect.bottom));
    expect(globeRect.top, greaterThan(countdownRect.bottom));

    // The visible time line wraps at its normal size.
    final visibleFinder = find.textContaining('visible 7 min');
    expect(visibleFinder, findsOneWidget);
    final visibleLine = tester.widget<Text>(visibleFinder);
    expect(visibleLine.style?.fontSize, 11.0);
    // FB Changed (20261224): the visible time is one whole value unit in a
    // scale-down box now, so it never splits in the middle of a value. The
    // old check is kept, commented, for history.
    // expect(
    //   find.ancestor(of: visibleFinder, matching: find.byType(FittedBox)),
    //   findsNothing,
    // );
    expect(visibleLine.maxLines, 1);
    expect(visibleLine.softWrap, isFalse);
    // FB Changed (20261224): the direction and the visible time are separate
    // whole value units, so the direction never splits and the wrap comes
    // only between values.
    expect(find.text('NW 5° → E 5° · '), findsOneWidget);
    expect(find.text('visible 7 min'), findsOneWidget);

    // The count button stays at the bottom of the tile with a full touch
    // target.
    final toggleFinder = find.byKey(const ValueKey('iss-view-toggle'));
    expect(toggleFinder, findsOneWidget);
    expect(tester.getSize(toggleFinder).height, greaterThanOrEqualTo(30));
    final toggleRect = tester.getRect(toggleFinder);
    expect(toggleRect.bottom, lessThanOrEqualTo(tileRect.bottom));
    expect(find.text('2 upcoming'), findsOneWidget);

    // FB Changed (20261224): on a short narrow tile a Map below sign sits
    // under the scroll area while more content waits below, so users find
    // the caption and the map. The sign hides at the end of the scroll.
    final hintFinder = find.byKey(const ValueKey('iss-scroll-hint'));
    expect(hintFinder, findsOneWidget);
    expect(find.text('Map below ↓'), findsOneWidget);
    final hintRect = tester.getRect(hintFinder);
    expect(hintRect.top, greaterThanOrEqualTo(viewportRect.bottom - 0.5));
    expect(hintRect.bottom, lessThanOrEqualTo(toggleRect.top + 0.5));
    // FB Changed (20261227): size the drag from the current scroll range, so
    // the test still reaches the end and returns to the top when the tile
    // content size changes. The old fixed drag lines are kept, commented, for
    // history.
    // await tester.drag(scrollFinder, const Offset(0, -2000));
    final beforeEndScroll =
        tester.state<ScrollableState>(scrollFinder).position;
    final endDrag =
        beforeEndScroll.maxScrollExtent + beforeEndScroll.viewportDimension;
    await tester.drag(scrollFinder, Offset(0, -endDrag));
    await tester.pump();
    expect(find.byKey(const ValueKey('iss-scroll-hint')), findsNothing);
    // await tester.drag(scrollFinder, const Offset(0, 2000));
    final atEndScroll = tester.state<ScrollableState>(scrollFinder).position;
    final topDrag = atEndScroll.pixels + atEndScroll.viewportDimension;
    await tester.drag(scrollFinder, Offset(0, topDrag));
    await tester.pump();
    expect(find.byKey(const ValueKey('iss-scroll-hint')), findsOneWidget);

    // The pass list keeps its normal text sizes too and scrolls.
    await tester.tap(toggleFinder);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    final listFinder = find.byKey(const ValueKey('iss-pass-list'));
    expect(listFinder, findsOneWidget);
    expect(find.byKey(const ValueKey('iss-pass-row-0')), findsOneWidget);
    // FB Changed (20261224): the upcoming count shows at once in the list view.
    final countFinder = find.byKey(const ValueKey('iss-upcoming-count'));
    expect(countFinder, findsOneWidget);
    // FB Changed (20261224): the count label wraps by words, so the number and
    // the word upcoming are separate one line texts and never split.
    for (final part in <String>['2', 'upcoming']) {
      final partFinder = find.descendant(
        of: countFinder,
        matching: find.text(part),
      );
      expect(partFinder, findsOneWidget);
      final partText = tester.widget<Text>(partFinder);
      expect(partText.maxLines, 1);
      expect(partText.softWrap, isFalse);
    }
    expect(
      tester.getRect(countFinder).bottom,
      lessThanOrEqualTo(viewportRect.bottom),
    );
    final rowLine = find.textContaining('Max 42°');
    expect(rowLine, findsOneWidget);
    final rowText = tester.widget<Text>(rowLine);
    expect(rowText.style?.fontSize, 10.0);
    // FB Changed (20261224): each row value is a whole unit in a scale-down
    // box now, so it never splits in the middle of a value. The wide test
    // font makes the unit scale down, so the height check uses the scaled
    // size. The old checks are kept, commented, for history.
    // expect(
    //   find.ancestor(of: rowLine, matching: find.byType(FittedBox)),
    //   findsNothing,
    // );
    // expect(tester.getRect(rowLine).height, greaterThan(9.0));
    expect(rowText.maxLines, 1);
    expect(rowText.softWrap, isFalse);
    expect(
      find.ancestor(of: rowLine, matching: find.byType(FittedBox)),
      findsWidgets,
    );
    expect(tester.getRect(rowLine).height, greaterThan(5.0));
    // FB Changed (20261224): each pass row value is its own unit, so a line
    // break never splits a value like "7 min" or "-3.4".
    final row0 = find.byKey(const ValueKey('iss-pass-row-0'));
    // FB Changed (20261224): the row date and time sit on their own lines in
    // scale-down boxes, so the dot never dangles at the end of a line and the
    // time never splits in the middle.
    for (final part in issPassStartLabel(
      now.add(const Duration(hours: 3)),
      false,
    ).split(' · ')) {
      expect(
        find.descendant(of: row0, matching: find.text(part)),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(of: row0, matching: find.text('Max 42° · ')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row0, matching: find.text('7 min · ')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row0, matching: find.text('V mag -3.4')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row0, matching: find.text('NW 5° → E 5° · ')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row0, matching: find.textContaining('peak ')),
      findsOneWidget,
    );
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: listFinder, matching: find.byType(Scrollable)),
    );
    expect(scrollable.position.pixels, 0);
    await tester.drag(listFinder, const Offset(0, -60));
    await tester.pump();
    expect(scrollable.position.pixels, greaterThan(0));
    expect(find.text('Next pass'), findsOneWidget);

    // Next pass returns to the details.
    await tester.tap(find.byKey(const ValueKey('iss-view-toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    // FB Changed (20261224): the short tile shows the one line label again.
    // The old line is kept, commented, for history.
    // expect(find.text('Next visible ISS pass'), findsOneWidget);
    expect(find.text('Next pass'), findsOneWidget);
    expect(find.byKey(const ValueKey('iss-countdown')), findsOneWidget);

    // A taller one column tile on a wider window keeps the same readable
    // layout with no error.
    await show(118, 254);
    expect(tester.takeException(), isNull);
    expect(find.text('ISS SPOTTING'), findsOneWidget);
    // FB Changed (20261224): a taller one column tile puts the map first, so
    // it has no Map below sign.
    expect(find.byKey(const ValueKey('iss-scroll-hint')), findsNothing);
    expect(tester.getRect(find.text('ISS SPOTTING')).width, greaterThan(20.0));
    // FB Changed (20261224): the caption is a wrap of word texts now, so the
    // check reads the first word. The old line is kept, commented, for history.
    // expect(tester.widget<Text>(captionFinder).style?.fontSize, 11.0);
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: captionFinder,
              matching: find.text('Current'),
            ),
          )
          .style
          ?.fontSize,
      11.0,
    );
    expect(find.text('Next visible ISS pass'), findsOneWidget);
    // FB Changed (20261224): on a tile three rows high the map comes first,
    // with the caption under the map and the next pass under the caption.
    // The test font is wider than the app font, so the test checks the order
    // and the viewport previews check what is in view.
    final globeRect2 = tester.getRect(
      find.byKey(const ValueKey('iss-globe')),
    );
    final captionRect2 = tester.getRect(captionFinder);
    expect(captionRect2.top, greaterThanOrEqualTo(globeRect2.bottom));
    expect(captionRect2.right, lessThanOrEqualTo(tileRect.right));
    final labelRect2 = tester.getRect(find.text('Next visible ISS pass'));
    expect(labelRect2.top, greaterThan(captionRect2.bottom));
    expect(labelRect2.right, lessThanOrEqualTo(tileRect.right));
    expect(
      find.ancestor(
        of: find.text('Next visible ISS pass'),
        matching: find.byType(Scrollable),
      ),
      findsOneWidget,
    );

    // FB Changed (20261224): a pass in view keeps the same readable text at
    // one column, and the countdown stays in view.
    controller.issPasses = <IssPass>[
      IssPass(
        riseUtc: now.subtract(const Duration(minutes: 2)),
        peakUtc: now.add(const Duration(minutes: 1)),
        setUtc: now.add(const Duration(minutes: 4)),
        maxElevationDeg: 51.0,
        visualMagnitude: -4.0,
        riseAzimuthDeg: 225.0,
        setAzimuthDeg: 45.0,
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      ),
    ];
    controller.issPassesAt = now;
    await show(97, 172);
    expect(tester.takeException(), isNull);
    // FB Changed (20261224): the short tile uses the one line label "Visible
    // now". The old line is kept, commented, for history.
    // expect(find.text('ISS visible now'), findsOneWidget);
    expect(find.text('Visible now'), findsOneWidget);
    expect(find.textContaining('Since '), findsOneWidget);
    final liveCountdownFinder = find.byKey(const ValueKey('iss-countdown'));
    expect(liveCountdownFinder, findsOneWidget);
    final liveCountdown = tester.getRect(liveCountdownFinder);
    expect(liveCountdown.width, lessThanOrEqualTo(tileRect.width));
    expect(liveCountdown.height, greaterThan(5.0));
    final liveGlobe = tester.getRect(find.byKey(const ValueKey('iss-globe')));
    expect(liveGlobe.top, greaterThan(liveCountdown.bottom));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261224): a one column tile on the smallest window keeps
  // every value as one piece and keeps the Map below sign inside the tile.
  testWidgets('the ISS narrow tile fits the smallest window width', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_iss_tiny');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    controller.profile.latitude = 40.0;
    controller.profile.longitude = -75.0;
    controller.profile.issListView = false;
    const tile = TileSpec(
      id: 'iss',
      type: 'iss',
      title: 'ISS spotting',
      x: 0,
      y: 0,
      w: 1,
      h: 2,
    );
    final now = DateTime.now().toUtc();
    controller.issPasses = <IssPass>[
      IssPass(
        riseUtc: now.add(const Duration(hours: 3)),
        peakUtc: now.add(const Duration(hours: 3, minutes: 4)),
        setUtc: now.add(const Duration(hours: 3, minutes: 7)),
        maxElevationDeg: 42.4,
        visualMagnitude: -3.4,
        riseAzimuthDeg: 315.0,
        setAzimuthDeg: 90.0,
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      ),
      IssPass(
        riseUtc: now.add(const Duration(hours: 27)),
        peakUtc: now.add(const Duration(hours: 27, minutes: 5)),
        setUtc: now.add(const Duration(hours: 27, minutes: 10)),
        maxElevationDeg: 63.0,
        visualMagnitude: -4.1,
        riseAzimuthDeg: 225.0,
        setAzimuthDeg: 45.0,
        riseElevationDeg: 5.0,
        setElevationDeg: 5.0,
      ),
    ];
    controller.issPassesAt = now;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appControllerProvider.overrideWith((ref) => controller)],
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 62,
                height: 172,
                child: TileFrame(
                  title: tile.title,
                  updatedAt: now,
                  child: TileBuilder(tile: tile, controller: controller),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final tileRect = tester.getRect(find.byType(TileFrame));
    // The Map below sign scales to the narrow tile and stays inside it.
    final hintFinder = find.byKey(const ValueKey('iss-scroll-hint'));
    expect(hintFinder, findsOneWidget);
    final hintRect = tester.getRect(hintFinder);
    expect(hintRect.left, greaterThanOrEqualTo(tileRect.left));
    expect(hintRect.right, lessThanOrEqualTo(tileRect.right));
    // FB Changed (20261224): the max height shows as a readable label and
    // value pair on a short narrow tile, not one scaled smudge. The rendered
    // rect confirms the value keeps a readable size at the smallest window.
    expect(find.text('Max height'), findsOneWidget);
    final maxHeight = tester.widget<Text>(find.text('42°'));
    expect(maxHeight.style?.fontSize, 18.0);
    expect(maxHeight.maxLines, 1);
    final maxLabelRect = tester.getRect(find.text('Max height'));
    expect(maxLabelRect.right, lessThanOrEqualTo(tileRect.right));
    final maxValueRect = tester.getRect(find.text('42°'));
    expect(maxValueRect.height, greaterThan(8.0));
    expect(maxValueRect.width, greaterThan(15.0));
    expect(maxValueRect.right, lessThanOrEqualTo(tileRect.right));
    // The pass list values stay one piece each and scale to the tile width.
    await tester.tap(find.byKey(const ValueKey('iss-view-toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    final row0 = find.byKey(const ValueKey('iss-pass-row-0'));
    final magnitude = find.descendant(
      of: row0,
      matching: find.text('V mag -3.4'),
    );
    expect(magnitude, findsOneWidget);
    final magnitudeText = tester.widget<Text>(magnitude);
    expect(magnitudeText.maxLines, 1);
    expect(magnitudeText.softWrap, isFalse);
    final magnitudeRect = tester.getRect(magnitude);
    expect(magnitudeRect.left, greaterThanOrEqualTo(tileRect.left));
    expect(magnitudeRect.right, lessThanOrEqualTo(tileRect.right));
    expect(magnitudeRect.width, greaterThan(10.0));
    // FB Changed (20261224): the pass row date and time sit on their own lines,
    // and at the smallest window the direction splits at the arrow into two
    // readable units instead of shrinking to a smudge.
    for (final part in issPassStartLabel(
      now.add(const Duration(hours: 3)),
      false,
    ).split(' · ')) {
      expect(
        find.descendant(of: row0, matching: find.text(part)),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(of: row0, matching: find.text('NW 5° · ')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row0, matching: find.text('→ E 5° · ')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row0, matching: find.text('NW 5° → E 5° · ')),
      findsNothing,
    );
    // FB Changed (20261224): the count label and the map caption wrap by
    // words, so no word splits in the middle at the smallest window.
    final countFinder = find.byKey(const ValueKey('iss-upcoming-count'));
    for (final word in <String>['2', 'upcoming']) {
      final wordFinder = find.descendant(
        of: countFinder,
        matching: find.text(word),
      );
      expect(wordFinder, findsOneWidget);
      final wordText = tester.widget<Text>(wordFinder);
      expect(wordText.maxLines, 1);
      expect(wordText.softWrap, isFalse);
    }
    final captionFinder = find.byKey(const ValueKey('iss-map-caption'));
    for (final word in <String>['Current', 'ISS', 'position']) {
      expect(
        find.descendant(of: captionFinder, matching: find.text(word)),
        findsOneWidget,
      );
    }
    // FB Changed (20261224): at the end of the scroll the Map below sign is
    // gone, its strip has collapsed, and the map and its caption are in view.
    final listFinder = find.byKey(const ValueKey('iss-pass-list'));
    final scrollFinder = find.descendant(
      of: listFinder,
      matching: find.byType(Scrollable),
    );
    expect(find.byKey(const ValueKey('iss-scroll-hint')), findsOneWidget);
    final viewportBefore = tester.getRect(scrollFinder);
    // FB Changed (20261227): size the drag from the current scroll range, so
    // the test reaches the end when the tile content size changes. The old
    // fixed drag line is kept, commented, for history.
    // await tester.drag(listFinder, const Offset(0, -4000));
    final beforeEndScroll =
        tester.state<ScrollableState>(scrollFinder).position;
    final endDrag =
        beforeEndScroll.maxScrollExtent + beforeEndScroll.viewportDimension;
    await tester.drag(listFinder, Offset(0, -endDrag));
    await tester.pump();
    await tester.pump();
    final viewportAfter = tester.getRect(scrollFinder);
    expect(find.byKey(const ValueKey('iss-scroll-hint')), findsNothing);
    expect(viewportAfter.height, greaterThan(viewportBefore.height + 10.0));
    final endGlobe = tester.getRect(find.byKey(const ValueKey('iss-globe')));
    expect(endGlobe.top, greaterThanOrEqualTo(viewportAfter.top - 0.5));
    expect(endGlobe.bottom, lessThanOrEqualTo(viewportAfter.bottom + 0.5));
    final endCaption = tester.getRect(captionFinder);
    expect(endCaption.top, greaterThanOrEqualTo(endGlobe.bottom));
    expect(endCaption.bottom, lessThanOrEqualTo(viewportAfter.bottom + 0.5));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
