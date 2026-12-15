// Tempest Console
// FB Changed (20261213): tests for the wind sock icon. They prove the mph
// bands, the calm handling of bad numbers, and that the shapes grow with the
// wind. No widget or network call is needed.
// FB Changed (20261215): the tests now prove the knot lift table, the level
// 15 knot sock, the 0 to 5 stripes, the bridle gap and the turn to downwind.
// The old mph note above is kept for history.

// FB Changed (20261215): flutter_test already provides Offset, so the extra
// dart:ui import is not needed. The old line is kept, commented, for history.
// import 'dart:ui' show Offset;

// FB Changed (20261215): the new sock tests need sin and cos.
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/wind_sock.dart';
import 'package:tempest_dashboard/core/wind_sock.dart';

// A small offset stops a round trip through m/s from landing just under an
// exact band edge (13 mph came back as 12.999999999999998).
double mph(double value) => (value + 0.000001) / metresPerSecondToMph;

// FB Changed (20261215): the sock now follows knots. A small offset stops a
// round trip through m/s from landing just under an exact band edge.
double knots(double value) => (value + 0.000001) / metresPerSecondToKnots;

// FB Changed (20261215): knots back to m/s for the speed-driven helpers.
double mpsFromKnots(double value) => value / metresPerSecondToKnots;

void main() {
  // FB Changed (20261215): the stages now follow the knot table. The old mph
  // test is kept, commented, for history.
  /*
  test('the wind sock follows the mph bands', () {
    expect(windSockStageFor(0), WindSockStage.calm);
    expect(windSockStageFor(mph(2.9)), WindSockStage.calm);
    expect(windSockStageFor(mph(3)), WindSockStage.light);
    expect(windSockStageFor(mph(7.9)), WindSockStage.light);
    expect(windSockStageFor(mph(8)), WindSockStage.gentle);
    expect(windSockStageFor(mph(12.9)), WindSockStage.gentle);
    expect(windSockStageFor(mph(13)), WindSockStage.moderate);
    expect(windSockStageFor(mph(18.9)), WindSockStage.moderate);
    expect(windSockStageFor(mph(19)), WindSockStage.fresh);
    expect(windSockStageFor(mph(24.9)), WindSockStage.fresh);
    expect(windSockStageFor(mph(25)), WindSockStage.strong);
    expect(windSockStageFor(mph(31.9)), WindSockStage.strong);
    expect(windSockStageFor(mph(32)), WindSockStage.gale);
  });
  */
  test('the wind sock follows the knot bands', () {
    expect(windSockStageFor(0), WindSockStage.calm);
    expect(windSockStageFor(knots(2.9)), WindSockStage.calm);
    expect(windSockStageFor(knots(3)), WindSockStage.light);
    expect(windSockStageFor(knots(5.9)), WindSockStage.light);
    expect(windSockStageFor(knots(6)), WindSockStage.gentle);
    expect(windSockStageFor(knots(6.9)), WindSockStage.gentle);
    expect(windSockStageFor(knots(7)), WindSockStage.moderate);
    expect(windSockStageFor(knots(9.9)), WindSockStage.moderate);
    expect(windSockStageFor(knots(10)), WindSockStage.fresh);
    expect(windSockStageFor(knots(14.9)), WindSockStage.fresh);
    expect(windSockStageFor(knots(15)), WindSockStage.strong);
    expect(windSockStageFor(knots(24.9)), WindSockStage.strong);
    expect(windSockStageFor(knots(25)), WindSockStage.gale);
  });

  test('a bad wind value is calm, never a crash', () {
    expect(windSockStageFor(-4), WindSockStage.calm);
    expect(windSockStageFor(double.nan), WindSockStage.calm);
    expect(windSockStageFor(double.infinity), WindSockStage.calm);
    expect(windSockStageFor(double.negativeInfinity), WindSockStage.calm);
  });

  test('the sock extends and widens as the wind rises', () {
    var extension = -1.0;
    var mouth = -1.0;
    for (final stage in WindSockStage.values) {
      final nextExtension = windSockExtensionFor(stage);
      final nextMouth = windSockMouthFor(stage);
      expect(nextExtension, greaterThanOrEqualTo(extension));
      expect(nextMouth, greaterThan(mouth));
      extension = nextExtension;
      mouth = nextMouth;
    }
    expect(windSockExtensionFor(WindSockStage.calm), 0);
    expect(windSockExtensionFor(WindSockStage.gale), 1);
  });

  // FB Changed (20261215): the lift angle follows the knot table for a real
  // wind sock. The old stage-based checks above stay for history.
  test('the sock lift angle follows the knot table', () {
    expect(windSockLiftDegreesForKnots(0), 0);
    expect(windSockLiftDegreesForKnots(2.9), 0);
    expect(windSockLiftDegreesForKnots(3), closeTo(15, 0.001));
    expect(windSockLiftDegreesForKnots(6), closeTo(30, 0.001));
    expect(windSockLiftDegreesForKnots(7), closeTo(45, 0.001));
    expect(windSockLiftDegreesForKnots(8), closeTo(45, 0.001));
    expect(windSockLiftDegreesForKnots(10), closeTo(60, 0.001));
    expect(windSockLiftDegreesForKnots(12), closeTo(75, 0.001));
    expect(windSockLiftDegreesForKnots(15), closeTo(90, 0.001));
    expect(windSockLiftDegreesForKnots(30), closeTo(90, 0.001));
    expect(windSockLiftDegreesForKnots(4.5), closeTo(22.5, 0.001));
    expect(windSockLiftDegreesForKnots(double.nan), 0);
    expect(windSockLiftDegreesForKnots(double.infinity), 0);
    expect(windSockLiftDegreesForKnots(-4), 0);
  });

  test('the sock extension rises from limp to level at 15 knots', () {
    expect(windSockExtensionForKnots(0), 0);
    expect(windSockExtensionForKnots(2.9), 0);
    expect(windSockExtensionForKnots(3), closeTo(15 / 90, 0.001));
    expect(windSockExtensionForKnots(7), closeTo(0.5, 0.001));
    expect(windSockExtensionForKnots(15), 1.0);
    expect(windSockExtensionForKnots(30), 1.0);
    expect(windSockExtensionForKnots(double.nan), 0);
    var last = -1.0;
    for (final value in [0.0, 2.9, 3.0, 4.5, 6.0, 7.0, 9.0, 10.0, 12.0, 15.0, 30.0]) {
      final next = windSockExtensionForKnots(value);
      expect(next, greaterThanOrEqualTo(last));
      last = next;
    }
  });

  test('the sock shows one more white stripe for each 3 knots', () {
    expect(windSockStripeCountForKnots(0), 0);
    expect(windSockStripeCountForKnots(2.9), 0);
    expect(windSockStripeCountForKnots(3), 1);
    expect(windSockStripeCountForKnots(5.9), 1);
    expect(windSockStripeCountForKnots(6), 2);
    expect(windSockStripeCountForKnots(8.9), 2);
    expect(windSockStripeCountForKnots(9), 3);
    expect(windSockStripeCountForKnots(11.9), 3);
    expect(windSockStripeCountForKnots(12), 4);
    expect(windSockStripeCountForKnots(14.9), 4);
    expect(windSockStripeCountForKnots(15), 5);
    expect(windSockStripeCountForKnots(40), 5);
    expect(windSockStripeCountForKnots(double.nan), 0);
    expect(windSockStripeCountForKnots(double.infinity), 0);
  });

  test('the sock turns downwind and lifts with the wind speed', () {
    final east15 = windSockAxisForSpeed(mpsFromKnots(15), 90);
    expect(east15.$1, closeTo(-1, 0.001));
    expect(east15.$2, closeTo(0, 0.001));
    final east7 = windSockAxisForSpeed(mpsFromKnots(7), 90);
    expect(east7.$1, closeTo(-0.7071, 0.001));
    expect(east7.$2, closeTo(0.7071, 0.001));
    final east3 = windSockAxisForSpeed(mpsFromKnots(3), 90);
    expect(
      east3.$1,
      closeTo(-math.sin(15 * math.pi / 180), 0.001),
    );
    expect(
      east3.$2,
      closeTo(math.cos(15 * math.pi / 180), 0.001),
    );
    final west15 = windSockAxisForSpeed(mpsFromKnots(15), 270);
    expect(west15.$1, closeTo(1, 0.001));
    expect(west15.$2, closeTo(0, 0.001));
    // FB Changed (20261215): the sock is drawn in a slight 3D view. At 15
    // knots every direction is near level and the sock still turns to the
    // downwind side. The old flat-axis expectations are kept, commented, for
    // history.
    // final north15 = windSockAxisForSpeed(mpsFromKnots(15), 0);
    // expect(north15.$1, closeTo(0, 0.001));
    // expect(north15.$2, closeTo(1, 0.001));
    // final southWest15 = windSockAxisForSpeed(mpsFromKnots(15), 225);
    // expect(southWest15.$1, closeTo(0.7071, 0.001));
    // expect(southWest15.$2, closeTo(-0.7071, 0.001));
    // final south7 = windSockAxisForSpeed(mpsFromKnots(7), 180);
    // expect(south7.$1, closeTo(-1, 0.001));
    // expect(south7.$2, closeTo(0, 0.001));
    // final south15 = windSockAxisForSpeed(mpsFromKnots(15), 180);
    // expect(south15.$1, closeTo(0, 0.001));
    // expect(south15.$2, closeTo(-1, 0.001));
    final north15 = windSockAxisForSpeed(mpsFromKnots(15), 0);
    expect(north15.$1, closeTo(-0.9487, 0.001));
    expect(north15.$2, closeTo(0.3162, 0.001));
    final southWest15 = windSockAxisForSpeed(mpsFromKnots(15), 225);
    expect(southWest15.$1, closeTo(0.9923, 0.001));
    expect(southWest15.$2, closeTo(-0.1240, 0.001));
    final northEast15 = windSockAxisForSpeed(mpsFromKnots(15), 45);
    expect(northEast15.$1, closeTo(-0.9923, 0.001));
    expect(northEast15.$2, closeTo(0.1240, 0.001));
    final south7 = windSockAxisForSpeed(mpsFromKnots(7), 180);
    expect(south7.$1, closeTo(0.6, 0.001));
    expect(south7.$2, closeTo(0.8, 0.001));
    final south15 = windSockAxisForSpeed(mpsFromKnots(15), 180);
    expect(south15.$1, closeTo(0.9487, 0.001));
    expect(south15.$2, closeTo(-0.3162, 0.001));
    // A 15 knot sock is within about 19 degrees of level for north and south
    // winds, so it is never a short upward stub.
    expect(south15.$2.abs(), lessThan(0.32));
    expect(north15.$2.abs(), lessThan(0.32));
    expect(windSockAxisForSpeed(mpsFromKnots(2), 90), (0.0, 1.0));
    expect(windSockAxisForSpeed(mpsFromKnots(15), double.nan), (0.0, 1.0));
  });

  test('the sock bridle moves the mouth away from the pole with wind', () {
    final calm = windSockBridleFor(0, 2);
    final light = windSockBridleFor(windSockExtensionForKnots(3), 2);
    final strong = windSockBridleFor(1, 2);
    expect(calm, greaterThan(0));
    expect(light, greaterThan(calm));
    expect(strong, greaterThan(light));
    expect(windSockBridleFor(1, 0), 0);
    expect(windSockBridleFor(double.nan, 2), 0);
    expect(windSockBridleFor(1, double.nan), 0);
  });

  // FB Changed (20261215): the speed-driven sock and its bridle stay inside
  // the box at every knot point and compass direction.
  test('the lifted sock with its bridle stays inside the box', () {
    const boxes = <(double, double)>[
      (96.2, 130.0),
      (72.0, 96.0),
      (58.0, 58.0),
      (36.0, 36.0),
      (88.0, 88.0),
    ];
    for (final box in boxes) {
      final width = box.$1;
      final height = box.$2;
      final scale = (height / 64.0).clamp(0.5, 3.0).toDouble();
      final margin = 2.0 * scale;
      final start = Offset(width / 2, height * windSockPivotFraction);
      for (final value in [0.0, 3.0, 6.0, 7.0, 8.0, 10.0, 12.0, 15.0, 30.0]) {
        final extension = windSockExtensionForKnots(value);
        final mouth = windSockMouthForKnots(value) * 0.62 * scale;
        final tipHalf = (1.8 + extension * 3.4) * scale;
        final bridle = windSockBridleFor(extension, scale);
        for (var degrees = 0; degrees < 360; degrees += 15) {
          final axisBase = windSockAxisForSpeed(
            mpsFromKnots(value),
            degrees.toDouble(),
          );
          final axis = Offset(axisBase.$1, axisBase.$2);
          final side = Offset(-axis.dy, axis.dx);
          final mouthCentre = start + axis * bridle;
          final length = windSockFittedLength(
            width: width,
            height: height,
            startX: mouthCentre.dx,
            startY: mouthCentre.dy,
            axisX: axis.dx,
            axisY: axis.dy,
            tipHalf: tipHalf,
            margin: margin,
          );
          expect(length, greaterThan(0.0));
          final tip = mouthCentre + axis * length;
          final corners = <Offset>[
            mouthCentre + side * mouth,
            mouthCentre - side * mouth,
            tip + side * tipHalf,
            tip - side * tipHalf,
          ];
          for (final corner in corners) {
            expect(corner.dx, greaterThanOrEqualTo(margin - 0.01));
            expect(corner.dx, lessThanOrEqualTo(width - margin + 0.01));
            expect(corner.dy, greaterThanOrEqualTo(margin - 0.01));
            expect(corner.dy, lessThanOrEqualTo(height - margin + 0.01));
          }
        }
      }
    }
  });

  // FB Changed (20261215): at 15 knots the sock points near level for every
  // direction, so the box does not cut a north or south sock to a stub.
  test('the 15 knot sock stays long for north and south winds', () {
    const width = 96.2;
    const height = 130.0;
    final scale = (height / 64.0).clamp(0.5, 3.0).toDouble();
    final margin = 2.0 * scale;
    final start = Offset(width / 2, height * windSockPivotFraction);
    double lengthFor(double direction) {
      final extension = windSockExtensionForKnots(15);
      final axisBase = windSockAxisForSpeed(mpsFromKnots(15), direction);
      final axis = Offset(axisBase.$1, axisBase.$2);
      final bridle = windSockBridleFor(extension, scale);
      final mouthCentre = start + axis * bridle;
      final tipHalf = (1.8 + extension * 3.4) * scale;
      return windSockFittedLength(
        width: width,
        height: height,
        startX: mouthCentre.dx,
        startY: mouthCentre.dy,
        axisX: axis.dx,
        axisY: axis.dy,
        tipHalf: tipHalf,
        margin: margin,
      );
    }

    final east = lengthFor(270);
    final north = lengthFor(0);
    final south = lengthFor(180);
    expect(east, greaterThan(30.0));
    expect(north, greaterThanOrEqualTo(east * 0.9));
    expect(south, greaterThanOrEqualTo(east * 0.9));
  });

  test('every stage has a spoken name', () {
    for (final stage in WindSockStage.values) {
      expect(windSockStageLabel(stage), isNotEmpty);
    }
  });

  // FB Changed (20261214): the old test checked the reversed direction. It is
  // kept for history and replaced by the downwind test below. A real sock
  // points away from where the wind comes from. y grows down, so north is
  // (0, -1) and south is (0, 1).
  /*
  // FB Changed (20261213): the sock turns to the wind. The tile reports the
  // direction the wind comes from and the compass arrow points there, so the
  // sock must point there too. y grows down, so north is (0, -1).
  test('the sock points the way the compass arrow does', () {
    final north = windSockAxisFor(WindSockStage.moderate, 0);
    expect(north.$1, closeTo(0, 0.001));
    expect(north.$2, closeTo(-1, 0.001));
    final east = windSockAxisFor(WindSockStage.moderate, 90);
    expect(east.$1, closeTo(1, 0.001));
    expect(east.$2, closeTo(0, 0.001));
    final south = windSockAxisFor(WindSockStage.moderate, 180);
    expect(south.$1, closeTo(0, 0.001));
    expect(south.$2, closeTo(1, 0.001));
    final west = windSockAxisFor(WindSockStage.moderate, 270);
    expect(west.$1, closeTo(-1, 0.001));
    expect(west.$2, closeTo(0, 0.001));
  });
  */
  // FB Changed (20261215): the cloth attaches at the top of the pole, not at
  // the middle, and all four corners stay inside the sock box at every stage
  // and compass point.
  test('the sock cloth sits at the top of the pole and stays in its box', () {
    expect(windSockPivotFraction, greaterThan(0.0));
    expect(windSockPivotFraction, lessThan(0.5));
    const boxes = <(double, double)>[
      (96.2, 130.0),
      (97.7, 132.0),
      (72.0, 96.0),
      (58.0, 58.0),
      (36.0, 36.0),
      (88.0, 88.0),
    ];
    for (final box in boxes) {
      final width = box.$1;
      final height = box.$2;
      final scale = (height / 64.0).clamp(0.5, 3.0).toDouble();
      final margin = 2.0 * scale;
      final start = Offset(width / 2, height * windSockPivotFraction);
      expect(start.dy, lessThan(height / 2));
      for (final stage in WindSockStage.values) {
        final mouth = windSockMouthFor(stage) * 0.62 * scale;
        final tipHalf = (1.8 + windSockExtensionFor(stage) * 3.4) * scale;
        for (var degrees = 0; degrees < 360; degrees += 15) {
          final axisBase = windSockAxisFor(stage, degrees.toDouble());
          final axis = Offset(axisBase.$1, axisBase.$2);
          final side = Offset(-axis.dy, axis.dx);
          final length = windSockFittedLength(
            width: width,
            height: height,
            startX: start.dx,
            startY: start.dy,
            axisX: axis.dx,
            axisY: axis.dy,
            tipHalf: tipHalf,
            margin: margin,
          );
          expect(length, greaterThan(0.0));
          final tip = start + axis * length;
          final corners = <Offset>[
            start + side * mouth,
            start - side * mouth,
            tip + side * tipHalf,
            tip - side * tipHalf,
          ];
          for (final corner in corners) {
            expect(corner.dx, greaterThanOrEqualTo(margin - 0.01));
            expect(corner.dx, lessThanOrEqualTo(width - margin + 0.01));
            expect(corner.dy, greaterThanOrEqualTo(margin - 0.01));
            expect(corner.dy, lessThanOrEqualTo(height - margin + 0.01));
          }
        }
      }
    }
  });

  test('the sock points downwind, opposite the compass arrow', () {
    final north = windSockAxisFor(WindSockStage.moderate, 0);
    expect(north.$1, closeTo(0, 0.001));
    expect(north.$2, closeTo(1, 0.001));
    final east = windSockAxisFor(WindSockStage.moderate, 90);
    expect(east.$1, closeTo(-1, 0.001));
    expect(east.$2, closeTo(0, 0.001));
    final south = windSockAxisFor(WindSockStage.moderate, 180);
    expect(south.$1, closeTo(0, 0.001));
    expect(south.$2, closeTo(-1, 0.001));
    final west = windSockAxisFor(WindSockStage.moderate, 270);
    expect(west.$1, closeTo(1, 0.001));
    expect(west.$2, closeTo(0, 0.001));
    // The owner's example: wind from the south west points the sock north
    // east, so the tip goes up and to the right on the screen.
    final southWest = windSockAxisFor(WindSockStage.moderate, 225);
    expect(southWest.$1, closeTo(0.7071, 0.001));
    expect(southWest.$2, closeTo(-0.7071, 0.001));
  });

  // FB Changed (20261213): a calm sock hangs straight down and a bad angle is
  // a hanging sock, never a crash.
  test('a calm sock hangs down and a bad direction is safe', () {
    expect(windSockAxisFor(WindSockStage.calm, 90), (0.0, 1.0));
    expect(windSockAxisFor(WindSockStage.calm, 0), (0.0, 1.0));
    expect(windSockAxisFor(WindSockStage.gale, double.nan), (0.0, 1.0));
    final far = windSockAxisFor(WindSockStage.gale, 720);
    // FB Changed (20261214): a north wind points the sock south. The old
    // expectation is kept for history.
    // expect(far.$1, closeTo(0, 0.001));
    // expect(far.$2, closeTo(-1, 0.001));
    expect(far.$1, closeTo(0, 0.001));
    expect(far.$2, closeTo(1, 0.001));
  });
}
