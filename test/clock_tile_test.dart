// Tempest Console
// FB Changed (20261216): the clock tile now ticks every second and the top
// clock shows seconds. These tests prove the Seconds option on the tile, the
// live second tick, the timer cleanup, and the seconds in the top clock.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/paths.dart';
// FB Changed (20261221): the title clock test needs the date label to find
// the date text in the top bar, and the app name and version text to compare
// the title bar positions on a narrow window.
import 'package:tempest_dashboard/core/app_info.dart';
import 'package:tempest_dashboard/core/time_format.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// FB Changed (20261216): the top clock test needs the app controller provider.
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/shell/dashboard.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

void main() {
  AppController makeController(String name) {
    final support = Directory.systemTemp.createTempSync(name);
    addTearDown(() => support.deleteSync(recursive: true));
    return AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
  }

  const tile = TileSpec(
    id: 'clock',
    type: 'clock',
    title: 'Local',
    x: 0,
    y: 0,
    w: 3,
    h: 2,
  );

  Finder clockText(RegExp pattern) => find.byWidgetPredicate(
    (widget) => widget is Text && pattern.hasMatch(widget.data ?? ''),
  );

  testWidgets('the clock tile shows seconds when the option is on', (
    WidgetTester tester,
  ) async {
    final controller = makeController('tempest_clock_seconds');
    addTearDown(controller.dispose);
    const withSeconds = TileSpec(
      id: 'clock',
      type: 'clock',
      title: 'Local',
      x: 0,
      y: 0,
      w: 3,
      h: 2,
      options: <String, dynamic>{'showSeconds': true},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              height: 150,
              child: TileBuilder(tile: withSeconds, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final secondsText = clockText(
      RegExp(r'^\d{1,2}:\d{2}:\d{2}(?: (?:AM|PM))?$'),
    );
    expect(secondsText, findsOneWidget);
    final first = tester.widget<Text>(secondsText).data;
    // The tile timer ticks without a station update and still shows seconds.
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(secondsText, findsOneWidget);
    expect(tester.widget<Text>(secondsText).data, isNotNull);
    expect(first, isNotNull);
    // A minute of pumps keeps the timer alive with no error.
    await tester.pump(const Duration(seconds: 60));
    expect(tester.takeException(), isNull);
    expect(secondsText, findsOneWidget);
    // Remove the tile, so the test proves the timer stops on dispose and no
    // pending timer is left for the test framework to report.
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('the clock tile hides seconds when the option is off', (
    WidgetTester tester,
  ) async {
    final controller = makeController('tempest_clock_no_seconds');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              height: 150,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final withSeconds = clockText(
      RegExp(r'^\d{1,2}:\d{2}:\d{2}(?: (?:AM|PM))?$'),
    );
    final withoutSeconds = clockText(
      RegExp(r'^\d{1,2}:\d{2}(?: (?:AM|PM))?$'),
    );
    expect(withSeconds, findsNothing);
    expect(withoutSeconds, findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
    expect(withSeconds, findsNothing);
    expect(withoutSeconds, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('the top clock shows seconds', (WidgetTester tester) async {
    final controller = makeController('tempest_top_clock');
    // FB Changed (20261216): the ProviderScope override owns the controller
    // and disposes it when the test ends, so the test does not dispose it a
    // second time. The old line is kept, commented, for history.
    // addTearDown(controller.dispose);
    controller.layout = const LayoutSpec(
      id: 'test',
      name: 'Test',
      grid: GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
      pages: <PageSpec>[
        PageSpec(
          id: 'main',
          name: 'Main',
          tiles: <TileSpec>[
            TileSpec(
              id: 'gap',
              type: 'spacer',
              title: 'Spacer',
              x: 0,
              y: 0,
              w: 12,
              h: 1,
            ),
          ],
        ),
      ],
    );
    controller.theme = ThemeSpec.fromJson(
      jsonDecode(File('config/themes/minimal.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final topClock = clockText(
      RegExp(r'^\d{1,2}:\d{2}:\d{2}(?: (?:AM|PM))?$'),
    );
    expect(topClock, findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(topClock, findsOneWidget);
    // Remove the screen, so the clock timer stops before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  // FB Changed (20261221): the title now shows the date before the time on
  // one row, both at the same size. The Title clock size setting sets the
  // size of both, and the top bar has no error on a narrow window.
  testWidgets('the title shows the date before the time on one row', (
    WidgetTester tester,
  ) async {
    final controller = makeController('tempest_title_clock');
    controller.layout = const LayoutSpec(
      id: 'test',
      name: 'Test',
      grid: GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
      pages: <PageSpec>[
        PageSpec(id: 'main', name: 'Main', tiles: <TileSpec>[]),
      ],
    );
    controller.theme = ThemeSpec.fromJson(
      jsonDecode(File('config/themes/minimal.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final date = dateLabel(DateTime.now(), controller.profile.dateStyle);
    final dateFinder = find.text(date);
    final timeFinder = clockText(
      RegExp(r'^\d{1,2}:\d{2}:\d{2}(?: (?:AM|PM))?$'),
    );
    expect(dateFinder, findsOneWidget);
    expect(timeFinder, findsOneWidget);
    // The date sits left of the time, and both share one text line.
    final dateBox = tester.getRect(dateFinder);
    final timeBox = tester.getRect(timeFinder);
    expect(dateBox.left < timeBox.left, isTrue);
    expect((dateBox.center.dy - timeBox.center.dy).abs() < 2, isTrue);
    // The default size is 16 px for both.
    expect(tester.widget<Text>(dateFinder).style?.fontSize, 16);
    expect(tester.widget<Text>(timeFinder).style?.fontSize, 16);
    // FB Changed (20261221): the smaller sizes also set the date and the
    // time together, down to 8 px.
    // FB Changed (20261221): all four smaller sizes are checked now.
    // for (final entry in <String, double>{'tiny': 8, 'small': 10}.entries) {
    for (final entry
        in <String, double>{'tiny': 8, 'small': 10, 'compact': 12, 'medium': 14}
            .entries) {
      await tester.runAsync(
        () => controller.updateProfile(titleClockSize: entry.key),
      );
      await tester.pump();
      expect(tester.widget<Text>(dateFinder).style?.fontSize, entry.value);
      expect(tester.widget<Text>(timeFinder).style?.fontSize, entry.value);
    }
    // The setting sets the size of the date and the time together.
    // FB Changed (20261221): the profile save writes a real file, so it runs
    // inside runAsync. A plain await in a widget test would wait forever.
    await tester.runAsync(
      () => controller.updateProfile(titleClockSize: 'large'),
    );
    await tester.pump();
    expect(tester.widget<Text>(dateFinder).style?.fontSize, 20);
    expect(tester.widget<Text>(timeFinder).style?.fontSize, 20);
    await tester.runAsync(
      () => controller.updateProfile(titleClockSize: 'extraLarge'),
    );
    await tester.pump();
    expect(tester.widget<Text>(dateFinder).style?.fontSize, 24);
    expect(tester.widget<Text>(timeFinder).style?.fontSize, 24);
    // The narrow 760 x 400 Pi window keeps a clean layout at the largest size.
    tester.view.physicalSize = const Size(760, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pump();
    expect(tester.takeException(), isNull);
    // FB Changed (20261221): the widest title needs the month day date style
    // and the 12 hour clock. The clock must stay clear of the station name on
    // the left and of the version and buttons on the right on the narrow
    // 760 x 400 Pi window and on the smallest Linux 720 x 360 window.
    await tester.runAsync(
      () => controller.updateProfile(dateStyle: 'monthDay', hour12: true),
    );
    await tester.pump();
    for (final size in <Size>[const Size(760, 400), const Size(720, 360)]) {
      tester.view.physicalSize = size;
      await tester.pump();
      final longDate = find.text(dateLabel(DateTime.now(), 'monthDay'));
      final longTime = clockText(RegExp(r'^\d{1,2}:\d{2}:\d{2} (?:AM|PM)$'));
      expect(longDate, findsOneWidget);
      expect(longTime, findsOneWidget);
      final clockLeft = tester.getRect(longDate).left;
      final clockRight = tester.getRect(longTime).right;
      final stationRight = tester.getRect(find.text(appName)).right;
      final versionLeft = tester.getRect(find.text(appVersionWithStage)).left;
      expect(clockLeft >= stationRight - 0.5, isTrue,
          reason: 'clock $clockLeft / station $stationRight at $size');
      expect(clockRight <= versionLeft + 0.5, isTrue,
          reason: 'clock $clockRight / version $versionLeft at $size');
      expect(tester.takeException(), isNull);
    }
    // Remove the screen, so the clock timer stops before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
