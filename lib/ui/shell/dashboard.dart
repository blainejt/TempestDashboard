// Tempest Console
// FB Changed (20261212): created this file. It draws pages and tiles from the
// loaded layout, with a status strip that shows source health. A tile that
// fails shows a readable panel, never a red screen.

import 'dart:async';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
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
import '../../data/update/update_client.dart';
import '../../state/app_controller.dart';
import '../../state/providers.dart';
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

  // FB Changed (20261220): listen for full screen events and read the current
  // mode, so the button starts with the right icon. A failed plugin call is
  // caught by WindowMode and does not stop the dashboard.
  @override
  void initState() {
    super.initState();
    if (WindowMode.isSupported) {
      windowManager.addListener(this);
    }
    _loadFullScreen();
  }

  @override
  void dispose() {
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
        await ref.read(appControllerProvider).updateProfile(fullScreen: next);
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

  // FB Changed (20261220): keep the button icon and the saved choice in step
  // when the window enters or leaves full screen from another control. The
  // old callback lines are kept, commented, for history.
  @override
  void onWindowEnterFullScreen() {
    // if (mounted && !_fullScreen) {
    //   setState(() => _fullScreen = true);
    // }
    _externalFullScreenChange(true);
  }

  @override
  void onWindowLeaveFullScreen() {
    // if (mounted && _fullScreen) {
    //   setState(() => _fullScreen = false);
    // }
    _externalFullScreenChange(false);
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
      await ref.read(appControllerProvider).updateProfile(
            fullScreen: fullScreen,
          );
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
    return Scaffold(
      backgroundColor: theme.background,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              // FB Changed (20261215): with no station name the caption shows
              // the app name, Tempest Dashboard. The old text is kept,
              // commented, for history.
              // ? 'Tempest Console'
              station: controller.profile.stationName.isEmpty
                  ? appName
                  : controller.profile.stationName,
              profile: controller.profile,
              pages: pages,
              page: _page,
              onPage: (index) => setState(() => _page = index),
              onSettings: _openSettings,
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
              availableUpdate: controller.availableUpdate,
              onUpdate: _openUpdateDialog,
              scrollbarAlwaysVisible: controller.profile.alwaysShowScrollbar,
              onToggleScrollbar: _toggleScrollbar,
            ),
          ],
        ),
      ),
    );
  }

  void _openSettings() {
    SettingsScope.maybeOf(context)?.openSettings();
  }

  // FB Changed (20261213): the owner can open the layout editor from the top
  // bar instead of hunting through Settings.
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
  const _TopBar({
    required this.station,
    required this.profile,
    required this.pages,
    required this.page,
    required this.onPage,
    required this.onSettings,
    required this.onLayout,
    required this.fullScreen,
    required this.onFullScreen,
  });

  final String station;
  final Profile profile;
  final List<PageSpec> pages;
  final int page;
  final ValueChanged<int> onPage;
  final VoidCallback onSettings;
  final VoidCallback onLayout;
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
                      IconButton(
                        onPressed: onLayout,
                        icon: const Icon(Icons.dashboard_customize_outlined),
                        tooltip: 'Edit layout',
                      ),
                      IconButton(
                        onPressed: onSettings,
                        icon: const Icon(Icons.settings_outlined),
                        tooltip: 'Settings',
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
                            title: tile.title,
                            updatedAt: controller.updatedForTile(tile.type),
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: health,
      builder: (context, _) {
        final items = health.items;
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
                                  color: Colors.white
                                      .withValues(alpha: 0.65),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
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
    );
  }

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
