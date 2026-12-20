// Tempest Dashboard
// FB Changed (20261220): created this helper. It lets the desktop build switch
// between a normal window and full screen, and it reports the current mode.
// A failed window call is logged and does not stop the app.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

import 'log.dart';

/// FB Changed (20261220): window mode actions for the desktop app.
class WindowMode {
  const WindowMode._();

  /// FB Changed (20261220): true on Windows and Linux desktop builds.
  static bool get isSupported =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux);

  /// FB Changed (20261220): reads whether the window is full screen now.
  /// An error returns false and is logged.
  static Future<bool> isFullScreen() async {
    if (!isSupported) {
      return false;
    }
    try {
      return await windowManager.isFullScreen();
    } catch (error) {
      AppLog.instance.warn('Full screen state failed: $error');
      return false;
    }
  }

  /// FB Changed (20261220): sets the window to full screen or windowed mode.
  /// Returns true when the request worked. An error is logged and returns
  /// false.
  static Future<bool> setFullScreen(bool fullScreen) async {
    if (!isSupported) {
      return false;
    }
    try {
      await windowManager.setFullScreen(fullScreen);
      return true;
    } catch (error) {
      AppLog.instance.warn('Full screen change failed: $error');
      return false;
    }
  }
}
