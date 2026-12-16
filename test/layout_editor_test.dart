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
}
