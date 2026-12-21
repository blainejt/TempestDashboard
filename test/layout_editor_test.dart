// Tempest Console
// FB Changed (20261214): the layout editor now warns before it closes with
// unsaved changes. This test proves a clean editor closes at once and an
// edited one asks to keep, discard or save.

import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/paths.dart';
import 'package:tempest_dashboard/core/paths.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// import 'package:tempest_console/state/providers.dart';
import 'package:tempest_dashboard/state/providers.dart';
// import 'package:tempest_console/ui/layout/layout_editor.dart';
import 'package:tempest_dashboard/ui/layout/layout_editor.dart';
// FB Changed (20261216): the layout editor test needs a temperature tile.
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';

void main() {
  testWidgets('the layout editor warns about unsaved changes', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_editor');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    // FB Changed (20261214): the provider owns the controller here, so the
    // test must not dispose it a second time.
    // addTearDown(controller.dispose);
    // FB Changed (20261216): give the editor a temperature tile so the
    // PiConsole 3h rate switch can be checked.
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
              id: 'temperature',
              type: 'temperature',
              title: 'Temperature',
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

    // FB Changed (20261220): the reorder arrows and the +/- size steppers are
    // large enough for a finger on a touch screen.
    for (final icon in <IconData>[
      Icons.keyboard_arrow_up,
      Icons.keyboard_arrow_down,
    ]) {
      final button = find.widgetWithIcon(IconButton, icon);
      expect(button, findsOneWidget);
      final buttonSize = tester.getSize(button);
      expect(buttonSize.width, greaterThanOrEqualTo(44));
      expect(buttonSize.height, greaterThanOrEqualTo(44));
    }
    final steppers = find.ancestor(
      of: find.byWidgetPredicate(
        (widget) =>
            widget is Icon &&
            (widget.icon == Icons.add || widget.icon == Icons.remove) &&
            widget.size == 22,
      ),
      matching: find.byType(IconButton),
    );
    expect(steppers, findsWidgets);
    for (var i = 0; i < steppers.evaluate().length; i++) {
      final stepperSize = tester.getSize(steppers.at(i));
      expect(stepperSize.width, greaterThanOrEqualTo(44));
      expect(stepperSize.height, greaterThanOrEqualTo(44));
    }

    // No change: the close button leaves at once.
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Layout editor'), findsNothing);

    // A changed layout name must ask before the editor closes.
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // FB Changed (20261216): the default temperature tile has the 3h rate
    // switch in its options. It starts off and toggles on.
    final rateRow = find.ancestor(
      // FB Changed (20261216): the option label no longer says PiConsole.
      // The old line is kept, commented, for history.
      // of: find.text('PiConsole 3h rate'),
      of: find.text('3h rate'),
      matching: find.byType(Row),
    ).first;
    final rateCheck = find.descendant(
      of: rateRow,
      matching: find.byType(Checkbox),
    );
    expect(tester.widget<Checkbox>(rateCheck).value, isFalse);
    await tester.tap(rateCheck);
    await tester.pump();
    expect(tester.widget<Checkbox>(rateCheck).value, isTrue);
    await tester.enterText(
      find.widgetWithText(TextField, 'Layout name'),
      'Rainy day',
    );
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Save your layout changes?'), findsOneWidget);

    // Keep editing leaves the editor open with the change.
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Layout editor'), findsOneWidget);

    // Discard closes it.
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard changes'));
    await tester.pumpAndSettle();
    expect(find.text('Layout editor'), findsNothing);
  });

  // FB Changed (20261220): after the touch buttons grew, a tile row must still
  // fit a narrow window with no overflow.
  testWidgets('a tile row fits a narrow editor window', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(440, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_editor_narrow');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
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
              id: 'temperature',
              type: 'temperature',
              title: 'Temperature',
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
        child: const MaterialApp(home: LayoutEditorScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Layout editor'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Move up'), findsOneWidget);
    expect(find.byTooltip('Move down'), findsOneWidget);
  });

  // FB Changed (20261220): the Tile shows field opens the tile data picker with
  // a wide scroll bar that stays visible. Choosing the same type keeps the
  // tile title and options, a new type replaces them, and the picker fits a
  // 760 x 400 touch screen.
  testWidgets('the Tile shows picker keeps a scroll bar on a Pi window', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_editor_picker');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    controller.layout = LayoutSpec(
      id: 'test',
      name: 'Test layout',
      grid: const GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
      pages: <PageSpec>[
        PageSpec(
          id: 'main',
          name: 'Main',
          tiles: <TileSpec>[
            TileSpec(
              id: 'temperature',
              type: 'temperature',
              title: 'My Temp',
              x: 0,
              y: 0,
              w: 4,
              h: 2,
              options: <String, dynamic>{'showHighLow': false},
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
        child: const MaterialApp(home: LayoutEditorScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(
      find.byKey(const ValueKey<String>('type-temperature-temperature')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Choose tile data'), findsOneWidget);
    final pickerBar = tester.widget<Scrollbar>(
      find.descendant(
        of: find.byType(Dialog).last,
        matching: find.byType(Scrollbar),
      ),
    );
    expect(pickerBar.thumbVisibility, isTrue);
    expect(pickerBar.trackVisibility, isTrue);
    expect(tester.takeException(), isNull);
    // FB Changed (20261221): the picker is grouped and sorted now. The first
    // group heading and the first sorted tile show at the top of the list.
    final picker = find.byType(Dialog).last;
    expect(
      find.descendant(
        of: picker,
        matching: find.text('Tempest station data'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: picker, matching: find.text('Forecast')),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(
        find.descendant(of: picker, matching: find.text('Forecast')),
      ).dy,
      lessThan(
        tester
            .getTopLeft(
              find.descendant(
                of: picker,
                matching: find.text('Temperature'),
              ),
            )
            .dy,
      ),
    );
    // Choosing the same type closes the picker with no reset.
    // FB Changed (20261221): the grouped list puts Temperature lower, so on
    // the 760 x 400 window it must be scrolled into view before the tap. The
    // old direct tap is kept, commented, for history.
    final temperature = find.byKey(
      const ValueKey<String>('tile-picker-temperature'),
    );
    // await tester.tap(temperature);
    await tester.scrollUntilVisible(
      temperature,
      100,
      scrollable: find
          .descendant(
            of: find.byType(Dialog).last,
            matching: find.byType(Scrollable),
          )
          .last,
    );
    await tester.ensureVisible(temperature);
    await tester.pumpAndSettle();
    await tester.tap(temperature);
    await tester.pumpAndSettle();
    expect(find.text('Choose tile data'), findsNothing);
    expect(find.text('My Temp'), findsOneWidget);
    final highLowCheck = find.descendant(
      of: find
          .ancestor(
            of: find.text('High and low'),
            matching: find.byType(Row),
          )
          .first,
      matching: find.byType(Checkbox),
    );
    expect(tester.widget<Checkbox>(highLowCheck).value, isFalse);
    // Choosing a new type updates the tile.
    await tester.tap(
      find.byKey(const ValueKey<String>('type-temperature-temperature')),
    );
    await tester.pumpAndSettle();
    final sun = find.byKey(const ValueKey<String>('tile-picker-sun'));
    await tester.scrollUntilVisible(
      sun,
      120,
      scrollable: find
          .descendant(
            of: find.byType(Dialog).last,
            matching: find.byType(Scrollable),
          )
          .last,
    );
    await tester.ensureVisible(sun);
    await tester.pumpAndSettle();
    await tester.tap(sun);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('type-temperature-sun')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
