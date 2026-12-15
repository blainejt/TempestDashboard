// Tempest Console
// FB Changed (20261213): created this file. It maps a wind speed to one of
// seven wind sock shapes. The thresholds are in miles per hour because an
// airport wind sock is fully extended near 17 mph. The tile still shows the
// owner's chosen wind unit; only the icon decision uses mph.

// FB Changed (20261213): the sock axis needs sin and cos.
import 'dart:math' as math;

/// The seven shapes drawn by the wind tile. Each shape has its own mouth size
/// and extension, so the icon changes as the measured wind rises.
enum WindSockStage { calm, light, gentle, moderate, fresh, strong, gale }

/// One metre per second in miles per hour.
const double metresPerSecondToMph = 2.2369362920544;

/// The icon stage for a measured wind speed. A bad value (negative, NaN or
/// infinite) is a calm sock, never a crash.
WindSockStage windSockStageFor(double metresPerSecond) {
  if (!metresPerSecond.isFinite || metresPerSecond <= 0) {
    return WindSockStage.calm;
  }
  final mph = metresPerSecond * metresPerSecondToMph;
  if (mph < 3) {
    return WindSockStage.calm;
  }
  if (mph < 8) {
    return WindSockStage.light;
  }
  if (mph < 13) {
    return WindSockStage.gentle;
  }
  if (mph < 19) {
    return WindSockStage.moderate;
  }
  if (mph < 25) {
    return WindSockStage.fresh;
  }
  if (mph < 32) {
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

// FB Changed (20261215): the sock geometry is pure so tests can check it. The
// cloth attaches at the top of the pole, at this part of the sock box height.
const double windSockPivotFraction = 0.22;

// FB Changed (20261215): the cloth length never exceeds this part of the sock
// box height.
const double windSockMaxLengthFraction = 0.45;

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
