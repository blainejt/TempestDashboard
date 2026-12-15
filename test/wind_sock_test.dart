// Tempest Console
// FB Changed (20261213): tests for the wind sock icon. They prove the mph
// bands, the calm handling of bad numbers, and that the shapes grow with the
// wind. No widget or network call is needed.

// FB Changed (20261215): flutter_test already provides Offset, so the extra
// dart:ui import is not needed. The old line is kept, commented, for history.
// import 'dart:ui' show Offset;

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/wind_sock.dart';
import 'package:tempest_dashboard/core/wind_sock.dart';

// A small offset stops a round trip through m/s from landing just under an
// exact band edge (13 mph came back as 12.999999999999998).
double mph(double value) => (value + 0.000001) / metresPerSecondToMph;

void main() {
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
