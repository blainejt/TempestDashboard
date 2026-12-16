// Tempest Console
// FB Changed (20261213): created this file. It maps a wind speed to one of
// seven wind sock shapes. The thresholds are in miles per hour because an
// airport wind sock is fully extended near 17 mph. The tile still shows the
// owner's chosen wind unit; only the icon decision uses mph.
// FB Changed (20261215): the sock now follows the real windsock knot table.
// It starts to lift at 3 knots, is level at 15 knots, and shows one white
// stripe for each 3 knots up to five. The old mph header is kept above for
// history. The tile still shows the owner's chosen wind unit.

// FB Changed (20261213): the sock axis needs sin and cos.
import 'dart:math' as math;

/// The seven shapes drawn by the wind tile. Each shape has its own mouth size
/// and extension, so the icon changes as the measured wind rises.
enum WindSockStage { calm, light, gentle, moderate, fresh, strong, gale }

/// One metre per second in miles per hour.
const double metresPerSecondToMph = 2.2369362920544;

// FB Changed (20261215): a real wind sock follows knots, so the sock
// appearance uses knots. The old mph helper stays for history.
// One metre per second in knots.
const double metresPerSecondToKnots = 1.9438444924406;

/// FB Changed (20261215): the wind speed in knots. A bad value reads as calm.
double windSockKnotsFor(double metresPerSecond) {
  if (!metresPerSecond.isFinite || metresPerSecond <= 0) {
    return 0.0;
  }
  return metresPerSecond * metresPerSecondToKnots;
}

/// The icon stage for a measured wind speed. A bad value (negative, NaN or
/// infinite) is a calm sock, never a crash.
WindSockStage windSockStageFor(double metresPerSecond) {
  if (!metresPerSecond.isFinite || metresPerSecond <= 0) {
    return WindSockStage.calm;
  }
  // FB Changed (20261215): the stages now follow the knot table for a real
  // wind sock: calm below 3 knots, light to 6, moderate to 10, fresh to 15,
  // strong to 25 and gale above. The old mph lines are kept, commented, for
  // history.
  // final mph = metresPerSecond * metresPerSecondToMph;
  // if (mph < 3) {
  //   return WindSockStage.calm;
  // }
  // if (mph < 8) {
  //   return WindSockStage.light;
  // }
  // if (mph < 13) {
  //   return WindSockStage.gentle;
  // }
  // if (mph < 19) {
  //   return WindSockStage.moderate;
  // }
  // if (mph < 25) {
  //   return WindSockStage.fresh;
  // }
  // if (mph < 32) {
  //   return WindSockStage.strong;
  // }
  // return WindSockStage.gale;
  final knots = windSockKnotsFor(metresPerSecond);
  if (knots < 3) {
    return WindSockStage.calm;
  }
  if (knots < 6) {
    return WindSockStage.light;
  }
  if (knots < 7) {
    return WindSockStage.gentle;
  }
  if (knots < 10) {
    return WindSockStage.moderate;
  }
  if (knots < 15) {
    return WindSockStage.fresh;
  }
  if (knots < 25) {
    return WindSockStage.strong;
  }
  return WindSockStage.gale;
}

/// A short, spoken name for the stage. It is the hover text on the icon.
String windSockStageLabel(WindSockStage stage) {
  switch (stage) {
    case WindSockStage.calm:
      return 'Calm';
    case WindSockStage.light:
      return 'Light';
    case WindSockStage.gentle:
      return 'Gentle';
    case WindSockStage.moderate:
      return 'Moderate';
    case WindSockStage.fresh:
      return 'Fresh';
    case WindSockStage.strong:
      return 'Strong';
    case WindSockStage.gale:
      return 'Gale';
  }
}

// FB Changed (20261215): the stage helpers below are kept for history and the
// old tests. The wind tile now uses the knot helpers for the sock shape.
/// How far the sock points out. 0 hangs down; 1 is straight out. A real wind
/// sock is fully out at about 15 knots, or 17 mph, so the high stages differ
/// by their mouth size rather than by more extension.
double windSockExtensionFor(WindSockStage stage) {
  switch (stage) {
    case WindSockStage.calm:
      return 0;
    case WindSockStage.light:
      return 0.20;
    case WindSockStage.gentle:
      return 0.42;
    case WindSockStage.moderate:
      return 0.65;
    case WindSockStage.fresh:
      return 0.85;
    case WindSockStage.strong:
      return 1.0;
    case WindSockStage.gale:
      return 1.0;
  }
}

/// FB Changed (20261215): the lift angle from the pole for a wind speed in
/// knots. 0 hangs straight down; 90 is level with the ground. The table
/// follows a real wind sock: limp below 3 knots, 15 to 30 degrees at 3 to 6
/// knots, 45 degrees at 7 to 8 knots, 60 to 75 degrees at 10 to 12 knots and
/// level at 15 knots or more. Values between the table points are linear.
/// A bad value is a limp sock, never a crash.
double windSockLiftDegreesForKnots(double knots) {
  if (!knots.isFinite || knots < 3) {
    return 0;
  }
  if (knots < 6) {
    return 15 + (knots - 3) * 5;
  }
  if (knots < 7) {
    return 30 + (knots - 6) * 15;
  }
  if (knots < 8) {
    return 45;
  }
  if (knots < 10) {
    return 45 + (knots - 8) * 7.5;
  }
  if (knots < 12) {
    return 60 + (knots - 10) * 7.5;
  }
  if (knots < 15) {
    return 75 + (knots - 12) * 5;
  }
  return 90;
}

/// FB Changed (20261215): how far the sock swings from straight down (0) to
/// level (1) for a wind speed in knots. This is the lift angle as a part of
/// 90 degrees. The painter and the bridle use it.
double windSockExtensionForKnots(double knots) {
  final lift = windSockLiftDegreesForKnots(knots);
  if (!lift.isFinite || lift <= 0) {
    return 0;
  }
  if (lift >= 90) {
    return 1;
  }
  return (lift / 90).clamp(0.0, 1.0).toDouble();
}

/// FB Changed (20261214): the unit vector the sock points along, with x to the
/// right and y down. The tile reports the direction the wind comes from, and a
/// real sock points downwind, so the sock points to the opposite bearing. A
/// wind from the south west (225°) points the cloth north east (45°). A calm
/// sock hangs straight down. A bad direction is a hanging sock, never a crash.
(double, double) windSockAxisFor(WindSockStage stage, double direction) {
  const downX = 0.0;
  const downY = 1.0;
  final extension = windSockExtensionFor(stage);
  if (!extension.isFinite || extension <= 0 || !direction.isFinite) {
    return (downX, downY);
  }
  // FB Changed (20261214): old line kept for history. It pointed at the source
  // bearing, which put the sock end on the wrong side.
  // final radians = direction * math.pi / 180;
  final radians = (direction + 180) * math.pi / 180;
  // A compass bearing on a screen where y grows down.
  final bearingX = math.sin(radians);
  final bearingY = -math.cos(radians);
  // FB Changed (20261213): the old lines blended a droop toward the mast,
  // which pulled the sock away from the reported direction. Kept for history.
  // final x = extension * bearingX + (1 - extension) * downX;
  // final y = extension * bearingY + (1 - extension) * downY;
  // final length = math.sqrt(x * x + y * y);
  final length = math.sqrt(bearingX * bearingX + bearingY * bearingY);
  if (!length.isFinite || length == 0) {
    return (downX, downY);
  }
  return (bearingX / length, bearingY / length);
}

/// FB Changed (20261215): the sock axis for a wind speed in m/s. The sock
/// hangs down when calm, lifts by the knot table angle, and turns around the
/// pole along the downwind bearing in a slight 3D view. At 15 knots or more it
/// is level and points downwind. A calm or bad wind hangs straight down,
/// never a crash.
(double, double) windSockAxisForSpeed(double metresPerSecond, double direction) {
  const downX = 0.0;
  const downY = 1.0;
  if (!direction.isFinite) {
    return (downX, downY);
  }
  final knots = windSockKnotsFor(metresPerSecond);
  // FB Changed (20261215): the sock is drawn in a slight 3D view. The 3D lift
  // angle from the knot table is the same for every wind direction, and the
  // horizontal downwind bearing is turned around the pole with a shallow
  // depth tilt. The old flat swing scaled the lift by the compass angle, so a
  // north wind stayed down and a south wind swung past level and got cut off
  // by the top of the box. The old lines are kept, commented, for history.
  // final extension = windSockExtensionForKnots(knots);
  // if (!extension.isFinite || extension <= 0) {
  //   return (downX, downY);
  // }
  // final radians = (direction + 180) * math.pi / 180;
  // final bearingX = math.sin(radians);
  // final bearingY = -math.cos(radians);
  // final downAngle = math.pi / 2;
  // final bearingAngle = math.atan2(bearingY, bearingX);
  // var delta = bearingAngle - downAngle;
  // while (delta > math.pi) {
  //   delta -= 2 * math.pi;
  // }
  // while (delta <= -math.pi) {
  //   delta += 2 * math.pi;
  // }
  // // FB Changed (20261215): an exact south wind has a 180 degree swing. Pick
  // // the positive side so the sock swings the same way every time.
  // if ((delta.abs() - math.pi).abs() < 1e-9) {
  //   delta = math.pi;
  // }
  // final angle = downAngle + delta * extension;
  // final x = math.cos(angle);
  // final y = math.sin(angle);
  final liftDegrees = windSockLiftDegreesForKnots(knots);
  if (!liftDegrees.isFinite || liftDegrees <= 0) {
    return (downX, downY);
  }
  final radians = (direction + 180) * math.pi / 180;
  final east = math.sin(radians);
  final south = -math.cos(radians);
  // A 3/4 view turns the downwind circle into a shallow ellipse. East and
  // west stay level, a south wind comes down and left, and a north wind goes
  // up and right, so the sock still turns around the pole to the wind.
  const double depthX = 0.6;
  const double depthY = 0.2;
  final horizontalX = east - south * depthX;
  final horizontalY = south * depthY;
  final lift = liftDegrees * math.pi / 180;
  final liftSin = math.sin(lift);
  final x = horizontalX * liftSin;
  final y = math.cos(lift) + horizontalY * liftSin;
  final length = math.sqrt(x * x + y * y);
  if (!length.isFinite || length <= 0) {
    return (downX, downY);
  }
  return (x / length, y / length);
}

/// Half the width of the sock mouth, in drawing units. A strong wind fills a
/// bigger sock, which keeps the two fully extended stages easy to tell apart.
double windSockMouthFor(WindSockStage stage) {
  switch (stage) {
    case WindSockStage.calm:
      return 6;
    case WindSockStage.light:
      return 7;
    case WindSockStage.gentle:
      return 8;
    case WindSockStage.moderate:
      return 9;
    case WindSockStage.fresh:
      return 10;
    case WindSockStage.strong:
      return 11;
    case WindSockStage.gale:
      return 12;
  }
}

/// FB Changed (20261215): half the mouth width for a wind speed in knots. It
/// grows with the extension from 6 at calm to 12 at 15 knots or more, so the
/// cloth widens as the wind fills it.
double windSockMouthForKnots(double knots) {
  final extension = windSockExtensionForKnots(knots);
  if (!extension.isFinite) {
    return 6;
  }
  return 6 + 6 * extension;
}

// FB Changed (20261215): the sock geometry is pure so tests can check it. The
// cloth attaches at the top of the pole, at this part of the sock box height.
// FB Changed (20261215): lower the pivot a little so an away sock has room to
// point up the box with five readable bands. The old 0.22 line is kept,
// commented, for history.
// const double windSockPivotFraction = 0.22;
const double windSockPivotFraction = 0.32;

// FB Changed (20261215): the cloth length never exceeds this part of the sock
// box height.
const double windSockMaxLengthFraction = 0.45;

/// FB Changed (20261215): the number of white stripes on a sock for a wind
/// speed in knots. Each fully extended stripe is about 3 knots: one at 3, two
/// at 6, three at 9, four at 12 and five at 15 or more. A calm or bad wind has
/// no extended stripe.
/// FB Changed (20261215): the sock always has five bands now, and this count
/// is the number of bands the wind fills. The old body is kept, commented, for
/// history; the new body reads the filled band helper below.
/*
int windSockStripeCountForKnots(double knots) {
  if (!knots.isFinite || knots < 3) {
    return 0;
  }
  if (knots < 6) {
    return 1;
  }
  if (knots < 9) {
    return 2;
  }
  if (knots < 12) {
    return 3;
  }
  if (knots < 15) {
    return 4;
  }
  return 5;
}
*/
int windSockStripeCountForKnots(double knots) {
  // FB Changed (20261215): kept for old callers and tests; the count is now
  // the number of wind filled bands out of the five fixed bands.
  return windSockFilledBandCountForKnots(knots);
}

/// FB Changed (20261215): the gap between the pole top and the sock mouth. The
/// strings span this gap. A calm sock sits close to the pole; a stronger wind
/// pushes the mouth further away. The gap grows with the extension and the
/// drawing scale.
double windSockBridleFor(double extension, double scale) {
  if (!extension.isFinite || !scale.isFinite || scale <= 0) {
    return 0.0;
  }
  final clamped = extension.clamp(0.0, 1.0).toDouble();
  return (0.5 + 3.5 * clamped) * scale;
}

/// FB Changed (20261215): the longest cloth that keeps both tip corners inside
/// a box of [width] by [height]. The mouth sits at the start point and does
/// not move, so only the two tip corners set the limit. A bad value gives 0.
double windSockFittedLength({
  required double width,
  required double height,
  required double startX,
  required double startY,
  required double axisX,
  required double axisY,
  required double tipHalf,
  required double margin,
}) {
  if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
    return 0.0;
  }
  if (!startX.isFinite ||
      !startY.isFinite ||
      !axisX.isFinite ||
      !axisY.isFinite ||
      !tipHalf.isFinite ||
      !margin.isFinite) {
    return 0.0;
  }
  // The side vector is (-axisY, axisX), the same as the painter uses.
  final sideX = -axisY;
  final sideY = axisX;
  double tipLimit(double baseX, double baseY) {
    var limit = height * windSockMaxLengthFraction;
    if (axisX > 1e-4) {
      limit = math.min(limit, (width - margin - baseX) / axisX);
    } else if (axisX < -1e-4) {
      limit = math.min(limit, (margin - baseX) / axisX);
    }
    if (axisY > 1e-4) {
      limit = math.min(limit, (height - margin - baseY) / axisY);
    } else if (axisY < -1e-4) {
      limit = math.min(limit, (margin - baseY) / axisY);
    }
    return limit;
  }

  final limitA = tipLimit(
    startX + sideX * tipHalf,
    startY + sideY * tipHalf,
  );
  final limitB = tipLimit(
    startX - sideX * tipHalf,
    startY - sideY * tipHalf,
  );
  final fitted = math.min(limitA, limitB);
  if (!fitted.isFinite) {
    return 0.0;
  }
  return fitted > 0 ? fitted : 0.0;
}

// FB Changed (20261215): a real wind sock always has five cloth bands in the
// fixed order orange, white, orange, white, orange. The wind fills the bands
// from the mouth toward the tail. A filled band lifts with the wind; an empty
// band hangs limp from the band before it. The view looks down from above,
// like an airplane, so a wind from the north projects toward the viewer in
// front of the pole and a wind from the south projects away behind it.
// These helpers keep the shape pure so the painter and the tests share one
// geometry.

/// FB Changed (20261215): the fixed number of bands on every sock.
const int windSockBandCount = 5;

/// FB Changed (20261215): the fixed band colours. False is orange and true is
/// white, giving orange, white, orange, white, orange from mouth to tail.
const List<bool> windSockBandIsWhite = <bool>[false, true, false, true, false];

/// FB Changed (20261215): the downward view angle in degrees. The camera sits
/// above the pole and to the south, like a look down from an airplane.
const double windSockAerialElevationDegrees = 40.0;

// FB Changed (20261215): the view turns slightly to the right of due south,
// like an airplane looking down at a small angle. This keeps a south wind
// from lining up with the view, so the filled bands stay visible and a limp
// tail does not cover them. The old zero line is kept, commented, for history.
// const double windSockAerialYawDegrees = 0.0;
// FB Changed (20261216): the global view stays at 18 degrees, the accepted
// look at higher speeds. The low speed yaw boost below turns the filled
// bands a little more at 3 to 6 knots. The old 26 degree line is kept,
// commented, for history.
// const double windSockAerialYawDegrees = 26.0;
const double windSockAerialYawDegrees = 18.0;

// FB Changed (20261216): extra view turn for the filled bands at low speed.
// It fades to zero at 7 knots, where the sock has lifted enough to show its
// depth by itself.
const double windSockLowLiftYawDegrees = 8.0;

// FB Changed (20261216): extra lean the raised view gives the filled bands
// at low speed, in degrees. Below 7 knots the sock hangs near the pole and
// north and south winds looked almost the same downward shape. The extra
// lean shows which way the filled bands reach in depth. The limp bands still
// hang straight down and the five bands stay in place.
const double windSockLowLiftLeanDegrees = 16.0;

// FB Changed (20261216): how much larger the toward-viewer sock is drawn at
// low speed, and how much smaller the away-from-viewer sock is drawn.
// FB Changed (20261216): the size cue fades to zero at 7 knots, where the
// sock has lifted enough to show its depth by itself. The old "lift fades"
// lines are kept, commented, for history.
// The lift fades to zero at 7 knots, where the sock has lifted enough to show
// its depth by itself.
const double windSockLowLiftDepthScale = 0.14;

/// FB Changed (20261215): the longest cloth as a part of the sock box height
/// and width. The shape is shrunk until every corner stays inside the box.
/// FB Changed (20261215): a slightly longer cloth makes each band longer than
/// it is wide, so the stripes read as a sock and not as short slabs. The old
/// 0.38 and 0.42 lines are kept, commented, for history.
// const double windSockClothHeightFraction = 0.38;
// const double windSockClothWidthFraction = 0.42;
const double windSockClothHeightFraction = 0.45;
const double windSockClothWidthFraction = 0.54;

/// FB Changed (20261215): half the mouth and tail widths in drawing scale.
/// The mouth keeps the same size at every speed, like a real sock hoop.
const double windSockMouthHalfScale = 6.0;
const double windSockTipHalfScale = 2.2;

/// FB Changed (20261215): a small perspective growth toward the viewer, in
/// drawing units, so a north wind sock looks closer and a south wind sock
/// looks farther away.
const double windSockPerspectivePerUnit = 0.006;

/// FB Changed (20261215): one point of the sock shape in drawing units.
class WindSockPoint {
  const WindSockPoint(this.x, this.y);

  final double x;
  final double y;
}

/// FB Changed (20261215): one cloth band with its four corners.
class WindSockBand {
  const WindSockBand({
    required this.mouthA,
    required this.mouthB,
    required this.tipA,
    required this.tipB,
    required this.isWhite,
    required this.filled,
  });

  final WindSockPoint mouthA;
  final WindSockPoint mouthB;
  final WindSockPoint tipA;
  final WindSockPoint tipB;
  final bool isWhite;
  final bool filled;
}

/// FB Changed (20261215): the full sock shape in the sock box. The bands run
/// from mouth to tail. The axis and depth describe the wind filled part, so
/// tests can check the turn and the north/south depth.
/// FB Changed (20261216): depth is the horizontal toward/away part of the
/// shown cloth, so it is positive for a north wind and negative for a south
/// wind at every speed. The old full depth note is kept above for history.
class WindSockShape {
  const WindSockShape({
    required this.pivotX,
    required this.pivotY,
    required this.bands,
    required this.behindPole,
    required this.filledCount,
    required this.depth,
    required this.axisX,
    required this.axisY,
  });

  final double pivotX;
  final double pivotY;
  final List<WindSockBand> bands;
  final bool behindPole;
  final int filledCount;
  final double depth;
  final double axisX;
  final double axisY;
}

/// FB Changed (20261216): how strongly the raised view shows the near and far
/// depth at low wind speeds. 1 from 0 to 3 knots, 0.5 at 6 knots and 0 at 7
/// knots or more. A bad value gives 0, never a crash.
double windSockLowLiftDepthWeightForKnots(double knots) {
  // FB Changed (20261216): the old condition is kept, commented, for history.
  // if (!knots.isFinite || knots >= 7) {
  if (!knots.isFinite || knots < 0 || knots >= 7) {
    return 0.0;
  }
  if (knots < 3) {
    return 1.0;
  }
  final lift = windSockLiftDegreesForKnots(knots);
  final weight = (45 - lift) / 30;
  if (!weight.isFinite) {
    return 0.0;
  }
  return weight.clamp(0.0, 1.0).toDouble();
}

/// FB Changed (20261215): how many bands the wind fills for a speed in knots.
/// One band at 3 knots, then one more for each 3 knots, and all five at 15
/// knots or more. A calm or bad value fills no band.
int windSockFilledBandCountForKnots(double knots) {
  if (!knots.isFinite || knots < 3) {
    return 0;
  }
  if (knots < 6) {
    return 1;
  }
  if (knots < 9) {
    return 2;
  }
  if (knots < 12) {
    return 3;
  }
  if (knots < 15) {
    return 4;
  }
  return windSockBandCount;
}

/// FB Changed (20261215): project a world vector onto the screen for the
/// elevated view. The world axes are east, north and up. The result is the
/// screen x (right), screen y (down) and depth (positive toward the viewer).
/// A north wind blows south, so it points toward the viewer; a south wind
/// blows north, so it points away. A bad value gives zero, never a crash.
(double, double, double) windSockProjectWorld(
  double east,
  double north,
  double up, {
  double elevationDegrees = windSockAerialElevationDegrees,
}) {
  if (!east.isFinite ||
      !north.isFinite ||
      !up.isFinite ||
      !elevationDegrees.isFinite) {
    return (0.0, 0.0, 0.0);
  }
  final elevation = elevationDegrees * math.pi / 180;
  final sinEl = math.sin(elevation);
  final cosEl = math.cos(elevation);
  final x = east;
  final y = -(north * sinEl + up * cosEl);
  final depth = -north * cosEl + up * sinEl;
  return (x, y, depth);
}

/// FB Changed (20261215): the flexible five band sock shape for a measured
/// wind and direction. Every call returns five bands in the fixed colour
/// order. Filled bands follow the lifted wind direction; empty bands hang
/// straight down from the joint before them. The cloth is scaled down until
/// every corner stays inside the box with a small margin. A bad direction
/// hangs a calm sock, and a bad box gives no bands, never a crash.
/// FB Changed (20261216): at 3 to 6 knots the filled bands lean a little more
/// in the raised view, and a toward sock is drawn larger and an away sock
/// smaller, so the near and far depth is clear. The five bands stay full
/// width, so the stripes show from every side, and the empty bands still hang
/// limp.
WindSockShape windSockShapeFor({
  required double speedMps,
  required double direction,
  required double width,
  required double height,
  double progress = 0.0,
}) {
  final safeWidth = width.isFinite && width > 0 ? width : 0.0;
  final safeHeight = height.isFinite && height > 0 ? height : 0.0;
  final pivotX = safeWidth / 2;
  final pivotY = safeHeight * windSockPivotFraction;
  if (safeWidth <= 0 || safeHeight <= 0) {
    return WindSockShape(
      pivotX: pivotX,
      pivotY: pivotY,
      bands: const <WindSockBand>[],
      behindPole: false,
      filledCount: 0,
      depth: 0.0,
      axisX: 0.0,
      axisY: 1.0,
    );
  }
  final scale = (safeHeight / 64.0).clamp(0.5, 3.0).toDouble();
  final margin = 2.0 * scale;
  final knots = windSockKnotsFor(speedMps);
  final hasDirection = direction.isFinite;
  final filledCount = hasDirection
      ? windSockFilledBandCountForKnots(knots)
      : 0;
  final liftDegrees = hasDirection ? windSockLiftDegreesForKnots(knots) : 0.0;
  final extension = hasDirection ? windSockExtensionForKnots(knots) : 0.0;
  final safeProgress = progress.isFinite ? progress : 0.0;
  // A small swing turns the lifted cloth side to side. Progress 0 is still.
  final swing = extension > 0
      ? math.sin(safeProgress * 2 * math.pi) * (0.02 + 0.04 * extension)
      : 0.0;
  final bearing = (hasDirection ? direction + 180 : 180) * math.pi / 180;
  final east0 = hasDirection ? math.sin(bearing) : 0.0;
  final north0 = hasDirection ? math.cos(bearing) : 0.0;
  final cosSwing = math.cos(swing);
  final sinSwing = math.sin(swing);
  final east = east0 * cosSwing - north0 * sinSwing;
  final north = east0 * sinSwing + north0 * cosSwing;
  // FB Changed (20261216): the filled bands lean more at low speed so a
  // north or south sock shows its toward or away depth, while the empty bands
  // hang straight down. The old fixed lift lines are kept, commented, for
  // history.
  /*
  final lift = liftDegrees * math.pi / 180;
  final liftSin = math.sin(lift);
  final liftCos = math.cos(lift);
  final dirEast = east * liftSin;
  final dirNorth = north * liftSin;
  final dirUp = -liftCos;
  */
  // FB Changed (20261216): the low speed weight is needed for the view turn
  // and the filled band lean. The old later definition is kept, commented,
  // for history.
  final lowLiftWeight = windSockLowLiftDepthWeightForKnots(knots) *
      (hasDirection && filledCount > 0 ? 1.0 : 0.0);
  final shownYawDegrees =
      windSockAerialYawDegrees + windSockLowLiftYawDegrees * lowLiftWeight;
  // FB Changed (20261215): turn the horizontal view by the small aerial yaw
  // before the raised projection, so north and south winds point to opposite
  // sides as well as in front and behind. The old direct projection line is
  // kept, commented, for history.
  // final projected = windSockProjectWorld(dirEast, dirNorth, dirUp);
  // FB Changed (20261216): the view turn grows a little at low speed. The old
  // fixed yaw line is kept, commented, for history.
  // final yawRadians = windSockAerialYawDegrees * math.pi / 180;
  final yawRadians = shownYawDegrees * math.pi / 180;
  final yawSin = math.sin(yawRadians);
  final yawCos = math.cos(yawRadians);
  (double, double, double) projectAerial(double eastWorld, double northWorld, double upWorld) {
    final turnedEast = eastWorld * yawCos + northWorld * yawSin;
    final turnedNorth = northWorld * yawCos - eastWorld * yawSin;
    return windSockProjectWorld(turnedEast, turnedNorth, upWorld);
  }
  // FB Changed (20261216): low speed weight, shown lift, depth and size cue.
  // FB Changed (20261216): the low speed weight is defined above for the view
  // turn. The old duplicate lines are kept, commented, for history.
  // final lowLiftWeight = windSockLowLiftDepthWeightForKnots(knots) *
  //     (hasDirection && filledCount > 0 ? 1.0 : 0.0);
  final shownLiftDegrees = liftDegrees > 0
      ? (liftDegrees + windSockLowLiftLeanDegrees * lowLiftWeight)
          .clamp(0.0, 90.0)
          .toDouble()
      : liftDegrees;
  final lift = shownLiftDegrees * math.pi / 180;
  final liftSin = math.sin(lift);
  final liftCos = math.cos(lift);
  final dirEast = east * liftSin;
  final dirNorth = north * liftSin;
  final dirUp = -liftCos;
  final projected = projectAerial(dirEast, dirNorth, dirUp);
  final px = projected.$1;
  final py = projected.$2;
  // FB Changed (20261216): depth is the horizontal toward/away part of the
  // shown cloth, so north is positive and south is negative at every speed.
  // The old full depth line is kept, commented, for history.
  // final depth = projected.$3;
  final horizontalDepth = projectAerial(east, north, 0.0).$3;
  final depth = horizontalDepth * liftSin;
  final toward = hasDirection ? -north : 0.0;
  final sizeCue = (1 +
          windSockLowLiftDepthScale * lowLiftWeight * toward.clamp(-1.0, 1.0))
      .clamp(0.75, 1.25)
      .toDouble();
  // FB Changed (20261215): an away wind (a south wind blowing north) can line
  // up with the raised view near 7 to 10 knots and fold into a flat sliver
  // behind the pole. The filled bands keep a small upward screen step so the
  // sock clearly points up and into the screen, while the limp bands hang
  // straight down. The old flat projection lines are kept, commented, for
  // history.
  // final screenLength = math.sqrt(px * px + py * py);
  // final axisX = screenLength.isFinite && screenLength > 1e-9
  //     ? px / screenLength
  //     : 0.0;
  // final axisY = screenLength.isFinite && screenLength > 1e-9
  //     ? py / screenLength
  //     : 1.0;
  // FB Changed (20261215): the away wind floor is removed. With the turned
  // view the raised projection already keeps the south wind visible, and the
  // floor folded the first bands back over the tail at low speeds. The old
  // floor lines are kept, commented, for history.
  // const double awayMinUp = 0.45;
  // const double awayMinUp = 0.70;
  // final stepY = isAway && py > -awayMinUp ? -awayMinUp : py;
  final isAway = dirNorth > 0.05;
  // FB Changed (20261215): keep the screen step of the filled bands at least
  // 78 percent long. The raised view foreshortens a south wind at 8 to 12
  // knots until each band is shorter than its width, which makes the bands
  // draw over each other. The old 60 percent and flat step lines are kept,
  // commented, for history.
  // final stepX = px;
  // final stepY = py;
  // final stepScale = rawLength < 0.60 ? 0.60 / rawLength : 1.0;
  final rawLength = math.sqrt(px * px + py * py);
  final stepScale = rawLength.isFinite && rawLength > 1e-9 && rawLength < 0.78
      ? 0.78 / rawLength
      : 1.0;
  final stepX = px * stepScale;
  final stepY = py * stepScale;
  final screenLength = math.sqrt(stepX * stepX + stepY * stepY);
  final axisX = screenLength.isFinite && screenLength > 1e-9
      ? stepX / screenLength
      : 0.0;
  final axisY = screenLength.isFinite && screenLength > 1e-9
      ? stepY / screenLength
      : 1.0;
  // FB Changed (20261215): an away wind sits behind the pole once a band is
  // filled. The old rule waited for two bands and could put east and west
  // socks behind the pole because of their downward hang. It is kept,
  // commented, for history.
  // final behindPole = filledCount >= 2 && depth < -0.05;
  final behindPole = filledCount >= 1 && isAway && depth < -0.05;
  final bridleWorld = windSockBridleFor(extension, scale);
  final mouthHalf = windSockMouthHalfScale * scale;
  final tipHalf = windSockTipHalfScale * scale;
  final targetTotal = math.max(
    0.0,
    math.min(
      safeHeight * windSockClothHeightFraction,
      safeWidth * windSockClothWidthFraction,
    ),
  );
  var bandWorld = targetTotal / windSockBandCount;
  var bands = const <WindSockBand>[];

  double perspectiveFor(double value) {
    final factor = 1 + value * windSockPerspectivePerUnit;
    if (!factor.isFinite) {
      return 1.0;
    }
    return factor.clamp(0.62, 1.45).toDouble();
  }

  for (var attempt = 0; attempt < 28; attempt++) {
    if (!bandWorld.isFinite || bandWorld < 0.01) {
      break;
    }
    final jointX = List<double>.filled(windSockBandCount + 1, 0);
    final jointY = List<double>.filled(windSockBandCount + 1, 0);
    final jointScale = List<double>.filled(windSockBandCount + 1, 1);
    // FB Changed (20261216): the perspective depth follows the horizontal
    // toward/away part of the filled bands, and moves away as the limp tail
    // hangs down. The old world position lines are kept, commented, for
    // history.
    // var worldEast = dirEast * bridleWorld;
    // var worldNorth = dirNorth * bridleWorld;
    // var worldUp = dirUp * bridleWorld;
    var displayDepth = horizontalDepth * liftSin * bridleWorld;
    // FB Changed (20261215): the filled bands move along the raised screen
    // step (with the away wind bias) and the limp bands hang straight down
    // the screen. Each joint still gets its perspective scale from the world
    // depth. The old loop, which projected every joint flat, is kept,
    // commented, for history.
    /*
    for (var j = 0; j <= windSockBandCount; j++) {
      final joint = windSockProjectWorld(worldEast, worldNorth, worldUp);
      final factor = perspectiveFor(joint.$3);
      jointX[j] = pivotX + joint.$1 * factor;
      jointY[j] = pivotY + joint.$2 * factor;
      jointScale[j] = factor;
      if (j < windSockBandCount) {
        if (j < filledCount) {
          worldEast += dirEast * bandWorld;
          worldNorth += dirNorth * bandWorld;
          worldUp += dirUp * bandWorld;
        } else {
          // An empty band hangs straight down from the joint before it.
          worldUp -= bandWorld;
        }
      }
    }
    */
    // FB Changed (20261215): take the depth from the turned aerial view. The
    // old direct call is kept, commented, for history.
    // final mouthDepth = windSockProjectWorld(
    //   worldEast,
    //   worldNorth,
    //   worldUp,
    // ).$3;
    // FB Changed (20261216): the mouth depth and scale use the horizontal
    // depth and the low speed size cue, so a toward sock is larger and an
    // away sock is smaller. The old depth and scale lines are kept, commented,
    // for history.
    // final mouthDepth = projectAerial(worldEast, worldNorth, worldUp).$3;
    // jointScale[0] = perspectiveFor(mouthDepth);
    jointScale[0] = perspectiveFor(displayDepth) * sizeCue;
    jointX[0] = pivotX + stepX * bridleWorld * jointScale[0];
    jointY[0] = pivotY + stepY * bridleWorld * jointScale[0];
    final hangStep = math.cos(
      windSockAerialElevationDegrees * math.pi / 180,
    );
    // FB Changed (20261216): a hanging band moves down, away from the camera,
    // in the raised view, so the tail shrinks a little with depth.
    final hangDepth = math.sin(
      windSockAerialElevationDegrees * math.pi / 180,
    );
    for (var j = 0; j < windSockBandCount; j++) {
      if (j < filledCount) {
        // FB Changed (20261216): move the display depth along the horizontal
        // part of the filled band. The old world lines are kept, commented,
        // for history.
        // worldEast += dirEast * bandWorld;
        // worldNorth += dirNorth * bandWorld;
        // worldUp += dirUp * bandWorld;
        displayDepth += horizontalDepth * liftSin * bandWorld;
        jointX[j + 1] = jointX[j] + stepX * bandWorld * jointScale[j];
        jointY[j + 1] = jointY[j] + stepY * bandWorld * jointScale[j];
      } else {
        // An empty band hangs straight down from the joint before it.
        // FB Changed (20261216): the old worldUp line is kept, commented, for
        // history.
        // worldUp -= bandWorld;
        displayDepth -= hangDepth * bandWorld;
        jointX[j + 1] = jointX[j];
        jointY[j + 1] = jointY[j] + hangStep * bandWorld * jointScale[j];
      }
      // FB Changed (20261215): take the joint depth from the turned aerial
      // view. The old direct call is kept, commented, for history.
      // final joint = windSockProjectWorld(worldEast, worldNorth, worldUp);
      // FB Changed (20261216): scale each joint from the display depth and the
      // low speed size cue. The old projection lines are kept, commented, for
      // history.
      // final joint = projectAerial(worldEast, worldNorth, worldUp);
      // jointScale[j + 1] = perspectiveFor(joint.$3);
      jointScale[j + 1] = perspectiveFor(displayDepth) * sizeCue;
    }
    final sideX = List<double>.filled(windSockBandCount, 0);
    final sideY = List<double>.filled(windSockBandCount, 0);
    var segmentsOk = true;
    for (var i = 0; i < windSockBandCount; i++) {
      final dx = jointX[i + 1] - jointX[i];
      final dy = jointY[i + 1] - jointY[i];
      final len = math.sqrt(dx * dx + dy * dy);
      if (!len.isFinite || len < 1e-6) {
        segmentsOk = false;
        break;
      }
      sideX[i] = -dy / len;
      sideY[i] = dx / len;
    }
    if (segmentsOk) {
      final jointSideX = List<double>.filled(windSockBandCount + 1, 0);
      final jointSideY = List<double>.filled(windSockBandCount + 1, 0);
      for (var j = 0; j <= windSockBandCount; j++) {
        if (j == 0) {
          jointSideX[j] = sideX[0];
          jointSideY[j] = sideY[0];
        } else if (j == windSockBandCount) {
          jointSideX[j] = sideX[windSockBandCount - 1];
          jointSideY[j] = sideY[windSockBandCount - 1];
        } else {
          final sx = sideX[j - 1] + sideX[j];
          final sy = sideY[j - 1] + sideY[j];
          final sl = math.sqrt(sx * sx + sy * sy);
          if (sl.isFinite && sl > 1e-6) {
            jointSideX[j] = sx / sl;
            jointSideY[j] = sy / sl;
          } else {
            jointSideX[j] = sideX[j];
            jointSideY[j] = sideY[j];
          }
        }
      }
      final cornerAX = List<double>.filled(windSockBandCount + 1, 0);
      final cornerAY = List<double>.filled(windSockBandCount + 1, 0);
      final cornerBX = List<double>.filled(windSockBandCount + 1, 0);
      final cornerBY = List<double>.filled(windSockBandCount + 1, 0);
      var inside = true;
      const eps = 1e-6;
      for (var j = 0; j <= windSockBandCount; j++) {
        final half =
            (mouthHalf + (tipHalf - mouthHalf) * (j / windSockBandCount)) *
            jointScale[j];
        cornerAX[j] = jointX[j] + jointSideX[j] * half;
        cornerAY[j] = jointY[j] + jointSideY[j] * half;
        cornerBX[j] = jointX[j] - jointSideX[j] * half;
        cornerBY[j] = jointY[j] - jointSideY[j] * half;
        final corners = <(double, double)>[
          (cornerAX[j], cornerAY[j]),
          (cornerBX[j], cornerBY[j]),
        ];
        for (final corner in corners) {
          if (corner.$1 < margin - eps ||
              corner.$1 > safeWidth - margin + eps ||
              corner.$2 < margin - eps ||
              corner.$2 > safeHeight - margin + eps) {
            inside = false;
          }
        }
      }
      if (inside) {
        bands = <WindSockBand>[
          for (var i = 0; i < windSockBandCount; i++)
            WindSockBand(
              mouthA: WindSockPoint(cornerAX[i], cornerAY[i]),
              mouthB: WindSockPoint(cornerBX[i], cornerBY[i]),
              tipA: WindSockPoint(cornerAX[i + 1], cornerAY[i + 1]),
              tipB: WindSockPoint(cornerBX[i + 1], cornerBY[i + 1]),
              isWhite: windSockBandIsWhite[i],
              filled: i < filledCount,
            ),
        ];
        break;
      }
    }
    bandWorld *= 0.86;
  }

  return WindSockShape(
    pivotX: pivotX,
    pivotY: pivotY,
    bands: bands,
    behindPole: behindPole,
    filledCount: filledCount,
    depth: depth,
    axisX: axisX,
    axisY: axisY,
  );
}
