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
const double windSockPivotFraction = 0.22;

// FB Changed (20261215): the cloth length never exceeds this part of the sock
// box height.
const double windSockMaxLengthFraction = 0.45;

/// FB Changed (20261215): the number of white stripes on a sock for a wind
/// speed in knots. Each fully extended stripe is about 3 knots: one at 3, two
/// at 6, three at 9, four at 12 and five at 15 or more. A calm or bad wind has
/// no extended stripe.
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
