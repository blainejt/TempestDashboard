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
// FB Changed (20261227): the preview color helper for the border match checks.
import 'package:tempest_dashboard/ui/layout/layout_preview.dart';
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

  // FB Changed (20261223): the W and H steppers move in half steps now. A
  // whole size shows as a whole number and a half size shows as 4.5.
  testWidgets('the W and H steppers use half steps', (
    WidgetTester tester,
  ) async {
    await _openEditorWithTile(tester, w: 4, h: 2);
    expect(tester.takeException(), isNull);
    expect(
      find.descendant(of: _stepperRow('W'), matching: find.text('4')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _stepperRow('H'), matching: find.text('2')),
      findsOneWidget,
    );
    final wPlus = _stepperButton('W', Icons.add);
    await tester.ensureVisible(wPlus);
    await tester.pump();
    await tester.tap(wPlus);
    await tester.pump();
    expect(
      find.descendant(of: _stepperRow('W'), matching: find.text('4.5')),
      findsOneWidget,
    );
    final hPlus = _stepperButton('H', Icons.add);
    await tester.tap(hPlus);
    await tester.pump();
    expect(
      find.descendant(of: _stepperRow('H'), matching: find.text('2.5')),
      findsOneWidget,
    );
    final wMinus = _stepperButton('W', Icons.remove);
    await tester.tap(wMinus);
    await tester.pump();
    expect(
      find.descendant(of: _stepperRow('W'), matching: find.text('4')),
      findsOneWidget,
    );
    final hMinus = _stepperButton('H', Icons.remove);
    await tester.tap(hMinus);
    await tester.pump();
    expect(
      find.descendant(of: _stepperRow('H'), matching: find.text('2')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261223): the H plus button turns off at 8 rows and the W
  // plus button turns off at 12 columns. The minus buttons turn off at one
  // cell. The old comment is kept, commented, for history.
  // // FB Changed (20261223): the H plus button turns off at 8 rows and the W
  // // plus button turns off at 12 columns. The minus buttons turn off at 0.5.
  testWidgets('the W and H steppers stop at their limits', (
    WidgetTester tester,
  ) async {
    await _openEditorWithTile(tester, w: 11.5, h: 7.5);
    expect(tester.takeException(), isNull);
    final wPlus = _stepperButton('W', Icons.add);
    final hPlus = _stepperButton('H', Icons.add);
    await tester.ensureVisible(wPlus);
    await tester.pump();
    expect(tester.widget<IconButton>(wPlus).onPressed, isNotNull);
    expect(tester.widget<IconButton>(hPlus).onPressed, isNotNull);
    await tester.tap(wPlus);
    await tester.pump();
    await tester.tap(hPlus);
    await tester.pump();
    expect(
      find.descendant(of: _stepperRow('W'), matching: find.text('12')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _stepperRow('H'), matching: find.text('8')),
      findsOneWidget,
    );
    expect(tester.widget<IconButton>(wPlus).onPressed, isNull);
    expect(tester.widget<IconButton>(hPlus).onPressed, isNull);
    final wMinus = _stepperButton('W', Icons.remove);
    final hMinus = _stepperButton('H', Icons.remove);
    // FB Changed (20261223): the smallest tile is one cell, so the minus
    // buttons stop at 1. The old 0.5 loop counts and checks are kept,
    // commented, for history.
    // for (var i = 0; i < 23; i++) {
    //   await tester.tap(wMinus);
    //   await tester.pump();
    // }
    // for (var i = 0; i < 15; i++) {
    //   await tester.tap(hMinus);
    //   await tester.pump();
    // }
    // expect(
    //   find.descendant(of: _stepperRow('W'), matching: find.text('0.5')),
    //   findsOneWidget,
    // );
    // expect(
    //   find.descendant(of: _stepperRow('H'), matching: find.text('0.5')),
    //   findsOneWidget,
    // );
    for (var i = 0; i < 22; i++) {
      await tester.tap(wMinus);
      await tester.pump();
    }
    for (var i = 0; i < 14; i++) {
      await tester.tap(hMinus);
      await tester.pump();
    }
    expect(
      find.descendant(of: _stepperRow('W'), matching: find.text('1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _stepperRow('H'), matching: find.text('1')),
      findsOneWidget,
    );
    expect(tester.widget<IconButton>(wMinus).onPressed, isNull);
    expect(tester.widget<IconButton>(hMinus).onPressed, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261223): half steps pack tiles at half positions too. An 8
  // wide tile with height 2.5 and a 1.5 wide tile move the rest of the row and
  // the next row. Save writes the half positions to the layout file.
  testWidgets('half-step tiles pack at half positions and save', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_editor_half');
    addTearDown(() => support.deleteSync(recursive: true));
    for (final name in <String>[
      'layouts',
      'themes',
      'sources',
      'secrets',
      'logs',
    ]) {
      Directory('${support.path}/$name').createSync(recursive: true);
    }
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
              id: 'temp_a',
              type: 'temperature',
              title: 'A',
              x: 0,
              y: 0,
              w: 8,
              h: 2,
            ),
            TileSpec(
              id: 'wind_b',
              type: 'wind',
              title: 'B',
              x: 8,
              y: 0,
              w: 2,
              h: 2,
            ),
            TileSpec(
              id: 'sun_c',
              type: 'sun',
              title: 'C',
              x: 10,
              y: 0,
              w: 2,
              h: 2,
            ),
            TileSpec(
              id: 'rain_d',
              type: 'rain',
              title: 'D',
              x: 0,
              y: 2,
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
    expect(tester.takeException(), isNull);
    final tempHPlus = _stepperButtonIn('temp_a', 'H', Icons.add);
    await tester.ensureVisible(tempHPlus);
    await tester.pump();
    await tester.tap(tempHPlus);
    await tester.pump();
    // FB Changed (20261226): the station picker and the location editor make
    // the tile rows taller. Check the first row before scrolling the second
    // row into view. The old check order is kept, commented, for history.
    // expect(_stepperValueIn('temp_a', 'H', '2.5'), findsOneWidget);
    expect(_stepperValueIn('temp_a', 'H', '2.5'), findsOneWidget);
    final listScroll = find
        .descendant(
          of: find.byType(LayoutEditorScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey<String>('wind_b')),
      100,
      scrollable: listScroll,
    );
    await tester.pumpAndSettle();
    final windWMinus = _stepperButtonIn('wind_b', 'W', Icons.remove);
    await tester.ensureVisible(windWMinus);
    await tester.pump();
    await tester.tap(windWMinus);
    await tester.pump();
    // FB Changed (20261226): the old wind value check stays here; the first
    // row check moved above. The old order is kept, commented, for history.
    // expect(_stepperValueIn('wind_b', 'W', '1.5'), findsOneWidget);
    expect(_stepperValueIn('wind_b', 'W', '1.5'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Save layout'));
    await tester.pump();
    for (var i = 0; i < 80; i++) {
      final current = controller.layout;
      if (current != null && current.id == 'custom') {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    final saved = controller.layout;
    expect(saved, isNotNull);
    final tiles = saved!.pages.first.tiles;
    TileSpec byId(String id) => tiles.firstWhere((tile) => tile.id == id);
    expect(tiles.length, 4);
    expect(byId('temp_a').x, 0);
    expect(byId('temp_a').y, 0);
    expect(byId('temp_a').w, 8);
    expect(byId('temp_a').h, 2.5);
    expect(byId('wind_b').x, 8);
    expect(byId('wind_b').y, 0);
    expect(byId('wind_b').w, 1.5);
    expect(byId('wind_b').h, 2);
    expect(byId('sun_c').x, 9.5);
    expect(byId('sun_c').y, 0);
    expect(byId('sun_c').w, 2);
    expect(byId('rain_d').x, 8);
    expect(byId('rain_d').y, 2);
    expect(byId('rain_d').w, 4);
    expect(byId('rain_d').h, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261226): the editor shows a small no-data preview at the
  // current window size. Neighboring tiles get different border colors, and a
  // size change updates the preview tile at once.
  testWidgets('the layout editor shows a live no-data preview', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support =
        Directory.systemTemp.createTempSync('tempest_editor_preview');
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
              id: 'a',
              type: 'clock',
              title: 'A',
              x: 0,
              y: 0,
              w: 4,
              h: 2,
            ),
            TileSpec(
              id: 'b',
              type: 'clock',
              title: 'B',
              x: 4,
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
    expect(find.byKey(const Key('layout-preview')), findsOneWidget);
    expect(find.text('Window 1000 × 700'), findsOneWidget);
    final first = find.byKey(
      const ValueKey<String>('layout-preview-tile-a'),
    );
    final second = find.byKey(
      const ValueKey<String>('layout-preview-tile-b'),
    );
    expect(first, findsOneWidget);
    expect(second, findsOneWidget);
    final firstBorder =
        (tester.widget<Container>(first).decoration! as BoxDecoration).border!
            as Border;
    final secondBorder =
        (tester.widget<Container>(second).decoration! as BoxDecoration).border!
            as Border;
    expect(firstBorder.top.color, isNot(secondBorder.top.color));
    // FB Changed (20261227): each editor row border matches its preview tile
    // border and the shared palette by tile position on the page.
    final rowA = _rowBorder(tester, 'a');
    final rowB = _rowBorder(tester, 'b');
    expect(rowA.top.color, firstBorder.top.color);
    expect(rowB.top.color, secondBorder.top.color);
    // FB Changed (20261227): the side carries the width, not Border. The old
    // lines are kept, commented, for history.
    // expect(rowA.width, 2);
    // expect(rowB.width, 2);
    expect(rowA.top.width, 2);
    expect(rowB.top.width, 2);
    expect(rowA.top.color, layoutPreviewColors[0]);
    expect(rowB.top.color, layoutPreviewColors[1]);
    // FB Changed (20261227): the row tinted fill and corner radius match the
    // preview tiles and the shared preview values.
    final rowDecoA = _rowDecoration(tester, 'a');
    final rowDecoB = _rowDecoration(tester, 'b');
    final previewDecoA = _previewDecoration(tester, 'a');
    final previewDecoB = _previewDecoration(tester, 'b');
    expect(rowDecoA.color, previewDecoA.color);
    expect(rowDecoB.color, previewDecoB.color);
    expect(rowDecoA.borderRadius, previewDecoA.borderRadius);
    expect(rowDecoB.borderRadius, previewDecoB.borderRadius);
    expect(
      rowDecoA.color,
      layoutPreviewColors[0].withValues(alpha: layoutPreviewFillOpacity),
    );
    expect(
      rowDecoB.color,
      layoutPreviewColors[1].withValues(alpha: layoutPreviewFillOpacity),
    );
    // FB Changed (20261227): compare with the shared radius value, not a
    // literal, so a deliberate preview radius change keeps the match. The old
    // line is kept, commented, for history.
    // expect(rowDecoA.borderRadius, BorderRadius.circular(3));
    expect(
      rowDecoA.borderRadius,
      BorderRadius.circular(layoutPreviewCornerRadius),
    );
    final before = tester.getSize(first);
    final wPlus = _stepperButtonIn('a', 'W', Icons.add);
    await tester.ensureVisible(wPlus);
    await tester.pump();
    await tester.tap(wPlus);
    await tester.pump();
    final after = tester.getSize(first);
    expect(after.width, greaterThan(before.width));
    // FB Changed (20261226): the Preview button hides and shows the pane.
    await tester.tap(find.byKey(const Key('layout-preview-toggle')));
    await tester.pump();
    expect(find.byKey(const Key('layout-preview')), findsNothing);
    expect(find.byTooltip('Show preview'), findsOneWidget);
    await tester.tap(find.byKey(const Key('layout-preview-toggle')));
    await tester.pump();
    expect(find.byKey(const Key('layout-preview')), findsOneWidget);
    expect(find.byTooltip('Hide preview'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261226): on a narrow, short window the preview starts hidden
  // so the tile rows keep their room, and the Preview button opens it with the
  // current window size.
  testWidgets('the preview button opens the preview on a small window', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support =
        Directory.systemTemp.createTempSync('tempest_editor_preview_small');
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
              id: 'a',
              type: 'clock',
              title: 'A',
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
    expect(find.byKey(const Key('layout-preview')), findsNothing);
    expect(find.byTooltip('Show preview'), findsOneWidget);
    await tester.tap(find.byKey(const Key('layout-preview-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('layout-preview')), findsOneWidget);
    expect(find.text('Window 800 × 600'), findsOneWidget);
    expect(find.byTooltip('Hide preview'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261226): the editor list follows the dashboard display order
  // (top edge, then left edge) when a saved layout lists its tiles differently,
  // and reordering keeps the packed positions in that same order.
  testWidgets('the layout editor list and packed tiles keep display order', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support =
        Directory.systemTemp.createTempSync('tempest_editor_order');
    addTearDown(() => support.deleteSync(recursive: true));
    // FB Changed (20261226): the save needs the profile and layout folders.
    for (final name in <String>[
      'layouts',
      'themes',
      'sources',
      'secrets',
      'logs',
    ]) {
      Directory('${support.path}/$name').createSync(recursive: true);
    }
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
              id: 'a',
              type: 'spacer',
              title: 'A',
              x: 0,
              y: 0,
              w: 8,
              h: 2,
            ),
            TileSpec(
              id: 'b',
              type: 'spacer',
              title: 'B',
              x: 0,
              y: 2,
              w: 6,
              h: 2,
            ),
            TileSpec(
              id: 'c',
              type: 'spacer',
              title: 'C',
              x: 8,
              y: 0,
              w: 3,
              h: 3,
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
    final rowA = tester.getTopLeft(find.byKey(const ValueKey<String>('a')));
    final rowB = tester.getTopLeft(find.byKey(const ValueKey<String>('b')));
    final rowC = tester.getTopLeft(find.byKey(const ValueKey<String>('c')));
    expect(rowA.dy, lessThan(rowC.dy));
    expect(rowC.dy, lessThan(rowB.dy));
    // FB Changed (20261227): the row and preview borders use the color of the
    // tile position on the page.
    expect(_rowBorder(tester, 'a').top.color, layoutPreviewColors[0]);
    expect(_rowBorder(tester, 'c').top.color, layoutPreviewColors[1]);
    expect(_rowBorder(tester, 'b').top.color, layoutPreviewColors[2]);
    expect(_previewBorder(tester, 'a').top.color, _rowBorder(tester, 'a').top.color);
    expect(_previewBorder(tester, 'c').top.color, _rowBorder(tester, 'c').top.color);
    expect(_previewBorder(tester, 'b').top.color, _rowBorder(tester, 'b').top.color);
    // FB Changed (20261227): the row fill and corner radius follow the preview
    // at each tile position too.
    expect(
      _rowDecoration(tester, 'a').color,
      _previewDecoration(tester, 'a').color,
    );
    expect(
      _rowDecoration(tester, 'c').color,
      _previewDecoration(tester, 'c').color,
    );
    expect(
      _rowDecoration(tester, 'c').borderRadius,
      _previewDecoration(tester, 'c').borderRadius,
    );
    expect(
      _rowDecoration(tester, 'b').color,
      layoutPreviewColors[2].withValues(alpha: layoutPreviewFillOpacity),
    );
    final moveC = find.descendant(
      of: find.byKey(const ValueKey<String>('c')),
      matching: find.byTooltip('Move down'),
    );
    await tester.ensureVisible(moveC);
    await tester.pump();
    await tester.tap(moveC);
    await tester.pump();
    // FB Changed (20261227): after the move the row and preview borders follow
    // the new tile order.
    expect(_rowBorder(tester, 'a').top.color, layoutPreviewColors[0]);
    expect(_rowBorder(tester, 'b').top.color, layoutPreviewColors[1]);
    expect(_rowBorder(tester, 'c').top.color, layoutPreviewColors[2]);
    expect(_previewBorder(tester, 'b').top.color, _rowBorder(tester, 'b').top.color);
    expect(_previewBorder(tester, 'c').top.color, _rowBorder(tester, 'c').top.color);
    // FB Changed (20261227): after the move the row fill and corner radius
    // match the preview tiles at their new positions.
    expect(
      _rowDecoration(tester, 'b').color,
      _previewDecoration(tester, 'b').color,
    );
    expect(
      _rowDecoration(tester, 'b').borderRadius,
      _previewDecoration(tester, 'b').borderRadius,
    );
    expect(
      _rowDecoration(tester, 'c').color,
      _previewDecoration(tester, 'c').color,
    );
    expect(
      _rowDecoration(tester, 'c').borderRadius,
      _previewDecoration(tester, 'c').borderRadius,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save layout'));
    await tester.pump();
    for (var i = 0; i < 80; i++) {
      final current = controller.layout;
      if (current != null && current.id == 'custom') {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    final saved = controller.layout;
    expect(saved, isNotNull);
    final tiles = saved!.pages.first.tiles;
    expect(tiles.map((tile) => tile.id).toList(), <String>['a', 'b', 'c']);
    expect(tiles[1].y, 2.0);
    expect(tiles[2].y, 2.0);
    expect(tiles[2].x, greaterThan(tiles[1].x));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

// FB Changed (20261223): open the layout editor with one temperature tile of
// the given size, so a test can tap the W and H buttons.
Future<void> _openEditorWithTile(
  WidgetTester tester, {
  required double w,
  required double h,
}) async {
  final support = Directory.systemTemp.createTempSync('tempest_editor_size');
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
            title: 'Temperature',
            x: 0,
            y: 0,
            w: w,
            h: h,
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
}

// FB Changed (20261223): the row of one stepper label, so a test taps the W or
// H button and not another stepper with the same icon.
Finder _stepperRow(String label) {
  return find
      .ancestor(of: find.text(label), matching: find.byType(Row))
      .first;
}

Finder _stepperButton(String label, IconData icon) {
  return find.descendant(
    of: _stepperRow(label),
    matching: find.widgetWithIcon(IconButton, icon),
  );
}

// FB Changed (20261223): find a stepper inside one tile row by tile id, for a
// layout with more than one tile.
Finder _stepperRowIn(String id, String label) {
  final labelFinder = find.descendant(
    of: find.byKey(ValueKey<String>(id)),
    matching: find.text(label),
  );
  return find.ancestor(of: labelFinder, matching: find.byType(Row)).first;
}

Finder _stepperButtonIn(String id, String label, IconData icon) {
  return find.descendant(
    of: _stepperRowIn(id, label),
    matching: find.widgetWithIcon(IconButton, icon),
  );
}

Finder _stepperValueIn(String id, String label, String value) {
  return find.descendant(
    of: _stepperRowIn(id, label),
    matching: find.text(value),
  );
}

// FB Changed (20261227): the border of the editor tile row of one tile.
Border _rowBorder(WidgetTester tester, String id) {
  // FB Changed (20261227): the lookup moved to _rowDecoration, shared with the
  // fill and radius checks. The old lines are kept, commented, for history.
  // final row = find.byKey(ValueKey<String>('layout-editor-tile-$id'));
  // final decoration = tester.widget<Container>(row).decoration! as BoxDecoration;
  // return decoration.border! as Border;
  return _rowDecoration(tester, id).border! as Border;
}

// FB Changed (20261227): the border of one tile in the layout preview.
Border _previewBorder(WidgetTester tester, String id) {
  // FB Changed (20261227): the lookup moved to _previewDecoration, shared with
  // the fill and radius checks. The old lines are kept, commented, for history.
  // final box = find.byKey(ValueKey<String>('layout-preview-tile-$id'));
  // final decoration = tester.widget<Container>(box).decoration! as BoxDecoration;
  // return decoration.border! as Border;
  return _previewDecoration(tester, id).border! as Border;
}

// FB Changed (20261227): the full decoration of the editor tile row of one
// tile, so tests can check its fill and corner radius too.
BoxDecoration _rowDecoration(WidgetTester tester, String id) {
  final row = find.byKey(ValueKey<String>('layout-editor-tile-$id'));
  return tester.widget<Container>(row).decoration! as BoxDecoration;
}

// FB Changed (20261227): the full decoration of one tile in the layout
// preview.
BoxDecoration _previewDecoration(WidgetTester tester, String id) {
  final box = find.byKey(ValueKey<String>('layout-preview-tile-$id'));
  return tester.widget<Container>(box).decoration! as BoxDecoration;
}
