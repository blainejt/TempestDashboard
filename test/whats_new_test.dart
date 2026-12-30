// Tempest Dashboard
// FB Changed (20261225): added tests for the What's new history, the dialog on
// first open, the profile seen version and the gear menu entries for Settings,
// About and What's new.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261228): the menu test wraps the dashboard in SettingsScope so
// it can check the Layout editor menu entry.
import 'package:tempest_dashboard/app/app.dart';
import 'package:tempest_dashboard/core/app_info.dart';
import 'package:tempest_dashboard/core/changelog.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/profile.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/about/about_dialog.dart';
import 'package:tempest_dashboard/ui/about/whats_new_dialog.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/shell/dashboard.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';
import 'package:flutter/services.dart' show rootBundle;

AppController _controller(Directory support) {
  for (final name in <String>['layouts', 'themes', 'sources', 'secrets', 'logs']) {
    Directory('${support.path}/$name').createSync(recursive: true);
  }
  return AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
  );
}

void _setDashboard(AppController controller) {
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
}

void main() {
  // FB Changed (20261225): the history lists every release in decreasing
  // version order and starts with the version in this build.
  test('the What\'s new history is complete and newest first', () {
    expect(appReleases, isNotEmpty);
    expect(appReleases.first.version, appVersion);
    expect(appReleases.last.version, '0.0.1');
    final seen = <String>{};
    for (var i = 0; i < appReleases.length; i++) {
      final release = appReleases[i];
      expect(seen.add(release.version), isTrue, reason: release.version);
      expect(release.version, matches(RegExp(r'^\d+\.\d+\.\d+$')));
      expect(release.date, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
      expect(release.changes, isNotEmpty, reason: release.version);
      if (i > 0) {
        expect(
          isNewerVersion(appReleases[i - 1].version, current: release.version),
          isTrue,
          reason: '${appReleases[i - 1].version} before ${release.version}',
        );
      }
    }
  });

  // FB Changed (20261225): the seen version is saved in the profile and an old
  // profile without it starts empty, so the dialog shows once.
  test('the profile saves the seen What\'s new version', () {
    final empty = Profile.fromJson(<String, dynamic>{});
    expect(empty.whatsNewSeenVersion, '');
    final profile = Profile()..whatsNewSeenVersion = appVersion;
    final copy = Profile.fromJson(profile.toJson());
    expect(copy.whatsNewSeenVersion, appVersion);
  });

  // FB Changed (20261225): the dialog lists all versions and the first-open
  // helper shows it once, then saves the seen version.
  testWidgets('the What\'s new dialog opens once on first open',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_whats_new');
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      // The profile save can keep the file busy for a moment. Wait and retry
      // the temp folder removal, like the alert ticker tests do.
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      for (var attempt = 0; attempt < 10; attempt++) {
        try {
          if (support.existsSync()) {
            support.deleteSync(recursive: true);
          }
          return;
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
    });
    final controller = _controller(support);
    final navKey = GlobalKey<NavigatorState>();
    BuildContext? hostContext;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        home: Builder(
          builder: (context) {
            hostContext = context;
            return const Scaffold(body: SizedBox());
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(WhatsNewDialog), findsNothing);
    final first = maybeShowWhatsNewOnFirstOpen(hostContext!, controller);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(WhatsNewDialog), findsOneWidget);
    expect(find.byKey(const Key('whats-new-title')), findsOneWidget);
    // FB Changed (20261227): use the app version label with its release
    // stage instead of a fixed Beta label, so a later release stage does not
    // break this check. The old line is kept, commented, for history.
    // expect(find.text('v$appVersion Beta'), findsOneWidget);
    expect(find.text(appVersionWithStage), findsOneWidget);
    expect(find.text('You have this version.'), findsOneWidget);
    // The list is newest first, so the oldest version comes into view only
    // after a scroll to the end.
    // FB Changed (20261227): check that the newest release is at the top and
    // build the release keys from the release list. The old check assumed the
    // list was long enough to keep the oldest release off screen at first and
    // that the oldest version was always 0.0.1. The old fixed key check is
    // kept, commented, for history.
    // expect(
    //   find.byKey(const ValueKey<String>('whats-new-version-0.0.1')),
    //   findsNothing,
    // );
    final newestRelease = find.byKey(
      ValueKey<String>('whats-new-version-${appReleases.first.version}'),
    );
    expect(newestRelease, findsOneWidget);
    // FB Changed (20261227): the 0.8.2 release note makes the list taller, so
    // a third drag is needed to reach the oldest release. The old line is
    // kept, commented, for history.
    // await tester.drag(find.byType(ListView), const Offset(0, -2500));
    // FB Changed (20261227): scroll to the oldest release with
    // scrollUntilVisible instead of fixed drag counts, so longer release notes
    // do not break this test. The old drag and pump lines are kept, commented,
    // for history.
    // await tester.drag(find.byType(ListView), const Offset(0, -2500));
    // await tester.pump();
    // await tester.drag(find.byType(ListView), const Offset(0, -2500));
    // await tester.pump();
    // FB Changed (20261227): use the oldest release from the list instead of a
    // fixed version in the key, so release list changes do not break this
    // test. The old fixed key lines are kept, commented, for history.
    // final oldestRelease = find.byKey(
    //   const ValueKey<String>('whats-new-version-0.0.1'),
    // );
    final oldestRelease = find.byKey(
      ValueKey<String>('whats-new-version-${appReleases.last.version}'),
    );
    await tester.scrollUntilVisible(
      oldestRelease,
      300,
      scrollable: find
          .descendant(
            of: find.byType(WhatsNewDialog),
            matching: find.byType(Scrollable),
          )
          .last,
      maxScrolls: 200,
    );
    await tester.ensureVisible(oldestRelease);
    await tester.pumpAndSettle();
    // FB Changed (20261227): check the same oldest release finder after the
    // scroll instead of a fixed version key. The old fixed key check is kept,
    // commented, for history.
    // expect(
    //   find.byKey(const ValueKey<String>('whats-new-version-0.0.1')),
    //   findsOneWidget,
    // );
    expect(oldestRelease, findsOneWidget);
    await tester.tap(find.byKey(const Key('whats-new-close-button')));
    await tester.pump();
    // The dialog route completes after its close animation. The helper saves
    // the seen version itself, so the test waits for that save to finish.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(WhatsNewDialog), findsNothing);
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();
    expect(controller.profile.whatsNewSeenVersion, appVersion);
    unawaited(first);
    final second = maybeShowWhatsNewOnFirstOpen(hostContext!, controller);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(WhatsNewDialog), findsNothing);
    unawaited(second);
  });

  // FB Changed (20261225): the gear button opens a menu with Settings, About
  // and What's new, and the dialogs open from the menu.
  // FB Changed (20261227): the top bar menu button shows a hamburger menu
  // icon now. The old test name lines are kept, commented, for history.
  // testWidgets('the gear menu opens About and What\'s new',
  //     (WidgetTester tester) async {
  testWidgets('the hamburger menu opens About and What\'s new',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_menu');
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      for (var attempt = 0; attempt < 10; attempt++) {
        try {
          if (support.existsSync()) {
            support.deleteSync(recursive: true);
          }
          return;
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
    });
    final controller = _controller(support);
    _setDashboard(controller);
    // FB Changed (20261228): the layout editor opens from the menu through
    // SettingsScope, so the test records that call. The old child line is
    // kept, commented, for history.
    //         child: const MaterialApp(home: DashboardScreen()),
    var layoutOpened = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: MaterialApp(
          home: SettingsScope(
            openSettings: () {},
            openLayoutEditor: () => layoutOpened = true,
            child: const DashboardScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // FB Changed (20261227): the top bar menu button shows a hamburger menu
    // icon with three lines and not a gear. This check is new.
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.byIcon(Icons.settings_outlined), findsNothing);
    // FB Changed (20261228): the layout editor button left the top bar for the
    // menu. This check is new.
    expect(find.byIcon(Icons.dashboard_customize_outlined), findsNothing);
    await tester.tap(find.byKey(const Key('top-menu')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('top-menu-settings')), findsOneWidget);
    expect(find.byKey(const Key('top-menu-about')), findsOneWidget);
    expect(find.byKey(const Key('top-menu-whats-new')), findsOneWidget);
    // FB Changed (20261228): the menu lists Layout editor second and About
    // last. These checks are new.
    expect(find.byKey(const Key('top-menu-layout')), findsOneWidget);
    expect(find.text('Layout editor'), findsOneWidget);
    // FB Changed (20261230): the top menu has a Check for updates item after
    // Layout editor. These lines are new.
    expect(find.byKey(const Key('top-menu-check-updates')), findsOneWidget);
    expect(find.text('Check for updates'), findsOneWidget);
    final settingsY = tester
        .getTopLeft(find.byKey(const Key('top-menu-settings')))
        .dy;
    final layoutY = tester
        .getTopLeft(find.byKey(const Key('top-menu-layout')))
        .dy;
    final whatsNewY = tester
        .getTopLeft(find.byKey(const Key('top-menu-whats-new')))
        .dy;
    final aboutY = tester
        .getTopLeft(find.byKey(const Key('top-menu-about')))
        .dy;
    // FB Changed (20261230): Check for updates sits between Layout editor and
    // What's new. These lines are new.
    final checkY = tester
        .getTopLeft(find.byKey(const Key('top-menu-check-updates')))
        .dy;
    // FB Changed (20261230): the old order check is kept, commented, because
    // Check for updates now sits between Layout editor and What's new.
    // expect(layoutY, lessThan(whatsNewY));
    expect(settingsY, lessThan(layoutY));
    expect(layoutY, lessThan(checkY));
    expect(checkY, lessThan(whatsNewY));
    expect(whatsNewY, lessThan(aboutY));
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('About'), findsOneWidget);
    expect(find.text("What's new"), findsOneWidget);
    // FB Changed (20261228): the Layout editor menu entry opens the editor and
    // closes the menu. These lines are new.
    await tester.tap(find.byKey(const Key('top-menu-layout')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(layoutOpened, isTrue);
    await tester.tap(find.byKey(const Key('top-menu')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('top-menu-about')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AppAboutDialog), findsOneWidget);
    await tester.tap(find.byKey(const Key('about-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AppAboutDialog), findsNothing);
    await tester.tap(find.byKey(const Key('top-menu')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('top-menu-whats-new')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(WhatsNewDialog), findsOneWidget);
    await tester.tap(find.byKey(const Key('whats-new-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(WhatsNewDialog), findsNothing);
    expect(controller.profile.whatsNewSeenVersion, appVersion);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
