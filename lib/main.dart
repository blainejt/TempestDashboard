// Tempest Console
// FB Changed (20261212): created this file. It starts the app inside a guarded
// zone, installs global error handlers, prepares the desktop window and loads
// the config before the first frame.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';
// FB Changed (20261215): the window caption shows the app name and version.
import 'core/app_info.dart';
import 'core/log.dart';
import 'core/paths.dart';
import 'state/app_controller.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // FB Changed (20261212): a widget that throws shows a small readable panel
  // instead of a red screen. The dashboard stays up.
  ErrorWidget.builder = (details) {
    return const Material(
      color: Color(0xFF0B1826),
      child: Center(
        child: Text(
          'This panel hit a problem.',
          style: TextStyle(color: Color(0xFF8AA4BD), fontSize: 12),
        ),
      ),
    );
  };

  FlutterError.onError = (details) {
    AppLog.instance.error(
      'Flutter error: ${details.exceptionAsString()}',
      details.exception,
      details.stack,
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.instance.error('Platform error', error, stack);
    return true;
  };

  Widget app = const _BootApp();

  await runZonedGuarded<Future<void>>(() async {
    final paths = await AppPaths.init();
    final controller = AppController(paths: paths, bundle: rootBundle);
    await controller.bootstrap();
    await _prepareWindow();
    app = ProviderScope(
      overrides: [
        appControllerProvider.overrideWith((ref) => controller),
      ],
      child: const TempestApp(),
    );
  }, (error, stack) {
    AppLog.instance.error('Uncaught error', error, stack);
    app = _FatalApp(message: '$error');
  });

  runApp(app);
}

Future<void> _prepareWindow() async {
  if (kIsWeb || (!Platform.isWindows && !Platform.isLinux)) {
    return;
  }
  try {
    await windowManager.ensureInitialized();
    const options = WindowOptions(
      size: Size(1280, 800),
      minimumSize: Size(900, 600),
      center: true,
      // FB Changed (20261215): the caption shows Tempest Dashboard and the
      // version. The old title is kept, commented, for history.
      // FB Changed (20261216): the caption shows only the app name now.
      // title: 'Tempest Console',
      title: appCaption,
      backgroundColor: Color(0xFF050B12),
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  } catch (error) {
    AppLog.instance.warn('Window setup skipped: $error');
  }
}

class _BootApp extends StatelessWidget {
  const _BootApp();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Color(0xFF050B12),
        body: Center(
          // FB Changed (20261215): the app name is Tempest Dashboard now.
          // The old text is kept, commented, for history.
          // 'Tempest Console is starting…',
          child: Text(
            '$appName is starting…',
            style: TextStyle(color: Color(0xFFE6F1FF)),
          ),
        ),
      ),
    );
  }
}

class _FatalApp extends StatelessWidget {
  const _FatalApp({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF050B12),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: Color(0xFFFFB347), size: 48),
                const SizedBox(height: 16),
                // FB Changed (20261215): the app name is Tempest Dashboard
                // now. The old text is kept, commented, for history.
                // 'Tempest Console could not start.',
                const Text(
                  '$appName could not start.',
                  style: TextStyle(color: Color(0xFFE6F1FF), fontSize: 20),
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF8AA4BD)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
