// Tempest Dashboard
// FB Changed (20261231): added tests for the startup window path in main.dart.
// The tests check the saved normal size, the platform default and minimum, the
// full screen choice and the maximized restore order for Windows and Linux
// (Raspberry Pi). This file is new.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/profile.dart';
import 'package:tempest_dashboard/main.dart' as app_main;

// FB Changed (20261231): runs the startup window path with a fake window
// manager channel and a fake display channel. It returns the recorded window
// manager calls. This helper is new.
Future<List<MethodCall>> _runStartup(
  Profile profile,
  TargetPlatform platform, {
  bool productionEntry = false,
}) async {
  const channel = MethodChannel('window_manager');
  const displayChannel =
      MethodChannel('dev.leanflutter.plugins/screen_retriever');
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final display = <String, Object?>{
    'id': '1',
    'name': 'Test Display',
    'size': <String, Object?>{'width': 1920.0, 'height': 1080.0},
    'visiblePosition': <String, Object?>{'dx': 0.0, 'dy': 0.0},
    'visibleSize': <String, Object?>{'width': 1920.0, 'height': 1080.0},
    'scaleFactor': 1.0,
    'rotation': 0.0,
  };
  messenger.setMockMethodCallHandler(displayChannel, (call) async {
    if (call.method == 'getAllDisplays') {
      return <String, Object?>{
        'displays': <Object?>[display],
      };
    }
    if (call.method == 'getPrimaryDisplay') {
      return display;
    }
    if (call.method == 'getCursorScreenPoint') {
      return <String, Object?>{'dx': 0.0, 'dy': 0.0};
    }
    return null;
  });
  messenger.setMockMethodCallHandler(channel, (call) async {
    calls.add(call);
    if (call.method == 'isFullScreen' ||
        call.method == 'isMaximized' ||
        call.method == 'isMinimized') {
      return false;
    }
    if (call.method == 'getBounds') {
      return <String, Object?>{
        'x': 0.0,
        'y': 0.0,
        'width': 1280.0,
        'height': 800.0,
      };
    }
    return true;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(displayChannel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  debugDefaultTargetPlatformOverride = platform;
  // FB Changed (20261231): the production entry takes no platform. The other
  // tests call the platform helper to cover Windows and Linux on one host.
  if (productionEntry) {
    await app_main.prepareStartupWindow(profile);
  } else {
    await app_main.prepareStartupWindowForPlatform(profile, platform);
  }
  return calls;
}

// FB Changed (20261231): lists the method names in call order. This helper is
// new.
List<String> _methodNames(List<MethodCall> calls) =>
    calls.map((call) => call.method).toList();

// FB Changed (20261231): finds the arguments of one window manager call. The
// optional [where] picks one call when the method runs more than once. This
// helper is new.
Map<Object?, Object?> _callArguments(
  List<MethodCall> calls,
  String method, {
  bool Function(Map<Object?, Object?> args)? where,
}) {
  for (final call in calls) {
    if (call.method != method) {
      continue;
    }
    final args = call.arguments;
    if (args is! Map) {
      continue;
    }
    final map = Map<Object?, Object?>.from(args);
    if (where == null || where(map)) {
      return map;
    }
  }
  fail('No $method call with matching arguments.');
}

// FB Changed (20261231): reads a width or height from one call. This helper is
// new.
double _sizeValue(
  List<MethodCall> calls,
  String method,
  String key, {
  bool Function(Map<Object?, Object?> args)? where,
}) {
  final args = _callArguments(calls, method, where: where);
  expect(args[key], isA<num>());
  return (args[key] as num).toDouble();
}

// FB Changed (20261231): picks the setBounds call that sets a width and height,
// not the call that only sets a window position. This helper is new.
bool _hasSize(Map<Object?, Object?> args) =>
    args.containsKey('width') && args.containsKey('height');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // FB Changed (20261231): a saved profile on Windows sets the saved normal
  // size and minimum size, then shows, focuses and maximizes the window. This
  // test is new.
  test('the Windows startup uses the saved size and restores maximized',
      () async {
    final calls = await _runStartup(
      Profile.fromJson(<String, dynamic>{
        'windowWidth': 1024,
        'windowHeight': 700,
        'windowMaximized': true,
      }),
      TargetPlatform.windows,
    );
    expect(
      _sizeValue(calls, 'setBounds', 'width', where: _hasSize),
      1024,
    );
    expect(
      _sizeValue(calls, 'setBounds', 'height', where: _hasSize),
      700,
    );
    expect(_sizeValue(calls, 'setMinimumSize', 'width'), 900);
    expect(_sizeValue(calls, 'setMinimumSize', 'height'), 600);
    expect(
      _callArguments(calls, 'setFullScreen')['isFullScreen'],
      isFalse,
    );
    expect(
      _callArguments(calls, 'setResizable')['isResizable'],
      isTrue,
    );
    expect(
      _callArguments(calls, 'setMaximizable')['isMaximizable'],
      isTrue,
    );
    final methods = _methodNames(calls);
    final showAt = methods.indexOf('show');
    final focusAt = methods.indexOf('focus');
    final maximizeAt = methods.indexOf('maximize');
    expect(showAt, isNonNegative);
    expect(focusAt, greaterThan(showAt));
    expect(maximizeAt, greaterThan(focusAt));
  });

  // FB Changed (20261231): the production entry point uses the real host
  // platform when no test platform is given, and restores the saved size and
  // maximized state. This test is new.
  test('the production startup entry uses the host platform and saved state',
      () async {
    if (!Platform.isWindows && !Platform.isLinux) {
      return;
    }
    final hostPlatform =
        Platform.isLinux ? TargetPlatform.linux : TargetPlatform.windows;
    final calls = await _runStartup(
      Profile.fromJson(<String, dynamic>{
        'windowWidth': 1024,
        'windowHeight': 700,
        'windowMaximized': true,
      }),
      hostPlatform,
      productionEntry: true,
    );
    expect(
      _sizeValue(calls, 'setBounds', 'width', where: _hasSize),
      1024,
    );
    expect(
      _sizeValue(calls, 'setBounds', 'height', where: _hasSize),
      700,
    );
    expect(
      _sizeValue(calls, 'setMinimumSize', 'width'),
      hostPlatform == TargetPlatform.linux ? 720 : 900,
    );
    expect(
      _sizeValue(calls, 'setMinimumSize', 'height'),
      hostPlatform == TargetPlatform.linux ? 360 : 600,
    );
    final methods = _methodNames(calls);
    final focusAt = methods.indexOf('focus');
    final maximizeAt = methods.indexOf('maximize');
    expect(focusAt, isNonNegative);
    expect(maximizeAt, greaterThan(focusAt));
  });

  // FB Changed (20261231): a Linux (Raspberry Pi) saved size below the minimum
  // is clamped to 720 x 360, and a windowed profile does not maximize. This
  // test is new.
  test('the Linux startup clamps a small saved size and stays windowed',
      () async {
    final calls = await _runStartup(
      Profile(
        windowWidth: 400,
        windowHeight: 300,
        windowMaximized: false,
      ),
      TargetPlatform.linux,
    );
    expect(
      _sizeValue(calls, 'setBounds', 'width', where: _hasSize),
      720,
    );
    expect(
      _sizeValue(calls, 'setBounds', 'height', where: _hasSize),
      360,
    );
    expect(_sizeValue(calls, 'setMinimumSize', 'width'), 720);
    expect(_sizeValue(calls, 'setMinimumSize', 'height'), 360);
    expect(
      _callArguments(calls, 'setFullScreen')['isFullScreen'],
      isFalse,
    );
    expect(_methodNames(calls), isNot(contains('maximize')));
  });

  // FB Changed (20261231): a full screen start on Linux (Raspberry Pi) with no
  // saved size uses the default 760 x 400 size and does not maximize. This
  // test is new.
  test('the Linux full screen start keeps the default size and no maximize',
      () async {
    final calls = await _runStartup(
      Profile(
        fullScreen: true,
        windowMaximized: true,
      ),
      TargetPlatform.linux,
    );
    expect(
      _sizeValue(calls, 'setBounds', 'width', where: _hasSize),
      760,
    );
    expect(
      _sizeValue(calls, 'setBounds', 'height', where: _hasSize),
      400,
    );
    expect(_sizeValue(calls, 'setMinimumSize', 'width'), 720);
    expect(_sizeValue(calls, 'setMinimumSize', 'height'), 360);
    expect(
      _callArguments(calls, 'setFullScreen')['isFullScreen'],
      isTrue,
    );
    expect(_methodNames(calls), isNot(contains('maximize')));
  });
}
