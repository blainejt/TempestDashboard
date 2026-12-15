// Tempest Dashboard
// FB Changed (20261215): added tests for the app name, the version, the match
// with pubspec.yaml, the version compare used by an update check and the
// version line in the dashboard caption.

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
// import 'package:tempest_console/core/app_info.dart';
import 'package:tempest_dashboard/core/app_info.dart';
// import 'package:tempest_console/core/paths.dart';
import 'package:tempest_dashboard/core/paths.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// import 'package:tempest_console/state/providers.dart';
import 'package:tempest_dashboard/state/providers.dart';
// import 'package:tempest_console/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// import 'package:tempest_console/ui/shell/dashboard.dart';
import 'package:tempest_dashboard/ui/shell/dashboard.dart';
// import 'package:tempest_console/ui/theme/theme_spec.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';

void main() {
  test('the app name is Tempest Dashboard and the caption shows the version', () {
    expect(appName, 'Tempest Dashboard');
    expect(appCaption, 'Tempest Dashboard $appVersionLabel');
    expect(appVersionLabel, 'v$appVersion');
    expect(appVersion, matches(RegExp(r'^\d+\.\d+\.\d+$')));
  });

  test('the app version matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match, isNotNull);
    expect(match!.group(1), appVersion);
    expect(match.group(2), appBuild);
  });

  test('a newer version is found for an update', () {
    expect(isNewerVersion('1.0.1'), isTrue);
    expect(isNewerVersion('1.1.0'), isTrue);
    expect(isNewerVersion('2.0.0'), isTrue);
    expect(isNewerVersion('1.0.0.1'), isTrue);
    expect(isNewerVersion('v1.2.3'), isTrue);
    expect(isNewerVersion('1.2.3+7'), isTrue);
    expect(isNewerVersion('1.0.0'), isFalse);
    expect(isNewerVersion('1.0'), isFalse);
    expect(isNewerVersion('0.9.9'), isFalse);
    expect(isNewerVersion('bad'), isFalse);
    expect(isNewerVersion(''), isFalse);
    expect(isNewerVersion('1.-1.0'), isFalse);
    expect(isNewerVersion('1.0.0', current: '2.0.0'), isFalse);
    expect(isNewerVersion('1.1', current: '1.0.9'), isTrue);
  });

  // FB Changed (20261215): the top bar shows the app name when the station
  // has no name, and the version sits in the caption on the right.
  testWidgets('the dashboard caption shows the app name and version', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_caption');
    addTearDown(() => support.deleteSync(recursive: true));
    for (final name in <String>['layouts', 'themes', 'sources', 'secrets', 'logs']) {
      Directory('${support.path}/$name').createSync(recursive: true);
    }
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    // A spacer tile is enough to draw the dashboard and its caption.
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
    // No station name is set, so the caption shows the app name.
    expect(find.text('Tempest Dashboard'), findsOneWidget);
    // The version sits in the caption, with the full name and version in its
    // tooltip.
    expect(find.text(appVersionLabel), findsOneWidget);
    expect(find.byTooltip(appCaption), findsOneWidget);
    // Remove the screen, so the clock timer stops before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
