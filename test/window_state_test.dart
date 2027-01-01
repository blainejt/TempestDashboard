// Tempest Dashboard
// FB Changed (20261231): added tests for saving the desktop window size and the
// maximized state while the dashboard runs, including a close right after a
// resize and a failed close that must let the window close again.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/app/app.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/shell/dashboard.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';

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

// FB Changed (20261231): sends one window manager event to the dashboard, as
// the native window would. This helper is new.
Future<void> _sendWindowEvent(WidgetTester tester, String name) async {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  await messenger.handlePlatformMessage(
    'window_manager',
    const StandardMethodCodec().encodeMethodCall(
      MethodCall('onEvent', <String, dynamic>{'eventName': name}),
    ),
    (data) {},
  );
  await tester.pump();
}

// FB Changed (20261231): lets a window state save finish, including the profile
// file write, then stops when the check passes. This helper is new.
Future<void> _waitForWindowSave(
  WidgetTester tester,
  bool Function() done,
) async {
  for (var attempt = 0; attempt < 40; attempt++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
    if (done()) {
      return;
    }
  }
  fail('The window state did not save.');
}

// FB Changed (20261231): starts the dashboard with a fake window manager
// channel and a temporary support folder. Both window tests share this setup.
// This helper is new.
Future<({AppController controller, Directory support})> _startDashboard(
  WidgetTester tester, {
  required Future<Object?> Function(MethodCall call) onWindowCall,
}) async {
  const windowChannel = MethodChannel('window_manager');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(windowChannel, onWindowCall);
  addTearDown(() {
    messenger.setMockMethodCallHandler(windowChannel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  final support = Directory.systemTemp.createTempSync('tempest_window_save');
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
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
      }
    }
  });
  final controller = _controller(support);
  _setDashboard(controller);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        appControllerProvider.overrideWith((ref) => controller),
      ],
      child: MaterialApp(
        home: SettingsScope(
          openSettings: () {},
          openLayoutEditor: () {},
          child: const DashboardScreen(),
        ),
      ),
    ),
  );
  await tester.pump();
  return (controller: controller, support: support);
}

void main() {
  // FB Changed (20261231): a resize saves the normal window size. Maximizing
  // saves the maximized state without replacing the normal size. Restoring
  // saves the normal size again. Full screen never saves its size. A resize
  // followed by a quick maximize or full screen keeps the new normal size. A
  // close right after a resize waits for the final save before it closes. This
  // test is new.
  testWidgets('the dashboard saves the window size and maximized state',
      (WidgetTester tester) async {
    final calls = <String, Object?>{};
    var fullScreen = false;
    var maximized = false;
    var windowWidth = 900.0;
    var windowHeight = 650.0;
    var destroyed = false;
    final result = await _startDashboard(
      tester,
      onWindowCall: (call) async {
        calls[call.method] = call.arguments;
        if (call.method == 'isFullScreen') {
          return fullScreen;
        }
        if (call.method == 'isMaximized') {
          return maximized;
        }
        if (call.method == 'getBounds') {
          return <String, dynamic>{
            'x': 0.0,
            'y': 0.0,
            'width': windowWidth,
            'height': windowHeight,
          };
        }
        if (call.method == 'destroy') {
          destroyed = true;
          return true;
        }
        return true;
      },
    );
    final controller = result.controller;
    final support = result.support;
    expect(tester.takeException(), isNull);
    expect(
      (calls['setPreventClose'] as Map)['isPreventClose'],
      isTrue,
    );
    windowWidth = 1040;
    windowHeight = 700;
    await _sendWindowEvent(tester, 'resize');
    await tester.pump(const Duration(milliseconds: 700));
    await _waitForWindowSave(
      tester,
      () => controller.profile.windowWidth == 1040,
    );
    expect(controller.profile.windowWidth, 1040);
    expect(controller.profile.windowHeight, 700);
    expect(controller.profile.windowMaximized, isFalse);
    maximized = true;
    windowWidth = 1366;
    windowHeight = 768;
    await _sendWindowEvent(tester, 'maximize');
    await _waitForWindowSave(
      tester,
      () => controller.profile.windowMaximized,
    );
    expect(controller.profile.windowMaximized, isTrue);
    expect(controller.profile.windowWidth, 1040);
    expect(controller.profile.windowHeight, 700);
    await _sendWindowEvent(tester, 'resize');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(controller.profile.windowWidth, 1040);
    expect(controller.profile.windowHeight, 700);
    maximized = false;
    windowWidth = 1000;
    windowHeight = 680;
    await _sendWindowEvent(tester, 'unmaximize');
    await _waitForWindowSave(
      tester,
      () => !controller.profile.windowMaximized &&
          controller.profile.windowWidth == 1000,
    );
    expect(controller.profile.windowWidth, 1000);
    expect(controller.profile.windowHeight, 680);
    expect(controller.profile.windowMaximized, isFalse);
    // FB Changed (20261231): a resize followed by full screen before the short
    // save timer fires keeps the new normal size. The full screen size is not
    // saved. These lines are new.
    windowWidth = 1080;
    windowHeight = 700;
    await _sendWindowEvent(tester, 'resize');
    fullScreen = true;
    windowWidth = 800;
    windowHeight = 480;
    await _sendWindowEvent(tester, 'enter-full-screen');
    await _waitForWindowSave(
      tester,
      () => controller.profile.fullScreen &&
          controller.profile.windowWidth == 1080 &&
          controller.profile.windowHeight == 700,
    );
    expect(controller.profile.windowWidth, 1080);
    expect(controller.profile.windowHeight, 700);
    await _sendWindowEvent(tester, 'resize');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(controller.profile.windowWidth, 1080);
    expect(controller.profile.windowHeight, 700);
    fullScreen = false;
    windowWidth = 1080;
    windowHeight = 700;
    await _sendWindowEvent(tester, 'leave-full-screen');
    await _waitForWindowSave(
      tester,
      () => !controller.profile.fullScreen &&
          controller.profile.windowWidth == 1080,
    );
    // FB Changed (20261231): a resize followed by maximize before the short
    // save timer fires keeps the new normal size on a close while maximized.
    // These lines are new.
    windowWidth = 1180;
    windowHeight = 690;
    await _sendWindowEvent(tester, 'resize');
    maximized = true;
    windowWidth = 1366;
    windowHeight = 768;
    await _sendWindowEvent(tester, 'maximize');
    await _sendWindowEvent(tester, 'close');
    await _waitForWindowSave(tester, () => destroyed);
    expect(destroyed, isTrue);
    expect(controller.profile.windowWidth, 1180);
    expect(controller.profile.windowHeight, 690);
    expect(controller.profile.windowMaximized, isTrue);
    final file = File('${support.path}/profile.json');
    // FB Changed (20261231): read the saved file in real async time, because a
    // file read inside the fake test clock never finishes. These lines are new.
    final saved = await tester.runAsync(() async {
      final text = await file.readAsString();
      return jsonDecode(text) as Map<String, dynamic>;
    });
    expect(saved?['windowWidth'], 1180);
    expect(saved?['windowHeight'], 690);
    expect(saved?['windowMaximized'], isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // FB Changed (20261231): a failed close releases the close hold and clears
  // the closing guard, so a second close request works. This test is new.
  testWidgets('a failed window close lets the window close again',
      (WidgetTester tester) async {
    var destroyCalls = 0;
    var destroyed = false;
    final preventCloseCalls = <Object?>[];
    final result = await _startDashboard(
      tester,
      onWindowCall: (call) async {
        if (call.method == 'isFullScreen' || call.method == 'isMaximized') {
          return false;
        }
        if (call.method == 'getBounds') {
          return <String, dynamic>{
            'x': 0.0,
            'y': 0.0,
            'width': 1000.0,
            'height': 680.0,
          };
        }
        if (call.method == 'setPreventClose') {
          preventCloseCalls.add(
            (call.arguments as Map)['isPreventClose'],
          );
          return true;
        }
        if (call.method == 'destroy') {
          destroyCalls++;
          if (destroyCalls == 1) {
            throw PlatformException(code: 'failed');
          }
          destroyed = true;
          return true;
        }
        return true;
      },
    );
    final controller = result.controller;
    expect(tester.takeException(), isNull);
    expect(preventCloseCalls, <Object?>[true]);
    await _sendWindowEvent(tester, 'close');
    await _waitForWindowSave(
      tester,
      () => destroyCalls == 1 && preventCloseCalls.length == 2,
    );
    expect(tester.takeException(), isNull);
    expect(destroyed, isFalse);
    expect(preventCloseCalls, <Object?>[true, false]);
    await _sendWindowEvent(tester, 'close');
    await _waitForWindowSave(tester, () => destroyed);
    expect(destroyCalls, 2);
    expect(controller.profile.windowWidth, 1000);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
