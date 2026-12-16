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

  // FB Changed (20261215): the sock now always has five bands in the fixed
  // order orange, white, orange, white, orange. The wind fills them from the
  // mouth, one band at 3 knots and all five at 15 knots, and empty bands hang
  // limp from the band before them. The tests above cover the kept historical
  // helpers; the tests below cover the flexible shape and the raised view
  // used by the tile.
  test('the sock always has five bands in the fixed colour order', () {
    expect(windSockBandCount, 5);
    expect(windSockBandIsWhite, <bool>[false, true, false, true, false]);
    for (final value in [0.0, 2.9, 3.0, 6.0, 9.0, 12.0, 15.0, 30.0]) {
      final shape = windSockShapeFor(
        speedMps: mpsFromKnots(value),
        direction: 270,
        width: 96.2,
        height: 130.0,
      );
      expect(shape.bands.length, 5);
      expect(
        shape.bands.map((band) => band.isWhite).toList(),
        <bool>[false, true, false, true, false],
      );
    }
    final bad = windSockShapeFor(
      speedMps: mpsFromKnots(15),
      direction: double.nan,
      width: 96.2,
      height: 130.0,
    );
    expect(bad.bands.length, 5);
    expect(bad.filledCount, 0);
    final empty = windSockShapeFor(
      speedMps: 5,
      direction: 270,
      width: 0,
      height: 0,
    );
    expect(empty.bands, isEmpty);
  });

  test('the wind fills one band for each 3 knots from the mouth', () {
    expect(windSockFilledBandCountForKnots(0), 0);
    expect(windSockFilledBandCountForKnots(2.9), 0);
    expect(windSockFilledBandCountForKnots(3), 1);
    expect(windSockFilledBandCountForKnots(5.9), 1);
    expect(windSockFilledBandCountForKnots(6), 2);
    expect(windSockFilledBandCountForKnots(9), 3);
    expect(windSockFilledBandCountForKnots(12), 4);
    expect(windSockFilledBandCountForKnots(15), 5);
    expect(windSockFilledBandCountForKnots(30), 5);
    expect(windSockFilledBandCountForKnots(double.nan), 0);
    expect(windSockFilledBandCountForKnots(double.infinity), 0);
    expect(windSockFilledBandCountForKnots(-4), 0);
    // FB Changed (20261215): the old stripe helper now returns the same count.
    expect(windSockStripeCountForKnots(3), 1);
    expect(windSockStripeCountForKnots(15), 5);
  });

  test('at 3 knots only the first band lifts and the rest hang limp', () {
    const width = 96.2;
    const height = 130.0;
    for (final direction in [
      0.0,
      45.0,
      90.0,
      135.0,
      180.0,
      225.0,
      270.0,
      315.0,
    ]) {
      final shape = windSockShapeFor(
        speedMps: mpsFromKnots(3),
        direction: direction,
        width: width,
        height: height,
      );
      expect(shape.filledCount, 1);
      expect(shape.bands.where((band) => band.filled).length, 1);
      expect(shape.bands.first.filled, isTrue);
      for (var i = 1; i < shape.bands.length; i++) {
        final band = shape.bands[i];
        expect(band.filled, isFalse);
        final dx =
            (band.tipA.x + band.tipB.x - band.mouthA.x - band.mouthB.x) / 2;
        final dy =
            (band.tipA.y + band.tipB.y - band.mouthA.y - band.mouthB.y) / 2;
        // FB Changed (20261215): perspective shifts a hanging band's x by a
        // small fraction of a pixel, so the sideways guard allows that while
        // still proving the band hangs down. The old 0.01 line is kept,
        // commented, for history.
        // expect(dx.abs(), lessThan(0.01));
        expect(dx.abs(), lessThan(0.2));
        expect(dy, greaterThan(0));
      }
    }
    final west3 = windSockShapeFor(
      speedMps: mpsFromKnots(3),
      direction: 270,
      width: width,
      height: height,
    );
    final first = west3.bands.first;
    final firstDx =
        (first.tipA.x + first.tipB.x - first.mouthA.x - first.mouthB.x) / 2;
    final firstDy =
        (first.tipA.y + first.tipB.y - first.mouthA.y - first.mouthB.y) / 2;
    expect(firstDx, greaterThan(0));
    expect(firstDy, greaterThan(0));
    expect(firstDy, greaterThan(firstDx));
  });

  test('the aerial view sends north toward the viewer and south away', () {
    const width = 96.2;
    const height = 130.0;
    final north = windSockShapeFor(
      speedMps: mpsFromKnots(15),
      direction: 0,
      width: width,
      height: height,
    );
    final south = windSockShapeFor(
      speedMps: mpsFromKnots(15),
      direction: 180,
      width: width,
      height: height,
    );
    // North wind blows south, toward the viewer: the sock points down the
    // screen in front of the pole. South wind blows north, away from the
    // viewer: the sock points up the screen behind the pole.
    expect(north.depth, greaterThan(0));
    expect(south.depth, lessThan(0));
    // FB Changed (20261215): the raised view now turns slightly to the side,
    // so the south wind points up and right and the north wind points down
    // and left. The old straight vertical lines are kept, commented, for
    // history.
    // expect(north.axisX.abs(), lessThan(0.001));
    // expect(south.axisX.abs(), lessThan(0.001));
    expect(north.axisX, lessThan(-0.1));
    expect(north.axisY, greaterThan(0.5));
    expect(south.axisX, greaterThan(0.1));
    expect(south.axisY, lessThan(-0.5));
    expect(north.behindPole, isFalse);
    expect(south.behindPole, isTrue);
    expect(north.filledCount, 5);
    expect(south.filledCount, 5);
    final northTip = north.bands.last;
    final southTip = south.bands.last;
    final northTipY = (northTip.tipA.y + northTip.tipB.y) / 2;
    final southTipY = (southTip.tipA.y + southTip.tipB.y) / 2;
    final northMouthY =
        (north.bands.first.mouthA.y + north.bands.first.mouthB.y) / 2;
    final southMouthY =
        (south.bands.first.mouthA.y + south.bands.first.mouthB.y) / 2;
    expect(northTipY, greaterThan(northMouthY));
    expect(southTipY, lessThan(southMouthY));
    final west = windSockShapeFor(
      speedMps: mpsFromKnots(15),
      direction: 270,
      width: width,
      height: height,
    );
    final east = windSockShapeFor(
      speedMps: mpsFromKnots(15),
      direction: 90,
      width: width,
      height: height,
    );
    // FB Changed (20261215): east and west winds stay nearly level in the
    // turned view, with a small droop. The old exact level lines are kept,
    // commented, for history.
    // expect(west.axisX, greaterThan(0.9));
    // expect(west.axisY.abs(), lessThan(0.001));
    // expect(east.axisX, lessThan(-0.9));
    // expect(east.axisY.abs(), lessThan(0.001));
    expect(west.axisX, greaterThan(0.8));
    expect(west.axisY.abs(), lessThan(0.35));
    expect(east.axisX, lessThan(-0.8));
    expect(east.axisY.abs(), lessThan(0.35));
    expect(windSockProjectWorld(0, -1, 0).$3, greaterThan(0));
    expect(windSockProjectWorld(0, 1, 0).$3, lessThan(0));
  });

  // FB Changed (20261215): away winds at 6 to 10 knots must not fold into a
  // sliver behind the pole. The filled bands point up and into the screen and
  // the limp bands hang down.
  test('a south wind keeps a visible shape at 6 to 10 knots', () {
    for (final knots in <double>[6, 7, 8, 9, 10]) {
      final shape = windSockShapeFor(
        speedMps: knots / metresPerSecondToKnots,
        direction: 180,
        width: 96.2,
        height: 130.0,
      );
      expect(shape.filledCount, windSockFilledBandCountForKnots(knots));
      expect(shape.behindPole, isTrue);
      // FB Changed (20261215): with the floor removed the south wind moves
      // from a slight droop to a slight lift as it fills. Check that every
      // filled band is visible and the limp bands hang down. The old straight
      // up checks are kept, commented, for history.
      // expect(shape.axisY, lessThan(-0.9));
      // expect(shape.axisY, lessThan(-0.7));
      // expect(shape.axisX, greaterThan(0.1));
      expect(shape.axisX.isFinite, isTrue);
      expect(shape.axisY.isFinite, isTrue);
      final filled = shape.bands.where((band) => band.filled).toList();
      final limp = shape.bands.where((band) => !band.filled).toList();
      expect(filled, isNotEmpty);
      expect(limp, isNotEmpty);
      var filledSpan = 0.0;
      for (final band in filled) {
        final midMouthX = (band.mouthA.x + band.mouthB.x) / 2;
        final midTipX = (band.tipA.x + band.tipB.x) / 2;
        final midMouthY = (band.mouthA.y + band.mouthB.y) / 2;
        final midTipY = (band.tipA.y + band.tipB.y) / 2;
        final dx = midTipX - midMouthX;
        final dy = midTipY - midMouthY;
        expect(dx.abs() + dy.abs(), greaterThan(0.8));
        filledSpan += dx.abs() + dy.abs();
      }
      expect(filledSpan, greaterThan(5.0));
      for (final band in limp) {
        final midMouthY = (band.mouthA.y + band.mouthB.y) / 2;
        final midTipY = (band.tipA.y + band.tipB.y) / 2;
        expect(midTipY, greaterThan(midMouthY));
      }
    }
    final south3 = windSockShapeFor(
      speedMps: 3 / metresPerSecondToKnots,
      direction: 180,
      width: 96.2,
      height: 130.0,
    );
    final north3 = windSockShapeFor(
      speedMps: 3 / metresPerSecondToKnots,
      direction: 0,
      width: 96.2,
      height: 130.0,
    );
    expect(south3.filledCount, 1);
    expect(south3.behindPole, isTrue);
    expect(north3.filledCount, 1);
    expect(north3.behindPole, isFalse);
    final firstSouth = south3.bands.first;
    final southMouthX =
        (firstSouth.mouthA.x + firstSouth.mouthB.x) / 2;
    final southTipX = (firstSouth.tipA.x + firstSouth.tipB.x) / 2;
    final southMouthY =
        (firstSouth.mouthA.y + firstSouth.mouthB.y) / 2;
    final southTipY = (firstSouth.tipA.y + firstSouth.tipB.y) / 2;
    // FB Changed (20261215): at 3 knots the first south band leans right
    // toward the way the wind goes and the tail hangs. The old up check is
    // kept, commented, for history.
    // expect(southTipY, lessThan(southMouthY));
    expect(southTipX, greaterThan(southMouthX + 0.2));
    expect(southTipY, greaterThan(southMouthY));
    final calmSouth = windSockShapeFor(
      speedMps: 0,
      direction: 180,
      width: 96.2,
      height: 130.0,
    );
    expect(calmSouth.filledCount, 0);
    expect(calmSouth.behindPole, isFalse);
  });

  // FB Changed (20261216): at 3 to 6 knots the raised view must show a north
  // wind toward the viewer and a south wind away from the viewer. The five
  // bands stay full width, so the stripes show from every side, and the empty
  // bands still hang limp.
  test('low speed north and south socks show their depth', () {
    const width = 96.2;
    const height = 130.0;
    double mouthWidth(WindSockShape shape) {
      final band = shape.bands.first;
      final dx = band.mouthA.x - band.mouthB.x;
      final dy = band.mouthA.y - band.mouthB.y;
      return math.sqrt(dx * dx + dy * dy);
    }

    double tipWidth(WindSockBand band) {
      final dx = band.tipA.x - band.tipB.x;
      final dy = band.tipA.y - band.tipB.y;
      return math.sqrt(dx * dx + dy * dy);
    }

    double bandArea(WindSockBand band) {
      final points = <(double, double)>[
        (band.mouthA.x, band.mouthA.y),
        (band.tipA.x, band.tipA.y),
        (band.tipB.x, band.tipB.y),
        (band.mouthB.x, band.mouthB.y),
      ];
      var sum = 0.0;
      for (var i = 0; i < points.length; i++) {
        final a = points[i];
        final b = points[(i + 1) % points.length];
        sum += a.$1 * b.$2 - b.$1 * a.$2;
      }
      return sum.abs() / 2;
    }

    double tipY(WindSockShape shape) {
      final band = shape.bands.last;
      return (band.tipA.y + band.tipB.y) / 2;
    }

    for (final knots in <double>[3, 4.5, 6]) {
      final north = windSockShapeFor(
        speedMps: knots / metresPerSecondToKnots,
        direction: 0,
        width: width,
        height: height,
      );
      final south = windSockShapeFor(
        speedMps: knots / metresPerSecondToKnots,
        direction: 180,
        width: width,
        height: height,
      );
      expect(north.filledCount, windSockFilledBandCountForKnots(knots));
      expect(south.filledCount, north.filledCount);
      // The toward sock is in front and the away sock is behind the pole.
      expect(north.depth, greaterThan(0));
      expect(south.depth, lessThan(0));
      expect(north.behindPole, isFalse);
      expect(south.behindPole, isTrue);
      // The toward sock leans left and down; the away sock leans right and
      // is shorter on screen, so the near and far sides read at a glance.
      expect(north.axisX, lessThan(-0.15));
      expect(south.axisX, greaterThan(0.3));
      expect(south.axisY, lessThan(north.axisY));
      expect(mouthWidth(north), greaterThan(mouthWidth(south) * 1.1));
      expect(tipY(north), greaterThan(tipY(south)));
      for (final shape in <WindSockShape>[north, south]) {
        expect(shape.bands.length, windSockBandCount);
        for (var i = 0; i < shape.bands.length; i++) {
          final band = shape.bands[i];
          // The colour follows the band position, not the side, so the
          // stripes go all the way around the cloth.
          expect(band.isWhite, windSockBandIsWhite[i]);
          expect(mouthWidth(shape), greaterThan(0.5));
          expect(tipWidth(band), greaterThan(0.5));
          expect(bandArea(band), greaterThan(0.5));
          if (!band.filled) {
            final midMouthX = (band.mouthA.x + band.mouthB.x) / 2;
            final midTipX = (band.tipA.x + band.tipB.x) / 2;
            final midMouthY = (band.mouthA.y + band.mouthB.y) / 2;
            final midTipY = (band.tipA.y + band.tipB.y) / 2;
            expect((midTipX - midMouthX).abs(), lessThan(0.2));
            expect(midTipY, greaterThan(midMouthY));
          }
        }
      }
    }
    expect(windSockLowLiftDepthWeightForKnots(3), 1.0);
    expect(windSockLowLiftDepthWeightForKnots(6), closeTo(0.5, 0.001));
    expect(windSockLowLiftDepthWeightForKnots(7), 0.0);
    expect(windSockLowLiftDepthWeightForKnots(-4), 0.0);
    expect(windSockLowLiftDepthWeightForKnots(double.nan), 0.0);
    expect(windSockLowLiftDepthWeightForKnots(double.infinity), 0.0);
  });

  // FB Changed (20261216): every direction keeps the five full width bands at
  // low speed, so the stripes are visible from the top, bottom, left and
  // right, not only from one side.
  test('the five stripes show from every side at low speed', () {
    const width = 96.2;
    const height = 130.0;
    for (final knots in <double>[3, 4.5, 6]) {
      for (var degrees = 0; degrees < 360; degrees += 45) {
        final shape = windSockShapeFor(
          speedMps: knots / metresPerSecondToKnots,
          direction: degrees.toDouble(),
          width: width,
          height: height,
        );
        expect(shape.bands.length, windSockBandCount);
        for (var i = 0; i < shape.bands.length; i++) {
          final band = shape.bands[i];
          expect(band.isWhite, windSockBandIsWhite[i]);
          final mouthDx = band.mouthA.x - band.mouthB.x;
          final mouthDy = band.mouthA.y - band.mouthB.y;
          final tipDx = band.tipA.x - band.tipB.x;
          final tipDy = band.tipA.y - band.tipB.y;
          expect(math.sqrt(mouthDx * mouthDx + mouthDy * mouthDy),
              greaterThan(0.5));
          expect(math.sqrt(tipDx * tipDx + tipDy * tipDy), greaterThan(0.5));
        }
      }
    }
  });

  test('every speed, direction and box keeps all five bands inside', () {
    const boxes = <(double, double)>[
      (96.2, 130.0),
      (72.0, 96.0),
      (58.0, 58.0),
      (36.0, 36.0),
      (88.0, 88.0),
      (100.0, 132.0),
    ];
    for (final box in boxes) {
      final width = box.$1;
      final height = box.$2;
      final scale = (height / 64.0).clamp(0.5, 3.0).toDouble();
      final margin = 2.0 * scale;
      for (final value in [
        0.0,
        2.0,
        3.0,
        6.0,
        7.0,
        10.0,
        12.0,
        15.0,
        30.0,
      ]) {
        for (var degrees = 0; degrees < 360; degrees += 15) {
          for (final progress in [0.0, 0.3, 0.7]) {
            final shape = windSockShapeFor(
              speedMps: mpsFromKnots(value),
              direction: degrees.toDouble(),
              width: width,
              height: height,
              progress: progress,
            );
            expect(shape.bands.length, 5);
            expect(
              shape.filledCount,
              windSockFilledBandCountForKnots(value),
            );
            for (final band in shape.bands) {
              for (final point in [
                band.mouthA,
                band.mouthB,
                band.tipA,
                band.tipB,
              ]) {
                expect(point.x, greaterThanOrEqualTo(margin - 0.01));
                expect(point.x, lessThanOrEqualTo(width - margin + 0.01));
                expect(point.y, greaterThanOrEqualTo(margin - 0.01));
                expect(point.y, lessThanOrEqualTo(height - margin + 0.01));
              }
            }
          }
        }
      }
    }
  });

  // FB Changed (20261216): the wind tile uses the new wind compass view. The
  // filled bands lie level downwind as the pointer, and the unfilled bands
  // droop from the tip as a limp tail. These tests prove the band count, the
  // pointer direction, the tail droop, and the safe handling of bad numbers.
  test('the compass sock fills one pointer band for each 3 knots', () {
    for (final entry in <(double, int)>[
      (0.0, 0),
      (2.9, 0),
      (3.0, 1),
      (5.9, 1),
      (6.0, 2),
      (8.9, 2),
      (9.0, 3),
      (11.9, 3),
      (12.0, 4),
      (14.9, 4),
      (15.0, 5),
      (30.0, 5),
    ]) {
      final shape = windSockCompassShapeFor(
        speedMps: mpsFromKnots(entry.$1),
        direction: 0,
      );
      expect(shape.bands, windSockBandCount);
      expect(shape.filledCount, entry.$2);
      expect(shape.centers.length, windSockBandCount + 1);
      expect(shape.radii.length, windSockBandCount + 1);
      expect(shape.rings.length, windSockBandCount + 1);
      for (final ring in shape.rings) {
        expect(ring.length, windSockCompassRingSteps);
      }
    }
    expect(windSockCompassMouthRadius, greaterThan(windSockCompassTipRadius));
  });

  test('the compass pointer lies level downwind and points down for north', () {
    final north = windSockCompassShapeFor(
      speedMps: mpsFromKnots(15),
      direction: 0,
    );
    expect(north.filledCount, 5);
    expect(north.pointerX, closeTo(0.0, 1e-9));
    expect(north.pointerY, closeTo(1.0, 1e-9));
    // Every joint of the full pointer stays level: no height change.
    for (var i = 0; i <= windSockBandCount; i++) {
      expect(north.centers[i].z, closeTo(0.0, 1e-9));
    }
    // Five bands of 0.2 make a pointer one unit long.
    final tip = north.centers[windSockBandCount];
    expect(tip.y, closeTo(-1.0, 1e-9));
    expect(tip.x, closeTo(0.0, 1e-9));
    // The level pointer projects straight down the screen for a north wind.
    final screen = windSockCompassProject(tip.x, tip.y, tip.z);
    expect(screen.$1, closeTo(0.0, 1e-9));
    expect(screen.$2, greaterThan(0.9));
    // A full sock has no drooping tail bands.
    expect(north.mouthNormal.y, closeTo(1.0, 1e-9));
    expect(north.tailNormal.y, closeTo(-1.0, 1e-9));
    expect(north.towardCamera.y, lessThan(0.0));

    final south = windSockCompassShapeFor(
      speedMps: mpsFromKnots(15),
      direction: 180,
    );
    expect(south.pointerX, closeTo(0.0, 1e-9));
    expect(south.pointerY, closeTo(-1.0, 1e-9));
    final southTip = south.centers[windSockBandCount];
    expect(southTip.y, closeTo(1.0, 1e-9));
    expect(southTip.z, closeTo(0.0, 1e-9));

    final east = windSockCompassShapeFor(
      speedMps: mpsFromKnots(15),
      direction: 90,
    );
    // East wind blows west, so the pointer points left on screen.
    expect(east.pointerX, closeTo(-1.0, 1e-9));
    expect(east.pointerY, closeTo(0.0, 1e-9));
    expect(east.centers[5].x, closeTo(-1.0, 1e-9));
    final west = windSockCompassShapeFor(
      speedMps: mpsFromKnots(15),
      direction: 270,
    );
    expect(west.pointerX, closeTo(1.0, 1e-9));
    expect(west.centers[5].x, closeTo(1.0, 1e-9));
  });

  test('the unfilled bands droop as a tail below the pointer tip', () {
    // 6 knots: two bands lie level as the pointer, three droop as the tail.
    final shape = windSockCompassShapeFor(
      speedMps: mpsFromKnots(6),
      direction: 0,
    );
    expect(shape.filledCount, 2);
    final pointerTip = shape.centers[2];
    expect(pointerTip.z, closeTo(0.0, 1e-9));
    expect(pointerTip.y, closeTo(-0.4, 1e-9));
    // The tail bends down and to the left of a downward pointer (north wind).
    for (var i = 3; i <= windSockBandCount; i++) {
      expect(shape.centers[i].x, lessThan(shape.centers[i - 1].x));
      expect(shape.centers[i].z, lessThan(-0.001));
      expect(shape.centers[i].y, lessThan(shape.centers[i - 1].y));
    }
    final tipScreen = windSockCompassProject(
      shape.centers[5].x,
      shape.centers[5].y,
      shape.centers[5].z,
    );
    final pointerScreen = windSockCompassProject(
      pointerTip.x,
      pointerTip.y,
      pointerTip.z,
    );
    expect(tipScreen.$2, greaterThan(pointerScreen.$2));
    // The tail directions are unit vectors that end pointing down.
    final dirs = windSockCompassTailDirections(0, 3);
    expect(dirs.length, 3);
    for (final dir in dirs) {
      final length = math.sqrt(dir.$1 * dir.$1 + dir.$2 * dir.$2);
      expect(length, closeTo(1.0, 1e-9));
    }
    expect(dirs.last.$2, greaterThan(dirs.first.$2));
  });

  test('a south wind tail drapes beside the upward pointer', () {
    // A south wind points the pointer up the screen. The tail turns to the
    // side of the pointer that points down, so the tail stays visible.
    final dirs = windSockCompassTailDirections(180, 1);
    expect(dirs.single.$1, greaterThan(0.0));
    expect(dirs.single.$2, greaterThan(0.0));
    final shape = windSockCompassShapeFor(
      speedMps: mpsFromKnots(6),
      direction: 180,
    );
    final pointerTip = shape.centers[2];
    expect(pointerTip.y, closeTo(0.4, 1e-9));
    expect(shape.centers[3].x, greaterThan(0.05));
    expect(shape.centers[5].x, greaterThan(shape.centers[3].x));
    final tipScreen = windSockCompassProject(
      shape.centers[5].x,
      shape.centers[5].y,
      shape.centers[5].z,
    );
    final pointerScreen = windSockCompassProject(
      pointerTip.x,
      pointerTip.y,
      pointerTip.z,
    );
    expect(tipScreen.$2, greaterThan(pointerScreen.$2));
  });

  test('every direction droops the tail below the pointer', () {
    for (var degrees = 0; degrees < 360; degrees += 45) {
      for (final knots in <double>[3, 6, 9, 12]) {
        final shape = windSockCompassShapeFor(
          speedMps: mpsFromKnots(knots),
          direction: degrees.toDouble(),
        );
        final filled = shape.filledCount;
        expect(filled, windSockFilledBandCountForKnots(knots));
        expect(filled, lessThan(windSockBandCount));
        final pointerTip = shape.centers[filled];
        expect(pointerTip.z, closeTo(0.0, 1e-9));
        final pointerScreen = windSockCompassProject(
          pointerTip.x,
          pointerTip.y,
          pointerTip.z,
        );
        final tip = shape.centers[windSockBandCount];
        final tipScreen = windSockCompassProject(tip.x, tip.y, tip.z);
        expect(tipScreen.$2, greaterThan(pointerScreen.$2 + 0.01));
        // The tail at every speed ends pointing almost straight down.
        final dirs = windSockCompassTailDirections(
          degrees.toDouble(),
          windSockBandCount - filled,
        );
        expect(dirs.length, windSockBandCount - filled);
        expect(dirs.last.$2, greaterThan(0.8));
      }
    }
  });

  test('a calm compass sock droops down the screen from the hub', () {
    final calm = windSockCompassShapeFor(speedMps: 0, direction: 90);
    expect(calm.filledCount, 0);
    // FB Changed (20261216): a calm sock now droops down the screen from the
    // hub instead of hanging straight at the camera, so the limp sock stays
    // visible in the near top-down view. The old straight-down checks are
    // kept, commented, for history.
    // for (var i = 1; i <= windSockBandCount; i++) {
    //   final c = calm.centers[i];
    //   expect(c.x, closeTo(0.0, 1e-9));
    //   expect(c.y, closeTo(0.0, 1e-9));
    //   expect(c.z, closeTo(-0.2 * i, 1e-9));
    // }
    // expect(calm.mouthNormal.z, closeTo(1.0, 1e-9));
    // expect(calm.tailNormal.z, closeTo(-1.0, 1e-9));
    for (var i = 1; i <= windSockBandCount; i++) {
      final c = calm.centers[i];
      final screen = windSockCompassProject(c.x, c.y, c.z);
      expect(screen.$2, greaterThan(0.0));
      expect(screen.$1, lessThan(0.0));
      expect(c.z, lessThan(0.0));
      expect(c.z.isFinite, isTrue);
    }
    expect(calm.pointerX, 0.0);
    expect(calm.pointerY, 1.0);
    expect(calm.tailNormal.z, lessThan(0.0));
    final tipScreen = windSockCompassProject(
      calm.centers[5].x,
      calm.centers[5].y,
      calm.centers[5].z,
    );
    // The tip hangs well down the screen, so the limp sock is easy to see.
    // Five bands of 0.2 units reach about 0.75 units down the screen. The old
    // 0.9 line is kept, commented, for history.
    // expect(tipScreen.$2, greaterThan(0.9));
    expect(tipScreen.$2, greaterThan(0.5));
    final tiny = windSockCompassShapeFor(
      speedMps: mpsFromKnots(2.9),
      direction: 0,
    );
    expect(tiny.filledCount, 0);
    final bad = windSockCompassShapeFor(
      speedMps: double.nan,
      direction: 0,
    );
    expect(bad.filledCount, 0);
  });

  test('bad compass inputs stay safe and never crash', () {
    final badDirection = windSockCompassShapeFor(
      speedMps: mpsFromKnots(15),
      direction: double.nan,
    );
    expect(badDirection.filledCount, 0);
    expect(badDirection.centers.length, windSockBandCount + 1);
    final badTilt = windSockCompassShapeFor(
      speedMps: mpsFromKnots(15),
      direction: 0,
      tiltDegrees: double.nan,
    );
    expect(badTilt.filledCount, 5);
    for (final shape in <WindSockCompassShape>[badDirection, badTilt]) {
      for (final ring in shape.rings) {
        for (final point in ring) {
          expect(point.point.x.isFinite, isTrue);
          expect(point.point.y.isFinite, isTrue);
          expect(point.point.z.isFinite, isTrue);
          expect(point.radial.x.isFinite, isTrue);
          expect(point.radial.y.isFinite, isTrue);
          expect(point.radial.z.isFinite, isTrue);
        }
      }
    }
    final extreme = windSockCompassShapeFor(
      speedMps: double.infinity,
      direction: 720,
      tiltDegrees: 80,
    );
    expect(extreme.filledCount, 0);
    // FB Changed (20261216): a calm sock now droops down the screen, so its
    // tip is not a straight world drop of one unit. The old line is kept,
    // commented, for history.
    // expect(extreme.centers[5].z, closeTo(-1.0, 1e-9));
    expect(extreme.centers[5].x.isFinite, isTrue);
    expect(extreme.centers[5].y.isFinite, isTrue);
    expect(extreme.centers[5].z.isFinite, isTrue);
    expect(extreme.centers[5].z, lessThan(-0.1));
    final lowTilt = windSockCompassShapeFor(
      speedMps: mpsFromKnots(15),
      direction: 0,
      tiltDegrees: -20,
    );
    expect(lowTilt.filledCount, 5);
    expect(lowTilt.centers[5].x.isFinite, isTrue);
    expect(windSockCompassProject(double.nan, 0, 0), (0.0, 0.0, 0.0));
    expect(
      windSockCompassProject(0, 0, 0, tiltDegrees: double.infinity),
      (0.0, 0.0, 0.0),
    );
    expect(windSockCompassPointerScreen(double.nan), (0.0, 1.0));
    final dirs = windSockCompassTailDirections(double.nan, 3);
    expect(dirs.length, 3);
    for (final dir in dirs) {
      expect(dir, (0.0, 1.0));
    }
    expect(windSockCompassTailDirections(0, 0).length, 1);
  });
}
