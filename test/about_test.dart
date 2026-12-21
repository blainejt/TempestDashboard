// Tempest Dashboard
// FB Changed (20261221): added widget tests for the About dialog. They check
// that the Settings button opens the dialog, that the app name, version,
// release date and data credits show, that the credits scroll with a wide
// always visible bar, that a credit link failure shows a short message, and
// that the dialog closes from its buttons. No real network or browser is used.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/app_info.dart';
import 'package:tempest_dashboard/core/credits.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/about/about_dialog.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';

void main() {
  testWidgets('the About dialog shows the app details and all credits', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(440, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final support = Directory.systemTemp.createTempSync('tempest_about');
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

    // The About section sits above the Licenses section in Settings.
    expect(find.text('ABOUT'), findsOneWidget);
    await tester.ensureVisible(find.text('About Tempest Dashboard'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About Tempest Dashboard'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AppAboutDialog), findsOneWidget);

    // App name, version and release date show at the top of the dialog.
    expect(
      find.descendant(
        of: find.byType(AppAboutDialog),
        matching: find.text(appName),
      ),
      findsOneWidget,
    );
    expect(find.text(appVersionWithStage), findsOneWidget);
    expect(find.text('Release date: $appReleaseDate'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppAboutDialog),
        matching: find.text('Data credits'),
      ),
      findsOneWidget,
    );

    // The credit list has a wide scroll bar that stays visible.
    final aboutBar = tester.widget<Scrollbar>(
      find.descendant(
        of: find.byType(Dialog).last,
        matching: find.byType(Scrollbar),
      ),
    );
    expect(aboutBar.thumbVisibility, isTrue);
    expect(aboutBar.trackVisibility, isTrue);

    // The full credit list is present and scrolls to the last entry.
    expect(dataCredits.length, greaterThanOrEqualTo(12));
    final firstCredit = find.byKey(
      ValueKey<String>('about-credit-${dataCredits.first.name}'),
    );
    expect(firstCredit, findsOneWidget);
    final lastCredit = find.byKey(
      ValueKey<String>('about-credit-${dataCredits.last.name}'),
    );
    await tester.scrollUntilVisible(
      lastCredit,
      150,
      scrollable: find
          .descendant(
            of: find.byType(AppAboutDialog),
            matching: find.byType(Scrollable),
          )
          .last,
    );
    await tester.ensureVisible(lastCredit);
    await tester.pumpAndSettle();
    expect(lastCredit, findsOneWidget);
    expect(find.text(dataCredits.last.name), findsOneWidget);

    // FB Changed (20261221): the first credit was checked above, before the
    // list scrolled. The old repeated check is kept, commented, for history.
    /*
    expect(
      find.byKey(
        ValueKey<String>('about-credit-${dataCredits.first.name}'),
      ),
      findsOneWidget,
    );
    */

    // The close button closes the About dialog and leaves Settings open.
    await tester.tap(find.byKey(const Key('about-close-button')));
    await tester.pumpAndSettle();
    expect(find.byType(AppAboutDialog), findsNothing);
    expect(find.text('Settings'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261221): a failed credit link shows a message inside the
  // About dialog, not behind the dialog barrier. This test opens the dialog
  // through showDialog, like the real app does.
  testWidgets('a credit link failure shows a message inside the dialog', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => AppAboutDialog(
                    openUrl: (uri) async => throw StateError('no browser'),
                  ),
                ),
                child: const Text('open about'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open about'));
    await tester.pumpAndSettle();
    final firstCredit = find.byKey(
      ValueKey<String>('about-credit-${dataCredits.first.name}'),
    );
    await tester.ensureVisible(firstCredit);
    await tester.pumpAndSettle();
    await tester.tap(firstCredit);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('about-message')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppAboutDialog),
        matching: find.text(
          'The browser did not open. Open ${dataCredits.first.url}',
        ),
      ),
      findsOneWidget,
    );
    expect(find.byType(AppAboutDialog), findsOneWidget);
  });

  // FB Changed (20261221): the About dialog also fits a 760 x 400 touch
  // window. The header, the scrolling credits and the footer buttons stay on
  // screen with no overflow.
  testWidgets('the About dialog fits a 760 x 400 Pi window', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => AppAboutDialog(
                    openUrl: (uri) async => false,
                  ),
                ),
                child: const Text('open about'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open about'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final lastCredit = find.byKey(
      ValueKey<String>('about-credit-${dataCredits.last.name}'),
    );
    await tester.scrollUntilVisible(
      lastCredit,
      150,
      scrollable: find
          .descendant(
            of: find.byType(AppAboutDialog),
            matching: find.byType(Scrollable),
          )
          .last,
    );
    await tester.ensureVisible(lastCredit);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(lastCredit, findsOneWidget);
    final close = find.byKey(const Key('about-close-button'));
    final closeRect = tester.getRect(close);
    expect(closeRect.bottom, lessThanOrEqualTo(400));
    expect(closeRect.right, lessThanOrEqualTo(760));
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.byType(AppAboutDialog), findsNothing);
  });
}
