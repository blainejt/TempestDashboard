// Tempest Dashboard
// FB Changed (20261220): tests for the touch scroll helpers. They check that
// the scrollbar stays visible with a wide draggable thumb, and that a drag
// with a mouse-like pointer scrolls the content on Linux only.

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/ui/scroll_area.dart';

void main() {
  test('the scroll behavior adds mouse drag on Linux only', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(
      const AppScrollBehavior().dragDevices,
      contains(PointerDeviceKind.mouse),
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(
      const AppScrollBehavior().dragDevices,
      isNot(contains(PointerDeviceKind.mouse)),
    );
  });

  testWidgets('ScrollArea shows a wide scrollbar that stays visible', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(
          // FB Changed (20261220): the static bar test turns the bar on
          // explicitly. The old call without the choice is kept, commented,
          // for history.
          // body: ScrollArea(
          body: ScrollArea(
            alwaysVisible: true,
            builder: (context, controller) => SingleChildScrollView(
              controller: controller,
              child: const SizedBox(width: double.infinity, height: 2000),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final bar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    expect(bar.thumbVisibility, isTrue);
    expect(bar.trackVisibility, isTrue);
    expect(bar.interactive, isTrue);
    expect(bar.thickness, appScrollbarThickness);
    expect(bar.controller, isNotNull);
    expect(tester.getSize(find.byType(Scrollbar)).height, greaterThan(0));
    expect(tester.getSize(find.byType(Scrollbar)).width, greaterThan(0));
    // FB Changed (20261220): the static bar has its own strip, so the content
    // stops before the bar instead of sitting under it.
    final contentRight =
        tester.getTopRight(find.byType(SingleChildScrollView)).dx;
    final areaRight = tester.getTopRight(find.byType(ScrollArea)).dx;
    expect(contentRight, lessThanOrEqualTo(areaRight - appScrollbarThickness));
  });

  // FB Changed (20261220): the dynamic default keeps the content full width
  // and lets the platform bar appear only while scrolling.
  testWidgets('ScrollArea uses the dynamic bar by default', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(
          body: ScrollArea(
            builder: (context, controller) => SingleChildScrollView(
              controller: controller,
              child: const SizedBox(width: double.infinity, height: 2000),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final contentWidth =
        tester.getSize(find.byType(SingleChildScrollView)).width;
    final areaWidth = tester.getSize(find.byType(ScrollArea)).width;
    expect(contentWidth, closeTo(areaWidth, 0.1));
    expect(find.byType(Scrollbar), findsNothing);
    final state = tester.state<ScrollableState>(find.byType(Scrollable));
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(state.position.pixels, greaterThan(0));
  });

  // FB Changed (20261220): the scope switches the bar from dynamic to static
  // and back, so the Settings switch changes every scroll area.
  testWidgets('ScrollAreaScope turns the wide static bar on and off', (
    WidgetTester tester,
  ) async {
    var staticBar = false;
    late StateSetter changeOuter;
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: StatefulBuilder(
          builder: (context, setState) {
            changeOuter = setState;
            return ScrollAreaScope(
              alwaysVisible: staticBar,
              child: Scaffold(
                body: ScrollArea(
                  builder: (context, controller) => SingleChildScrollView(
                    controller: controller,
                    child: const SizedBox(
                      width: double.infinity,
                      height: 2000,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final areaWidth = tester.getSize(find.byType(ScrollArea)).width;
    expect(
      tester.getSize(find.byType(SingleChildScrollView)).width,
      closeTo(areaWidth, 0.1),
    );
    changeOuter(() => staticBar = true);
    await tester.pumpAndSettle();
    expect(find.byType(Scrollbar), findsOneWidget);
    expect(
      tester.getSize(find.byType(SingleChildScrollView)).width,
      closeTo(areaWidth - appScrollbarThickness, 0.2),
    );
    changeOuter(() => staticBar = false);
    await tester.pumpAndSettle();
    expect(find.byType(Scrollbar), findsNothing);
  });

  testWidgets('a mouse drag scrolls the content on Linux', (
    WidgetTester tester,
  ) async {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(
          body: ScrollArea(
            builder: (context, controller) => SingleChildScrollView(
              controller: controller,
              child: const SizedBox(width: double.infinity, height: 2000),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final view = find.byType(SingleChildScrollView);
    final dragState = tester.state<ScrollableState>(find.byType(Scrollable));
    // A touch drag scrolls on every platform.
    await tester.drag(view, const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(dragState.position.pixels, greaterThan(0));
    dragState.position.jumpTo(0);
    await tester.pumpAndSettle();
    // On Linux a mouse-like pointer scrolls too, so a Pi touch screen that
    // reports a finger as a mouse still scrolls.
    await tester.drag(
      view,
      const Offset(0, -200),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(dragState.position.pixels, greaterThan(0));
  });

  // FB Changed (20261220): the wide bar can be dragged itself with a finger,
  // so the user does not have to swipe the page content to scroll.
  testWidgets('the scrollbar thumb can be dragged with a finger', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        home: Scaffold(
          // FB Changed (20261220): the thumb drag test needs the static bar
          // on. The old call is kept, commented, for history.
          // body: ScrollArea(
          body: ScrollArea(
            alwaysVisible: true,
            builder: (context, controller) => SingleChildScrollView(
              controller: controller,
              child: const SizedBox(width: double.infinity, height: 2000),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final state = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(state.position.pixels, 0);
    final area = tester.getRect(find.byType(ScrollArea));
    // The thumb sits on the right edge and starts at the top.
    await tester.dragFrom(
      Offset(area.right - 8, area.top + 24),
      const Offset(0, 120),
    );
    await tester.pumpAndSettle();
    expect(state.position.pixels, greaterThan(0));
  });
}
