// Tempest Dashboard
// FB Changed (20261220): created this helper. It lets the desktop build switch
// between a normal window and full screen, and it reports the current mode.
// A failed window call is logged and does not stop the app.

import 'dart:io';

import 'package:flutter/foundation.dart';
// FB Changed (20261230): Android Exit closes the activity with the system
// navigator. This import line is new.
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import 'log.dart';

/// FB Changed (20261220): window mode actions for the desktop app.
class WindowMode {
  const WindowMode._();

  /// FB Changed (20261220): true on Windows and Linux desktop builds.
  // FB Changed (20261231): use the same platform source as the Window size
  // submenu check. The old lines are kept, commented, for history.
  // static bool get isSupported =>
  //     !kIsWeb && (Platform.isWindows || Platform.isLinux);
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  /// FB Changed (20261231): true on Linux desktop builds, where the top bar
  /// menu shows the Window size submenu. Windows has these controls in the
  /// window caption, so its menu does not repeat them. Android has one mode,
  /// so it stays as it is and shows no Window size submenu. This getter is
  /// new.
  static bool get showsWindowSizeMenu =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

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
      // FB Changed (20261230): when the app returns to a normal window, make
      // sure the Pi window can still be resized and maximized. These lines are
      // new.
      if (!fullScreen) {
        await ensureWindowControls();
      }
      return true;
    } catch (error) {
      AppLog.instance.warn('Full screen change failed: $error');
      return false;
    }
  }

  /// FB Changed (20261231): keeps the desktop window resizable and
  /// maximizable after the app leaves full screen. The Pi title bar buttons
  /// come from the title bar layout in the Linux runner. An error is logged
  /// and never stops the app. The old comment is kept, commented, for history.
  /// FB Changed (20261231): this method also runs at startup on Linux, the
  /// Raspberry Pi and Windows, so a normal window starts resizable. This
  /// comment is new.
  // FB Changed (20261230): makes the desktop window resizable and
  // maximizable. On the Raspberry Pi, a normal window type keeps the window
  // manager maximize control and edge resize working in windowed mode. An
  // error is logged and never stops the app. This method is new.
  static Future<void> ensureWindowControls() async {
    if (!isSupported) {
      return;
    }
    // FB Changed (20261230): each window control is set in its own try block,
    // so one failed call does not skip the other. These lines are new.
    try {
      await windowManager.setResizable(true);
    } catch (error) {
      AppLog.instance.warn('Window resize setup failed: $error');
    }
    try {
      await windowManager.setMaximizable(true);
    } catch (error) {
      AppLog.instance.warn('Window maximize setup failed: $error');
    }
  }

  /// FB Changed (20261230): closes the app from the menu. Desktop builds close
  /// the window, and Android closes the app activity. An unsupported platform
  /// returns false. An error is logged and returns false. This method is new.
  static Future<bool> exitApp() async {
    try {
      if (isSupported) {
        await windowManager.close();
        return true;
      }
      if (!kIsWeb && Platform.isAndroid) {
        await SystemNavigator.pop();
        return true;
      }
      return false;
    } catch (error) {
      AppLog.instance.warn('App exit failed: $error');
      return false;
    }
  }

  /// FB Changed (20261230): reads whether the desktop window is maximized.
  /// An error is logged and returns false. This method is new.
  static Future<bool> isMaximized() async {
    if (!isSupported) {
      return false;
    }
    try {
      return await windowManager.isMaximized();
    } catch (error) {
      AppLog.instance.warn('Maximize state failed: $error');
      return false;
    }
  }

  /// FB Changed (20261230): maximizes or restores the desktop window without
  /// full screen, so the Pi version can maximize from the menu. Returns true
  /// when the request worked. An error is logged and returns false. This
  /// method is new.
  static Future<bool> setMaximized(bool maximized) async {
    if (!isSupported) {
      return false;
    }
    try {
      if (maximized) {
        await windowManager.maximize();
      } else {
        await windowManager.unmaximize();
      }
      return true;
    } catch (error) {
      AppLog.instance.warn('Window maximize change failed: $error');
      return false;
    }
  }

  /// FB Changed (20261231): minimizes the desktop window from the Window size
  /// submenu. Returns true when the request worked. An error is logged and
  /// returns false. This method is new.
  static Future<bool> minimize() async {
    if (!isSupported) {
      return false;
    }
    try {
      await windowManager.minimize();
      return true;
    } catch (error) {
      AppLog.instance.warn('Window minimize failed: $error');
      return false;
    }
  }
}
