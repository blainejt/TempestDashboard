// Tempest Dashboard
// FB Changed (20261226): added golden image tests for the Moon views. The tests
// draw the eight Moon phases with the real bundled NASA Moon picture and the
// southern hemisphere view, then compare each drawn image with its approved
// PNG image in test/goldens/. Update the approved images with
// flutter test --update-goldens only after checking the new pictures.

import 'dart:ui' as ui;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/ui/moon/moon_disc.dart';
import 'package:tempest_dashboard/ui/moon/moon_disc_view.dart';
// FB Changed (20261226): use the shared comparator that allows a small pixel
// difference between operating systems.
import 'golden_support.dart';

// FB Changed (20261226): the dark tile colour behind the Moon in the approved
// images. The Moon disc itself is transparent outside its round edge.
const Color _moonGoldenBackground = Color(0xFF07131F);

// FB Changed (20261226): the eight phases in order from new moon through the
// waxing half, full moon and the waning half. Phase 0 is new and 0.5 is full.
const List<double> _moonPhases = <double>[
  0.0,
  0.125,
  0.25,
  0.375,
  0.5,
  0.625,
  0.75,
  0.875,
];

// FB Changed (20261226): one square Moon cell. It uses the same
// MoonDiscPainter as the app, so the golden image matches the drawn result.
class _MoonCell extends StatelessWidget {
  const _MoonCell({
    required this.surface,
    required this.phase,
    this.southern = false,
    this.size = 160.0,
  });

  final ui.Image surface;
  final double phase;
  final bool southern;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: MoonDiscPainter(
          phase: phase,
          surface: surface,
          southern: southern,
        ),
      ),
    );
  }
}

// FB Changed (20261226): one square cell for the Moon loading placeholder and
// the drawn fallback Moon. showDrawnFallback false draws the neutral grey
// placeholder while the NASA picture loads; true draws the old Moon surface
// when the bundled picture cannot load.
class _MoonStateCell extends StatelessWidget {
  const _MoonStateCell({
    required this.phase,
    required this.showDrawnFallback,
    this.size = 180.0,
  });

  final double phase;
  final bool showDrawnFallback;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: MoonDiscPainter(
          phase: phase,
          showDrawnFallback: showDrawnFallback,
        ),
      ),
    );
  }
}

// FB Changed (20261226): loads the bundled NASA picture inside runAsync, since
// the image decode is real async work during a widget test.
Future<ui.Image> _loadMoonSurfaceForGolden(WidgetTester tester) async {
  ui.Image? surface;
  await tester.runAsync(() async {
    surface = await loadMoonSurface();
  });
  expect(
    surface,
    isNotNull,
    reason: 'the bundled Moon picture must load for the golden tests',
  );
  return surface!;
}

// FB Changed (20261226): pumps one scene inside a RepaintBoundary and compares
// the captured pixels with its approved PNG image.
Future<void> _expectMoonGolden(
  WidgetTester tester, {
  required Widget child,
  required String goldenPath,
}) async {
  // FB Changed (20261226): use the shared comparator for these golden tests.
  useTempestGoldenComparator(Uri.parse('test/moon_golden_test.dart'));
  const Key boundaryKey = ValueKey<String>('moon-golden-image');
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: boundaryKey,
          child: ColoredBox(color: _moonGoldenBackground, child: child),
        ),
      ),
    ),
  );
  await tester.pump();
  expect(tester.takeException(), isNull);
  await expectLater(
    find.byKey(boundaryKey),
    matchesGoldenFile(goldenPath),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

void main() {
  // FB Changed (20261226): compare the eight drawn Moon phases with the
  // approved image. The grid is four columns by two rows, in phase order.
  testWidgets('the Moon phases match the approved image', (
    WidgetTester tester,
  ) async {
    final ui.Image surface = await _loadMoonSurfaceForGolden(tester);
    final Widget sheet = SizedBox(
      width: 640,
      height: 320,
      child: Wrap(
        children: <Widget>[
          for (final double phase in _moonPhases)
            _MoonCell(surface: surface, phase: phase),
        ],
      ),
    );
    await _expectMoonGolden(
      tester,
      child: sheet,
      goldenPath: 'goldens/moon_phases.png',
    );
  });

  // FB Changed (20261226): compare the southern hemisphere view with the
  // approved image. The first quarter and full moon are turned half a circle,
  // so the lit side and the lunar surface show the southern orientation.
  testWidgets('the southern hemisphere Moon view matches the approved image', (
    WidgetTester tester,
  ) async {
    final ui.Image surface = await _loadMoonSurfaceForGolden(tester);
    final Widget sheet = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _MoonCell(
          surface: surface,
          phase: 0.25,
          southern: true,
          size: 180.0,
        ),
        _MoonCell(
          surface: surface,
          phase: 0.5,
          southern: true,
          size: 180.0,
        ),
      ],
    );
    await _expectMoonGolden(
      tester,
      child: sheet,
      goldenPath: 'goldens/moon_southern_hemisphere.png',
    );
  });

  // FB Changed (20261226): compare the Moon loading placeholder and the drawn
  // error fallback with their approved image. The left cell is the neutral
  // grey placeholder shown while the NASA picture loads; the right cell is the
  // drawn Moon shown if the bundled picture cannot load.
  testWidgets('the Moon loading placeholder and fallback match the approved image', (
    WidgetTester tester,
  ) async {
    final Widget sheet = Row(
      mainAxisSize: MainAxisSize.min,
      children: const <Widget>[
        // FB Changed (20261226): pass the cell size so the optional size
        // parameter has a caller. The old lines are kept, commented, for
        // history.
        // _MoonStateCell(phase: 0.5, showDrawnFallback: false),
        // _MoonStateCell(phase: 0.5, showDrawnFallback: true),
        _MoonStateCell(phase: 0.5, showDrawnFallback: false, size: 180.0),
        _MoonStateCell(phase: 0.5, showDrawnFallback: true, size: 180.0),
      ],
    );
    await _expectMoonGolden(
      tester,
      child: sheet,
      goldenPath: 'goldens/moon_placeholder_fallback.png',
    );
  });
}
