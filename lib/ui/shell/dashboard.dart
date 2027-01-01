// Tempest Console
// FB Changed (20261212): created this file. It draws pages and tiles from the
// loaded layout, with a status strip that shows source health. A tile that
// fails shows a readable panel, never a red screen.

import 'dart:async';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
// FB Changed (20261230): the Copy status action uses the system clipboard.
// This import line is new.
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// FB Changed (20261220): the dashboard listens for full screen changes and has
// a top bar button that switches the window mode.
import 'package:window_manager/window_manager.dart';

import '../../app/app.dart';
// FB Changed (20261215): the caption shows the app name and version.
// FB Changed (20261216): the caption shows only the app name now; the top
// bar shows the version and release stage.
import '../../core/app_info.dart';
import '../../core/health.dart';
// FB Changed (20261220): a failed scroll bar choice rollback is logged here.
import '../../core/log.dart';
import '../../core/profile.dart';
import '../../core/time_format.dart';
// FB Changed (20261220): the window mode helper switches between a normal
// window and full screen.
import '../../core/window_mode.dart';
// FB Changed (20261217): the top bar shows an update dot and opens the update
// dialog when a newer release is known.
import '../../data/sources/alerts.dart';
import '../../data/update/update_client.dart';
import '../../state/app_controller.dart';
import '../../state/providers.dart';
// FB Changed (20261222): the footer can show the scrolling alert ticker
// instead of the age and health text while alerts are active.
import '../alerts/alert_ticker.dart';
// FB Changed (20261225): the gear menu opens the About dialog and the What's new
// dialog as well as Settings.
import '../about/about_dialog.dart';
import '../about/whats_new_dialog.dart';
import '../layout/layout_spec.dart';
// FB Changed (20261220): the dashboard page now scrolls inside a wide, always
// visible scrollbar that works on a touch screen.
import '../scroll_area.dart';
import '../tiles/tiles.dart';
import '../tiles/tile_frame.dart';
import '../update/update_dialog.dart';

// FB Changed (20261220): the update notice colour. Yellow is bright on the
// dark top bar and stays visible to colour blind users; red can look black.
const Color updateNoticeYellow = Color(0xFFFFEB3B);

// FB Changed (20261220): the data age moved to the left end of the footer, so
// the old 10 character gap to the age is gone. The old constant is kept,
// commented, for history.
// const double footerUpdateAgeGap = 56.0;

// FB Changed (20261220): touch friendly footer sizes. The footer is taller,
// and the controls have 44 px or larger tap targets and clear gaps.
const double footerHeight = 52.0;
const double footerAgeHealthGap = 20.0;
const double footerUpdateToggleGap = 20.0;

// FB Changed (20261221): the title shows the date and the time on one row.
// The gap sits between the date and the time, and both use the Title clock
// size setting.
const double titleClockGap = 10.0;

// FB Changed (20261221): the top bar now uses a Row, so this measure helper
// is no longer used. It is kept, commented, for history.
/*
// FB Changed (20261221): the width in pixels of the one-row title clock for
// the current settings and text size.
double _titleClockRowWidth(BuildContext context, Profile profile) {
  final size = titleClockFontSize(profile.titleClockSize);
  final now = DateTime.now();
  double measure(String text, double letterSpacing) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w600,
          letterSpacing: letterSpacing,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  return measure(dateLabel(now, profile.dateStyle), 0.4) +
      titleClockGap +
      measure(clock(now, seconds: true, hour12: profile.hour12), 0.6);
}
*/

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

// FB Changed (20261220): the state listens for window mode events, so the top
// bar button shows the right icon after a change from any place. The old
// class line is kept, commented, for history.
// class _DashboardScreenState extends ConsumerState<DashboardScreen> {
class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with WindowListener {
  int _page = 0;
  // FB Changed (20261220): the current window mode and a guard while a switch
  // is still running.
  bool _fullScreen = false;
  bool _windowModeBusy = false;
  // FB Changed (20261230): the current maximized state, so the menu shows
  // Maximize window or Restore window. This field is new.
  // FB Changed (20261231): the state now enables Maximize or Restore in the
  // Window size submenu. This comment is new.
  bool _maximized = false;
  // FB Changed (20261231): saves the normal desktop window size and the
  // maximized state, so the next start opens the same window. These fields are
  // new.
  Timer? _windowStateTimer;
  Future<void> _windowStateSaveChain = Future<void>.value();
  bool _windowClosing = false;
  // FB Changed (20261231): remembers the last normal window size read at once
  // on a resize, so a maximize or full screen right after a resize does not
  // lose the new normal size. Only one read runs at a time, and a resize
  // during a read asks for one more read. These fields are new.
  Size? _normalWindowSize;
  Future<void>? _normalWindowSizeRead;
  bool _normalWindowSizeReadAgain = false;
  // FB Changed (20261222): true after the footer X closes the alert ticker in
  // this session. The footer alert button sets it back to false. The saved
  // Show alert ticker switch in Settings is not changed by X.
  bool _tickerClosedInFooter = false;

  // FB Changed (20261220): listen for full screen events and read the current
  // mode, so the button starts with the right icon. A failed plugin call is
  // caught by WindowMode and does not stop the dashboard.
  @override
  void initState() {
    super.initState();
    if (WindowMode.isSupported) {
      windowManager.addListener(this);
      // FB Changed (20261231): hold the window close for one final window
      // state save, so the last size and maximized state reach the profile.
      // This line is new.
      unawaited(WindowMode.holdCloseForWindowStateSave());
    }
    _loadFullScreen();
    // FB Changed (20261230): read the maximized state for the window menu
    // item. This line is new.
    _loadMaximized();
  }

  @override
  void dispose() {
    // FB Changed (20261231): stop a pending window state save when the
    // dashboard closes. These lines are new.
    _windowStateTimer?.cancel();
    _windowStateTimer = null;
    // FB Changed (20261220): stop listening when the dashboard closes.
    if (WindowMode.isSupported) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }

  Future<void> _loadFullScreen() async {
    final fullScreen = await WindowMode.isFullScreen();
    if (mounted) {
      setState(() => _fullScreen = fullScreen);
    }
  }

  // FB Changed (20261230): reads whether the window is maximized, so the menu
  // shows Maximize window or Restore window. This method is new.
  // FB Changed (20261231): the state now enables the Window size submenu
  // items. This comment is new.
  Future<void> _loadMaximized() async {
    final maximized = await WindowMode.isMaximized();
    if (mounted) {
      setState(() => _maximized = maximized);
    }
  }

  // FB Changed (20261220): switch between a normal window and full screen now,
  // then save the choice so the next start uses the same mode. A failed window
  // change or save shows a short message and does not crash.
  Future<void> _toggleFullScreen() async {
    if (_windowModeBusy) {
      return;
    }
    final next = !_fullScreen;
    setState(() => _windowModeBusy = true);
    try {
      final changed = await WindowMode.setFullScreen(next);
      if (!mounted) {
        return;
      }
      if (!changed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The window mode did not change.')),
        );
        return;
      }
      setState(() => _fullScreen = next);
      try {
        // FB Changed (20261231): save the full screen choice and the last
        // normal window size in one profile write, so the two writes cannot
        // overlap. The old line is kept, commented, for history.
        // await ref.read(appControllerProvider).updateProfile(fullScreen: next);
        await _saveFullScreenChoice(next);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content:
                  Text('The window changed, but the choice did not save.'),
            ),
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _windowModeBusy = false);
      }
    }
  }

  // FB Changed (20261230): maximizes or restores the normal window from the
  // menu, so the Pi version can maximize without full screen. A failed change
  // shows a short message and does not crash. This method is new.
  /*
  Future<void> _toggleMaximized() async {
    final next = !_maximized;
    final changed = await WindowMode.setMaximized(next);
    if (!mounted) {
      return;
    }
    if (!changed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The window size did not change.')),
      );
      return;
    }
    setState(() => _maximized = next);
  }
  */

  // FB Changed (20261231): the Window size submenu has separate Maximize,
  // Minimize and Restore items now. The old toggle method is kept, commented,
  // above. A failed change shows a short message and does not crash. These
  // methods are new.
  /*
  Future<void> _maximizeWindow() async {
    final changed = await WindowMode.setMaximized(true);
    if (!mounted) {
      return;
    }
    if (!changed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The window size did not change.')),
      );
      return;
    }
    setState(() => _maximized = true);
  }

  Future<void> _restoreWindow() async {
    final changed = await WindowMode.setMaximized(false);
    if (!mounted) {
      return;
    }
    if (!changed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The window size did not change.')),
      );
      return;
    }
    setState(() => _maximized = false);
  }
  */

  // FB Changed (20261231): Maximize and Restore share one helper, so the error
  // message and the state update live in one place. The old methods are kept,
  // commented, above. These methods are new.
  Future<void> _maximizeWindow() => _setMaximized(true);

  Future<void> _restoreWindow() => _setMaximized(false);

  Future<void> _setMaximized(bool maximized) async {
    final changed = await WindowMode.setMaximized(maximized);
    if (!mounted) {
      return;
    }
    if (!changed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The window size did not change.')),
      );
      return;
    }
    setState(() => _maximized = maximized);
    // FB Changed (20261231): save the maximized state at once, and after a
    // restore also save the restored normal window size. This line is new.
    _scheduleWindowStateSave(immediate: true);
  }

  Future<void> _minimizeWindow() async {
    final changed = await WindowMode.minimize();
    if (!mounted) {
      return;
    }
    if (!changed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The window did not minimize.')),
      );
    }
  }

  // FB Changed (20261220): the footer button switches the dashboard scroll bar
  // between dynamic and always visible for touch screens, and saves the choice
  // so the next start and the Settings switch use the same value. An error
  // shows a short message, never a crash.
  Future<void> _toggleScrollbar() async {
    final controller = ref.read(appControllerProvider);
    final previous = controller.profile.alwaysShowScrollbar;
    final next = !previous;
    try {
      await controller.updateProfile(alwaysShowScrollbar: next);
    } catch (error) {
      // FB Changed (20261220): a failed save puts the old choice back, so the
      // screen and the saved file agree. The old plain catch is kept,
      // commented, for history.
      // if (mounted) {
      try {
        await controller.updateProfile(alwaysShowScrollbar: previous);
      } catch (rollbackError) {
        AppLog.instance.warn(
          'Scroll bar choice rollback failed: $rollbackError',
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The scroll bar choice did not save.')),
        );
      }
    }
  }

  // FB Changed (20261222): the footer ticker X now hides the ticker only for
  // this session with local state, so it never changes the saved Settings
  // switch. The old profile-saving helper is kept, commented, for history.
  /*
  Future<void> _setAlertTicker(bool show) async {
    final controller = ref.read(appControllerProvider);
    final previous = controller.profile.showAlertTicker;
    if (previous == show) {
      return;
    }
    try {
      await controller.updateProfile(showAlertTicker: show);
    } catch (error) {
      try {
        await controller.updateProfile(showAlertTicker: previous);
      } catch (rollbackError) {
        AppLog.instance.warn(
          'Alert ticker choice rollback failed: $rollbackError',
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('The alert ticker choice did not save.'),
          ),
        );
      }
    }
  }
  */

  // FB Changed (20261220): keep the button icon and the saved choice in step
  // when the window enters or leaves full screen from another control. The
  // old callback lines are kept, commented, for history.
  @override
  void onWindowEnterFullScreen() {
    // if (mounted && !_fullScreen) {
    //   setState(() => _fullScreen = true);
    // }
    // FB Changed (20261231): the full screen choice save also saves the last
    // normal window size, so a pending resize save can stop and the full screen
    // size is never saved as the normal window size. These lines are new.
    _externalFullScreenChange(true);
    _windowStateTimer?.cancel();
    _windowStateTimer = null;
  }

  @override
  void onWindowLeaveFullScreen() {
    // if (mounted && _fullScreen) {
    //   setState(() => _fullScreen = false);
    // }
    _externalFullScreenChange(false);
    // FB Changed (20261231): after leaving full screen, save the restored
    // normal window size and maximized state. This line is new.
    _scheduleWindowStateSave();
  }

  // FB Changed (20261230): keep the Maximize window menu label in step when
  // the window is maximized or restored from another control. These methods
  // are new.
  // FB Changed (20261231): the state now keeps the Window size submenu in step
  // too. This comment is new.
  @override
  void onWindowMaximize() {
    if (mounted && !_maximized) {
      setState(() => _maximized = true);
    }
    // FB Changed (20261231): save the maximized state at once. This line is
    // new.
    _scheduleWindowStateSave(immediate: true);
  }

  @override
  void onWindowUnmaximize() {
    if (mounted && _maximized) {
      setState(() => _maximized = false);
    }
    // FB Changed (20261231): save the restored normal window size and the
    // windowed state at once. This line is new.
    _scheduleWindowStateSave(immediate: true);
  }

  // FB Changed (20261220): a window manager key or a desktop shortcut can
  // change the window mode without the top-bar button. Save that mode too, so
  // the next start uses it and the Settings switch shows the same choice. A
  // switch started by the top-bar button saves the choice itself, so it is
  // skipped here while that switch runs.
  Future<void> _externalFullScreenChange(bool fullScreen) async {
    if (!mounted) {
      return;
    }
    if (_fullScreen != fullScreen) {
      setState(() => _fullScreen = fullScreen);
    }
    if (_windowModeBusy) {
      return;
    }
    try {
      // FB Changed (20261231): save the full screen choice and the last normal
      // window size together, so the two profile writes cannot overlap. The old
      // call is kept, commented, for history.
      // await ref.read(appControllerProvider).updateProfile(
      //       fullScreen: fullScreen,
      //     );
      await _saveFullScreenChoice(fullScreen);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('The window changed, but the choice did not save.'),
          ),
        );
      }
    }
  }

  // FB Changed (20261231): a window resize, including a restore from
  // maximized, saves the normal window size after a short pause. This method
  // is new.
  @override
  void onWindowResize() {
    // FB Changed (20261231): read the normal size now, before a maximize or
    // full screen event can replace it, and save it after a short pause. This
    // line is new.
    unawaited(_captureNormalWindowSize());
    _scheduleWindowStateSave();
  }

  // FB Changed (20261231): starts one normal size read. The stored size is used
  // when a maximize or full screen event cancels the short save timer, so the
  // new normal size is not lost. Only one read runs at a time, and a resize
  // during a read asks for one more read. These methods are new.
  Future<void> _captureNormalWindowSize() async {
    if (!WindowMode.isSupported) {
      return;
    }
    if (_normalWindowSizeRead != null) {
      _normalWindowSizeReadAgain = true;
      return;
    }
    final read = _readNormalWindowSize();
    _normalWindowSizeRead = read;
    try {
      await read;
    } finally {
      if (identical(_normalWindowSizeRead, read)) {
        _normalWindowSizeRead = null;
      }
    }
  }

  Future<void> _readNormalWindowSize() async {
    try {
      do {
        _normalWindowSizeReadAgain = false;
        final fullScreen = await WindowMode.isFullScreen();
        if (!mounted || fullScreen) {
          return;
        }
        final maximized = await WindowMode.isMaximized();
        if (!mounted || maximized) {
          return;
        }
        final size = await WindowMode.windowSize();
        if (mounted && size != null && _isValidNormalWindowSize(size)) {
          _normalWindowSize = size;
        }
      } while (_normalWindowSizeReadAgain && mounted);
    } catch (error) {
      AppLog.instance.warn('Window size read failed: $error');
    }
  }

  // FB Changed (20261231): holds the window close for one final save of the
  // window size and maximized state, then closes the window. A failed save or
  // close is logged and never stops the close. This method is new.
  @override
  Future<void> onWindowClose() async {
    if (_windowClosing) {
      return;
    }
    _windowClosing = true;
    _windowStateTimer?.cancel();
    _windowStateTimer = null;
    try {
      await _saveWindowStateNow();
    } catch (error) {
      AppLog.instance.warn('Window state save before close failed: $error');
    }
    final closed = await WindowMode.destroyWindow();
    // FB Changed (20261231): if the close failed, let the window close again,
    // so a failed request never leaves the window stuck. These lines are new.
    if (!closed) {
      _windowClosing = false;
      await WindowMode.releaseCloseHold();
    }
  }

  // FB Changed (20261231): schedules the window state save after a short pause,
  // or starts it now when asked. A pending timer is replaced, so a drag saves
  // once when it stops. This method is new.
  void _scheduleWindowStateSave({bool immediate = false}) {
    if (!WindowMode.isSupported || !mounted) {
      return;
    }
    _windowStateTimer?.cancel();
    _windowStateTimer = null;
    if (immediate) {
      unawaited(_saveWindowStateNow());
      return;
    }
    _windowStateTimer = Timer(const Duration(milliseconds: 600), () {
      _windowStateTimer = null;
      unawaited(_saveWindowStateNow());
    });
  }

  // FB Changed (20261231): runs one window state save after the earlier saves
  // finish, so two saves cannot overlap. The returned future completes when
  // this save is done. This method is new.
  Future<void> _saveWindowStateNow() {
    final next = _windowStateSaveChain.then((_) => _persistWindowState());
    _windowStateSaveChain = next.catchError((Object error) {
      AppLog.instance.warn('Window state save failed: $error');
    });
    return next;
  }

  // FB Changed (20261231): saves the normal desktop window size and the
  // maximized state. The size is saved only for a normal window, so a
  // maximized or full screen window never replaces the saved normal size. A
  // failed call is logged by WindowMode and never stops the dashboard. This
  // method is new.
  Future<void> _persistWindowState() async {
    if (!mounted || !WindowMode.isSupported) {
      return;
    }
    try {
      final fullScreen = await WindowMode.isFullScreen();
      if (!mounted) {
        return;
      }
      final bool? maximized;
      if (fullScreen) {
        maximized = null;
      } else {
        maximized = await WindowMode.isMaximized();
        // FB Changed (20261231): stop when the dashboard closed during the
        // read, so no disposed provider is used. These lines are new.
        if (!mounted) {
          return;
        }
      }
      Size? normalSize;
      if (maximized == false) {
        final size = await WindowMode.windowSize();
        if (!mounted) {
          return;
        }
        if (size != null && _isValidNormalWindowSize(size)) {
          normalSize = size;
          // FB Changed (20261231): keep the latest normal size for a later
          // maximize or full screen save. These lines are new.
          _normalWindowSize = size;
        }
      } else {
        // FB Changed (20261231): while maximized or full screen, use the normal
        // size read before that change, so the full screen or maximized bounds
        // are never saved as the normal size. Wait for a read already running.
        // These lines are new.
        final readDone = _normalWindowSizeRead;
        if (readDone != null) {
          await readDone;
          if (!mounted) {
            return;
          }
        }
        final cached = _normalWindowSize;
        if (cached != null && _isValidNormalWindowSize(cached)) {
          normalSize = cached;
        }
      }
      final controller = ref.read(appControllerProvider);
      final width = normalSize?.width;
      final height = normalSize?.height;
      final sizeChanged = width != null &&
          height != null &&
          (controller.profile.windowWidth != width ||
              controller.profile.windowHeight != height);
      final maxChanged =
          maximized != null && controller.profile.windowMaximized != maximized;
      if (!sizeChanged && !maxChanged) {
        return;
      }
      await controller.updateProfile(
        windowWidth: sizeChanged ? width : null,
        windowHeight: sizeChanged ? height : null,
        windowMaximized: maxChanged ? maximized : null,
      );
    } catch (error) {
      AppLog.instance.warn('Window state save failed: $error');
    }
  }

  // FB Changed (20261231): true when a window size is a valid normal desktop
  // size for the profile. This method is new.
  bool _isValidNormalWindowSize(Size size) =>
      isValidSavedWindowDimension(size.width) &&
      isValidSavedWindowDimension(size.height);

  // FB Changed (20261231): saves the full screen start choice and the last
  // normal window size together, in one profile write. A resize read already
  // running is awaited first, so the newest normal size is kept. This method
  // is new.
  Future<void> _saveFullScreenChoice(bool fullScreen) async {
    if (fullScreen) {
      final read = _normalWindowSizeRead;
      if (read != null) {
        await read;
      }
    }
    if (!mounted) {
      return;
    }
    final cached = fullScreen ? _normalWindowSize : null;
    final normalSize =
        cached != null && _isValidNormalWindowSize(cached) ? cached : null;
    await ref.read(appControllerProvider).updateProfile(
          fullScreen: fullScreen,
          windowWidth: normalSize?.width,
          windowHeight: normalSize?.height,
        );
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final layout = controller.layout;
    final theme = controller.theme;
    if (layout == null || theme == null) {
      return _ConfigError(onSettings: _openSettings);
    }
    final pages = layout.pages;
    if (_page >= pages.length) {
      _page = 0;
    }
    // FB Changed (20261228): report the page on screen to the controller, so
    // the local radar alert overlay timer only refreshes tiles on this page.
    controller.setVisibleLayoutPage(_page);
    return Scaffold(
      backgroundColor: theme.background,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              // FB Changed (20261230): the bottom menu Exit item closes the app.
              // This line is new.
              onExit: _exitApp,
              // FB Changed (20261230): the Maximize window menu item needs the
              // state and callback. These lines are new.
              maximized: _maximized,
              // FB Changed (20261231): the Window size submenu has separate
              // Maximize, Minimize and Restore items. The old callback line is
              // kept, commented, and the new callbacks are below it.
              // onMaximize: _toggleMaximized,
              onMaximize: _maximizeWindow,
              onRestore: _restoreWindow,
              onMinimize: _minimizeWindow,
              // FB Changed (20261230): read the maximized state again when the
              // menu opens. This line is new.
              onMenuOpened: _loadMaximized,
              // FB Changed (20261230): the menu Check for updates item runs an
              // update check from the dashboard. This line is new.
              onCheckUpdates: _checkForUpdatesFromMenu,
              // FB Changed (20261215): with no station name the caption shows
              // the app name, Tempest Dashboard. The old text is kept,
              // commented, for history.
              // ? 'Tempest Console'
              // FB Changed (20261226): the caption always shows the app name.
              // Station names show on the tiles and tile titles now. The old
              // station name lines are kept, commented, for history.
              // station: controller.profile.stationName.isEmpty
              //     ? appName
              //     : controller.profile.stationName,
              station: appName,
              profile: controller.profile,
              pages: pages,
              page: _page,
              // FB Changed (20261228): report a page change to the controller,
              // so the local radar alert overlay timer only refreshes visible
              // tiles. The old line is kept, commented, for history.
              // onPage: (index) => setState(() => _page = index),
              onPage: (index) {
                controller.setVisibleLayoutPage(index);
                setState(() => _page = index);
              },
              onSettings: _openSettings,
              // FB Changed (20261225): the gear menu also opens About and What's
              // new.
              onAbout: _openAbout,
              onWhatsNew: _openWhatsNew,
              onLayout: _openLayoutEditor,
              // FB Changed (20261220): the update notice moved from the top
              // bar to the bottom strip. The old top bar lines are kept,
              // commented, for history.
              // FB Changed (20261217): the top bar needs the newer release,
              // when one is known, and the callback that opens the update
              // dialog.
              // update: controller.availableUpdate,
              // onUpdate: _openUpdateDialog,
              // FB Changed (20261220): the top bar gets the window mode and the
              // callback that switches it.
              fullScreen: _fullScreen,
              onFullScreen: _toggleFullScreen,
            ),
            if (controller.setupMessage != null)
              _SetupBanner(message: controller.setupMessage!),
            Expanded(
              child: Padding(
                padding: EdgeInsets.all(layout.grid.padding),
                child: _GridPage(
                  page: pages[_page],
                  grid: layout.grid,
                  controller: controller,
                ),
              ),
            ),
            // FB Changed (20261220): the update link moved to the bottom strip,
            // left of the data age. The old line is kept, commented, for
            // history.
            // _StatusStrip(health: controller.health),
            // FB Changed (20261220): the footer also gets the scroll bar toggle
            // state and callback, so the button sits on the dashboard. The old
            // call is kept, commented, for history.
            // _StatusStrip(
            //   health: controller.health,
            //   availableUpdate: controller.availableUpdate,
            //   onUpdate: _openUpdateDialog,
            // ),
            _StatusStrip(
              health: controller.health,
              // FB Changed (20261230): the Data status dialog can retry a
              // failed or paused source. This line is new.
              onRetrySource: controller.retryHealthSource,
              availableUpdate: controller.availableUpdate,
              onUpdate: _openUpdateDialog,
              scrollbarAlwaysVisible: controller.profile.alwaysShowScrollbar,
              onToggleScrollbar: _toggleScrollbar,
              // FB Changed (20261222): the footer gets the active alerts, the
              // saved ticker choice, the clock style and the dialog opener.
              // The alerts poll runs on every page, so the ticker works even
              // when no Alerts tile is on the layout.
              // FB Changed (20261226): the ticker now follows the Alerts tiles
              // in the layout. The old note above and the old single alerts
              // line are kept, commented, for history.
              // alerts: controller.alerts,
              alerts: controller.alerts,
              locatedAlerts: controller.tickerAlerts,
              hour12: controller.profile.hour12,
              // FB Changed (20261222): the footer ticker X hides the ticker
              // only for this session; the footer alert button brings it back.
              // The saved Settings switch still turns the ticker on or off.
              // The old saved-profile line is kept, commented, for history.
              // showAlertTicker: controller.profile.showAlertTicker,
              showAlertTicker: controller.profile.showAlertTicker &&
                  !_tickerClosedInFooter,
              onOpenAlerts: _openAlertsDialog,
              // FB Changed (20261224): the footer config error bar has a gear
              // button that opens Settings. This callback is new.
              onOpenSettings: _openSettings,
              // FB Changed (20261222): X closes the ticker for this session.
              // The footer alert button exists only while the Settings switch
              // is on, so Off leaves the normal footer without that button.
              // The old lines are kept, commented, for history.
              // onHideTicker: () => _setAlertTicker(false),
              // onShowTicker: () => _setAlertTicker(true),
              onHideTicker: () =>
                  setState(() => _tickerClosedInFooter = true),
              onShowTicker: controller.profile.showAlertTicker
                  ? () => setState(() => _tickerClosedInFooter = false)
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  // FB Changed (20261230): closes the app from the Exit item at the bottom of
  // the menu. A failed close shows a short message and does not crash. This
  // method is new.
  Future<void> _exitApp() async {
    // FB Changed (20261231): start a window state save before Exit closes the
    // app, and let the held close finish that save before the window closes.
    // Exit never waits for the file write, so a slow disk cannot block it.
    // The old wait lines are kept, commented, for history.
    // _windowStateTimer?.cancel();
    // _windowStateTimer = null;
    // try {
    //   await _saveWindowStateNow();
    // } catch (error) {
    //   AppLog.instance.warn('Window state save before exit failed: $error');
    // }
    // FB Changed (20261231): the held close saves the window state in
    // onWindowClose, so Exit starts no extra save. The old lines are kept,
    // commented, for history.
    // _windowStateTimer?.cancel();
    // _windowStateTimer = null;
    // unawaited(_saveWindowStateNow());
    final closed = await WindowMode.exitApp();
    if (!closed && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The app could not close.')),
      );
    }
  }

  void _openSettings() {
    SettingsScope.maybeOf(context)?.openSettings();
  }

  // FB Changed (20261230): runs a manual update check from the top bar menu.
  // A newer release opens the update dialog; no update shows a short message.
  // This method is new.
  Future<void> _checkForUpdatesFromMenu() async {
    final controller = ref.read(appControllerProvider);
    if (!mounted) {
      return;
    }
    try {
      await controller.checkForUpdatesNow();
      if (!mounted) {
        return;
      }
      if (controller.availableUpdate != null) {
        await _openUpdateDialog();
        return;
      }
      final error = controller.updateError?.trim() ?? '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.isNotEmpty ? error : 'You are up to date.'),
        ),
      );
    } catch (error) {
      AppLog.instance.warn('Update check from menu failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The update check failed.')),
        );
      }
    }
  }

  // FB Changed (20261225): opens the About dialog from the gear menu. A dialog
  // error shows a short message and never crashes the dashboard.
  Future<void> _openAbout() async {
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => const AppAboutDialog(),
      );
    } catch (error) {
      AppLog.instance.warn('About dialog failed: $error');
    }
  }

  // FB Changed (20261225): opens the What's new dialog from the gear menu at any
  // time. A dialog error shows a short message and never crashes the dashboard.
  Future<void> _openWhatsNew() async {
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (_) => const WhatsNewDialog(),
      );
      // FB Changed (20261225): opening the dialog counts as seen for this
      // version, so it does not open again on the next start.
      await ref.read(appControllerProvider).markWhatsNewSeen();
    } catch (error) {
      AppLog.instance.warn("What's new dialog failed: $error");
    }
  }

  // FB Changed (20261213): the owner can open the layout editor from the top
  // bar instead of hunting through Settings.
  // FB Changed (20261228): the layout editor now opens from the top bar menu,
  // not from a title bar button. This note is new.
  void _openLayoutEditor() {
    SettingsScope.maybeOf(context)?.openLayoutEditor();
  }

  // FB Changed (20261217): opens the update dialog from the orange dot by the
  // version. A dialog that fails to open shows a short message, never a
  // crash.
  // FB Changed (20261220): the dialog now opens from the yellow Update notice
  // between the clock and the version.
  // FB Changed (20261220): the dialog now opens from Click to update in the
  // bottom strip, left of the data age.
  Future<void> _openUpdateDialog() async {
    final update = ref.read(appControllerProvider).availableUpdate;
    if (update == null || !mounted) {
      return;
    }
    try {
      // FB Changed (20261218): pass the controller so the dialog shows the
      // install progress and buttons. The old builder is kept, commented, for
      // history.
      // await showDialog<void>(
      //   context: context,
      //   builder: (_) => UpdateDialog(update: update),
      // );
      await showDialog<void>(
        context: context,
        builder: (_) => UpdateDialog(
          update: update,
          controller: ref.read(appControllerProvider),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The update dialog did not open.')),
        );
      }
    }
  }

  // FB Changed (20261222): opens the alert dialog from the ticker. One alert
  // opens its details; two or more open the full alert list. A dialog that
  // fails to open shows a short message, never a crash. The old wording is
  // kept, commented, for history.
  // FB Changed (20261222): opens the full alert list from the ticker when two
  // or more alerts are active. A dialog that fails to open shows a short
  // message, never a crash.
  Future<void> _openAlertsDialog() async {
    final controller = ref.read(appControllerProvider);
    // FB Changed (20261226): the dialog follows the layout's Alerts tiles, the
    // same list as the ticker. The old line is kept, commented, for history.
    // final alerts = controller.alerts;
    final located = controller.tickerAlerts;
    final alerts = located
        .map((entry) => entry.alert)
        .toList(growable: false);
    // FB Changed (20261222): the ticker also opens details for one alert.
    // The old guard is kept, commented, for history.
    // if (alerts.length < 2 || !mounted) {
    if (alerts.isEmpty || !mounted) {
      return;
    }
    // FB Changed (20261230): remember the last alert shown in this dialog, so
    // an alert that ends keeps its title and issue time with the ended banner.
    // These lines are new.
    WeatherAlert? lastKnownAlert;
    String lastKnownLocation = '';
    try {
      await showDialog<void>(
        context: context,
        // FB Changed (20261222): the dialog follows controller updates, so an
        // alert that expires or changes while the dialog is open is refreshed
        // instead of showing a stale list. The old fixed-list builder is kept,
        // commented, for history.
        // builder: (_) => AlertListDialog(
        //   alerts: alerts,
        //   hour12: controller.profile.hour12,
        // ),
        // FB Changed (20261222): one alert opens the details dialog; two or
        // more open the full list. The old builder is kept, commented, for
        // history.
        // builder: (_) => AnimatedBuilder(
        //   animation: controller,
        //   builder: (context, _) => AlertListDialog(
        //     alerts: controller.alerts,
        //     hour12: controller.profile.hour12,
        //   ),
        // ),
        // FB Changed (20261230): rebuild the dialog every 15 seconds, so an
        // alert drops at its end time without waiting for the next poll. The
        // old builder line is kept, commented, for history.
        // builder: (_) => AnimatedBuilder(
        builder: (_) => AlertLiveClock(
          builder: (context) => AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            // FB Changed (20261226): use the located ticker alerts, so an
            // alert that expires or changes stays in step with the layout
            // and its location label. The old lines are kept, commented, for
            // history.
            // final current = controller.alerts;
            // FB Changed (20261230): controller.tickerAlerts keeps only
            // alerts that are active at the current time, so the 15 second
            // clock drops an ended alert from this list. This comment is new.
            final currentLocated = controller.tickerAlerts;
            final current = currentLocated
                .map((entry) => entry.alert)
                .toList(growable: false);
            // FB Changed (20261230): keep the latest alert and location label
            // for the ended detail dialog. These lines are new.
            if (current.isNotEmpty) {
              lastKnownAlert = current.first;
              lastKnownLocation = currentLocated.first.locationLabel;
            }
            if (current.length == 1) {
              return AlertDetailDialog(
                alert: current.first,
                hour12: controller.profile.hour12,
                locationLabel: currentLocated.first.locationLabel,
              );
            }
            // FB Changed (20261230): when every ticker alert ended, show the
            // last known alert details with the ended banner instead of an
            // empty list. These lines are new.
            final endedAlert = lastKnownAlert;
            if (current.isEmpty && endedAlert != null) {
              return AlertDetailDialog(
                alert: endedAlert,
                hour12: controller.profile.hour12,
                locationLabel: lastKnownLocation,
                ended: true,
              );
            }
            return AlertListDialog(
              alerts: current,
              hour12: controller.profile.hour12,
              locatedAlerts: currentLocated,
            );
          },
        ),
        ),
      );
    } catch (error) {
      AppLog.instance.warn('Alerts dialog failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The alerts list did not open.')),
        );
      }
    }
  }
}

class _TopBar extends StatelessWidget {
  // FB Changed (20261217): the top bar also gets the newer release, when one
  // is known, and the callback that opens the update dialog. The old
  // constructor is kept, commented, for history.
  // const _TopBar({
  //   required this.station,
  //   required this.profile,
  //   required this.pages,
  //   required this.page,
  //   required this.onPage,
  //   required this.onSettings,
  //   required this.onLayout,
  // });
  // FB Changed (20261220): the top bar also gets the full screen state and
  // the callback that switches the window mode. The old constructor is kept,
  // commented, for history.
  // const _TopBar({
  //   required this.station,
  //   required this.profile,
  //   required this.pages,
  //   required this.page,
  //   required this.onPage,
  //   required this.onSettings,
  //   required this.onLayout,
  //   required this.update,
  //   required this.onUpdate,
  // });
  // FB Changed (20261220): the top bar no longer takes the update or its
  // callback. The old constructor is kept, commented, for history. The new
  // constructor below has no update fields.
  /*
  const _TopBar({
    required this.station,
    required this.profile,
    required this.pages,
    required this.page,
    required this.onPage,
    required this.onSettings,
    required this.onLayout,
    required this.update,
    required this.onUpdate,
    required this.fullScreen,
    required this.onFullScreen,
  });
  */
  // FB Changed (20261225): the top bar gets the About and What's new openers
  // for the gear menu. The old constructor is kept, commented, for history.
  // const _TopBar({
  //   required this.station,
  //   required this.profile,
  //   required this.pages,
  //   required this.page,
  //   required this.onPage,
  //   required this.onSettings,
  //   required this.onLayout,
  //   required this.fullScreen,
  //   required this.onFullScreen,
  // });
  const _TopBar({
    required this.station,
    required this.profile,
    required this.pages,
    required this.page,
    required this.onPage,
    required this.onSettings,
    required this.onAbout,
    required this.onWhatsNew,
    required this.onLayout,
    // FB Changed (20261230): the Menu has a Check for updates item. This
    // parameter is new.
    required this.onCheckUpdates,
    // FB Changed (20261230): the Maximize window menu item needs the state
    // and callback. These parameters are new.
    required this.maximized,
    required this.onMaximize,
    // FB Changed (20261231): the Window size submenu also has Minimize and
    // Restore items. These parameters are new.
    required this.onRestore,
    required this.onMinimize,
    // FB Changed (20261230): reads the maximized state again when the menu
    // opens. This parameter is new.
    required this.onMenuOpened,
    // FB Changed (20261230): the bottom Exit menu item closes the app. This
    // parameter is new.
    required this.onExit,
    required this.fullScreen,
    required this.onFullScreen,
  });

  final String station;
  final Profile profile;
  final List<PageSpec> pages;
  final int page;
  final ValueChanged<int> onPage;
  final VoidCallback onSettings;
  // FB Changed (20261225): openers for the About and What's new entries in the
  // gear menu.
  final VoidCallback onAbout;
  final VoidCallback onWhatsNew;
  final VoidCallback onLayout;
  // FB Changed (20261230): runs the manual update check from the menu. This
  // field is new.
  final VoidCallback onCheckUpdates;
  // FB Changed (20261230): true when the normal desktop window is maximized,
  // and the callback that maximizes or restores it. These fields are new.
  final bool maximized;
  final VoidCallback onMaximize;
  // FB Changed (20261231): the Window size submenu also has Minimize and
  // Restore actions. These fields are new.
  final VoidCallback onRestore;
  final VoidCallback onMinimize;
  // FB Changed (20261230): refreshes the window state when the menu opens.
  // This field is new.
  final VoidCallback onMenuOpened;
  // FB Changed (20261230): closes the app from the bottom menu item. This
  // field is new.
  final VoidCallback onExit;
  // FB Changed (20261217): the newer release shown by the orange dot, and the
  // callback that opens the update dialog. Null update keeps the plain
  // version text.
  // FB Changed (20261220): the update now shows as a yellow Update notice
  // between the clock and the version; the version text stays plain.
  // FB Changed (20261220): the update fields moved off the top bar. They are
  // kept, commented, for history.
  // final UpdateInfo? update;
  // final VoidCallback onUpdate;
  // FB Changed (20261220): the current full screen state and the callback
  // that switches between a window and full screen.
  final bool fullScreen;
  final VoidCallback onFullScreen;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261213): the clock now sits in the top caption, centered.
    // The station and page buttons stay left; the two action buttons stay
    // right. The clock follows the saved 12/24-hour and date choices.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // FB Changed (20261221): the one-row title clock is wider than the
          // old two-row stack. The top bar is now one Row: a flexible left
          // block, the date and time in the middle, and the version and
          // buttons on the right. The two side blocks get an equal share of
          // the free space, so the clock stays centered. When the window is
          // too narrow, the right block scales down a little, the station
          // name shortens and the page row scrolls, so the clock can never
          // cover them. The old Stack layout and width measure are kept,
          // commented, for history.
          /*
          final clockRowWidth = _titleClockRowWidth(context, profile);
          final half = (constraints.maxWidth - clockRowWidth) / 2 - 10;
          final oldWidth = constraints.maxWidth * 0.44;
          final leftWidth = oldWidth < half
              ? oldWidth
              : (half < 120.0 ? 120.0 : half);
          return SizedBox(
            height: 44,
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    // FB Changed (20261221): the left block uses leftWidth so
                    // the one-row clock has room in the middle. The old fixed
                    // width is kept, commented, for history.
                    // width: constraints.maxWidth * 0.44,
                    width: leftWidth,
                    child: Row(
                      children: [
          */
          return SizedBox(
            height: 44,
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                        // FB Changed (20261215): the caption shows the app icon
                        // from the weather-dashboard-icon artwork. The old
                        // generic glyph is kept, commented, for history.
                        // const Icon(Icons.cyclone, size: 22),
                        Image.asset(
                          'assets/icon/weather-station-icon-72.png',
                          width: 22,
                          height: 22,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(Icons.cyclone, size: 22),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            station,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (var i = 0; i < pages.length; i++)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 4),
                                    child: TextButton(
                                      onPressed: () => onPage(i),
                                      style: TextButton.styleFrom(
                                        foregroundColor: i == page
                                            ? null
                                            : Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                        backgroundColor: i == page
                                            ? Theme.of(context)
                                                .colorScheme
                                                .primary
                                                .withValues(alpha: 0.15)
                                            : null,
                                      ),
                                      child: Text(pages[i].name),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                // FB Changed (20261221): the clock sits in the middle of the
                // Row now. It stays centered because the two expanded side
                // blocks get equal space. The old Stack wrappers are kept,
                // commented, for history.
                /*
                ),
                Center(child: _TopClock(profile: profile)),
                Align(
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                */
                _TopClock(profile: profile),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                      // FB Changed (20261215): the app version sits in the
                      // top caption, left of the two buttons. The tooltip
                      // gives the full app name and version.
                      // FB Changed (20261216): the version text now adds the
                      // release stage, for example "v0.0.1 Beta". The hover
                      // text gives the app name, version and stage. The old
                      // lines are kept, commented, for history.
                      // FB Changed (20261216): 0.0.1 is in Alpha now, so the
                      // top bar shows "v0.0.1 Alpha".
                      // FB Changed (20261217): when a newer release is known,
                      // the version text gets an orange dot and opens the
                      // update dialog. Without an update it looks and works as
                      // before. The old fixed version text is kept, commented,
                      // for history.
                      // Tooltip(
                      //   // message: appCaption,
                      //   message: appVersionTooltip,
                      //   child: Padding(
                      //     padding: const EdgeInsets.only(right: 8),
                      //     child: Text(
                      //       // appVersionLabel,
                      //       appVersionWithStage,
                      //       style: TextStyle(
                      //         fontSize: 11,
                      //         fontWeight: FontWeight.w500,
                      //         color: Colors.white.withValues(alpha: 0.55),
                      //       ),
                      //     ),
                      //   ),
                      // ),
                      // FB Changed (20261220): the update notice is separate
                      // from the version now. It sits between the clock and
                      // the version in yellow, so it is easy to see and does
                      // not look black to colour blind users. The version text
                      // keeps the app name tooltip in both states. The old
                      // version-with-orange-dot block is kept, commented, for
                      // history.
                      // if (update == null)
                      //   Tooltip(
                      //     message: appVersionTooltip,
                      //     child: Padding(
                      //       padding: const EdgeInsets.only(right: 8),
                      //       child: Text(
                      //         appVersionWithStage,
                      //         style: TextStyle(
                      //           fontSize: 11,
                      //           fontWeight: FontWeight.w500,
                      //           color: Colors.white.withValues(alpha: 0.55),
                      //         ),
                      //       ),
                      //     ),
                      //   )
                      // else
                      //   Tooltip(
                      //     message: 'Update available: ${update!.versionLabel}',
                      //     child: InkWell(
                      //       onTap: onUpdate,
                      //       borderRadius: BorderRadius.circular(6),
                      //       child: Padding(
                      //         padding: const EdgeInsets.fromLTRB(4, 14, 8, 14),
                      //         child: Row(
                      //           mainAxisSize: MainAxisSize.min,
                      //           children: <Widget>[
                      //             Container(
                      //               width: 8,
                      //               height: 8,
                      //               decoration: const BoxDecoration(
                      //                 color: Color(0xFFFFB347),
                      //                 shape: BoxShape.circle,
                      //               ),
                      //             ),
                      //             const SizedBox(width: 6),
                      //             Text(
                      //               appVersionWithStage,
                      //               style: TextStyle(
                      //                 fontSize: 11,
                      //                 fontWeight: FontWeight.w500,
                      //                 color:
                      //                     Colors.white.withValues(alpha: 0.55),
                      //               ),
                      //             ),
                      //           ],
                      //         ),
                      //       ),
                      //     ),
                      //   ),
                      // FB Changed (20261220): the top bar update notice moved
                      // to the bottom strip. The old block is kept, commented,
                      // for history.
                      /*
                      if (update != null)
                        Tooltip(
                          message: 'Update available: ${update!.versionLabel}',
                          child: InkWell(
                            onTap: onUpdate,
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              // FB Changed (20261220): the notice has a tall
                              // tap area and sits left of the version text,
                              // so it is easy to hit on a touch screen.
                              padding: const EdgeInsets.fromLTRB(6, 12, 8, 12),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Container(
                                    width: 9,
                                    height: 9,
                                    decoration: const BoxDecoration(
                                      color: updateNoticeYellow,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  // FB Changed (20261220): the short word keeps
                                  // the notice between the clock and the version
                                  // on a narrow 760 pixel Pi window. The full
                                  // text is in the tooltip.
                                  Text(
                                    'Update',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: updateNoticeYellow,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      */
                      Tooltip(
                        message: appVersionTooltip,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            appVersionWithStage,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.55),
                            ),
                          ),
                        ),
                      ),
                      // FB Changed (20261220): show the full screen toggle on
                      // desktop builds only. The icon and tooltip match the
                      // current mode.
                      if (WindowMode.isSupported)
                        IconButton(
                          onPressed: onFullScreen,
                          icon: Icon(
                            fullScreen
                                ? Icons.fullscreen_exit
                                : Icons.fullscreen,
                          ),
                          tooltip: fullScreen
                              ? 'Exit full screen'
                              : 'Full screen',
                        ),
                      // FB Changed (20261228): the layout editor button moved
                      // from the top bar into the menu. The old button is kept,
                      // commented, for history.
                      // IconButton(
                      //   onPressed: onLayout,
                      //   icon: const Icon(Icons.dashboard_customize_outlined),
                      //   tooltip: 'Edit layout',
                      // ),
                      // FB Changed (20261225): the gear button opens a menu with
                      // Settings, About and What's new. The old Settings-only
                      // button is kept, commented, for history.
                      // FB Changed (20261228): the menu now holds Settings,
                      // Layout editor, What's new and About last. This note is
                      // new.
                      // IconButton(
                      //   onPressed: onSettings,
                      //   icon: const Icon(Icons.settings_outlined),
                      //   tooltip: 'Settings',
                      // ),
                      // FB Changed (20261231): the window options moved into a
                      // Window size submenu. Windows keeps these controls in the
                      // window caption, so the submenu shows only on Linux and
                      // the Raspberry Pi in a normal window. A full screen kiosk
                      // keeps only Exit. The old popup menu is kept, commented,
                      // for history.
                      // PopupMenuButton<String>(
                      //   key: const Key('top-menu'),
                      //   tooltip: 'Menu',
                      //   // FB Changed (20261230): read the maximized state again
                      //   // when the menu opens, so the label matches the real
                      //   // window even if the window manager ignored a request.
                      //   // This line is new.
                      //   onOpened: onMenuOpened,
                      //   // FB Changed (20261227): the top bar menu button now
                      //   // shows a hamburger menu icon with three lines instead
                      //   // of a gear. The old icon line is kept, commented, for
                      //   // history.
                      //   // icon: const Icon(Icons.settings_outlined),
                      //   icon: const Icon(Icons.menu),
                      //   onSelected: (value) {
                      //     switch (value) {
                      //       case 'settings':
                      //         onSettings();
                      //         break;
                      //       // FB Changed (20261228): the menu now opens the
                      //       // layout editor too. This case is new.
                      //       case 'layout':
                      //         onLayout();
                      //         break;
                      //       case 'about':
                      //         onAbout();
                      //         break;
                      //       // FB Changed (20261230): the Menu Check for updates
                      //       // item runs an update check. This case is new.
                      //       case 'check-updates':
                      //         onCheckUpdates();
                      //         break;
                      //       case 'whats-new':
                      //         onWhatsNew();
                      //         break;
                      //       // FB Changed (20261230): the Maximize window or
                      //       // Restore window item changes the normal window
                      //       // size. This case is new.
                      //       case 'maximize':
                      //         onMaximize();
                      //         break;
                      //       // FB Changed (20261230): the bottom Exit item
                      //       // closes the app. This case is new.
                      //       case 'exit':
                      //         onExit();
                      //         break;
                      //     }
                      //   },
                      //   // FB Changed (20261228): the menu order is Settings,
                      //   // Layout editor, What's new and About last. The old
                      //   // list and order are kept, commented, for history.
                      //   /*
                      //   itemBuilder: (context) => const <PopupMenuEntry<String>>[
                      //     PopupMenuItem<String>(
                      //       key: Key('top-menu-settings'),
                      //       value: 'settings',
                      //       child: Row(
                      //         children: <Widget>[
                      //           Icon(Icons.settings_outlined, size: 18),
                      //           SizedBox(width: 10),
                      //           Text('Settings'),
                      //         ],
                      //       ),
                      //     ),
                      //     PopupMenuItem<String>(
                      //       key: Key('top-menu-about'),
                      //       value: 'about',
                      //       child: Row(
                      //         children: <Widget>[
                      //           Icon(Icons.info_outline, size: 18),
                      //           SizedBox(width: 10),
                      //           Text('About'),
                      //         ],
                      //       ),
                      //     ),
                      //     PopupMenuItem<String>(
                      //       key: Key('top-menu-whats-new'),
                      //       value: 'whats-new',
                      //       child: Row(
                      //         children: <Widget>[
                      //           Icon(Icons.new_releases_outlined, size: 18),
                      //           SizedBox(width: 10),
                      //           Text("What's new"),
                      //         ],
                      //       ),
                      //     ),
                      //   ],
                      //   */
                      //   // FB Changed (20261230): the item list is not const
                      //   // now, so Maximize window can hide in full screen.
                      //   // The old line is kept, commented, for history.
                      //   // itemBuilder: (context) => const <PopupMenuEntry<String>>[
                      //   itemBuilder: (context) => <PopupMenuEntry<String>>[
                      //     PopupMenuItem<String>(
                      //       key: Key('top-menu-settings'),
                      //       value: 'settings',
                      //       child: Row(
                      //         children: <Widget>[
                      //           Icon(Icons.settings_outlined, size: 18),
                      //           SizedBox(width: 10),
                      //           Text('Settings'),
                      //         ],
                      //       ),
                      //     ),
                      //     PopupMenuItem<String>(
                      //       key: Key('top-menu-layout'),
                      //       value: 'layout',
                      //       child: Row(
                      //         children: <Widget>[
                      //           Icon(
                      //             Icons.dashboard_customize_outlined,
                      //             size: 18,
                      //           ),
                      //           SizedBox(width: 10),
                      //           Text('Layout editor'),
                      //         ],
                      //       ),
                      //     ),
                      //     // FB Changed (20261230): the Menu now lists Check
                      //     // for updates after Layout editor. This item is new.
                      //     PopupMenuItem<String>(
                      //       key: Key('top-menu-check-updates'),
                      //       value: 'check-updates',
                      //       child: Row(
                      //         children: <Widget>[
                      //           Icon(Icons.refresh, size: 18),
                      //           SizedBox(width: 10),
                      //           // FB Changed (20261230): keep the wide menu
                      //           // label inside a narrow menu. This line is new.
                      //           Flexible(
                      //             child: Text(
                      //               'Check for updates',
                      //               maxLines: 1,
                      //               overflow: TextOverflow.ellipsis,
                      //             ),
                      //           ),
                      //         ],
                      //       ),
                      //     ),
                      //     PopupMenuItem<String>(
                      //       key: Key('top-menu-whats-new'),
                      //       value: 'whats-new',
                      //       child: Row(
                      //         children: <Widget>[
                      //           Icon(Icons.new_releases_outlined, size: 18),
                      //           SizedBox(width: 10),
                      //           Text("What's new"),
                      //         ],
                      //       ),
                      //     ),
                      //     PopupMenuItem<String>(
                      //       key: Key('top-menu-about'),
                      //       value: 'about',
                      //       child: Row(
                      //         children: <Widget>[
                      //           Icon(Icons.info_outline, size: 18),
                      //           SizedBox(width: 10),
                      //           Text('About'),
                      //         ],
                      //       ),
                      //     ),
                      //     // FB Changed (20261230): a normal desktop window
                      //     // gets Maximize window or Restore window above Exit,
                      //     // so the Pi window can maximize without full screen.
                      //     // This item is new.
                      //     if (!fullScreen && WindowMode.isSupported)
                      //       PopupMenuItem<String>(
                      //         key: const Key('top-menu-maximize'),
                      //         value: 'maximize',
                      //         child: Row(
                      //           children: <Widget>[
                      //             Icon(
                      //               maximized
                      //                   ? Icons.crop_square
                      //                   : Icons.maximize,
                      //               size: 18,
                      //             ),
                      //             SizedBox(width: 10),
                      //             Text(
                      //               maximized
                      //                   ? 'Restore window'
                      //                   : 'Maximize window',
                      //             ),
                      //           ],
                      //         ),
                      //       ),
                      //     // FB Changed (20261230): Exit sits last at the
                      //     // bottom of the menu and closes the app, so a full
                      //     // screen kiosk needs no window caption X. This item
                      //     // is new.
                      //     PopupMenuItem<String>(
                      //       key: Key('top-menu-exit'),
                      //       value: 'exit',
                      //       child: Row(
                      //         children: <Widget>[
                      //           Icon(Icons.exit_to_app, size: 18),
                      //           SizedBox(width: 10),
                      //           Text('Exit'),
                      //         ],
                      //       ),
                      //     ),
                      //   ],
                      // ),
                      MenuAnchor(
                        onOpen: onMenuOpened,
                        menuChildren: <Widget>[
                          MenuItemButton(
                            key: const Key('top-menu-settings'),
                            onPressed: onSettings,
                            leadingIcon: const Icon(
                              Icons.settings_outlined,
                              size: 18,
                            ),
                            child: const Text('Settings'),
                          ),
                          MenuItemButton(
                            key: const Key('top-menu-layout'),
                            onPressed: onLayout,
                            leadingIcon: Icon(
                              Icons.dashboard_customize_outlined,
                              size: 18,
                            ),
                            child: const Text('Layout editor'),
                          ),
                          MenuItemButton(
                            key: const Key('top-menu-check-updates'),
                            onPressed: onCheckUpdates,
                            leadingIcon: const Icon(Icons.refresh, size: 18),
                            child: const Text('Check for updates'),
                          ),
                          MenuItemButton(
                            key: const Key('top-menu-whats-new'),
                            onPressed: onWhatsNew,
                            leadingIcon: const Icon(
                              Icons.new_releases_outlined,
                              size: 18,
                            ),
                            child: const Text("What's new"),
                          ),
                          MenuItemButton(
                            key: const Key('top-menu-about'),
                            onPressed: onAbout,
                            leadingIcon: const Icon(
                              Icons.info_outline,
                              size: 18,
                            ),
                            child: const Text('About'),
                          ),
                          // FB Changed (20261231): a normal window on Linux and
                          // the Raspberry Pi gets a Window size submenu with
                          // Maximize, Minimize and Restore. Windows has these
                          // controls in the window caption, so its menu does
                          // not repeat them. This submenu is new.
                          if (!fullScreen && WindowMode.showsWindowSizeMenu)
                            SubmenuButton(
                              key: const Key('top-menu-window-size'),
                              leadingIcon: const Icon(
                                Icons.aspect_ratio,
                                size: 18,
                              ),
                              menuChildren: <Widget>[
                                MenuItemButton(
                                  key: const Key('top-menu-maximize'),
                                  onPressed: maximized ? null : onMaximize,
                                  leadingIcon: const Icon(
                                    Icons.maximize,
                                    size: 18,
                                  ),
                                  child: const Text('Maximize'),
                                ),
                                MenuItemButton(
                                  key: const Key('top-menu-minimize'),
                                  onPressed: onMinimize,
                                  leadingIcon: const Icon(
                                    Icons.minimize,
                                    size: 18,
                                  ),
                                  child: const Text('Minimize'),
                                ),
                                MenuItemButton(
                                  key: const Key('top-menu-restore'),
                                  onPressed: maximized ? onRestore : null,
                                  leadingIcon: const Icon(
                                    Icons.crop_square,
                                    size: 18,
                                  ),
                                  child: const Text('Restore'),
                                ),
                              ],
                              child: const Text('Window size'),
                            ),
                          // FB Changed (20261230): Exit sits last at the
                          // bottom of the menu and closes the app, so a full
                          // screen kiosk needs no window caption X. This item
                          // is new.
                          MenuItemButton(
                            key: const Key('top-menu-exit'),
                            onPressed: onExit,
                            leadingIcon: const Icon(
                              Icons.exit_to_app,
                              size: 18,
                            ),
                            child: const Text('Exit'),
                          ),
                        ],
                        builder: (
                          BuildContext context,
                          MenuController controller,
                          Widget? child,
                        ) {
                          return IconButton(
                            key: const Key('top-menu'),
                            tooltip: 'Menu',
                            icon: const Icon(Icons.menu),
                            onPressed: () {
                              if (controller.isOpen) {
                                controller.close();
                              } else {
                                controller.open();
                              }
                            },
                          );
                        },
                      ),
                        ],
                      ),
                    ),
                      // FB Changed (20261221): close the FittedBox, the Align
                      // and the right Expanded, then the top bar Row. The old
                      // Stack closing lines are kept, commented, for history.
                      /*
                    ],
                  ),
                ),
              ],
            ),
                      */
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TopClock extends StatefulWidget {
  const _TopClock({required this.profile});

  final Profile profile;

  @override
  State<_TopClock> createState() => _TopClockState();
}

class _TopClockState extends State<_TopClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    // FB Changed (20261221): the title shows the date first and the time
    // second, on one row and at the same size. The size comes from the Title
    // clock size setting (16, 20 or 24 px). The old two-row column is kept,
    // commented, for history.
    // FB Changed (20261221): the size setting now covers 8 px to 24 px, so the
    // old range in the comment above is out of date.
    /*
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          // FB Changed (20261216): the clock at the top of the screen now
          // shows seconds, so it matches the clock tile option and ticks every
          // second. The old line is kept, commented, for history.
          // clock(now, hour12: widget.profile.hour12),
          clock(now, seconds: true, hour12: widget.profile.hour12),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
        Text(
          dateLabel(now, widget.profile.dateStyle),
          style: TextStyle(
            fontSize: 9.5,
            color: Colors.white.withValues(alpha: 0.55),
          ),
        ),
      ],
    );
    */
    final size = titleClockFontSize(widget.profile.titleClockSize);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          dateLabel(now, widget.profile.dateStyle),
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
            color: Colors.white.withValues(alpha: 0.75),
          ),
        ),
        const SizedBox(width: titleClockGap),
        Text(
          clock(now, seconds: true, hour12: widget.profile.hour12),
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _GridPage extends StatelessWidget {
  const _GridPage({
    required this.page,
    required this.grid,
    required this.controller,
  });

  final PageSpec page;
  final GridSpec grid;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cell = (width - grid.gap * (grid.columns - 1)) / grid.columns;
        // FB Changed (20261213): old lines kept for history. An empty page
        // made maxY 0 and the height negative, which asserts in debug.
        // final maxY = page.tiles.fold<int>(
        //   0,
        //   (value, tile) => tile.y + tile.h > value ? tile.y + tile.h : value,
        // );
        // final height = maxY * grid.rowHeight + (maxY - 1) * grid.gap;
        final height = pagePixelHeight(page, grid);
        // FB Changed (20261220): the page scroll view now has an always
        // visible, wide scrollbar that is easy to drag on a touch screen. The
        // old direct SingleChildScrollView is kept, commented, for history.
        // return SingleChildScrollView(
        //   child: SizedBox(
        return ScrollArea(
          builder: (context, scrollController) => SingleChildScrollView(
            controller: scrollController,
            child: SizedBox(
              height: height,
              child: Stack(
              children: [
                for (final tile in page.tiles)
                  Positioned(
                    left: tile.x * (cell + grid.gap),
                    top: tile.y * (grid.rowHeight + grid.gap),
                    width: tile.w * cell + (tile.w - 1) * grid.gap,
                    height: tile.h * grid.rowHeight + (tile.h - 1) * grid.gap,
                    // FB Changed (20261214): every tile now shows the time of
                    // the data it holds. The tile decides that time by type.
                    // FB Changed (20261215): a spacer tile draws nothing. It
                    // has no frame, title or time, only its empty grid space.
                    // child: TileFrame(
                    //   title: tile.title,
                    //   updatedAt: controller.updatedForTile(tile.type),
                    //   child: TileBuilder(tile: tile, controller: controller),
                    // ),
                    child: tile.type == 'spacer'
                        ? const SizedBox.shrink()
                        : TileFrame(
                            // FB Changed (20261228): a Tempest station tile
                            // adds its station name to the frame title, so the
                            // page shows which station the tile uses. The old
                            // line is kept, commented, for history.
                            // title: tile.title,
                            title: controller.tileDisplayTitle(tile),
                            // FB Changed (20261226): station tiles show their
                            // own runtime data time. The old line is kept,
                            // commented, for history.
                            // updatedAt: controller.updatedForTile(tile.type),
                            updatedAt: controller.updatedForSource(tile),
                            child: TileBuilder(
                              tile: tile,
                              controller: controller,
                            ),
                          ),
                  ),
              ],
            ),
          ),
          // FB Changed (20261220): closes the scroll view inside ScrollArea.
          ),
        );
      },
    );
  }
}

class _StatusStrip extends StatelessWidget {
  // FB Changed (20261220): the strip also shows the update link and opens the
  // update dialog. The old constructor line is kept, commented, for history.
  // const _StatusStrip({required this.health});
  const _StatusStrip({
    required this.health,
    this.availableUpdate,
    this.onUpdate,
    // FB Changed (20261220): the scroll bar toggle state and callback are new.
    this.scrollbarAlwaysVisible = false,
    this.onToggleScrollbar,
    // FB Changed (20261222): the footer also takes the active alerts, the
    // saved ticker switch, the clock style and the callback that opens the
    // full alert list. Empty alerts keep the old footer layout.
    this.alerts = const <WeatherAlert>[],
    // FB Changed (20261226): alerts from the layout's Alerts tiles. When this
    // is given, an empty list means no Alerts tile or no alerts, so no ticker
    // shows. Null keeps the old footer rule over alerts.
    this.locatedAlerts,
    this.hour12 = false,
    this.showAlertTicker = false,
    this.onOpenAlerts,
    // FB Changed (20261222): callbacks that hide the ticker from its close
    // button and show it again from the footer alert button.
    this.onHideTicker,
    this.onShowTicker,
    // FB Changed (20261224): the config error bar can open Settings from its
    // gear button. This parameter is new.
    this.onOpenSettings,
    // FB Changed (20261230): the Data status dialog retries a source. This
    // parameter is new.
    this.onRetrySource,
  });

  final HealthRegistry health;
  // FB Changed (20261220): the newer release, when one is known, and the
  // callback that opens the update dialog from the footer link.
  final UpdateInfo? availableUpdate;
  final VoidCallback? onUpdate;
  // FB Changed (20261220): the scroll bar toggle state and the callback from
  // the footer button.
  final bool scrollbarAlwaysVisible;
  final VoidCallback? onToggleScrollbar;
  // FB Changed (20261222): the active alerts, clock style, ticker switch and
  // dialog opener for the footer ticker.
  final List<WeatherAlert> alerts;
  // FB Changed (20261226): alerts from the layout's Alerts tiles, with their
  // location labels. Null keeps the old footer behavior.
  final List<LocatedAlert>? locatedAlerts;
  final bool hour12;
  final bool showAlertTicker;
  final VoidCallback? onOpenAlerts;
  // FB Changed (20261222): the footer ticker close and show callbacks.
  final VoidCallback? onHideTicker;
  final VoidCallback? onShowTicker;
  // FB Changed (20261224): opens Settings from the config error bar. This field
  // is new.
  final VoidCallback? onOpenSettings;
  // FB Changed (20261230): retries a failed or paused source from the Data
  // status dialog. This field is new.
  final Future<void> Function(String id)? onRetrySource;

  // FB Changed (20261228): opens the Data status dialog from a press on the
  // footer data status icon or a footer source. A dialog failure is logged and
  // shows a short message, never a crash. This method is new.
  Future<void> _openDataStatus(BuildContext context, {String? focusId}) async {
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => _DataStatusDialog(
          health: health,
          focusId: focusId,
          // FB Changed (20261230): pass the recovery actions to the dialog.
          // These lines are new.
          onOpenSettings: onOpenSettings,
          onRetrySource: onRetrySource,
        ),
      );
    } catch (error) {
      AppLog.instance.warn('Data status dialog failed: $error');
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('The Data status dialog did not open.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261230): rebuild the footer every 15 seconds, so the
    // alert ticker and the footer alert list drop an alert at its end time
    // without waiting for the next poll. The old return line is kept,
    // commented, for history.
    // return AnimatedBuilder(
    return AlertLiveClock(
      builder: (context) => AnimatedBuilder(
      animation: health,
      builder: (context, _) {
        // FB Changed (20261224): a bad local config file takes over the whole
        // footer with a red error bar, so the error is noticed on every page.
        // The old footer showed Config files only as a small health item.
        final configError = health.configError;
        if (configError != null) {
          // FB Changed (20261224): the error bar has a Settings button, so the
          // owner can see the full Source health message and config folder.
          // The old line is kept, commented, for history.
          // return _ConfigErrorBar(message: configError.message ?? '');
          return _ConfigErrorBar(
            message: configError.message ?? '',
            onOpenSettings: onOpenSettings,
          );
        }
        // FB Changed (20261224): the healthy Config files entry stays out of
        // the footer, so only real data sources show there. The old line is
        // kept, commented, for history.
        // final items = health.items;
        final items = health.items
            .where((item) => item.id != 'config')
            .toList(growable: false);
        // FB Changed (20261222): the footer keeps the data health visible
        // while the ticker is on, and shows a stale or error icon in the
        // normal footer when the internet data or the Tempest station has a
        // problem. The old footer showed neither.
        // FB Changed (20261222): the health registry now gives the bad items,
        // the worst state and the tooltip text, so the footer and other views
        // share one rule. The old local list is kept, commented, for history.
        // final badItems =
        //     items.where((item) => item.isBad).toList(growable: false);
        final badItems = health.badItems;
        final worstState = health.worstState;
        final statusSummary = health.statusSummary;
        // FB Changed (20261228): the tooltip names the press action only when
        // there is a problem to read. This line is new.
        final statusHint = badItems.isEmpty
            ? statusSummary
            : '$statusSummary. Press to show the cause.';
        // FB Changed (20261226): the ticker follows the located alerts when
        // they are given, so a layout without an Alerts tile shows no ticker.
        // The old line is kept, commented, for history.
        // final tickerActive = showAlertTicker && alerts.isNotEmpty;
        // FB Changed (20261230): count only alerts that are active at the
        // current time, so the ticker and the footer list drop an ended alert
        // on the 15 second clock. The old block is kept, commented, for
        // history.
        /*
        final hasAlerts = locatedAlerts != null
            ? locatedAlerts!.isNotEmpty
            : alerts.isNotEmpty;
        */
        final now = DateTime.now().toUtc();
        // FB Changed (20261230): use the shared active-only filter helpers, so
        // the rule has one owner. The old filter lines are kept, commented,
        // for history.
        // final activeAlerts = alerts
        //     .where((alert) => alertIsActiveAt(alert, now))
        //     .toList(growable: false);
        // final activeLocatedAlerts = locatedAlerts
        //     ?.where((entry) => alertIsActiveAt(entry.alert, now))
        //     .toList(growable: false);
        final activeAlerts = activeAlertsAt(alerts, now);
        final activeLocatedAlerts = locatedAlerts == null
            ? null
            : activeLocatedAlertsAt(locatedAlerts!, now);
        final hasAlerts = activeLocatedAlerts != null
            ? activeLocatedAlerts.isNotEmpty
            : activeAlerts.isNotEmpty;
        final tickerActive = showAlertTicker && hasAlerts;
        return Container(
          // FB Changed (20261220): taller footer for finger friendly controls.
          // The old height is kept, commented, for history.
          // height: 30,
          height: footerHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
            ),
          ),
          child: Row(
            children: [
              // FB Changed (20261220): the data age is now the first item on the
              // far left, before all the update times. The old age text that
              // sat on the right is kept, commented, for history.
              // Text(
              //   'age ${age(items.isEmpty ? null : items.first.lastSuccess)}',
              //   style: TextStyle(
              //     fontSize: 10.5,
              //     color: Colors.white.withValues(alpha: 0.5),
              //   ),
              // ),
              // FB Changed (20261222): while the ticker switch is on and
              // alerts are active, the ticker takes this space from the age
              // text up to the Click to update link. The old age and health
              // footer stays in the else branch, unchanged, for times with no
              // active alerts or with the ticker switch off.
              // FB Changed (20261222): the data status icon and the ticker
              // close button now sit beside the ticker, so data health stays
              // visible and the ticker can be closed from the footer. The old
              // branch line is kept, commented, for history.
              // if (showAlertTicker && alerts.isNotEmpty)
              if (tickerActive) ...<Widget>[
                // FB Changed (20261222): the data status icon stays in the
                // footer while the ticker is on. Green means no problems,
                // amber means stale data and red means an error. It is display
                // only now, so X is the one ticker close control and a tap on
                // the status icon never hides the ticker. The old tap-to-hide
                // button is kept, commented, for history.
                /*
                Tooltip(
                  message: onHideTicker == null
                      ? _statusSummary(items)
                      : '${_statusSummary(items)}. Press to show the data '
                          'status.',
                  child: IconButton(
                    key: const Key('footer-data-status'),
                    onPressed: onHideTicker,
                    iconSize: 18,
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 44),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      _statusIcon(_worstState(items)),
                      color: _colour(_worstState(items)),
                    ),
                  ),
                ),
                */
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  // FB Changed (20261228): a press on the status icon opens the
                  // Data status dialog with the cause of each problem while the
                  // ticker stays open behind it. The old display only block is
                  // kept, commented, for history.
                  // child: Tooltip(
                  //   key: const Key('footer-data-status'),
                  //   message: statusSummary,
                  //   child: Icon(
                  //     _statusIcon(worstState),
                  //     size: 18,
                  //     color: _colour(worstState),
                  //   ),
                  // ),
                  child: InkWell(
                    key: const Key('footer-data-status-button'),
                    onTap: () => _openDataStatus(context),
                    borderRadius: BorderRadius.circular(4),
                    // FB Changed (20261228): the icon sits in a 36 px touch
                    // target, so a finger can press it on a tablet. The old
                    // Tooltip child is kept, commented, for history.
                    /*
                    child: Tooltip(
                      key: const Key('footer-data-status'),
                      message: '$statusSummary. Press to show the cause.',
                      child: Icon(
                        _statusIcon(worstState),
                        size: 18,
                        color: _colour(worstState),
                      ),
                    ),
                    */
                    child: SizedBox(
                      width: 36,
                      height: 36,
                      child: Center(
                        child: Tooltip(
                          key: const Key('footer-data-status'),
                          message: statusHint,
                          child: Icon(
                            _statusIcon(worstState),
                            size: 18,
                            color: _colour(worstState),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: AlertTicker(
                    // FB Changed (20261230): pass only the active alerts and
                    // located alerts, so an ended alert drops on the 15 second
                    // clock. The old lines are kept, commented, for history.
                    // alerts: alerts,
                    alerts: activeAlerts,
                    // FB Changed (20261226): pass the located alerts so the
                    // ticker shows the location labels when needed.
                    // locatedAlerts: locatedAlerts,
                    locatedAlerts: activeLocatedAlerts,
                    hour12: hour12,
                    // FB Changed (20261222): the ticker also opens the details
                    // dialog for one alert, so the callback is always passed.
                    // The old line is kept, commented, for history.
                    // onOpenAll: alerts.length > 1 ? onOpenAlerts : null,
                    onOpenAll: onOpenAlerts,
                  ),
                ),
                // FB Changed (20261222): the close button hides the ticker and
                // returns to the normal footer with the data age and health
                // strip. The saved choice turns off, so the ticker stays
                // closed until the footer alert button or Settings turns it
                // on again.
                IconButton(
                  key: const Key('alert-ticker-close'),
                  onPressed: onHideTicker,
                  tooltip: 'Hide alert ticker',
                  iconSize: 18,
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.close,
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                ),
              ]
              else ...<Widget>[
              // FB Changed (20261222): in the normal footer the data status
              // icon shows at the left of the age when any source is stale or
              // in error, so a lost internet connection or an offline Tempest
              // station is visible even when the health text scrolls off
              // screen. Green adds nothing here because the health list shows
              // every source.
              if (badItems.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  // FB Changed (20261222): use the shared health registry
                  // values for the icon. The old calls are kept, commented, for
                  // history.
                  // child: Tooltip(
                  //   key: const Key('footer-data-status'),
                  //   message: _statusSummary(items),
                  //   child: Icon(
                  //     _statusIcon(_worstState(items)),
                  //     size: 18,
                  //     color: _colour(_worstState(items)),
                  //   ),
                  // ),
                  // FB Changed (20261228): a press on the status icon opens the
                  // Data status dialog with the cause of each problem. The old
                  // display only block is kept, commented, for history.
                  // child: Tooltip(
                  //   key: const Key('footer-data-status'),
                  //   message: statusSummary,
                  //   child: Icon(
                  //     _statusIcon(worstState),
                  //     size: 18,
                  //     color: _colour(worstState),
                  //   ),
                  // ),
                  child: InkWell(
                    key: const Key('footer-data-status-button'),
                    onTap: () => _openDataStatus(context),
                    borderRadius: BorderRadius.circular(4),
                    // FB Changed (20261228): the icon sits in a 36 px touch
                    // target, so a finger can press it on a tablet. The old
                    // Tooltip child is kept, commented, for history.
                    /*
                    child: Tooltip(
                      key: const Key('footer-data-status'),
                      message: '$statusSummary. Press to show the cause.',
                      child: Icon(
                        _statusIcon(worstState),
                        size: 18,
                        color: _colour(worstState),
                      ),
                    ),
                    */
                    child: SizedBox(
                      width: 36,
                      height: 36,
                      child: Center(
                        child: Tooltip(
                          key: const Key('footer-data-status'),
                          message: statusHint,
                          child: Icon(
                            _statusIcon(worstState),
                            size: 18,
                            color: _colour(worstState),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Text(
                'age ${age(items.isEmpty ? null : items.first.lastSuccess)}',
                style: TextStyle(
                  fontSize: 10.5,
                  color: Colors.white.withValues(alpha: 0.5),
                ),
              ),
              // FB Changed (20261220): clear space after the age, before the
              // first update time.
              const SizedBox(width: footerAgeHealthGap),
              // FB Changed (20261220): the health items scroll sideways in the
              // free space, so the update link and the scroll bar button stay
              // on screen on a narrow 760 px Pi window. The old unrolled items
              // and Spacer are kept, commented, for history.
              /*
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Row(
                    children: [
                      Icon(
                        _icon(item.state),
                        size: 11,
                        color: _colour(item.state),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${item.label} ${_stateLabel(item)}',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ),
                ),
              const Spacer(),
              */
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (final item in items)
                        Padding(
                          padding: const EdgeInsets.only(right: 14),
                          // FB Changed (20261228): a press on a footer health
                          // item opens the Data status dialog at that source,
                          // with its cause and last good data. The old display
                          // only row is kept, commented, for history.
                          // child: Row(
                          //   children: <Widget>[
                          //     Icon(
                          //       _icon(item.state),
                          //       size: 11,
                          //       color: _colour(item.state),
                          //     ),
                          //     const SizedBox(width: 4),
                          //     Text(
                          //       '${item.label} ${_stateLabel(item)}',
                          //       style: TextStyle(
                          //         fontSize: 10.5,
                          //         color: Colors.white
                          //             .withValues(alpha: 0.65),
                          //       ),
                          //     ),
                          //   ],
                          // ),
                          child: InkWell(
                            key: Key('footer-health-${item.id}'),
                            onTap: () => _openDataStatus(
                              context,
                              focusId: item.id,
                            ),
                            borderRadius: BorderRadius.circular(4),
                            // FB Changed (20261228): the row is 40 px tall so a
                            // finger can press it on a tablet. The old padding
                            // block is kept, commented, for history.
                            /*
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 6,
                              ),
                              child: Row(
                                children: <Widget>[
                                  Icon(
                                    _icon(item.state),
                                    size: 11,
                                    color: _colour(item.state),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${item.label} ${_stateLabel(item)}',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: Colors.white.withValues(
                                        alpha: 0.65,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            */
                            child: SizedBox(
                              height: 40,
                              child: Row(
                                children: <Widget>[
                                  Icon(
                                    _icon(item.state),
                                    size: 11,
                                    color: _colour(item.state),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${item.label} ${_stateLabel(item)}',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: Colors.white.withValues(
                                        alpha: 0.65,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              // FB Changed (20261222): when the ticker is off but alerts are
              // active, a small alert button in the footer turns the ticker
              // back on. The old footer had no such button.
              // FB Changed (20261222): the footer alert button shows only
              // after X closed the ticker in this session. With the Settings
              // switch off, onShowTicker is null and the footer has no alert
              // button. The old condition is kept, commented, for history.
              // if (alerts.isNotEmpty)
              // FB Changed (20261226): the alert button follows the same
              // located alert rule as the ticker. The old condition is kept,
              // commented, for history.
              // if (alerts.isNotEmpty && onShowTicker != null)
              if (hasAlerts && onShowTicker != null)
                IconButton(
                  key: const Key('footer-show-ticker'),
                  onPressed: onShowTicker,
                  tooltip: 'Show alert ticker',
                  iconSize: 20,
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  padding: EdgeInsets.zero,
                  icon: const Icon(
                    Icons.warning_amber_rounded,
                    color: alertWatchColor,
                  ),
                ),
              // FB Changed (20261222): closes the footer else branch above.
              ],
              // FB Changed (20261220): the update link sits next to the scroll
              // bar button, with a 44 px tap target for touch screens. The old
              // link and its gap to the age are kept, commented, for history.
              /*
              if (availableUpdate != null) ...<Widget>[
                InkWell(
                  key: const Key('footer-update-link'),
                  onTap: onUpdate,
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(
                      'Click to update',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: updateNoticeYellow,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: footerUpdateAgeGap),
              ],
              */
              if (availableUpdate != null) ...<Widget>[
                SizedBox(
                  height: 44,
                  child: InkWell(
                    key: const Key('footer-update-link'),
                    onTap: onUpdate,
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Center(
                        child: Text(
                          'Click to update',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: updateNoticeYellow,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // FB Changed (20261220): plenty of space between the touch
                // targets on each side of the scroll bar button.
                const SizedBox(width: footerUpdateToggleGap),
              ],
              // FB Changed (20261220): the show/hide scroll bar button sits in
              // the bottom right corner. Its 48 px tap target works with a
              // finger, and the icon turns yellow when the static bar is on.
              IconButton(
                key: const Key('footer-scrollbar-toggle'),
                onPressed: onToggleScrollbar,
                tooltip: scrollbarAlwaysVisible
                    ? 'Use dynamic scroll bar'
                    : 'Always show scroll bar',
                iconSize: 24,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.view_sidebar_outlined,
                  color: scrollbarAlwaysVisible
                      ? updateNoticeYellow
                      : Colors.white.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        );
      },
    ),
    );
  }

  // FB Changed (20261222): the worst state rule moved to HealthRegistry, so
  // the footer and other views share it. The old helper is kept, commented,
  // for history.
  /*
  static HealthState _worstState(List<SourceHealth> items) {
    var worst = HealthState.ok;
    for (final item in items) {
      if (item.state == HealthState.error) {
        return HealthState.error;
      }
      if (item.state == HealthState.stale) {
        worst = HealthState.stale;
      }
    }
    return worst;
  }
  */

  // FB Changed (20261222): the icon for the footer data status. Red error and
  // amber stale match the source icons; a green check means no problems.
  static IconData _statusIcon(HealthState state) {
    switch (state) {
      case HealthState.error:
        return Icons.error_outline;
      case HealthState.stale:
        return Icons.schedule;
      case HealthState.ok:
      case HealthState.disabled:
      case HealthState.unknown:
        return Icons.check_circle_outline;
    }
  }

  // FB Changed (20261222): the tooltip text rule moved to HealthRegistry. The
  // old helper is kept, commented, for history.
  /*
  static String _statusSummary(List<SourceHealth> items) {
    final bad = items.where((item) => item.isBad).toList(growable: false);
    if (bad.isEmpty) {
      return 'Data status: no problems';
    }
    final parts = bad.take(4).map(
          (item) => '${item.label} ${_stateLabel(item)}',
        );
    final extra = bad.length > 4 ? ' and ${bad.length - 4} more' : '';
    return 'Data status: ${parts.join(', ')}$extra';
  }
  */

  static IconData _icon(HealthState state) {
    switch (state) {
      case HealthState.ok:
        return Icons.circle;
      case HealthState.stale:
        return Icons.schedule;
      case HealthState.error:
        return Icons.error_outline;
      case HealthState.disabled:
        return Icons.block;
      case HealthState.unknown:
        return Icons.help_outline;
    }
  }

  static Color _colour(HealthState state) {
    switch (state) {
      case HealthState.ok:
        return const Color(0xFF58D68D);
      case HealthState.stale:
        return const Color(0xFFFFB347);
      case HealthState.error:
        return const Color(0xFFFF5A5A);
      case HealthState.disabled:
        return const Color(0xFF8AA4BD);
      case HealthState.unknown:
        return const Color(0xFF8AA4BD);
    }
  }

  static String _stateLabel(SourceHealth item) {
    switch (item.state) {
      case HealthState.ok:
        return age(item.lastSuccess);
      case HealthState.stale:
        return 'stale';
      case HealthState.error:
        return 'error';
      case HealthState.disabled:
        return 'off';
      case HealthState.unknown:
        return 'waiting';
    }
  }
}

// FB Changed (20261228): created this dialog. A press on the footer data
// status icon or on a footer source opens it. It lists the cause of each
// error, stale and no data state, with the last good data time, and updates
// while it stays open.
class _DataStatusDialog extends StatelessWidget {
  // FB Changed (20261230): the dialog also takes recovery actions. The old
  // constructor line is kept, commented, for history.
  // const _DataStatusDialog({required this.health, this.focusId});
  const _DataStatusDialog({
    required this.health,
    this.focusId,
    this.onOpenSettings,
    this.onRetrySource,
  });

  final HealthRegistry health;
  final String? focusId;
  // FB Changed (20261230): actions that retry a source or open Settings. These
  // fields are new.
  final VoidCallback? onOpenSettings;
  final Future<void> Function(String id)? onRetrySource;

  // FB Changed (20261230): the state name now comes from the shared Data status
  // text helper, so the dialog and the copied report use the same words. The old
  // method is kept, commented, for history.
  /*
  static String _stateName(HealthState state) {
    switch (state) {
      case HealthState.error:
        return 'Error';
      case HealthState.stale:
        return 'Stale';
      case HealthState.disabled:
        return 'Off';
      case HealthState.unknown:
        return 'Waiting';
      case HealthState.ok:
        return 'OK';
    }
  }
  */

  static String _causeText(SourceHealth item) {
    final message = item.message?.trim() ?? '';
    if (message.isNotEmpty) {
      return message;
    }
    switch (item.state) {
      case HealthState.error:
        return 'No cause text was saved. Check the log file for the details.';
      case HealthState.stale:
        return 'No new data arrived in the time this source allows.';
      case HealthState.disabled:
        return 'This source is off, or it has no feed for this place.';
      case HealthState.unknown:
        return 'Waiting for the first data.';
      case HealthState.ok:
        return 'Working.';
    }
  }

  // FB Changed (20261228): the old focus helper is no longer used; the
  // selected source now has its own section at the top of the dialog. It is
  // kept, commented, for history.
  /*
  // FB Changed (20261228): the old focus helper is no longer used; the
  // selected source now has its own section at the top of the dialog. It is
  // kept, commented, for history.
  /*
  static List<SourceHealth> _focusedFirst(
    Iterable<SourceHealth> source,
    String? focusId,
  ) {
    final list = source.toList();
    if (focusId == null) {
      return list;
    }
    final index = list.indexWhere((item) => item.id == focusId);
    if (index <= 0) {
      return list;
    }
    final first = list.removeAt(index);
    list.insert(0, first);
    return list;
  }
  */
  */

  // FB Changed (20261230): each row gets its recovery actions, and the
  // actions close the dialog before they run. The old section helper is kept,
  // commented, for history.
  // List<Widget> _section(String title, List<SourceHealth> items) {
  List<Widget> _section(
    BuildContext context,
    String title,
    List<SourceHealth> items,
  ) {
    return <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: Colors.white.withValues(alpha: 0.55),
          ),
        ),
      ),
      for (final item in items)
        // FB Changed (20261230): the old call line is kept, commented, for
        // history.
        // _DataStatusRow(item: item, focused: item.id == focusId),
        _DataStatusRow(
          item: item,
          focused: item.id == focusId,
          // FB Changed (20261230): the row buttons call these actions. These
          // lines are new.
          onRetry: onRetrySource == null
              ? null
              : () => _retrySource(context, item.id),
          onOpenSettings: onOpenSettings == null
              ? null
              : () => _openSettingsFromDialog(context),
        ),
    ];
  }

  // FB Changed (20261230): runs a source retry and shows a short result
  // message. A failure never escapes the dialog. This method is new.
  Future<void> _retrySource(BuildContext context, String id) async {
    final retry = onRetrySource;
    if (retry == null) {
      return;
    }
    try {
      await retry(id);
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Retry requested.')),
        );
      }
    } catch (error) {
      AppLog.instance.warn('Data source retry failed: $error');
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('The retry did not start.')),
        );
      }
    }
  }

  // FB Changed (20261230): closes the dialog and opens Settings for token and
  // key errors. A failure shows a short message. This method is new.
  void _openSettingsFromDialog(BuildContext context) {
    try {
      Navigator.of(context).pop();
      onOpenSettings?.call();
    } catch (error) {
      AppLog.instance.warn('Open Settings from Data status failed: $error');
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Settings did not open.')),
        );
      }
    }
  }

  // FB Changed (20261230): copies the masked Data status summary and the log
  // tail to the clipboard. A failure shows a short message. This method is
  // new.
  Future<void> _copyStatus(BuildContext context) async {
    try {
      final buffer = StringBuffer(health.dataStatusReportText());
      final lines = await AppLog.instance.recentLines(
        maxLines: 50,
        maxBytes: 8 * 1024,
      );
      if (lines.isNotEmpty) {
        buffer
          ..writeln()
          ..writeln('Log tail:')
          ..write(lines.join('\n'));
      }
      final text = AppLog.instance.mask(buffer.toString());
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Data status copied.')),
        );
      }
    } catch (error) {
      AppLog.instance.warn('Copy Data status failed: $error');
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Data status was not copied.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261230): a one second timer rebuilds the dialog while it
    // stays open, so age text and exact times stay live. The old direct return
    // is kept, commented, for history.
    // return AnimatedBuilder(
    return _DataStatusLive(
      builder: (context) => AnimatedBuilder(
      animation: health,
      builder: (context, _) {
        final items = health.items
            .where((item) => item.id != 'config')
            .toList(growable: false);
        // FB Changed (20261228): the selected source now shows in its own
        // section at the top, so a tapped no data or working item is visible
        // even when the Problems list is long. The old group only focus order
        // is kept, commented, for history.
        // final bad = _focusedFirst(
        //   items.where((item) => item.isBad),
        //   focusId,
        // );
        // final idle = _focusedFirst(
        //   items.where(
        //     (item) => !item.isBad && item.state != HealthState.ok,
        //   ),
        //   focusId,
        // );
        // final ok = _focusedFirst(
        //   items.where((item) => item.state == HealthState.ok),
        //   focusId,
        // );
        final selected = focusId == null
            ? const <SourceHealth>[]
            : items
                  .where((item) => item.id == focusId)
                  .toList(growable: false);
        bool notSelected(SourceHealth item) =>
            focusId == null || item.id != focusId;
        final bad = items
            .where((item) => item.isBad && notSelected(item))
            .toList(growable: false);
        final idle = items
            .where(
              (item) =>
                  !item.isBad &&
                  item.state != HealthState.ok &&
                  notSelected(item),
            )
            .toList(growable: false);
        final ok = items
            .where((item) => item.state == HealthState.ok && notSelected(item))
            .toList(growable: false);
        final worst = health.worstState;
        final hasProblem =
            worst == HealthState.error || worst == HealthState.stale;
        // FB Changed (20261230): the summary line now comes from the shared Data
        // status text helper. The old lines are kept, commented, for history.
        // final problemCount = items.where((item) => item.isBad).length;
        // final summary = problemCount == 0
        //     ? 'No problems. Every data source is current.'
        //     : '$problemCount '
        //           '${problemCount == 1 ? 'source needs' : 'sources need'} '
        //           'attention.';
        final summary = HealthRegistry.dataStatusSummaryText(items);
        return Dialog(
          key: const Key('data-status-dialog'),
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640, maxHeight: 640),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        hasProblem
                            ? _StatusStrip._statusIcon(worst)
                            : Icons.info_outline,
                        size: 22,
                        color: _StatusStrip._colour(worst),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text(
                              'Data status',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              summary,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.white.withValues(alpha: 0.65),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // FB Changed (20261230): the header has a masked Copy
                      // status action. This button is new.
                      IconButton(
                        key: const Key('data-status-copy'),
                        onPressed: () => _copyStatus(context),
                        tooltip: 'Copy status',
                        icon: const Icon(Icons.copy_rounded),
                      ),
                      IconButton(
                        key: const Key('data-status-close'),
                        onPressed: () => Navigator.of(context).pop(),
                        tooltip: 'Close',
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Flexible(
                  child: items.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text('No data sources are listed yet.'),
                        )
                      : SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              // FB Changed (20261228): the tapped source comes
                              // first, so it is on screen without scrolling.
                              // FB Changed (20261230): the old section calls
                              // are kept, commented, for history.
                              // if (selected.isNotEmpty)
                              //   ..._section('Selected source', selected),
                              // if (bad.isNotEmpty)
                              //   ..._section('Problems', bad),
                              // if (idle.isNotEmpty)
                              //   ..._section('No data or off', idle),
                              // if (ok.isNotEmpty) ..._section('Working', ok),
                              // FB Changed (20261230): every section call now
                              // passes the context and header. These lines are
                              // new.
                              if (selected.isNotEmpty)
                                ..._section(context, 'Selected source', selected),
                              if (bad.isNotEmpty)
                                ..._section(context, 'Problems', bad),
                              if (idle.isNotEmpty)
                                ..._section(context, 'No data or off', idle),
                              if (ok.isNotEmpty)
                                ..._section(context, 'Working', ok),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
      ),
    );
  }
}

// FB Changed (20261230): rebuilds the Data status dialog every second while it
// stays open, so the age text and exact local times stay live. The timer is
// cancelled when the dialog closes. This widget is new.
class _DataStatusLive extends StatefulWidget {
  const _DataStatusLive({required this.builder});

  final WidgetBuilder builder;

  @override
  State<_DataStatusLive> createState() => _DataStatusLiveState();
}

class _DataStatusLiveState extends State<_DataStatusLive> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    try {
      return widget.builder(context);
    } catch (error) {
      AppLog.instance.warn('Data status rebuild failed: $error');
      return const SizedBox.shrink();
    }
  }
}

// FB Changed (20261228): one source row in the Data status dialog. It shows the
// state, the cause text and, for a problem, the last good data time.
class _DataStatusRow extends StatelessWidget {
  // FB Changed (20261230): the row has recovery action callbacks. The old
  // constructor line is kept, commented, for history.
  // const _DataStatusRow({required this.item, required this.focused});
  const _DataStatusRow({
    required this.item,
    required this.focused,
    this.onRetry,
    this.onOpenSettings,
  });

  final SourceHealth item;
  final bool focused;
  // FB Changed (20261230): row recovery actions. These fields are new.
  final VoidCallback? onRetry;
  final VoidCallback? onOpenSettings;

  // FB Changed (20261230): true when the cause looks like a token, key or
  // permission problem, so Open Settings is offered. This helper is new.
  static bool _needsSettings(SourceHealth item) {
    final text = '${item.id} ${item.message ?? ''}'.toLowerCase();
    return RegExp(
      r'(token|api[\s_-]?key|401|403|unauthorized|forbidden|credential)',
    ).hasMatch(text);
  }

  // FB Changed (20261230): true for a source whose recovery action is a
  // WebSocket reconnect. This helper is new.
  static bool _isSocketSource(SourceHealth item) {
    return item.liveSocketPhase != null ||
        item.id == 'weatherflow' ||
        item.id.startsWith('weatherflow:') ||
        item.id.startsWith('lightning');
  }

  // FB Changed (20261230): the live WebSocket and last live text now come from
  // the shared Data status text helpers in HealthRegistry, so the dialog and the
  // copied report use the same words. The old methods are kept, commented, for
  // history.
  /*
  // FB Changed (20261228): the plain name of the live WebSocket phase shown in
  // the Data status row. This method is new.
  static String _socketPhaseLabel(LiveSocketPhase phase) {
    switch (phase) {
      case LiveSocketPhase.stopped:
        return 'Off';
      case LiveSocketPhase.connecting:
        return 'Connecting';
      case LiveSocketPhase.live:
        return 'Live';
      case LiveSocketPhase.reconnecting:
        return 'Reconnecting';
      case LiveSocketPhase.rejected:
        return 'Rejected';
    }
  }

  // FB Changed (20261228): the live WebSocket line for the Data status row. It
  // shows the phase, the retry attempt count and the next retry clock time.
  // This method is new.
  static String _socketSummary(SourceHealth item) {
    final phase = item.liveSocketPhase;
    final label = phase == null ? 'Unknown' : _socketPhaseLabel(phase);
    final nextRetry = item.liveSocketNextRetry;
    final nextText = nextRetry == null
        ? 'none'
        : clock(nextRetry, seconds: true);
    return 'Live WebSocket: $label · Attempt ${item.liveSocketAttempt} · '
        'Next retry: $nextText';
  }

  // FB Changed (20261228): the last live time line for the Data status row.
  // This method is new.
  static String _lastLiveText(SourceHealth item) {
    final lastLive = item.liveSocketLastLive;
    if (lastLive == null) {
      return 'Last live: none yet';
    }
    return 'Last live: ${clock(lastLive, seconds: true)} (${age(lastLive)})';
  }
  */

  @override
  Widget build(BuildContext context) {
    final colour = _StatusStrip._colour(item.state);
    final cause = _DataStatusDialog._causeText(item);
    // FB Changed (20261230): retry progress, pause end and last retry text come
    // from the shared Data status helpers. These lines are new.
    final retryText = HealthRegistry.dataStatusRetryText(item);
    final lastRetryText = HealthRegistry.dataStatusLastRetryText(item);
    final lastSuccess = item.lastSuccess;
    // FB Changed (20261230): the last good text now comes from the shared Data
    // status text helper. This line is new.
    final lastGood = HealthRegistry.dataStatusLastGood(item);
    final showLastGood =
        item.state == HealthState.error || item.state == HealthState.stale;
    // FB Changed (20261228): the live WebSocket details show when this source
    // has a socket row. This line is new.
    final socketPhase = item.liveSocketPhase;
    // FB Changed (20261230): the recovery button tests share one flag and the
    // settings check runs once. These lines are new.
    final needsSettings = _needsSettings(item);
    final canRetry =
        item.isBad ||
        socketPhase == LiveSocketPhase.reconnecting ||
        socketPhase == LiveSocketPhase.rejected;
    return Container(
      key: Key('data-status-item-${item.id}'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: focused
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: focused
              ? colour.withValues(alpha: 0.6)
              : Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              _StatusStrip._icon(item.state),
              size: 15,
              color: colour,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        item.label,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      // FB Changed (20261230): the state name now comes from the
                      // shared Data status text helper. The old line is kept,
                      // commented, for history.
                      // _DataStatusDialog._stateName(item.state),
                      HealthRegistry.dataStatusStateLabel(item.state),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: colour,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      age(lastSuccess),
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  cause,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.82),
                  ),
                ),
                // FB Changed (20261230): the retry status moved below the row
                // buttons, so the buttons stay in place and on screen. The old
                // position is kept, commented, for history.
                /*
                if (retryText != null) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(
                    retryText,
                    key: Key('data-status-retry-state-${item.id}'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                  ),
                ],
                if (lastRetryText != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    lastRetryText,
                    key: Key('data-status-last-retry-${item.id}'),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.6),
                    ),
                  ),
                ],
                */
                if (showLastGood) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(
                    // FB Changed (20261230): the last good age text now comes from
                    // the shared Data status text helper. The old lines are kept,
                    // commented, for history.
                    // lastSuccess == null
                    //     ? 'Last good data: none yet'
                    //     : 'Last good data: ${age(lastSuccess)}',
                    'Last good data: ${lastGood.ageText}',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ),
                  // FB Changed (20261230): show the exact local last good time
                  // next to its age. This line is new.
                  // FB Changed (20261230): the condition and clock text now come
                  // from the shared Data status text helper. The old lines are
                  // kept, commented, for history.
                  // if (lastSuccess != null)
                  //   Text(
                  //     'Last good at: ${clock(lastSuccess, seconds: true)}',
                  if (lastGood.clockText != null)
                    Text(
                      'Last good at: ${lastGood.clockText}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.55),
                      ),
                    ),
                ],
                // FB Changed (20261230): add recovery buttons for failed or
                // paused sources and for token errors. This block is new.
                // FB Changed (20261230): the condition now uses the shared
                // canRetry and needsSettings flags. The old lines are kept,
                // commented, for history.
                // if ((item.isBad ||
                //         socketPhase == LiveSocketPhase.reconnecting ||
                //         socketPhase == LiveSocketPhase.rejected ||
                //         _needsSettings(item)) &&
                //     (onRetry != null ||
                //         (onOpenSettings != null && _needsSettings(item))))
                if ((canRetry || needsSettings) &&
                    (onRetry != null ||
                        (onOpenSettings != null && needsSettings)))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: <Widget>[
                        // FB Changed (20261230): the retry button uses the
                        // shared canRetry flag. The old lines are kept,
                        // commented, for history.
                        // if (onRetry != null &&
                        //     (item.isBad ||
                        //         socketPhase == LiveSocketPhase.reconnecting ||
                        //         socketPhase == LiveSocketPhase.rejected))
                        if (onRetry != null && canRetry)
                          OutlinedButton(
                            key: Key('data-status-retry-${item.id}'),
                            onPressed: onRetry,
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: const Size(0, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(fontSize: 11.5),
                            ),
                            child: Text(
                              _isSocketSource(item)
                                  ? 'Reconnect'
                                  : 'Retry now',
                            ),
                          ),
                        // FB Changed (20261230): the settings button uses the
                        // shared needsSettings flag. The old line is kept,
                        // commented, for history.
                        // if (onOpenSettings != null && _needsSettings(item))
                        if (onOpenSettings != null && needsSettings)
                          OutlinedButton(
                            key: Key('data-status-settings-${item.id}'),
                            onPressed: onOpenSettings,
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: const Size(0, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(fontSize: 11.5),
                            ),
                            child: const Text('Open Settings'),
                          ),
                      ],
                    ),
                  ),
                // FB Changed (20261230): retry progress, the REST pause end and
                // the last retry result show below the row buttons. One line
                // shows at a time, so the row stays compact. These lines are new.
                if (retryText != null) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    retryText,
                    key: Key('data-status-retry-state-${item.id}'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                  ),
                ] else if (lastRetryText != null) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    lastRetryText,
                    key: Key('data-status-last-retry-${item.id}'),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.6),
                    ),
                  ),
                ],
                // FB Changed (20261228): the live WebSocket details show in the
                // Data status row: phase, attempt count, next retry time and
                // last live time. This block is new.
                if (socketPhase != null) ...<Widget>[
                  const SizedBox(height: 5),
                  Container(
                    key: Key('data-status-socket-${item.id}'),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          // FB Changed (20261230): the live WebSocket line now
                          // comes from the shared Data status text helper. The old
                          // line is kept, commented, for history.
                          // _socketSummary(item),
                          HealthRegistry.dataStatusSocketText(item),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.82),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          // FB Changed (20261230): the last live line now comes from
                          // the shared Data status text helper. The old line is kept,
                          // commented, for history.
                          // _lastLiveText(item),
                          HealthRegistry.dataStatusLastLiveText(item),
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// FB Changed (20261224): created this widget. It takes the whole footer while
// a local config file is bad, so the error is hard to miss. The red bar shows
// the file name and reason; the next good config reload removes it.
class _ConfigErrorBar extends StatelessWidget {
  // FB Changed (20261224): the bar can open Settings from its gear button. The
  // old constructor is kept, commented, for history.
  // const _ConfigErrorBar({required this.message});
  const _ConfigErrorBar({required this.message, this.onOpenSettings});

  final String message;
  // FB Changed (20261224): opens Settings from the config error bar. This field
  // is new.
  final VoidCallback? onOpenSettings;

  // FB Changed (20261228): opens a dialog with the full config file error when
  // the bar is pressed. The gear button still opens Settings. A dialog failure
  // is logged and shows a short message. This method is new.
  Future<void> _showConfigError(BuildContext context, String text) async {
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => Dialog(
          key: const Key('config-error-dialog'),
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.error_outline,
                        size: 22,
                        color: Color(0xFFFF5A5A),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Config file error',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('config-error-close'),
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        tooltip: 'Close',
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                    child: Text(
                      text,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (error) {
      AppLog.instance.warn('Config error dialog failed: $error');
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('The config error dialog did not open.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = message.trim().isEmpty ? 'A config file is wrong.' : message;
    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Config file error. $text',
      excludeSemantics: true,
      // FB Changed (20261228): a press on the error bar opens the cause dialog.
      // The old Container child is kept, commented, for history.
      // child: Container(
      child: InkWell(
        key: const Key('footer-config-error-button'),
        onTap: () => _showConfigError(context, text),
        child: Container(
        key: const Key('footer-config-error'),
        width: double.infinity,
        // FB Changed (20261224): the error bar keeps the normal footer height,
        // so it replaces the footer without moving the dashboard tiles. The old
        // minimum height line is kept, commented, for history.
        // constraints: const BoxConstraints(minHeight: footerHeight),
        height: footerHeight,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: const BoxDecoration(
          color: Color(0xFF8C1D18),
          border: Border(
            top: BorderSide(color: Color(0xFFFF5A5A), width: 1.5),
          ),
        ),
        child: Row(
          children: <Widget>[
            const Icon(
              Icons.error_outline,
              size: 20,
              color: Colors.white,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Tooltip(
                message: text,
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            // FB Changed (20261224): the gear button opens Settings, where the
            // full Source health message and Config folder path show. This
            // button is new.
            if (onOpenSettings != null)
              IconButton(
                key: const Key('footer-config-error-open'),
                onPressed: onOpenSettings,
                tooltip: 'Open Settings',
                iconSize: 20,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.settings, color: Colors.white),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class _SetupBanner extends StatelessWidget {
  const _SetupBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFB347).withValues(alpha: 0.12),
        border: Border.all(color: const Color(0xFFFFB347).withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        message,
        style: const TextStyle(color: Color(0xFFFFD08A), fontSize: 12.5),
      ),
    );
  }
}

class _ConfigError extends StatelessWidget {
  const _ConfigError({required this.onSettings});

  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.description_outlined, size: 40),
            const SizedBox(height: 12),
            const Text('No layout or theme loaded.'),
            const SizedBox(height: 12),
            FilledButton(onPressed: onSettings, child: const Text('Open settings')),
          ],
        ),
      ),
    );
  }
}
