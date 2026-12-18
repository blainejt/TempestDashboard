// Tempest Dashboard
// FB Changed (20261217): added a widget test for the Licenses section in
// Settings. It checks that the button opens Flutter's LicensePage with the
// app name and version, that a license entry from LicenseRegistry shows as a
// package tile, that the tile opens the license text, and that Back returns
// to Settings. No real network or browser is used.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/app_info.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';

const String _legalese =
    'Licensed under the GNU General Public License v3.0.';
const String _packageName = 'demo_package';
const String _licenseLine = 'Copyright 2026 Demo Author.';

void main() {
  testWidgets('the Settings licenses button opens the license page',
      (WidgetTester tester) async {
    // The test binding adds no license collectors of its own. Add one entry
    // through the same LicenseRegistry that Flutter's license page reads in
    // the real app, where the collectors load the package LICENSE files.
    LicenseRegistry.addLicense(() async* {
      yield const LicenseEntryWithLineBreaks(
        <String>[_packageName],
        'Demo package license\n\n$_licenseLine\n\nPermission is granted.',
      );
    });
    addTearDown(LicenseRegistry.reset);

    // A narrow window makes the license page show a plain list first. It is
    // 440 wide, the same narrow size the Settings header test uses.
    tester.view.physicalSize = const Size(440, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final support = Directory.systemTemp.createTempSync('tempest_licenses');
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
    // ProviderScope disposes the controller when the test removes the tree
    // at the end, so this test does not call dispose a second time.
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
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

    // The new section sits at the bottom of Settings.
    expect(find.text('LICENSES'), findsOneWidget);
    await tester.ensureVisible(find.text('View open-source licenses'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View open-source licenses'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Flutter's license page opens above the Settings dialog with the app
    // name, version and license line.
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('Licenses'), findsOneWidget);
    expect(find.text(appName), findsOneWidget);
    expect(find.text(appVersionWithStage), findsOneWidget);
    // FB Changed (20261217): the license page is the app's about page and now
    // also shows the build commit id. The old check is kept, commented, for
    // history.
    // expect(find.text(_legalese), findsOneWidget);
    expect(find.textContaining(_legalese), findsOneWidget);
    expect(find.text(appLicenseLegalese), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(LicensePage),
        matching: find.textContaining('Commit: $appCommitLabel'),
      ),
      findsOneWidget,
    );
    expect(find.text('Powered by Flutter'), findsOneWidget);

    // The license entry shows as a package tile above the package list.
    expect(find.text(_packageName), findsOneWidget);
    final packageTiles = find.descendant(
      of: find.byType(LicensePage),
      matching: find.byType(ListTile),
    );
    expect(packageTiles, findsOneWidget);

    // Tapping the tile opens the license text.
    await tester.tap(packageTiles);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining(_licenseLine), findsOneWidget);

    // Back returns to the package list, and Back again to Settings.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Powered by Flutter'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsNothing);
    expect(find.text('Settings'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
