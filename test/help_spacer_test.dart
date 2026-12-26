// Tempest Console
// FB Changed (20261215): added tests for the help topics, the help window,
// the fixed settings header, the fixed layout editor save button and the
// spacer tile. These tests prove the help text exists for every tile type
// and that the two dialog headers stay still while their content scrolls.

import 'dart:convert';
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
// import 'package:tempest_console/core/validate.dart';
import 'package:tempest_dashboard/core/validate.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// import 'package:tempest_console/state/providers.dart';
import 'package:tempest_dashboard/state/providers.dart';
// import 'package:tempest_console/ui/help/help_window.dart';
import 'package:tempest_dashboard/ui/help/help_window.dart';
// import 'package:tempest_console/ui/layout/layout_editor.dart';
import 'package:tempest_dashboard/ui/layout/layout_editor.dart';
// import 'package:tempest_console/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// import 'package:tempest_console/ui/settings/settings_screen.dart';
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';
// import 'package:tempest_console/ui/tiles/tiles.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';
// FB Changed (20261221): the help window scroll bar test checks the shared
// wide bar size and its visibility flags.
import 'package:tempest_dashboard/ui/scroll_area.dart';

// FB Changed (20261215): the caller owns the dispose. A controller inside a
// ProviderScope override is disposed by the provider, and a second dispose
// fails the test. The app makes these folders at start; a test temp folder
// needs them too before a save can write a file.
AppController _controller(Directory support) {
  for (final name in <String>['layouts', 'themes', 'sources', 'secrets', 'logs']) {
    Directory('${support.path}/$name').createSync(recursive: true);
  }
  return AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
  );
}

// FB Changed (20261215): the visible dialog surface, so a test can measure the
// gap between the header's last button and the dialog's right inner edge.
Rect _dialogSurface(WidgetTester tester) {
  return tester.getRect(
    find
        .descendant(of: find.byType(Dialog), matching: find.byType(Material))
        .first,
  );
}

void main() {
  test('every tile type in the picker has a help topic', () {
    for (final type in tileTypeLabels.keys) {
      expect(
        helpTopics.containsKey('tile_$type'),
        isTrue,
        reason: 'no help topic for tile $type',
      );
    }
    expect(tileTypes.contains('spacer'), isTrue);
    expect(tileTypeLabels.containsKey('spacer'), isTrue);
    // Every settings and editor topic has a title and a body.
    for (final entry in helpTopics.entries) {
      expect(entry.value.title.trim(), isNotEmpty, reason: entry.key);
      expect(entry.value.body.trim(), isNotEmpty, reason: entry.key);
    }
    for (final id in <String>[
      'settings',
      'station',
      'airkey',
      'units',
      'rain',
      'time',
      'theme',
      'layout',
      'loops',
      'themeshare',
      'health',
      'configfolder',
      'editor',
      'tileoptions',
      // FB Changed (20261221): the report block and window have help text.
      'report',
    ]) {
      expect(helpTopics.containsKey(id), isTrue, reason: id);
    }
  });

  // FB Changed (20261215): a spacer is a normal tile type, so a layout that
  // holds one validates and keeps it after a JSON round trip.
  test('a spacer tile validates and round trips', () {
    final raw =
        jsonDecode(File('config/layouts/default.json').readAsStringSync())
            as Map<String, dynamic>;
    final pages = raw['pages'] as List<dynamic>;
    final first = pages.first as Map<String, dynamic>;
    final tiles = first['tiles'] as List<dynamic>;
    tiles.add(<String, dynamic>{
      'id': 'gap_1',
      'type': 'spacer',
      'title': 'Spacer',
      'x': 0,
      'y': 30,
      'w': 12,
      'h': 1,
      'options': <String, dynamic>{},
    });
    expect(validateLayout(raw), isEmpty);
    final layout = LayoutSpec.fromJson(raw);
    final spacer = layout.pages.first.tiles.firstWhere(
      (tile) => tile.id == 'gap_1',
    );
    expect(spacer.type, 'spacer');
    expect(spacer.w, 12);
    final copy = LayoutSpec.fromJson(layout.toJson());
    expect(
      copy.pages.first.tiles.any((tile) => tile.type == 'spacer'),
      isTrue,
    );
  });

  testWidgets('a spacer tile builds with no content', (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_spacer');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    addTearDown(controller.dispose);
    const tile = TileSpec(
      id: 'gap',
      type: 'spacer',
      title: 'Spacer',
      x: 0,
      y: 0,
      w: 12,
      h: 1,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: 60,
            child: TileBuilder(tile: tile, controller: controller),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('settings keeps the close button still and opens help', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_help');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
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
    expect(find.text('Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Save and close sits in the header, on the right side with the info
    // icon and the close X, in this order.
    final save = find.widgetWithText(FilledButton, 'Save and close');
    expect(save, findsOneWidget);
    final headerHelp = find.byTooltip('Help: Settings');
    expect(
      tester.getTopRight(save).dx,
      lessThanOrEqualTo(tester.getTopLeft(headerHelp).dx + 0.01),
    );
    expect(
      tester.getTopRight(headerHelp).dx,
      lessThanOrEqualTo(tester.getTopLeft(find.byIcon(Icons.close)).dx + 0.01),
    );
    // The group sits on the right half of the dialog.
    expect(
      tester.getTopLeft(save).dx,
      greaterThan(tester.getCenter(find.byType(MaterialApp)).dx),
    );
    // The close button ends at the dialog's right inner edge (8 px padding),
    // so the group is flush right and leaves no gap there.
    final closeButton = find.widgetWithIcon(IconButton, Icons.close);
    expect(
      _dialogSurface(tester).right - tester.getTopRight(closeButton).dx,
      inInclusiveRange(0, 12),
    );

    // The Save and close button and the close X stay at the same place while
    // the content scrolls.
    final closeBefore = tester.getRect(find.byIcon(Icons.close));
    final saveBefore = tester.getRect(save);
    // FB Changed (20261226): the Station and credentials section is now the
    // Weather stations section. The old heading is kept, commented, for
    // history.
    // final headingBefore = tester.getRect(find.text('STATION AND CREDENTIALS'));
    final headingBefore = tester.getRect(find.text('WEATHER STATIONS'));
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -260));
    await tester.pumpAndSettle();
    // final headingAfter = tester.getRect(find.text('STATION AND CREDENTIALS'));
    final headingAfter = tester.getRect(find.text('WEATHER STATIONS'));
    expect(headingAfter.top, lessThan(headingBefore.top));
    expect(tester.getRect(find.byIcon(Icons.close)), closeBefore);
    expect(tester.getRect(save), saveBefore);

    // The air quality key has a link button and an info button. The link is
    // not pressed here, because a test has no browser.
    await tester.ensureVisible(find.text('Get an OpenAQ key'));
    await tester.pumpAndSettle();
    expect(find.text('Get an OpenAQ key'), findsOneWidget);
    expect(find.byTooltip('Help: OpenAQ key (air quality)'), findsOneWidget);

    // The info button in the header opens the floating help window, and the
    // dialog under it stays open.
    // The config folder path is one SelectableText in the dialog itself, so
    // the help window adds the second one.
    expect(find.byType(SelectableText), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Help: Settings'));
    await tester.tap(find.byTooltip('Help: Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsNWidgets(2));
    expect(find.text('Settings'), findsNWidgets(2));
    expect(find.text('Save and close'), findsWidgets);

    // FB Changed (20261226): the Station number field is gone, so the test
    // types in the theme code field while the help window stays open. The old
    // station field lines are kept, commented, for history.
    // // The dialog under the help window still takes input: type in the
    // // station field while the help window stays open.
    // final station = find.widgetWithText(TextField, 'Station number');
    // await tester.ensureVisible(station);
    // await tester.pumpAndSettle();
    // await tester.tap(station);
    // await tester.pump();
    // await tester.enterText(station, '123456');
    // await tester.pump();
    // expect(find.text('123456'), findsOneWidget);
    final themeCode = find.widgetWithText(
      TextField,
      'Paste a WX1 code to add a theme',
    );
    await tester.ensureVisible(themeCode);
    await tester.pumpAndSettle();
    await tester.tap(themeCode);
    await tester.pump();
    await tester.enterText(themeCode, 'WX1-test-code');
    await tester.pump();
    expect(find.text('WX1-test-code'), findsOneWidget);
    expect(find.byType(SelectableText), findsNWidgets(2));

    await tester.tap(find.byTooltip('Close help'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    // The header Save and close button saves the profile and closes the
    // dialog. The profile write is real file work, so let it run.
    await tester.tap(save);
    await tester.pump();
    for (var i = 0; i < 80 && find.text('Settings').evaluate().isNotEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsNothing);
    // FB Changed (20261226): the old station field typed 123456 here. The old
    // expectation is kept, commented, for history. Settings no longer changes
    // the old station number.
    // expect(controller.profile.stationId, '123456');
    expect(controller.profile.stationId, isEmpty);
  });

  testWidgets('layout editor puts Save layout in the fixed header', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_editor_save');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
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
    expect(tester.takeException(), isNull);

    final save = find.widgetWithText(FilledButton, 'Save layout');
    expect(save, findsOneWidget);
    // The save button sits above the Add tile row, in the header.
    expect(
      tester.getTopLeft(save).dy,
      lessThan(tester.getTopLeft(find.text('Add tile')).dy),
    );
    // Save layout, the info icon and the close X sit flush on the right side,
    // in this order, right of the title.
    final editorHelp = find.byTooltip('Help: Layout editor');
    final headerClose = find.byIcon(Icons.close);
    expect(
      tester.getTopRight(save).dx,
      lessThanOrEqualTo(tester.getTopLeft(editorHelp).dx + 0.01),
    );
    expect(
      tester.getTopRight(editorHelp).dx,
      lessThanOrEqualTo(tester.getTopLeft(headerClose).dx + 0.01),
    );
    // The group sits on the right half of the dialog.
    expect(
      tester.getTopLeft(save).dx,
      greaterThan(tester.getCenter(find.byType(MaterialApp)).dx),
    );
    // The close button ends at the dialog's right inner edge (8 px padding),
    // so the group is flush right. The old Flexible title with a Spacer left
    // a gap after the close X.
    expect(
      _dialogSurface(tester).right -
          tester.getTopRight(find.widgetWithIcon(IconButton, Icons.close)).dx,
      inInclusiveRange(0, 12),
    );
    // The empty layout starts with no tiles. Add five temperature tiles from
    // the picker, so the tile list has enough rows to scroll. The first menu
    // item stays on the test screen; the later items are far down the menu.
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('Add tile'));
      await tester.pumpAndSettle();
      // FB Changed (20261220): the picker is a dialog list now, with a wide
      // scroll bar that stays visible. The old popup menu finder is kept,
      // commented, for history.
      // final item = find.byWidgetPredicate(
      //   (widget) =>
      //       widget is PopupMenuItem<String> && widget.value == 'temperature',
      // );
      // await tester.tap(item.first);
      if (i == 0) {
        final pickerBar = tester.widget<Scrollbar>(
          find.descendant(
            of: find.byType(Dialog).last,
            matching: find.byType(Scrollbar),
          ),
        );
        expect(pickerBar.thumbVisibility, isTrue);
        expect(pickerBar.trackVisibility, isTrue);
      }
      await tester.tap(
        find.byKey(const ValueKey<String>('tile-picker-temperature')),
      );
      await tester.pumpAndSettle();
    }
    expect(find.byType(ListView), findsOneWidget);
    // Each visible tile row has its own help button for its type, and a help
    // button for the controls every row shares. The list builds only the rows
    // on screen, so not all five are in the tree.
    expect(find.byTooltip('Help: Temperature tile'), findsWidgets);
    expect(find.byTooltip('Help: Tile controls'), findsWidgets);
    expect(find.byTooltip('Help: Layout editor'), findsOneWidget);
    final saveBefore = tester.getRect(save);
    final firstRow = find.byKey(const ValueKey<String>('temperature_1'));
    final rowBefore = tester.getRect(firstRow);
    await tester.drag(find.byType(ListView), const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(tester.getRect(save), saveBefore);
    expect(tester.getRect(firstRow).top, lessThan(rowBefore.top));

    // The shared-controls info button opens its help window, and the window
    // closes before the editor does.
    await tester.ensureVisible(find.byTooltip('Help: Tile controls').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Help: Tile controls').first);
    await tester.pumpAndSettle();
    expect(find.text('Tile controls'), findsOneWidget);
    await tester.tap(find.byTooltip('Close help'));
    await tester.pumpAndSettle();
    expect(find.text('Tile controls'), findsNothing);
  });

  // FB Changed (20261215): a Spacer added from the picker is a full-row gap,
  // so the tile after it starts on the next row. Save writes it into the
  // custom layout.
  testWidgets('a spacer tile from the picker ends the row and saves', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_editor_gap');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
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

    Future<void> addType(String type) async {
      await tester.tap(find.text('Add tile'));
      await tester.pumpAndSettle();
      // FB Changed (20261220): the tile picker dialog list scrolls with its
      // always visible scroll bar. The old popup menu finder is kept,
      // commented, for history.
      // final item = find.byWidgetPredicate(
      //   (widget) => widget is PopupMenuItem<String> && widget.value == type,
      // );
      // await tester.tap(item.last);
      final item = find.byKey(ValueKey<String>('tile-picker-$type'));
      await tester.scrollUntilVisible(
        item,
        120,
        scrollable: find
            .descendant(
              of: find.byType(Dialog).last,
              matching: find.byType(Scrollable),
            )
            .last,
      );
      // FB Changed (20261220): scrollUntilVisible can stop with the row built
      // just below the dialog edge, so bring it fully on screen before the tap.
      // The old direct tap is kept, commented, for history.
      // await tester.tap(item);
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    await addType('temperature');
    await addType('spacer');
    await addType('temperature');
    expect(find.byTooltip('Help: Spacer tile'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.widgetWithText(FilledButton, 'Save layout'));
    await tester.pump();
    // The save writes a file and reloads the config. Real file work needs
    // runAsync; pump lets the widget side continue, until the saved custom
    // layout is the active one.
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
    final spacer = tiles.firstWhere((tile) => tile.type == 'spacer');
    expect(spacer.w, 12);
    final after = tiles[tiles.indexOf(spacer) + 1];
    expect(after.type, 'temperature');
    expect(after.y, spacer.y + spacer.h);
  });

  // FB Changed (20261215): the header button groups must fit on a narrow
  // window. The title shrinks with an ellipsis and the buttons stay whole.
  testWidgets('both dialog headers fit a narrow window', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(440, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_narrow');
    addTearDown(() => support.deleteSync(recursive: true));

    // A new key each time builds a fresh app, so the first dialog and its
    // controller are gone before the second dialog opens.
    Widget app(AppController controller, WidgetBuilder dialog) {
      return ProviderScope(
        key: UniqueKey(),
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
                    builder: dialog,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Settings: the title shrinks and Save and close, the info icon and the
    // close X stay on one line with no overflow.
    await tester.pumpWidget(app(_controller(support), (_) => const SettingsScreen()));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(FilledButton, 'Save and close'), findsOneWidget);
    expect(
      _dialogSurface(tester).right -
          tester.getTopRight(find.widgetWithIcon(IconButton, Icons.close)).dx,
      inInclusiveRange(0, 12),
    );

    // Layout editor: same header rule, one line with no overflow.
    await tester.pumpWidget(
      app(_controller(support), (_) => const LayoutEditorScreen()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(FilledButton, 'Save layout'), findsOneWidget);
    expect(
      _dialogSurface(tester).right -
          tester.getTopRight(find.widgetWithIcon(IconButton, Icons.close)).dx,
      inInclusiveRange(0, 12),
    );
  });

  // FB Changed (20261221): the help window must keep its wide, always visible
  // scroll bar even when the saved dashboard scroll bar setting is off.
  testWidgets('the help window keeps a wide visible scroll bar', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ScrollAreaScope(
        alwaysVisible: false,
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: const HelpButton(topic: 'settings'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Help: Settings'));
    await tester.pumpAndSettle();
    final barFinder = find.byType(Scrollbar);
    expect(barFinder, findsOneWidget);
    final bar = tester.widget<Scrollbar>(barFinder);
    expect(bar.thumbVisibility, isTrue);
    expect(bar.trackVisibility, isTrue);
    expect(bar.thickness, appScrollbarThickness);
    expect(bar.interactive, isTrue);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Close help'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close help'), findsNothing);
  });
}
