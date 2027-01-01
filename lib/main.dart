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
// FB Changed (20261231): the window starts at the saved desktop size and
// maximized state. This import line is new.
import 'core/profile.dart';
// FB Changed (20261221): the global error handlers also save a local error
// report for the Report a problem or idea window.
import 'core/report.dart';
// FB Changed (20261231): the window starts resizable on desktop builds. This
// import line is new.
import 'core/window_mode.dart';
// FB Changed (20261221): the update helper branch and its job variable name.
import 'data/update/update_applier.dart';
import 'state/app_controller.dart';
import 'state/providers.dart';
// FB Changed (20261221): the Flutter updater window shown while an update is
// applied. No batch or shell script is used now.
import 'ui/update/update_helper_app.dart';
// FB Changed (20261225): the What's new dialog opens once after the first frame
// on a version the owner has not seen yet.
import 'ui/about/whats_new_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // FB Changed (20261221): when the new version is started by the update
  // flow, TEMPEST_UPDATE_JOB points at pending_update.json. This copy shows
  // the updater window instead of the dashboard. The normal startup path
  // below stays the same.
  final updateJobPath = Platform.environment[updateHelperJobEnv] ?? '';
  if (updateJobPath.trim().isNotEmpty) {
    await runUpdateHelper(updateJobPath.trim());
    return;
  }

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
    // FB Changed (20261221): save a local error report too. It does nothing
    // before the app folders are ready and never stops the app.
    _saveLocalErrorReport('Flutter error', details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.instance.error('Platform error', error, stack);
    // FB Changed (20261221): save a local error report too.
    _saveLocalErrorReport('Platform error', error, stack);
    return true;
  };

  // FB Changed (20261224): track whether startup finished, so the new app
  // writes the started marker only after its first frame. A startup error
  // leaves the marker unwritten and the updater restores the old version.
  var startupFailed = false;
  AppPaths? startedPaths;
  // FB Changed (20261225): keep the controller so the startup code can open the
  // What's new dialog and save the seen version after the first frame.
  AppController? startedController;
  Widget app = const _BootApp();

  await runZonedGuarded<Future<void>>(() async {
    final paths = await AppPaths.init();
    // FB Changed (20261221): local error reports are saved in userdata/reports
    // from this point on. An error before the folders exist is only logged.
    AppReports.instance.attach(paths);
    final controller = AppController(paths: paths, bundle: rootBundle);
    // FB Changed (20261230): saved error reports include the same masked Data
    // status summary as the Copy status action. These lines are new.
    AppReports.instance.setDataStatusSummary(
      controller.health.dataStatusReportText,
    );
    await controller.bootstrap();
    // FB Changed (20261220): the saved profile picks full screen or windowed
    // start. The old call is kept, commented, for history.
    // await _prepareWindow();
    // FB Changed (20261231): pass the loaded profile, so the window can use the
    // saved normal size and maximized state. The old call is kept, commented,
    // for history.
    // await _prepareWindow(controller.profile.fullScreen);
    // FB Changed (20261231): call the public startup window function, so the
    // startup window test covers the same code path as main. The old call is
    // kept, commented, for history.
    // await _prepareWindow(controller.profile);
    await prepareStartupWindow(controller.profile);
    // FB Changed (20261224): keep the app paths so the first frame can write
    // the update started marker when the updater started this copy.
    startedPaths = paths;
    // FB Changed (20261225): keep the controller for the What's new startup
    // check below.
    startedController = controller;
    app = ProviderScope(
      overrides: [
        appControllerProvider.overrideWith((ref) => controller),
      ],
      child: const TempestApp(),
    );
  }, (error, stack) {
    AppLog.instance.error('Uncaught error', error, stack);
    // FB Changed (20261221): save a local error report too when the folders
    // are ready, so the start error can be reported after the next start.
    _saveLocalErrorReport('Uncaught error', error, stack);
    // FB Changed (20261224): a startup error must not write the started marker,
    // so the updater puts the old version back.
    startupFailed = true;
    app = _FatalApp(message: '$error');
  });

  runApp(app);
  // FB Changed (20261224): tell the updater that the new version runs after
  // the first frame. This runs only when the updater started this copy, so a
  // normal start writes no marker. The old flow had no marker, so the updater
  // restored the backup only when the copy or the start call failed.
  if (!startupFailed &&
      startedPaths != null &&
      (Platform.environment[updateHelperPidEnv] ?? '').trim().isNotEmpty) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // FB Changed (20261224): pass the userdata folder, not the AppPaths
      // object. The old line is kept, commented, for history.
      // unawaited(markUpdateStarted(startedPaths!));
      unawaited(markUpdateStarted(startedPaths!.supportDir));
    });
  }
  // FB Changed (20261225): open the What's new dialog once after the dashboard
  // first shows on a version the owner has not seen. A dialog error is only
  // logged, so startup keeps running.
  if (!startupFailed && startedController != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = appNavigatorKey.currentContext;
      if (context != null) {
        unawaited(maybeShowWhatsNewOnFirstOpen(context, startedController!));
      }
    });
  }
}

// FB Changed (20261221): saves a local error report from a global error
// handler. If the report code fails, the error is only in the app log and
// the app keeps running.
void _saveLocalErrorReport(String message, Object? error, StackTrace? stack) {
  try {
    unawaited(
      AppReports.instance.captureError(
        message,
        error: error,
        stack: stack,
        screen: _reportScreenSize(),
      ),
    );
  } catch (_) {
    // The app log already holds the error.
  }
}

// FB Changed (20261221): the screen size text for a saved error report. A
// failed read shows unknown.
String _reportScreenSize() {
  try {
    final views = PlatformDispatcher.instance.views;
    if (views.isEmpty) {
      return 'unknown';
    }
    final view = views.first;
    final ratio = view.devicePixelRatio;
    if (ratio <= 0) {
      return 'unknown';
    }
    final size = view.physicalSize / ratio;
    return reportScreenLabel(size.width, size.height);
  } catch (_) {
    return 'unknown';
  }
}

// FB Changed (20261220): the start mode comes from the saved profile. The old
// signature is kept, commented, for history.
// Future<void> _prepareWindow() async {
// FB Changed (20261231): pass the profile, so the window uses the saved normal
// size and maximized state too. The old signature is kept, commented, for
// history.
// Future<void> _prepareWindow(bool startFullScreen) async {
// FB Changed (20261231): make the startup window function public for the
// startup window test. The old signature is kept, commented, for history.
// Future<void> _prepareWindow(Profile profile) async {
// FB Changed (20261231): start the desktop window from the saved profile on
// the real host platform. The platform-specific helper below is the shared
// implementation for Windows and Linux. This function is new.
Future<void> prepareStartupWindow(Profile profile) {
  if (kIsWeb || (!Platform.isWindows && !Platform.isLinux)) {
    return Future<void>.value();
  }
  final platform =
      Platform.isLinux ? TargetPlatform.linux : TargetPlatform.windows;
  return prepareStartupWindowForPlatform(profile, platform);
}

// FB Changed (20261231): run the startup window setup for one desktop
// platform. A test calls this helper for both Windows and Linux on one test
// host. A platform other than Windows or Linux is skipped. This function is
// new.
@visibleForTesting
Future<void> prepareStartupWindowForPlatform(
  Profile profile,
  TargetPlatform platform,
) async {
  if (kIsWeb ||
      (platform != TargetPlatform.windows &&
          platform != TargetPlatform.linux)) {
    return;
  }
  // FB Changed (20261231): read the saved start mode, normal window size and
  // maximized state, and use the chosen desktop platform for the size rules.
  // These lines are new.
  final startFullScreen = profile.fullScreen;
  final defaultSize = platform == TargetPlatform.linux
      ? const Size(760, 400)
      : const Size(1280, 800);
  final minimumSize = platform == TargetPlatform.linux
      ? const Size(720, 360)
      : const Size(900, 600);
  final windowSize = WindowMode.startWindowSize(
    defaultSize: defaultSize,
    minimumSize: minimumSize,
    savedWidth: profile.windowWidth,
    savedHeight: profile.windowHeight,
  );
  try {
    await windowManager.ensureInitialized();
    // FB Changed (20261231): keep the window resizable at start on Linux, the
    // Raspberry Pi and Windows. Android has one mode, so it is not changed.
    // This line is new.
    await WindowMode.ensureWindowControls();
    // FB Changed (20261220): the options are not const now, because the saved
    // profile picks full screen or windowed start on Windows and Linux. The
    // old lines are kept, commented, for history.
    // FB Changed (20261220): the options are not const now, because Linux
    // starts full screen and Windows keeps its window. The old line is kept,
    // commented, for history.
    // const options = WindowOptions(
    final options = WindowOptions(
      // FB Changed (20261220): the Linux windowed start uses a size that fits
      // the 800 x 480 Raspberry Pi touchscreen and can shrink further. Windows
      // keeps the old larger window. The old lines are kept, commented, for
      // history.
      // size: Size(1280, 800),
      // minimumSize: Size(900, 600),
      // FB Changed (20261231): use the saved normal window size, clamped to
      // the platform minimum, or the platform default on a first start. The
      // old lines are kept, commented, for history.
      // size: Platform.isLinux ? const Size(760, 400) : const Size(1280, 800),
      // minimumSize: Platform.isLinux
      //     ? const Size(720, 360)
      //     : const Size(900, 600),
      size: windowSize,
      minimumSize: minimumSize,
      center: true,
      // FB Changed (20261220): start full screen only when the saved setting
      // asks for it. Both Windows and Linux use the same setting. The old
      // Linux-only lines are kept, commented, for history.
      // FB Changed (20261220): start full screen on Linux. This covers the
      // Raspberry Pi OS desktop panel. Windows keeps its normal window. GTK
      // applies this request when the window is shown.
      // fullScreen: Platform.isLinux ? true : null,
      fullScreen: startFullScreen,
      // FB Changed (20261215): the caption shows Tempest Dashboard and the
      // version. The old title is kept, commented, for history.
      // FB Changed (20261216): the caption shows only the app name now.
      // title: 'Tempest Console',
      title: appCaption,
      backgroundColor: Color(0xFF050B12),
    );
    // FB Changed (20261220): run the show steps in this try block after
    // waitUntilReadyToShow returns, so an error from show or focus goes to the
    // catch below. The old callback is kept, commented, for history.
    // await windowManager.waitUntilReadyToShow(options, () async {
    //   await windowManager.show();
    //   await windowManager.focus();
    // });
    await windowManager.waitUntilReadyToShow(options);
    await windowManager.show();
    await windowManager.focus();
    // FB Changed (20261231): restore a saved maximized normal window after
    // the window is shown. A full screen start stays full screen. A failed
    // maximize is logged by WindowMode and leaves the saved normal size. This
    // line is new.
    await WindowMode.restoreMaximizedAtStart(
      fullScreen: startFullScreen,
      maximized: profile.windowMaximized,
    );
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
