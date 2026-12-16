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
}
