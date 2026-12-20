// Tempest Dashboard
// FB Changed (20261217): added widget tests for the update notice. They cover
// the orange dot and update dialog on the dashboard, the release page button
// and its error line, and the Updates section in Settings with its status
// lines and Check for updates button. No real network or browser is used.
// FB Changed (20261217): the app version is 0.0.2 now, so the demo update in
// these tests is 0.0.3. The old lines are kept, commented, for history.
// FB Changed (20261217): the app version is 0.0.3 now, so the demo update in
// these tests is 0.0.4. The old lines are kept, commented, for history.
// FB Changed (20261220): the app version is 0.0.5 now, so the demo update in
// these tests is 0.0.6. The old lines are kept, commented, for history.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// FB Changed (20261217): the package name is tempest_dashboard now.
import 'package:tempest_dashboard/core/app_info.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/update/update_cache.dart';
import 'package:tempest_dashboard/data/update/update_client.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';
import 'package:tempest_dashboard/ui/shell/dashboard.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';
import 'package:tempest_dashboard/ui/update/update_dialog.dart';

const String _hex =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
// FB Changed (20261217): the demo update is 0.0.3 now. The old lines are kept,
// commented, for history.
// FB Changed (20261217): the app version is 0.0.3 now, so the demo update is
// 0.0.4. The old lines are kept, commented, for history.
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.2-alpha';
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.3-alpha';
// FB Changed (20261218): the app version is 0.0.4 now, so the demo update is
// 0.0.5. The old line is kept, commented, for history.
// FB Changed (20261220): the demo update is 0.0.6 now. The old lines are
// kept, commented, for history.
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.4-alpha';
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.5-alpha';
const String _pageUrl =
    'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.6-alpha';

UpdateInfo _demoUpdate({
  String notes = "What's new\n\n• Update check added.",
  String page = _pageUrl,
}) {
  return UpdateInfo(
    // FB Changed (20261217): the demo update is 0.0.3 now. The old lines are
    // kept, commented, for history.
    // FB Changed (20261217): the app version is 0.0.3 now, so the demo update
    // is 0.0.4. The old lines are kept, commented, for history.
    // tag: 'v0.0.2-alpha',
    // tag: 'v0.0.3-alpha',
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261220): the demo update is 0.0.6 now. The old lines are
    // kept, commented, for history.
    // tag: 'v0.0.4-alpha',
    // tag: 'v0.0.5-alpha',
    tag: 'v0.0.6-alpha',
    // version: '0.0.2',
    // version: '0.0.3',
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // version: '0.0.4',
    // version: '0.0.5',
    version: '0.0.6',
    notes: notes,
    releasePageUrl: page,
    asset: const UpdateAsset(
      // name: 'tempest-dashboard-0.0.2-windows-x64.zip',
      // name: 'tempest-dashboard-0.0.3-windows-x64.zip',
      // FB Changed (20261220): the demo update is 0.0.6 now. The old lines are
      // kept, commented, for history.
      // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
      // kept, commented, for history.
      // name: 'tempest-dashboard-0.0.4-windows-x64.zip',
      // name: 'tempest-dashboard-0.0.5-windows-x64.zip',
      name: 'tempest-dashboard-0.0.6-windows-x64.zip',
      downloadUrl:
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.2-alpha/tempest-dashboard-0.0.2-windows-x64.zip',
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.3-alpha/tempest-dashboard-0.0.3-windows-x64.zip',
          // FB Changed (20261218): the demo update is 0.0.5 now. The old line
          // is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.4-alpha/tempest-dashboard-0.0.4-windows-x64.zip',
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.5-alpha/tempest-dashboard-0.0.5-windows-x64.zip',
          'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.6-alpha/tempest-dashboard-0.0.6-windows-x64.zip',
      size: 12345,
      sha256: _hex,
    ),
  );
}

String _releaseJson() {
  return jsonEncode(<String, dynamic>{
    // FB Changed (20261217): the demo update is 0.0.3 now. The old lines are
    // kept, commented, for history.
    // FB Changed (20261217): the app version is 0.0.3 now, so the demo update
    // is 0.0.4. The old lines are kept, commented, for history.
    // 'tag_name': 'v0.0.2-alpha',
    // 'tag_name': 'v0.0.3-alpha',
    // FB Changed (20261220): the demo update is 0.0.6 now. The old lines are
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // 'tag_name': 'v0.0.4-alpha',
    // 'tag_name': 'v0.0.5-alpha',
    'tag_name': 'v0.0.6-alpha',
    // 'name': 'Tempest Dashboard 0.0.2 Alpha',
    // 'name': 'Tempest Dashboard 0.0.3 Alpha',
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.0.4 Alpha',
    // 'name': 'Tempest Dashboard 0.0.5 Alpha',
    'name': 'Tempest Dashboard 0.0.6 Alpha',
    'body': "## What's new\n\n* **Update check** added.",
    'html_url': _pageUrl,
    'draft': false,
    'prerelease': false,
    'assets': <Map<String, dynamic>>[
      <String, dynamic>{
        // 'name': 'tempest-dashboard-0.0.2-windows-x64.zip',
        // 'name': 'tempest-dashboard-0.0.3-windows-x64.zip',
        // FB Changed (20261220): the demo update is 0.0.6 now. The old lines
        // are kept, commented, for history.
        // FB Changed (20261218): the demo update is 0.0.5 now. The old line
        // is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.0.4-windows-x64.zip',
        // 'name': 'tempest-dashboard-0.0.5-windows-x64.zip',
        'name': 'tempest-dashboard-0.0.6-windows-x64.zip',
        'browser_download_url':
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.2-alpha/tempest-dashboard-0.0.2-windows-x64.zip',
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.3-alpha/tempest-dashboard-0.0.3-windows-x64.zip',
            // FB Changed (20261218): the demo update is 0.0.5 now. The old
            // line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.4-alpha/tempest-dashboard-0.0.4-windows-x64.zip',
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.5-alpha/tempest-dashboard-0.0.5-windows-x64.zip',
            'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.6-alpha/tempest-dashboard-0.0.6-windows-x64.zip',
        'size': 12345,
        'digest': 'sha256:$_hex',
      },
    ],
  });
}

// FB Changed (20261217): the widget tests run on Flutter's fake clock, where
// a real cache file write never finishes. This cache keeps the saved answer
// in memory; the real file cache is covered by the unit tests.
class _MemoryUpdateCache extends UpdateCache {
  _MemoryUpdateCache() : super(File('tempest_update_memory_cache.json'));

  UpdateSnapshot? saved;

  @override
  Future<UpdateSnapshot?> read() async => saved;

  @override
  Future<void> write(UpdateSnapshot snapshot) async {
    saved = snapshot;
  }
}

AppController _controller(
  Directory support, {
  http.Client? client,
  DateTime? checkedAt,
}) {
  for (final name in <String>['layouts', 'themes', 'sources', 'secrets', 'logs']) {
    Directory('${support.path}/$name').createSync(recursive: true);
  }
  final controller = AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
    updateClient: UpdateClient(
      httpClient: client ??
          MockClient((request) async => http.Response('{}', 500)),
      currentVersion: appVersion,
      platformKey: 'windows-x64',
    ),
    // FB Changed (20261217): the widget tests use the in-memory cache above
    // and never write the cache file inside the fake test clock.
    updateCache: _MemoryUpdateCache(),
    now: () => checkedAt ?? DateTime.utc(2026, 12, 17, 12),
  );
  // A spacer tile is enough to draw the dashboard; the theme comes from the
  // built-in minimal theme.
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
  return controller;
}

Future<void> _openSettings(
  WidgetTester tester,
  AppController controller,
) async {
  await tester.pumpWidget(
    ProviderScope(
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
}

void main() {
  testWidgets('the top bar shows an update dot and opens the update dialog',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_bar');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support)
      ..availableUpdate = _demoUpdate()
      ..updateLastCheckedUtc = DateTime.utc(2026, 12, 17, 12);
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

    // The version text stays, now with the update tooltip.
    expect(find.text(appVersionWithStage), findsOneWidget);
    expect(find.byTooltip(appVersionTooltip), findsNothing);
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.byTooltip('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.byTooltip('Update available: v0.0.5 Alpha'), findsOneWidget);
    expect(find.byTooltip('Update available: v0.0.6 Alpha'), findsOneWidget);

    // Tapping the version opens the update dialog with the release notes.
    await tester.tap(find.text(appVersionWithStage));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsOneWidget);
    expect(
      // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
      // kept, commented, for history.
      // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
      // kept, commented, for history.
      // find.text('Tempest Dashboard v0.0.2 Alpha is ready to download.'),
      // find.text('Tempest Dashboard v0.0.3 Alpha is ready to download.'),
      // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
      // kept, commented, for history.
      // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
      // kept, commented, for history.
      // find.text('Tempest Dashboard v0.0.4 Alpha is ready to download.'),
      // find.text('Tempest Dashboard v0.0.5 Alpha is ready to download.'),
      find.text('Tempest Dashboard v0.0.6 Alpha is ready to download.'),
      findsOneWidget,
    );
    // FB Changed (20261217): the app version is 0.0.2 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the app version is 0.0.3 now. The old line is
    // kept, commented, for history.
    // expect(find.text('You have v0.0.1 Alpha.'), findsOneWidget);
    // expect(find.text('You have v0.0.2 Alpha.'), findsOneWidget);
    // FB Changed (20261220): the app version is 0.0.5 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the app version is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.text('You have v0.0.3 Alpha.'), findsOneWidget);
    // expect(find.text('You have v0.0.4 Alpha.'), findsOneWidget);
    expect(find.text('You have v0.0.5 Alpha.'), findsOneWidget);
    expect(find.text("What's new"), findsOneWidget);
    expect(find.textContaining('Update check added.'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('Open release page'), findsOneWidget);

    // Later closes the dialog and leaves the dot in place.
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.byTooltip('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.byTooltip('Update available: v0.0.5 Alpha'), findsOneWidget);
    expect(find.byTooltip('Update available: v0.0.6 Alpha'), findsOneWidget);

    // Remove the screen so the clock timer stops before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the dot appears on the dashboard when a check finds an update',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_live');
    addTearDown(() => support.deleteSync(recursive: true));
    final client = MockClient(
      (request) async => http.Response.bytes(utf8.encode(_releaseJson()), 200),
    );
    final controller = _controller(support, client: client);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pump();
    expect(find.byTooltip(appVersionTooltip), findsOneWidget);
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.2 Alpha'), findsNothing);
    // expect(find.byTooltip('Update available: v0.0.3 Alpha'), findsNothing);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.4 Alpha'), findsNothing);
    // expect(find.byTooltip('Update available: v0.0.5 Alpha'), findsNothing);
    expect(find.byTooltip('Update available: v0.0.6 Alpha'), findsNothing);

    // A finished check with a newer release turns the version into the dot.
    await controller.checkForUpdatesNow();
    await tester.pump();
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.byTooltip('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.byTooltip('Update available: v0.0.5 Alpha'), findsOneWidget);
    expect(find.byTooltip('Update available: v0.0.6 Alpha'), findsOneWidget);
    expect(find.byTooltip(appVersionTooltip), findsNothing);
    expect(find.text(appVersionWithStage), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('settings disables Check for updates while a check runs',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_busy');
    addTearDown(() => support.deleteSync(recursive: true));
    final completer = Completer<http.Response>();
    var calls = 0;
    final client = MockClient((request) {
      calls++;
      return completer.future;
    });
    final controller = _controller(support, client: client);
    await _openSettings(tester, controller);
    await tester.ensureVisible(find.text('Check for updates'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check for updates'));
    await tester.pump();

    expect(calls, 1);
    expect(find.text('Checking for updates…'), findsOneWidget);
    final busy = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Check for updates'),
    );
    expect(busy.onPressed, isNull);

    completer.complete(http.Response.bytes(utf8.encode(_releaseJson()), 200));
    await tester.pumpAndSettle();
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.5 Alpha'), findsOneWidget);
    expect(find.text('Update available: v0.0.6 Alpha'), findsOneWidget);
    final ready = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Check for updates'),
    );
    expect(ready.onPressed, isNotNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the update dialog opens the release page in the browser',
      (WidgetTester tester) async {
    Uri? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateDialog(
            update: _demoUpdate(),
            openUrl: (uri) async {
              opened = uri;
              return true;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open release page'));
    await tester.pumpAndSettle();
    expect(opened.toString(), _pageUrl);
    expect(find.textContaining('The browser did not open.'), findsNothing);
    // The dialog stays open for a second look or for Later.
    expect(find.text('Later'), findsOneWidget);
  });

  testWidgets('the update dialog shows a clear error when the browser fails',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateDialog(
            update: _demoUpdate(),
            openUrl: (uri) async => throw StateError('no browser'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open release page'));
    await tester.pumpAndSettle();
    expect(
      find.text('The browser did not open. Open $_pageUrl'),
      findsOneWidget,
    );
    expect(find.text('Later'), findsOneWidget);
  });

  testWidgets('an update dialog with no notes or a bad link stays safe',
      (WidgetTester tester) async {
    var called = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateDialog(
            update: _demoUpdate(notes: '', page: 'http://example.com/update'),
            openUrl: (uri) async {
              called = true;
              return true;
            },
          ),
        ),
      ),
    );
    expect(
      find.text('See the release page for what is new in this version.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Open release page'));
    await tester.pumpAndSettle();
    expect(called, isFalse);
    expect(
      find.text('The browser did not open. Open http://example.com/update'),
      findsOneWidget,
    );
  });

  testWidgets('settings shows the Updates section and checks on the button',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_set');
    addTearDown(() => support.deleteSync(recursive: true));
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response.bytes(utf8.encode(_releaseJson()), 200);
    });
    final controller = _controller(support, client: client);
    await _openSettings(tester, controller);

    // The new section sits at the bottom of Settings with the current
    // version and the first-run status.
    expect(find.text('UPDATES'), findsOneWidget);
    expect(find.text('Current version: $appVersionWithStage'), findsOneWidget);
    // FB Changed (20261217): the Updates section now shows the build commit
    // id under the version line.
    expect(find.text('Commit: $appCommitLabel'), findsOneWidget);
    expect(find.text('Not checked yet.'), findsOneWidget);
    expect(find.text('Check for updates'), findsOneWidget);
    expect(find.text('View update'), findsNothing);

    await tester.ensureVisible(find.text('Check for updates'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.5 Alpha'), findsOneWidget);
    expect(find.text('Update available: v0.0.6 Alpha'), findsOneWidget);
    expect(find.text('View update'), findsOneWidget);

    // View update opens the same dialog above the Settings dialog.
    await tester.ensureVisible(find.text('View update'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View update'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsOneWidget);
    expect(find.textContaining('Update check added.'), findsOneWidget);
    expect(find.text('Open release page'), findsOneWidget);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
    expect(find.text('Current version: $appVersionWithStage'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('settings shows the error line and the up-to-date line',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_line');
    addTearDown(() => support.deleteSync(recursive: true));

    final failing = _controller(support)..updateError = 'No internet connection.';
    await _openSettings(tester, failing);
    expect(find.text('UPDATES'), findsOneWidget);
    expect(
      find.text('Could not check for updates: No internet connection.'),
      findsOneWidget,
    );

    final fresh = _controller(support)
      ..updateLastCheckedUtc = DateTime.utc(2026, 12, 17, 12);
    await _openSettings(tester, fresh);
    expect(find.textContaining('Up to date. Last checked '), findsOneWidget);

    final ready = _controller(support)
      ..availableUpdate = _demoUpdate()
      ..updateLastCheckedUtc = DateTime.utc(2026, 12, 17, 12);
    await _openSettings(tester, ready);
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.5 Alpha'), findsOneWidget);
    expect(find.text('Update available: v0.0.6 Alpha'), findsOneWidget);
    expect(find.text('View update'), findsOneWidget);
    expect(find.textContaining('Last check failed:'), findsNothing);

    // A known update stays on offer when a later check fails, and the reason
    // shows on its own line.
    final readyFailed = _controller(support)
      ..availableUpdate = _demoUpdate()
      ..updateError = 'No internet connection.';
    await _openSettings(tester, readyFailed);
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.5 Alpha'), findsOneWidget);
    expect(find.text('Update available: v0.0.6 Alpha'), findsOneWidget);
    expect(find.text('Last check failed: No internet connection.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
