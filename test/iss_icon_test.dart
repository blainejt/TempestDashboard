// Tempest Dashboard
// FB Changed (20261221): tests for the ISS passing icon. They check the fade
// curve that hides the loop restart, the painted pixels at the start, middle
// and end of the pass, the station size in the normal and compact boxes, and
// that reduced motion keeps the icon still.

import 'dart:ui' as ui;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/ui/iss/iss_icon.dart';

// FB Changed (20261221): paints the icon over black inside a repaint boundary
// and returns how many pixels are not black, the total brightness, and the
// width and height of the painted box. The fade makes the numbers fall to
// zero, so a lost fade fails the test, and the box shows the station size.
// The old two value return is kept, commented, for history.
// Future<(int, int)> _shot(WidgetTester tester) async {
Future<(int, int, int, int)> _shot(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('iss-fade')),
  );
  var nonBlack = 0;
  var brightness = 0;
  // FB Changed (20261221): the painted box bounds, for the station size.
  var minX = 1 << 30;
  var maxX = -1;
  var minY = 1 << 30;
  var maxY = -1;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final width = image.width;
    image.dispose();
    if (data == null) {
      throw StateError('The ISS icon image has no pixels.');
    }
    final bytes = data.buffer.asUint8List();
    for (var i = 0; i + 3 < bytes.length; i += 4) {
      final r = bytes[i];
      final g = bytes[i + 1];
      final b = bytes[i + 2];
      if (r > 0 || g > 0 || b > 0) {
        nonBlack++;
        final pixel = i ~/ 4;
        final x = pixel % width;
        final y = pixel ~/ width;
        if (x < minX) {
          minX = x;
        }
        if (x > maxX) {
          maxX = x;
        }
        if (y < minY) {
          minY = y;
        }
        if (y > maxY) {
          maxY = y;
        }
      }
      brightness += r + g + b;
    }
  });
  return (
    nonBlack,
    brightness,
    maxX >= minX ? maxX - minX + 1 : 0,
    maxY >= minY ? maxY - minY + 1 : 0,
  );
}

// FB Changed (20261221): the icon on a black box, so the fade shows up as
// black pixels.
// FB Changed (20261228): the box can set the Android disableAnimations flag
// and the iOS reduceMotion flag apart from each other, so the tests check
// that only reduceMotion stops the station. The old helper is kept, commented,
// for history.
// Widget _iconBox({bool reducedMotion = false}) {
//   const icon = SizedBox(
//     width: 66,
//     height: 30,
//     child: ColoredBox(
//       color: Color(0xFF000000),
//       child: IssPassingIcon(width: 66, height: 30),
//     ),
//   );
//   return MaterialApp(
//     home: Center(
//       child: RepaintBoundary(
//         key: const ValueKey('iss-fade'),
//         child: reducedMotion
//             ? const MediaQuery(
//                 data: MediaQueryData(disableAnimations: true),
//                 child: icon,
//               )
//             : icon,
//       ),
//     ),
//   );
// }
Widget _iconBox({bool reducedMotion = false, bool disableAnimations = false}) {
  const icon = SizedBox(
    width: 66,
    height: 30,
    child: ColoredBox(
      color: Color(0xFF000000),
      child: IssPassingIcon(width: 66, height: 30),
    ),
  );
  final Widget content = !reducedMotion && !disableAnimations
      ? icon
      : MediaQuery(
          data: MediaQueryData(
            reduceMotion: reducedMotion,
            disableAnimations: disableAnimations,
          ),
          child: icon,
        );
  return MaterialApp(
    home: Center(
      child: RepaintBoundary(
        key: const ValueKey('iss-fade'),
        child: content,
      ),
    ),
  );
}

// FB Changed (20261221): the compact tile uses a 54 wide box, so the station
// is checked there too.
Widget _compactBox() {
  const icon = SizedBox(
    width: 54,
    height: 24.84,
    child: ColoredBox(
      color: Color(0xFF000000),
      child: IssPassingIcon(width: 54, height: 24.84),
    ),
  );
  return const MaterialApp(
    home: Center(
      child: RepaintBoundary(
        key: ValueKey('iss-fade'),
        child: icon,
      ),
    ),
  );
}

void main() {
  // FB Changed (20261221): the station is clear at the wrap point and fades
  // in and out at the two ends of the pass, so the jump is not seen.
  test('the ISS icon fades in and out at the ends of the pass', () {
    expect(issIconOpacity(0.0), 0.0);
    expect(issIconOpacity(1.0), 0.0);
    expect(issIconOpacity(issIconFadeFraction), 1.0);
    expect(issIconOpacity(0.5), 1.0);
    expect(issIconOpacity(1.0 - issIconFadeFraction), 1.0);
    // The fade in goes up step by step, and the fade out mirrors it.
    var last = 0.0;
    for (var i = 0; i <= 10; i++) {
      final t = issIconFadeFraction * i / 10.0;
      final value = issIconOpacity(t);
      expect(value, greaterThanOrEqualTo(last));
      last = value;
      expect(issIconOpacity(1.0 - t), closeTo(value, 1e-9));
    }
    // FB Changed (20261221): the pass is doubled to 14 seconds, so each fade
    // is about two seconds. The old one second checks are kept, commented,
    // for history.
    // The fade time at each end is about one second of the pass.
    final fadeMs =
        issIconPassDuration.inMilliseconds * issIconFadeFraction;
    // expect(fadeMs, greaterThanOrEqualTo(900));
    // expect(fadeMs, lessThanOrEqualTo(1300));
    expect(issIconPassDuration, const Duration(seconds: 14));
    expect(fadeMs, greaterThanOrEqualTo(1900));
    expect(fadeMs, lessThanOrEqualTo(2300));
    // Values outside 0..1 are held at the ends, so a bad input cannot make a
    // wild opacity.
    expect(issIconOpacity(-1.0), 0.0);
    expect(issIconOpacity(2.0), 0.0);
  });

  testWidgets('the painted ISS icon fades in, shows, and fades out', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_iconBox());
    expect(tester.takeException(), isNull);
    // t = 0: the station is clear at the start of the pass, so the box is
    // all black.
    final start = await _shot(tester);
    expect(start.$1, 0);
    // t = 0.5: the station is fully clear in the middle of the pass.
    // FB Changed (20261221): the pass is 14 seconds now, so the middle is at
    // 7 seconds. The old 7 second timing is kept, commented, for history.
    // await tester.pump(const Duration(milliseconds: 3500));
    await tester.pump(const Duration(milliseconds: 7000));
    final middle = await _shot(tester);
    expect(middle.$1, greaterThan(100));
    expect(middle.$2, greaterThan(start.$2 + 1000));
    // FB Changed (20261221): the station is about a quarter smaller than
    // before, so the painted box is well inside the 66 x 30 icon box. The old
    // box was about 55 x 20 px at the middle of the pass.
    // FB Changed (20261221): the bounds are now tight to the chosen size.
    // Over black the dark pad stays black, so the painted box is the station
    // itself: about 40 x 15 px at the middle of the pass. The old loose bounds
    // are kept, commented, for history.
    // expect(middle.$3, greaterThanOrEqualTo(30));
    // expect(middle.$3, lessThanOrEqualTo(48));
    // expect(middle.$4, greaterThanOrEqualTo(10));
    // expect(middle.$4, lessThanOrEqualTo(18));
    expect(middle.$3, greaterThanOrEqualTo(39));
    expect(middle.$3, lessThanOrEqualTo(41));
    expect(middle.$4, greaterThanOrEqualTo(14));
    expect(middle.$4, lessThanOrEqualTo(16));
    // Near the end the station is almost gone, and after the wrap it is
    // still faint, so the loop restart is not seen.
    // FB Changed (20261221): the old 3470 ms pump is kept, commented, for
    // history.
    // await tester.pump(const Duration(milliseconds: 3470));
    await tester.pump(const Duration(milliseconds: 6970));
    final nearEnd = await _shot(tester);
    await tester.pump(const Duration(milliseconds: 60));
    final afterWrap = await _shot(tester);
    expect(nearEnd.$2, lessThan(middle.$2 ~/ 2));
    expect(afterWrap.$2, lessThan(middle.$2 ~/ 2));
    // The faint brightness just before and just after the wrap is about the
    // same, so the restart is not a flash or a jump.
    expect(
      (afterWrap.$2 - nearEnd.$2).abs(),
      lessThanOrEqualTo(nearEnd.$2 ~/ 10 + 10),
    );
    // At the middle of the next pass the station is clear and full again.
    // FB Changed (20261221): the old 3470 ms pump is kept, commented, for
    // history.
    // await tester.pump(const Duration(milliseconds: 3470));
    await tester.pump(const Duration(milliseconds: 6970));
    final nextMiddle = await _shot(tester);
    expect(nextMiddle.$1, middle.$1);
    // Remove the icon, so its ticker stops before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  // FB Changed (20261221): the compact tile uses a 54 x 24.84 box. The
  // station there stays about 32 x 12 px and stays inside the box.
  testWidgets('the painted compact ISS icon keeps the station small', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_compactBox());
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 7000));
    final middle = await _shot(tester);
    expect(middle.$1, greaterThan(50));
    expect(middle.$2, greaterThan(500));
    // FB Changed (20261221): the painted box is the station itself, about
    // 32 x 12 px.
    expect(middle.$3, greaterThanOrEqualTo(31));
    expect(middle.$3, lessThanOrEqualTo(33));
    expect(middle.$4, greaterThanOrEqualTo(12));
    expect(middle.$4, lessThanOrEqualTo(14));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  // FB Changed (20261221): with reduced motion the station stays still in the
  // middle of its box and stays fully clear.
  testWidgets('the ISS icon stays still with reduced motion', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_iconBox(reducedMotion: true));
    expect(tester.takeException(), isNull);
    final first = await _shot(tester);
    expect(first.$1, greaterThan(100));
    await tester.pump(const Duration(seconds: 2));
    final second = await _shot(tester);
    expect(second.$1, first.$1);
    expect(second.$2, first.$2);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  // FB Changed (20261228): Android sets disableAnimations from its animation
  // scale even when the Remove animations setting is off. The pass must still
  // run then, and only reduceMotion keeps the icon still. This test is new.
  testWidgets('the ISS icon still animates when Android disables animations', (
    WidgetTester tester,
  ) async {
    // FB Changed (20261228): the debug flag also sets the engine level
    // disableAnimations flag, so this test fails if the controller loses its
    // preserve behavior and shortens the pass. These two lines are new.
    debugSemanticsDisableAnimations = true;
    addTearDown(() => debugSemanticsDisableAnimations = null);
    await tester.pumpWidget(
      _iconBox(reducedMotion: false, disableAnimations: true),
    );
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 7));
    final middle = await _shot(tester);
    expect(middle.$2, greaterThan(500));
    await tester.pump(const Duration(milliseconds: 6900));
    final nearEnd = await _shot(tester);
    expect(nearEnd.$2, lessThan(middle.$2 ~/ 2));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
