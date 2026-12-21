// Tempest Dashboard
// FB Changed (20261220): created this file. It holds the shared helpers that
// make scrolling easy on a touch screen. ScrollArea uses the normal dynamic
// scroll bar by default, which shows while scrolling and fades away. With the
// static setting on, it uses a wide scrollbar that stays visible and sits in
// its own strip beside the content. AppScrollBehavior lets a drag on the
// content scroll even when a touch screen reports its touches as a mouse,
// which some Raspberry Pi touch screens do.

// FB Changed (20261220): the scroll behavior needs PointerDeviceKind and
// defaultTargetPlatform.
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// FB Changed (20261220): the width of the app scrollbar in pixels. The
/// desktop default is narrow; a wider bar is easier to hold with a finger.
const double appScrollbarThickness = 16.0;

/// FB Changed (20261220): the rounded ends of the scrollbar thumb.
const Radius appScrollbarRadius = Radius.circular(appScrollbarThickness / 2);

/// FB Changed (20261220): the app scroll behavior. On Linux it also scrolls
/// when the pointer is reported as a mouse, because some Pi touch screens
/// report a finger as a mouse and the default then ignores the drag. Windows
/// keeps its default drag devices. Every other scroll behavior stays as the
/// Material default.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices {
    final devices = <PointerDeviceKind>{...super.dragDevices};
    if (defaultTargetPlatform == TargetPlatform.linux) {
      devices.add(PointerDeviceKind.mouse);
    }
    return devices;
  }

  // FB Changed (20261220): the old buildScrollbar override is kept,
  // commented, for history. It removed the automatic desktop bar for every
  // scroll view in the app. ScrollArea now hides that bar only around its own
  // scroll view with _ScrollAreaBehavior, so other lists keep their bar.
  // @override
  // Widget buildScrollbar(
  //   BuildContext context,
  //   Widget child,
  //   ScrollableDetails details,
  // ) {
  //   return child;
  // }
}

/// FB Changed (20261220): the scroll behavior used only inside [ScrollArea].
/// It keeps the Linux mouse drag from AppScrollBehavior and stops the
/// automatic thin desktop scrollbar, so only the wide ScrollArea bar shows.
class _ScrollAreaBehavior extends AppScrollBehavior {
  const _ScrollAreaBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

/// FB Changed (20261220): shares the saved scroll bar choice with every
/// ScrollArea, including scroll areas inside dialogs and the help window.
/// Without this scope, or when false, ScrollArea uses the dynamic bar.
class ScrollAreaScope extends InheritedWidget {
  const ScrollAreaScope({
    super.key,
    required this.alwaysVisible,
    required super.child,
  });

  final bool alwaysVisible;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ScrollAreaScope>()
          ?.alwaysVisible ??
      false;

  @override
  bool updateShouldNotify(ScrollAreaScope oldWidget) =>
      oldWidget.alwaysVisible != alwaysVisible;
}

/// FB Changed (20261220): a scroll view whose bar can be dynamic or static.
/// [alwaysVisible] true keeps the wide bar visible beside the content;
/// false or null uses the scope value, then the dynamic platform bar.
/// [builder] gets the controller that the scroll view and its bar share.
class ScrollArea extends StatefulWidget {
  // FB Changed (20261220): the optional alwaysVisible choice is new. The old
  // constructor line is kept, commented, for history.
  // const ScrollArea({super.key, required this.builder});
  const ScrollArea({super.key, required this.builder, this.alwaysVisible});

  final Widget Function(BuildContext context, ScrollController controller)
      builder;

  /// FB Changed (20261220): true keeps the static wide bar. Null follows the
  /// nearest ScrollAreaScope; without a scope it uses the dynamic bar.
  final bool? alwaysVisible;

  @override
  State<ScrollArea> createState() => _ScrollAreaState();
}

class _ScrollAreaState extends State<ScrollArea> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261220): the old build always showed the wide static bar.
    // It is kept, commented, for history. The new build uses the dynamic
    // platform bar by default, and the wide static bar only when asked. The
    // static bar now has its own strip on the right, so it never covers tiles.
    /*
    return Scrollbar(
      controller: _controller,
      // FB Changed (20261220): the thumb and the track stay visible, so a
      // touch screen user can see where to drag. interactive lets the thumb
      // itself be dragged.
      thumbVisibility: true,
      trackVisibility: true,
      interactive: true,
      thickness: appScrollbarThickness,
      radius: appScrollbarRadius,
      // FB Changed (20261220): the scroll view inside this area uses
      // _ScrollAreaBehavior, so the automatic desktop bar is not drawn on
      // top of this wide bar.
      child: ScrollConfiguration(
        behavior: const _ScrollAreaBehavior(),
        child: widget.builder(context, _controller),
      ),
    );
    */
    final staticBar = widget.alwaysVisible ?? ScrollAreaScope.of(context);
    if (!staticBar) {
      // FB Changed (20261220): dynamic bar. AppScrollBehavior keeps the Linux
      // mouse drag and lets the platform draw its normal bar, which appears
      // while scrolling and fades away.
      return ScrollConfiguration(
        behavior: const AppScrollBehavior(),
        child: widget.builder(context, _controller),
      );
    }
    return Scrollbar(
      controller: _controller,
      // FB Changed (20261220): the thumb and the track stay visible, so a
      // touch screen user can see where to drag. interactive lets the thumb
      // itself be dragged.
      thumbVisibility: true,
      trackVisibility: true,
      interactive: true,
      thickness: appScrollbarThickness,
      radius: appScrollbarRadius,
      // FB Changed (20261220): the right padding gives the wide bar its own
      // strip, so the bar and its track do not cover tiles or other content.
      // The old direct child is kept, commented, for history.
      // child: ScrollConfiguration(
      child: Padding(
        padding: const EdgeInsets.only(right: appScrollbarThickness),
        child: ScrollConfiguration(
          behavior: const _ScrollAreaBehavior(),
          child: widget.builder(context, _controller),
        ),
      ),
    );
  }
}
