// Tempest Dashboard
// FB Changed (20261225): created this file. It draws the Moon for the Moon tile.
// FB Changed (20261225): the tile now uses the real NASA Lunar Reconnaissance
// Orbiter color picture, projected to a full near-side disc and bundled as
// assets/moon/moon_near_side.jpg. The old PNG path is kept, commented, for
// history.
// assets/moon/moon_near_side.png. The painter draws that picture when it is
// ready, with the phase lighting over it. The old surface, made of drawn maria,
// highlands, craters and Tycho rays, stays as the fallback. The day side follows
// the true terminator ellipse for the phase, and the night side stays faintly
// visible as earthshine.

import 'dart:math' as math;
// FB Changed (20261225): Float64List carries the unit disc transform for the
// precomputed mare paths.
import 'dart:typed_data';
import 'dart:ui' as ui;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

// FB Changed (20261225): wraps a phase into the range 0 to 1. A bad value
// falls back to a full moon, so the tile still shows a clear Moon.
double normaliseMoonPhase(double phase) {
  if (!phase.isFinite) {
    return 0.5;
  }
  final double wrapped = phase % 1.0;
  return wrapped < 0 ? wrapped + 1.0 : wrapped;
}

// FB Changed (20261225): a repaint key for the phase, rounded to 1/10000 of a
// lunation. A smaller change moves the terminator by less than a pixel at tile
// size, so a parent rebuild with the same moon does not repaint the surface.
int _moonPhasePaintKey(double phase) {
  final double value = normaliseMoonPhase(phase);
  return (value * 10000).round() % 10000;
}

// FB Changed (20261225): the lit part of the Moon at a phase. The outer edge
// follows the visible limb and the inner edge follows the terminator ellipse.
// Waxing light is on the right; waning light is on the left. At phase 0 the
// path has no area, and at phase 0.5 it covers the full disc.
Path moonLitPath(Offset centre, double radius, double phase) {
  final Path path = Path();
  if (!centre.dx.isFinite ||
      !centre.dy.isFinite ||
      !radius.isFinite ||
      radius <= 0) {
    return path;
  }
  final double value = normaliseMoonPhase(phase);
  final bool waxing = value < 0.5;
  final double limbSide = waxing ? 1.0 : -1.0;
  // FB Changed (20261225): the terminator is a half ellipse across the disc.
  // Its width is the cosine of the phase angle, with the side mirrored for
  // the waning half.
  final double terminatorSide = waxing ? 1.0 : -1.0;
  final double terminatorWidth =
      terminatorSide * math.cos(2 * math.pi * value);
  const int steps = 72;
  final List<Offset> limb = <Offset>[];
  final List<Offset> terminator = <Offset>[];
  for (int i = 0; i <= steps; i++) {
    final double y = -1.0 + 2.0 * i / steps;
    final double width = math.sqrt(math.max(0.0, 1.0 - y * y));
    limb.add(
      Offset(
        centre.dx + radius * limbSide * width,
        centre.dy + radius * y,
      ),
    );
    terminator.add(
      Offset(
        centre.dx + radius * terminatorWidth * width,
        centre.dy + radius * y,
      ),
    );
  }
  path.moveTo(limb.first.dx, limb.first.dy);
  for (final Offset point in limb.skip(1)) {
    path.lineTo(point.dx, point.dy);
  }
  for (final Offset point in terminator.reversed) {
    path.lineTo(point.dx, point.dy);
  }
  path.close();
  return path;
}

// FB Changed (20261225): the mare data now forms connected seas instead of
// separate round spots. Each shape is the union of a few overlapping ellipses,
// so it has an uneven outline like the lunar maria. The coordinates use x to
// the right and y down, with the disc radius as 1. The places follow the near
// side of the Moon: Procellarum, Imbrium, Serenitatis, Tranquillitatis,
// Crisium, Fecunditatis, Nectaris, Nubium, Humorum, Frigoris and Vaporum.
// The old single spot class and list are kept, commented, for history.
/*
class _MareSpot {
  const _MareSpot(
    this.x,
    this.y,
    this.rx,
    this.ry,
    this.rotation,
    this.tone,
  );

  final double x;
  final double y;
  final double rx;
  final double ry;
  final double rotation;
  final int tone;
}

const List<_MareSpot> _mareSpots = <_MareSpot>[
  _MareSpot(-0.56, -0.20, 0.28, 0.43, -0.20, 0),
  _MareSpot(-0.70, -0.42, 0.14, 0.18, 0.25, 0),
  _MareSpot(-0.32, -0.44, 0.30, 0.25, 0.22, 0),
  _MareSpot(-0.30, -0.56, 0.20, 0.15, -0.15, 1),
  _MareSpot(-0.05, -0.83, 0.38, 0.055, 0.04, 1),
  _MareSpot(0.25, -0.47, 0.18, 0.16, 0.10, 0),
  _MareSpot(0.47, -0.22, 0.21, 0.16, -0.35, 0),
  _MareSpot(0.36, -0.31, 0.12, 0.11, 0.20, 1),
  _MareSpot(0.76, -0.32, 0.10, 0.09, 0.10, 0),
  _MareSpot(0.70, 0.10, 0.14, 0.16, 0.20, 1),
  _MareSpot(0.52, 0.23, 0.10, 0.09, -0.20, 1),
  _MareSpot(-0.28, 0.34, 0.19, 0.16, 0.35, 0),
  _MareSpot(-0.57, 0.35, 0.12, 0.11, -0.10, 0),
  _MareSpot(-0.10, 0.10, 0.14, 0.10, 0.40, 1),
];
*/
class _MareLobe {
  const _MareLobe(
    this.x,
    this.y,
    this.rx,
    this.ry,
    this.rotation,
  );

  final double x;
  final double y;
  final double rx;
  final double ry;
  final double rotation;
}

class _MareShape {
  const _MareShape(this.tone, this.lobes);

  final int tone;
  final List<_MareLobe> lobes;
}

const List<_MareShape> _mareShapes = <_MareShape>[
  // Oceanus Procellarum with Mare Imbrium and their connecting bays.
  _MareShape(0, <_MareLobe>[
    _MareLobe(-0.58, -0.10, 0.21, 0.35, -0.18),
    _MareLobe(-0.66, -0.36, 0.15, 0.16, 0.20),
    _MareLobe(-0.52, -0.36, 0.15, 0.17, 0.35),
    _MareLobe(-0.67, 0.14, 0.13, 0.17, -0.25),
    _MareLobe(-0.42, 0.02, 0.15, 0.18, 0.25),
    _MareLobe(-0.31, -0.48, 0.19, 0.18, 0.30),
    _MareLobe(-0.36, -0.61, 0.16, 0.11, -0.05),
    _MareLobe(-0.18, -0.37, 0.12, 0.13, 0.40),
  ]),
  // Mare Serenitatis with Mare Tranquillitatis.
  _MareShape(0, <_MareLobe>[
    _MareLobe(0.25, -0.46, 0.14, 0.15, 0.08),
    _MareLobe(0.29, -0.38, 0.07, 0.08, 0.30),
    _MareLobe(0.44, -0.22, 0.16, 0.18, -0.45),
    _MareLobe(0.34, -0.30, 0.09, 0.10, 0.00),
    _MareLobe(0.55, -0.05, 0.09, 0.11, -0.25),
    _MareLobe(0.49, -0.30, 0.08, 0.09, -0.20),
  ]),
  // Mare Crisium.
  _MareShape(0, <_MareLobe>[
    _MareLobe(0.81, -0.29, 0.105, 0.078, -0.06),
  ]),
  // Mare Fecunditatis with Mare Nectaris.
  _MareShape(1, <_MareLobe>[
    _MareLobe(0.74, 0.14, 0.12, 0.16, 0.10),
    _MareLobe(0.71, 0.02, 0.07, 0.08, 0.20),
    _MareLobe(0.79, 0.25, 0.07, 0.08, -0.10),
    _MareLobe(0.55, 0.27, 0.09, 0.08, -0.15),
    _MareLobe(0.62, 0.22, 0.07, 0.065, 0.20),
  ]),
  // Mare Nubium.
  _MareShape(0, <_MareLobe>[
    _MareLobe(-0.27, 0.35, 0.15, 0.13, 0.30),
    _MareLobe(-0.36, 0.27, 0.08, 0.075, 0.10),
    _MareLobe(-0.16, 0.43, 0.075, 0.07, -0.10),
    _MareLobe(-0.31, 0.46, 0.06, 0.06, 0.20),
  ]),
  // Mare Humorum.
  _MareShape(0, <_MareLobe>[
    _MareLobe(-0.56, 0.38, 0.11, 0.10, -0.20),
    _MareLobe(-0.49, 0.34, 0.055, 0.055, 0.00),
  ]),
  // Mare Frigoris, the thin northern sea.
  _MareShape(1, <_MareLobe>[
    _MareLobe(-0.36, -0.78, 0.19, 0.045, -0.14),
    _MareLobe(-0.08, -0.83, 0.19, 0.045, -0.02),
    _MareLobe(0.20, -0.80, 0.17, 0.045, 0.10),
    _MareLobe(0.40, -0.70, 0.11, 0.04, 0.28),
  ]),
  // Mare Vaporum and the smaller seas near the centre.
  _MareShape(1, <_MareLobe>[
    _MareLobe(0.07, -0.22, 0.075, 0.055, -0.25),
    _MareLobe(-0.38, 0.14, 0.075, 0.065, 0.20),
    _MareLobe(-0.34, -0.02, 0.055, 0.05, 0.10),
    _MareLobe(0.00, -0.06, 0.06, 0.04, 0.10),
  ]),
];

// FB Changed (20261225): the mare unions and their soft inner patches are built
// once in unit disc coordinates. Each paint only scales the ready path to the
// tile size, so the slow Path.combine work is not repeated on every repaint.
class _MareTextureSpot {
  const _MareTextureSpot(this.x, this.y, this.size, this.darker);

  final double x;
  final double y;
  final double size;
  final bool darker;
}

class _MarePath {
  _MarePath(this.tone, this.path, this.textures);

  final int tone;
  final Path path;
  final List<_MareTextureSpot> textures;
}

final List<_MarePath> _mareUnitPaths = _buildMareUnitPaths();

List<_MarePath> _buildMareUnitPaths() {
  final List<_MarePath> result = <_MarePath>[];
  for (int shapeIndex = 0; shapeIndex < _mareShapes.length; shapeIndex++) {
    final _MareShape shape = _mareShapes[shapeIndex];
    double sumX = 0.0;
    double sumY = 0.0;
    for (final _MareLobe lobe in shape.lobes) {
      sumX += lobe.x;
      sumY += lobe.y;
    }
    final double midX = sumX / shape.lobes.length;
    final double midY = sumY / shape.lobes.length;
    Path? combined;
    double span = 0.0;
    for (final _MareLobe lobe in shape.lobes) {
      final double dx = lobe.x - midX;
      final double dy = lobe.y - midY;
      span = math.max(
        span,
        math.sqrt(dx * dx + dy * dy) + math.max(lobe.rx, lobe.ry),
      );
      const int steps = 28;
      final Path oval = Path();
      final double cosR = math.cos(lobe.rotation);
      final double sinR = math.sin(lobe.rotation);
      for (int i = 0; i <= steps; i++) {
        final double angle = 2.0 * math.pi * i / steps;
        final double ex = math.cos(angle) * lobe.rx;
        final double ey = math.sin(angle) * lobe.ry;
        final double x = lobe.x + ex * cosR - ey * sinR;
        final double y = lobe.y + ex * sinR + ey * cosR;
        if (i == 0) {
          oval.moveTo(x, y);
        } else {
          oval.lineTo(x, y);
        }
      }
      oval.close();
      final Path? current = combined;
      if (current == null) {
        combined = oval;
      } else {
        try {
          combined = Path.combine(ui.PathOperation.union, current, oval);
        } catch (_) {
          // FB Changed (20261225): if a union fails on a platform, both shapes
          // still draw together with the same colour.
          current.addPath(oval, Offset.zero);
          combined = current;
        }
      }
    }
    final Path? shapePath = combined;
    if (shapePath == null) {
      continue;
    }
    final math.Random random = math.Random(700 + shapeIndex);
    final List<_MareTextureSpot> textures = <_MareTextureSpot>[];
    for (int i = 0; i < 4; i++) {
      final double angle = random.nextDouble() * math.pi * 2.0;
      final double distance = random.nextDouble() * span * 0.55;
      final double size = 0.035 + random.nextDouble() * 0.070;
      textures.add(
        _MareTextureSpot(
          midX + math.cos(angle) * distance,
          midY + math.sin(angle) * distance,
          size,
          i.isEven,
        ),
      );
    }
    result.add(_MarePath(shape.tone, shapePath, textures));
  }
  return result;
}

// FB Changed (20261225): the transform from unit disc coordinates to the tile
// disc, in the column-major order Path.transform expects.
Float64List _discTransform(Offset centre, double radius) {
  final Float64List matrix = Float64List(16);
  matrix[0] = radius;
  matrix[5] = radius;
  matrix[10] = 1.0;
  matrix[15] = 1.0;
  matrix[12] = centre.dx;
  matrix[13] = centre.dy;
  return matrix;
}

// FB Changed (20261225): one named crater: position and size in disc units,
// and a strength for the bright rim and the dark floor.
class _CraterSpot {
  const _CraterSpot(this.x, this.y, this.size, this.strength);

  final double x;
  final double y;
  final double size;
  final double strength;
}

const List<_CraterSpot> _craters = <_CraterSpot>[
  _CraterSpot(-0.17, 0.64, 0.040, 1.0), // Tycho
  _CraterSpot(-0.26, 0.06, 0.046, 0.95), // Copernicus
  _CraterSpot(-0.48, 0.08, 0.030, 0.85), // Kepler
  _CraterSpot(-0.56, -0.13, 0.026, 1.0), // Aristarchus
  _CraterSpot(-0.11, -0.61, 0.044, 0.75), // Plato
  _CraterSpot(-0.33, 0.79, 0.036, 0.75), // Clavius
  _CraterSpot(-0.50, 0.32, 0.026, 0.7), // Gassendi
  _CraterSpot(-0.55, 0.57, 0.034, 0.65), // Bailly
  _CraterSpot(-0.71, 0.53, 0.033, 0.6), // Schickard
  _CraterSpot(-0.82, 0.02, 0.032, 0.7), // Grimaldi
  _CraterSpot(0.58, 0.26, 0.030, 0.8), // Langrenus
  _CraterSpot(0.39, 0.19, 0.027, 0.8), // Theophilus
  _CraterSpot(0.67, 0.33, 0.024, 0.65), // Petavius
  _CraterSpot(0.62, -0.05, 0.018, 0.65), // Taruntius
  _CraterSpot(-0.22, -0.27, 0.022, 0.6), // Eratosthenes
  _CraterSpot(-0.15, -0.33, 0.026, 0.55), // Archimedes
];

// FB Changed (20261225): the highland mottle and fine speckle positions are
// built once with fixed seeds. Each paint uses the same list, so the surface
// stays the same and no random numbers are drawn on the paint path.
class _MottleSpot {
  const _MottleSpot(this.x, this.y, this.size, this.alpha, this.lighter);

  final double x;
  final double y;
  final double size;
  final double alpha;
  final bool lighter;
}

final List<_MottleSpot> _mottleSpots = _buildMottleSpots();

List<_MottleSpot> _buildMottleSpots() {
  final math.Random random = math.Random(2601);
  final List<_MottleSpot> result = <_MottleSpot>[];
  for (int i = 0; i < 18; i++) {
    final double angle = random.nextDouble() * math.pi * 2.0;
    final double distance = math.sqrt(random.nextDouble()) * 0.82;
    final double size = 0.07 + random.nextDouble() * 0.10;
    final bool lighter = random.nextBool();
    result.add(
      _MottleSpot(
        math.cos(angle) * distance,
        math.sin(angle) * distance,
        size,
        lighter ? 0.050 : 0.040,
        lighter,
      ),
    );
  }
  return result;
}

class _SpeckleSpot {
  const _SpeckleSpot(this.x, this.y, this.size, this.alpha);

  final double x;
  final double y;
  final double size;
  final double alpha;
}

final List<_SpeckleSpot> _speckleSpots = _buildSpeckleSpots();

List<_SpeckleSpot> _buildSpeckleSpots() {
  final math.Random random = math.Random(20261225);
  final List<_SpeckleSpot> result = <_SpeckleSpot>[];
  for (int i = 0; i < 40; i++) {
    final double angle = random.nextDouble() * math.pi * 2.0;
    final double distance = math.sqrt(random.nextDouble()) * 0.93;
    final double size = 0.004 + random.nextDouble() * 0.010;
    final double alpha = 0.10 + random.nextDouble() * 0.16;
    result.add(
      _SpeckleSpot(
        math.cos(angle) * distance,
        math.sin(angle) * distance,
        size,
        alpha,
      ),
    );
  }
  return result;
}

// FB Changed (20261225): slightly more neutral grey tones, closer to the real
// Moon than the first blue-grey palette. The old colours are kept, commented,
// for history.
// const List<Color> _mareColours = <Color>[
//   Color(0xFF69737F),
//   Color(0xFF7B8591),
//   Color(0xFF8A939E),
// ];
const List<Color> _mareColours = <Color>[
  Color(0xFF646D78),
  Color(0xFF747D87),
  Color(0xFF848C96),
];

class MoonDiscPainter extends CustomPainter {
  // FB Changed (20261225): the painter can now take the loaded NASA Moon
  // picture. Without it, the old drawn surface stays as the fallback. The old
  // constructor line is kept, commented, for history.
  // MoonDiscPainter({required this.phase});
  // FB Changed (20261225): while the picture loads, a neutral grey placeholder
  // is shown. The old drawn surface is only the error fallback, when
  // showDrawnFallback is true. Direct painter callers still get the drawn
  // surface by default, so the old behaviour is the default.
  MoonDiscPainter({
    required this.phase,
    this.surface,
    this.showDrawnFallback = true,
    // FB Changed (20261225): true turns the whole Moon half a circle for
    // observers in the southern hemisphere, so the lit side and the dark side
    // match the view from there. False keeps the northern view, the old look.
    this.southern = false,
  });

  final double phase;
  // FB Changed (20261225): true when the observer is south of the equator.
  final bool southern;
  // FB Changed (20261225): the loaded NASA Moon picture, or null before the
  // picture is ready.
  final ui.Image? surface;
  // FB Changed (20261225): true only when the picture failed to load, so the
  // old drawn Moon can show as the error fallback.
  final bool showDrawnFallback;

  // FB Changed (20261225): the paint method now turns the whole Moon half a
  // circle when southern is true, so the lit side and the maria match the view
  // from the southern hemisphere. The old method header and size checks are
  // kept, commented, for history; the old body now lives in _paintMoon.
  /*
  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 2 ||
        size.height <= 2) {
      return;
    }
    final Offset centre = Offset(size.width / 2, size.height / 2);
    final double radius = math.min(size.width, size.height) / 2 - 1.0;
    if (!radius.isFinite || radius <= 1) {
      return;
    }
  */
  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 2 ||
        size.height <= 2) {
      return;
    }
    final Offset centre = Offset(size.width / 2, size.height / 2);
    final double radius = math.min(size.width, size.height) / 2 - 1.0;
    if (!radius.isFinite || radius <= 1) {
      return;
    }
    if (!southern) {
      _paintMoon(canvas, size, centre, radius);
      return;
    }
    canvas.save();
    try {
      canvas.translate(centre.dx, centre.dy);
      canvas.rotate(math.pi);
      canvas.translate(-centre.dx, -centre.dy);
      _paintMoon(canvas, size, centre, radius);
    } finally {
      canvas.restore();
    }
  }

  // FB Changed (20261225): draws the Moon in the northern view, or inside the
  // half turn that paint adds for the southern hemisphere. The rest of the old
  // paint body is unchanged.
  void _paintMoon(Canvas canvas, Size size, Offset centre, double radius) {
    // FB Changed (20261225): use the real NASA lunar picture when it is ready.
    // The old drawn surface below stays as the fallback.
    final ui.Image? image = surface;
    if (image != null) {
      _paintSurface(canvas, size, image);
      return;
    }
    // FB Changed (20261225): show a neutral grey placeholder while the NASA
    // picture loads, so the rejected spotted surface never flashes on screen.
    if (!showDrawnFallback) {
      _paintPlaceholder(canvas, size);
      return;
    }
    final double value = normaliseMoonPhase(phase);
    final Rect disc = Rect.fromCircle(center: centre, radius: radius);
    final Path discPath = Path()..addOval(disc);
    final Path lit = moonLitPath(centre, radius, value);

    // FB Changed (20261225): the full disc paints the highlands first, then
    // the maria, crater rays, craters and fine crater speckles. The night
    // overlay goes over this surface, so the dark side still shows it faintly
    // as earthshine instead of turning into a blank dot.
    canvas.save();
    canvas.clipPath(discPath);
    final Paint highlands = Paint()
      // FB Changed (20261225): the highlands use a more neutral light grey,
      // so the Moon does not look cream coloured. The old gradient is kept,
      // commented, for history.
      /*
      ..shader = const RadialGradient(
        center: Alignment(-0.30, -0.35),
        radius: 1.05,
        colors: <Color>[
          Color(0xFFF7F4EA),
          Color(0xFFE4E2DA),
          Color(0xFFB9BDC2),
        ],
        stops: <double>[0.0, 0.60, 1.0],
      ).createShader(disc);
      */
      ..shader = const RadialGradient(
        center: Alignment(-0.30, -0.35),
        radius: 1.05,
        colors: <Color>[
          Color(0xFFF4F2EC),
          Color(0xFFDDDDD9),
          Color(0xFFB1B6BB),
        ],
        stops: <double>[0.0, 0.58, 1.0],
      ).createShader(disc);
    canvas.drawCircle(centre, radius, highlands);
    // FB Changed (20261225): soft light and dark mottling breaks up the flat
    // highland base before the maria go on top.
    _drawMottling(canvas, centre, radius);
    _drawMaria(canvas, centre, radius);
    _drawRays(canvas, centre, radius);
    _drawCraters(canvas, centre, radius);
    _drawSpeckles(canvas, centre, radius);
    canvas.restore();

    // FB Changed (20261225): limb darkening, night side, earthshine and rim
    // now come from the shared _paintLighting helper, so the drawn and photo
    // Moons use one lighting pipeline. The old inline block is kept,
    // commented, for history.
    /*
    // Limb darkening makes the disc read as a sphere, not a flat circle.
    final Paint limb = Paint()
      ..shader = const RadialGradient(
        center: Alignment(0, 0),
        radius: 0.95,
        colors: <Color>[
          Color(0x00FFFFFF),
          Color(0x00FFFFFF),
          Color(0x55090F18),
        ],
        stops: <double>[0.0, 0.70, 1.0],
      ).createShader(disc);
    canvas.drawCircle(centre, radius, limb);

    // The night side is the disc with the lit path cut out. Its colour is a
    // dark blue-grey with a little transparency, so the maria and craters on
    // the dark side show through very softly.
    if (value != 0.5) {
      final Path night = Path()
        ..fillType = ui.PathFillType.evenOdd
        ..addOval(disc)
        ..addPath(lit, Offset.zero);
      final Paint nightPaint = Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.20, -0.25),
          radius: 1.05,
          colors: <Color>[
            Color(0xE6182A3C),
            Color(0xEF0A131E),
          ],
        ).createShader(disc);
      canvas.save();
      canvas.clipPath(night);
      canvas.drawCircle(centre, radius, nightPaint);
      // A faint blue earthshine lifts the middle of the dark side a little.
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.15, -0.20),
            radius: 1.0,
            colors: <Color>[
              Color(0x1F7FA6CC),
              Color(0x007FA6CC),
            ],
            stops: <double>[0.0, 0.95],
          ).createShader(disc),
      );
      canvas.restore();
    }
    canvas.restore();

    // A thin rim keeps the round edge clear on the dark tile background.
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: 0.20),
    );
    */
    _paintLighting(canvas, disc, centre, radius, lit, value);
  }

  // FB Changed (20261225): draws the real NASA lunar picture as the Moon
  // surface. The picture is a full near-side grey Moon; the phase lighting,
  // faint earthshine and rim go over it. The old drawn surface above stays as
  // the fallback for when the picture is not ready.
  void _paintSurface(Canvas canvas, Size size, ui.Image image) {
    final Offset centre = Offset(size.width / 2, size.height / 2);
    final double radius = math.min(size.width, size.height) / 2 - 1.0;
    if (!radius.isFinite ||
        radius <= 1 ||
        image.width <= 0 ||
        image.height <= 0) {
      return;
    }
    final double value = normaliseMoonPhase(phase);
    final Rect disc = Rect.fromCircle(center: centre, radius: radius);
    final Path discPath = Path()..addOval(disc);
    final Path lit = moonLitPath(centre, radius, value);

    canvas.save();
    canvas.clipPath(discPath);
    // Fit the square picture to the round disc. The picture has a clean
    // transparent edge, so the limb stays smooth at every tile size.
    final Rect src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    canvas.drawImageRect(
      image,
      src,
      disc,
      Paint()
        ..isAntiAlias = true
        ..filterQuality = FilterQuality.high,
    );
    canvas.restore();

    // FB Changed (20261225): limb darkening, night side, earthshine and rim
    // moved to the shared _paintLighting helper. The old inline block is kept,
    // commented, for history.
    /*
    // Subtle limb darkening makes the picture read as a sphere.
    final Paint limb = Paint()
      ..shader = const RadialGradient(
        colors: <Color>[
          Color(0x00FFFFFF),
          Color(0x00FFFFFF),
          Color(0x3D08111C),
        ],
        stops: <double>[0.0, 0.78, 1.0],
      ).createShader(disc);
    canvas.drawCircle(centre, radius, limb);

    // Night side: the disc minus the lit path. The dark blue-grey layer is
    // mostly opaque, so a little of the real surface shows through as
    // earthshine on the dark side.
    if (value != 0.5) {
      final Path night = Path()
        ..fillType = ui.PathFillType.evenOdd
        ..addOval(disc)
        ..addPath(lit, Offset.zero);
      final Paint nightPaint = Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.20, -0.25),
          radius: 1.05,
          colors: <Color>[
            Color(0xE3142638),
            Color(0xEE08111C),
          ],
        ).createShader(disc);
      canvas.save();
      canvas.clipPath(night);
      canvas.drawCircle(centre, radius, nightPaint);
      // A faint blue earthshine lifts the middle of the dark side a little.
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.15, -0.20),
            radius: 1.0,
            colors: <Color>[
              Color(0x1F7FA6CC),
              Color(0x007FA6CC),
            ],
            stops: <double>[0.0, 0.95],
          ).createShader(disc),
      );
      canvas.restore();
    }
    canvas.restore();

    // A thin rim keeps the round edge clear on the dark tile background.
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: 0.22),
    );
    */
    _paintLighting(canvas, disc, centre, radius, lit, value);
  }

  // FB Changed (20261225): one lighting pass shared by the photo Moon and the
  // drawn fallback. Limb darkening makes the disc read as a sphere; the night
  // side is the disc minus the lit path and keeps a faint earthshine; a thin
  // rim keeps the edge clear on the dark tile.
  void _paintLighting(
    Canvas canvas,
    Rect disc,
    Offset centre,
    double radius,
    Path lit,
    double value,
  ) {
    final Paint limb = Paint()
      ..shader = const RadialGradient(
        colors: <Color>[
          Color(0x00FFFFFF),
          Color(0x00FFFFFF),
          Color(0x3D08111C),
        ],
        stops: <double>[0.0, 0.78, 1.0],
      ).createShader(disc);
    canvas.drawCircle(centre, radius, limb);

    if (value != 0.5) {
      final Path night = Path()
        ..fillType = ui.PathFillType.evenOdd
        ..addOval(disc)
        ..addPath(lit, Offset.zero);
      final Paint nightPaint = Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.20, -0.25),
          radius: 1.05,
          colors: <Color>[
            Color(0xE3142638),
            Color(0xEE08111C),
          ],
        ).createShader(disc);
      canvas.save();
      canvas.clipPath(night);
      canvas.drawCircle(centre, radius, nightPaint);
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.15, -0.20),
            radius: 1.0,
            colors: <Color>[
              Color(0x1F7FA6CC),
              Color(0x007FA6CC),
            ],
            stops: <double>[0.0, 0.95],
          ).createShader(disc),
      );
      canvas.restore();
    }

    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: 0.22),
    );
  }

  // FB Changed (20261225): neutral grey sphere shown for the moment before the
  // NASA picture is decoded. It has no spots and is not white, so the first
  // frame never shows the rejected look.
  void _paintPlaceholder(Canvas canvas, Size size) {
    final Offset centre = Offset(size.width / 2, size.height / 2);
    final double radius = math.min(size.width, size.height) / 2 - 1.0;
    if (!radius.isFinite || radius <= 1) {
      return;
    }
    final double value = normaliseMoonPhase(phase);
    final Rect disc = Rect.fromCircle(center: centre, radius: radius);
    final Path discPath = Path()..addOval(disc);
    final Path lit = moonLitPath(centre, radius, value);
    canvas.save();
    canvas.clipPath(discPath);
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.25, -0.30),
          radius: 1.05,
          colors: <Color>[
            Color(0xFFB9BBBD),
            Color(0xFF8C9094),
            Color(0xFF5D6369),
          ],
          stops: <double>[0.0, 0.65, 1.0],
        ).createShader(disc),
    );
    canvas.restore();
    _paintLighting(canvas, disc, centre, radius, lit, value);
  }

  // FB Changed (20261225): soft light and dark patches across the highlands.
  // The seed is fixed, so the surface is the same on every paint.
  void _drawMottling(Canvas canvas, Offset centre, double radius) {
    // FB Changed (20261225): the soft patches come from the precomputed list.
    // The old random loop is kept, commented, for history.
    /*
    void _drawMottling(Canvas canvas, Offset centre, double radius) {
      // FB Changed (20261225): more, softer patches give the highlands a natural
      // uneven brightness. The old count is kept, commented, for history.
      // for (int i = 0; i < 16; i++) {
      final math.Random random = math.Random(2601);
      for (int i = 0; i < 26; i++) {
        final double angle = random.nextDouble() * math.pi * 2.0;
        final double distance = math.sqrt(random.nextDouble()) * 0.82;
        final Offset pos = Offset(
          centre.dx + math.cos(angle) * distance * radius,
          centre.dy + math.sin(angle) * distance * radius,
        );
        final double patch = radius * (0.07 + random.nextDouble() * 0.10);
        final bool lighter = random.nextBool();
        canvas.drawCircle(
          pos,
          patch,
          Paint()
            ..color = (lighter
                    ? const Color(0xFFFDFBF4)
                    : const Color(0xFF8F97A1))
                .withValues(alpha: lighter ? 0.050 : 0.040)
            ..maskFilter = ui.MaskFilter.blur(
              ui.BlurStyle.normal,
              math.max(0.8, patch * 0.45),
            ),
        );
      }
    }
    */
    for (final _MottleSpot spot in _mottleSpots) {
      final Offset pos = Offset(
        centre.dx + spot.x * radius,
        centre.dy + spot.y * radius,
      );
      final double patch = radius * spot.size;
      canvas.drawCircle(
        pos,
        patch,
        Paint()
          ..color = (spot.lighter
                  ? const Color(0xFFFDFBF4)
                  : const Color(0xFF8F97A1))
              .withValues(alpha: spot.alpha)
          ..maskFilter = ui.MaskFilter.blur(
            ui.BlurStyle.normal,
            math.max(0.8, patch * 0.45),
          ),
      );
    }
  }

  // FB Changed (20261225): paints each mare as one connected shape, built from
  // the union of its ellipse lobes, so the sea has an uneven natural outline
  // and no darker seams where its lobes overlap. The old per-spot loop is kept,
  // commented, for history.
  /*
  void _drawMaria(Canvas canvas, Offset centre, double radius) {
    for (final _MareSpot spot in _mareSpots) {
      final Offset pos = Offset(
        centre.dx + spot.x * radius,
        centre.dy + spot.y * radius,
      );
      final Color colour =
          _mareColours[spot.tone.clamp(0, _mareColours.length - 1)];
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(spot.rotation);
      final Rect oval = Rect.fromCenter(
        center: Offset.zero,
        width: spot.rx * 2.0 * radius,
        height: spot.ry * 2.0 * radius,
      );
      canvas.drawOval(
        oval,
        Paint()
          ..color = colour.withValues(alpha: 0.86)
          ..maskFilter = ui.MaskFilter.blur(
            ui.BlurStyle.normal,
            math.max(0.6, radius * 0.014),
          ),
      );
      // A darker inner patch gives the middle of the mare more depth.
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(0, -spot.ry * radius * 0.12),
          width: spot.rx * 1.20 * radius,
          height: spot.ry * 1.20 * radius,
        ),
        Paint()
          ..color = _mareColours[0].withValues(alpha: 0.24)
          ..maskFilter = ui.MaskFilter.blur(
            ui.BlurStyle.normal,
            math.max(0.8, radius * 0.035),
          ),
      );
      canvas.restore();
    }
  }
  */
  void _drawMaria(Canvas canvas, Offset centre, double radius) {
    // FB Changed (20261225): the mare paths and their inner patches are
    // precomputed in unit coordinates. The old per-paint build is kept,
    // commented, for history.
    /*
    void _drawMaria(Canvas canvas, Offset centre, double radius) {
      for (int shapeIndex = 0; shapeIndex < _mareShapes.length; shapeIndex++) {
        final _MareShape shape = _mareShapes[shapeIndex];
        Path? combined;
        for (final _MareLobe lobe in shape.lobes) {
          final Offset pos = Offset(
            centre.dx + lobe.x * radius,
            centre.dy + lobe.y * radius,
          );
          const int steps = 28;
          final Path oval = Path();
          final double cosR = math.cos(lobe.rotation);
          final double sinR = math.sin(lobe.rotation);
          for (int i = 0; i <= steps; i++) {
            final double angle = 2.0 * math.pi * i / steps;
            final double ex = math.cos(angle) * lobe.rx * radius;
            final double ey = math.sin(angle) * lobe.ry * radius;
            final double x = pos.dx + ex * cosR - ey * sinR;
            final double y = pos.dy + ex * sinR + ey * cosR;
            if (i == 0) {
              oval.moveTo(x, y);
            } else {
              oval.lineTo(x, y);
            }
          }
          oval.close();
          final Path? current = combined;
          if (current == null) {
            combined = oval;
          } else {
            try {
              combined = Path.combine(ui.PathOperation.union, current, oval);
            } catch (_) {
              // FB Changed (20261225): if a union fails on a platform, both
              // shapes still draw together with the same colour.
              current.addPath(oval, Offset.zero);
              combined = current;
            }
          }
        }
        final Path? shapePath = combined;
        if (shapePath == null) {
          continue;
        }
        final Color colour = _mareColours[shape.tone.clamp(
          0,
          _mareColours.length - 1,
        )];
        // FB Changed (20261225): a wider soft edge blends the maria into the
        // highlands, and a few soft patches inside the shape give the sea depth.
        // The old crisp edge values are kept, commented, for history.
        // ..color = colour.withValues(alpha: 0.92)
        // ..maskFilter = ui.MaskFilter.blur(
        //   ui.BlurStyle.normal,
        //   math.max(0.5, radius * 0.008),
        // ),
        canvas.drawPath(
          shapePath,
          Paint()
            ..color = colour.withValues(alpha: 0.88)
            ..maskFilter = ui.MaskFilter.blur(
              ui.BlurStyle.normal,
              math.max(0.8, radius * 0.020),
            ),
        );
        double sumX = 0.0;
        double sumY = 0.0;
        double span = 0.0;
        for (final _MareLobe lobe in shape.lobes) {
          sumX += lobe.x;
          sumY += lobe.y;
        }
        final Offset mid = Offset(
          centre.dx + (sumX / shape.lobes.length) * radius,
          centre.dy + (sumY / shape.lobes.length) * radius,
        );
        for (final _MareLobe lobe in shape.lobes) {
          final double dx =
              (centre.dx + lobe.x * radius - mid.dx) /
              math.max(radius, 1.0);
          final double dy =
              (centre.dy + lobe.y * radius - mid.dy) /
              math.max(radius, 1.0);
          span = math.max(
            span,
            math.sqrt(dx * dx + dy * dy) + math.max(lobe.rx, lobe.ry),
          );
        }
        canvas.save();
        canvas.clipPath(shapePath);
        final math.Random random = math.Random(700 + shapeIndex);
        for (int i = 0; i < 5; i++) {
          final double angle = random.nextDouble() * math.pi * 2.0;
          final double distance = random.nextDouble() * span * 0.55;
          final Offset pos = Offset(
            mid.dx + math.cos(angle) * distance * radius,
            mid.dy + math.sin(angle) * distance * radius,
          );
          final double patch = math.max(
            1.0,
            radius * (0.035 + random.nextDouble() * 0.070),
          );
          final bool darker = i.isEven;
          canvas.drawCircle(
            pos,
            patch,
            Paint()
              ..color =
                  (darker ? const Color(0xFF394551) : const Color(0xFFA7AFB8))
                      .withValues(alpha: darker ? 0.22 : 0.10)
              ..maskFilter = ui.MaskFilter.blur(
                ui.BlurStyle.normal,
                math.max(0.8, patch * 0.55),
              ),
          );
        }
        canvas.restore();
      }
    }
    */
    final Float64List transform = _discTransform(centre, radius);
    for (final _MarePath shape in _mareUnitPaths) {
      final Path shapePath = shape.path.transform(transform);
      final Color colour = _mareColours[shape.tone.clamp(
        0,
        _mareColours.length - 1,
      )];
      canvas.drawPath(
        shapePath,
        Paint()
          ..color = colour.withValues(alpha: 0.88)
          ..maskFilter = ui.MaskFilter.blur(
            ui.BlurStyle.normal,
            math.max(0.8, radius * 0.020),
          ),
      );
      canvas.save();
      canvas.clipPath(shapePath);
      for (final _MareTextureSpot spot in shape.textures) {
        final Offset pos = Offset(
          centre.dx + spot.x * radius,
          centre.dy + spot.y * radius,
        );
        final double patch = math.max(1.0, radius * spot.size);
        canvas.drawCircle(
          pos,
          patch,
          Paint()
            ..color =
                (spot.darker
                        ? const Color(0xFF394551)
                        : const Color(0xFFA7AFB8))
                    .withValues(alpha: spot.darker ? 0.22 : 0.10)
            ..maskFilter = ui.MaskFilter.blur(
              ui.BlurStyle.normal,
              math.max(0.8, patch * 0.55),
            ),
        );
      }
      canvas.restore();
    }
  }

  // FB Changed (20261225): the bright rays that spread from Tycho across the
  // southern and central near side.
  void _drawRays(Canvas canvas, Offset centre, double radius) {
    final Offset origin = Offset(
      centre.dx - 0.17 * radius,
      centre.dy + 0.64 * radius,
    );
    const List<Offset> ends = <Offset>[
      Offset(-0.86, 0.16),
      Offset(-0.62, -0.30),
      Offset(-0.32, -0.72),
      Offset(0.04, -0.56),
      Offset(0.36, -0.22),
      Offset(0.60, 0.16),
      Offset(0.52, 0.60),
      Offset(0.18, 0.84),
      Offset(-0.50, 0.76),
      Offset(-0.78, 0.58),
      Offset(0.74, 0.42),
    ];
    // FB Changed (20261225): a soft bright blanket around Tycho and stronger
    // rays make the ray system read on both light and dark ground. The old
    // values and the two extra ray ends are new. The old ray paint is kept,
    // commented, for history.
    // ..color = Colors.white.withValues(alpha: 0.22)
    // ..strokeWidth = math.max(0.7, radius * 0.016)
    canvas.drawCircle(
      origin,
      radius * 0.26,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.08)
        ..maskFilter = ui.MaskFilter.blur(
          ui.BlurStyle.normal,
          math.max(0.8, radius * 0.12),
        ),
    );
    // FB Changed (20261225): the rays now sit between the two earlier passes:
    // bright enough to read, soft enough not to look like lines. The old
    // values are kept, commented, for history.
    // ..color = Colors.white.withValues(alpha: 0.30)
    // ..strokeWidth = math.max(0.8, radius * 0.020)
    // ..maskFilter = ui.MaskFilter.blur(
    //   ui.BlurStyle.normal,
    //   math.max(0.5, radius * 0.010),
    // ),
    // ..color = Colors.white.withValues(alpha: 0.20)
    // ..strokeWidth = math.max(0.8, radius * 0.015)
    // ..maskFilter = ui.MaskFilter.blur(
    //   ui.BlurStyle.normal,
    //   math.max(0.8, radius * 0.022),
    // ),
    final Paint ray = Paint()
      ..color = Colors.white.withValues(alpha: 0.26)
      ..strokeWidth = math.max(0.8, radius * 0.018)
      ..strokeCap = StrokeCap.round
      ..maskFilter = ui.MaskFilter.blur(
        ui.BlurStyle.normal,
        math.max(0.6, radius * 0.014),
      );
    for (final Offset end in ends) {
      canvas.drawLine(
        origin,
        Offset(centre.dx + end.dx * radius, centre.dy + end.dy * radius),
        ray,
      );
    }
  }

  // FB Changed (20261225): the named craters. Each has a soft bright blanket,
  // a dark floor and a bright rim on the side away from the shadow.
  void _drawCraters(Canvas canvas, Offset centre, double radius) {
    for (final _CraterSpot crater in _craters) {
      final Offset pos = Offset(
        centre.dx + crater.x * radius,
        centre.dy + crater.y * radius,
      );
      final double craterRadius = math.max(1.0, crater.size * radius);
      final double strength = crater.strength.clamp(0.0, 1.0).toDouble();
      // FB Changed (20261225): softer crater rims and floors, so the craters
      // blend into the surface instead of looking like white rings. The old
      // values are kept, commented, for history.
      // alpha: 0.10 * strength, ... alpha: 0.46 * strength,
      // strokeWidth: math.max(0.7, craterRadius * 0.30),
      // color: Colors.white.withValues(alpha: 0.58 * strength),
      canvas.drawCircle(
        pos,
        craterRadius * 1.9,
        Paint()
          ..color = const Color(0xFFF4F2EC).withValues(
            alpha: 0.075 * strength,
          )
          ..maskFilter = ui.MaskFilter.blur(
            ui.BlurStyle.normal,
            craterRadius * 0.85,
          ),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: pos.translate(craterRadius * 0.08, craterRadius * 0.10),
          width: craterRadius * 1.85,
          height: craterRadius * 1.70,
        ),
        Paint()
          ..color = const Color(0xFF56606C).withValues(
            alpha: 0.34 * strength,
          )
          ..maskFilter = ui.MaskFilter.blur(
            ui.BlurStyle.normal,
            math.max(0.4, craterRadius * 0.16),
          ),
      );
      canvas.drawArc(
        Rect.fromCircle(center: pos, radius: craterRadius),
        math.pi * 0.92,
        math.pi * 0.88,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.6, craterRadius * 0.22)
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.34 * strength),
      );
      canvas.drawCircle(
        pos.translate(-craterRadius * 0.22, craterRadius * 0.22),
        craterRadius * 0.26,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.16 * strength)
          ..maskFilter = ui.MaskFilter.blur(
            ui.BlurStyle.normal,
            math.max(0.3, craterRadius * 0.18),
          ),
      );
    }
  }

  // FB Changed (20261225): a fixed set of small craters fills the highlands
  // with fine detail. The seed is fixed, so the Moon looks the same on every
  // paint and refresh.
  void _drawSpeckles(Canvas canvas, Offset centre, double radius) {
    // FB Changed (20261225): many small soft pits with a faint light edge
    // replace the ringed dots, so the fine craters read as texture and not as
    // bubbles. The old loop is kept, commented, for history.
    /*
    final math.Random random = math.Random(20261225);
    for (int i = 0; i < 24; i++) {
      final double angle = random.nextDouble() * math.pi * 2.0;
      final double distance = math.sqrt(random.nextDouble()) * 0.90;
      final Offset pos = Offset(
        centre.dx + math.cos(angle) * distance * radius,
        centre.dy + math.sin(angle) * distance * radius,
      );
      final double speckle = math.max(
        0.7,
        radius * (0.006 + random.nextDouble() * 0.012),
      );
      final double alpha = 0.12 + random.nextDouble() * 0.18;
      canvas.drawCircle(
        pos,
        speckle,
        Paint()
          ..color = const Color(0xFF67717D).withValues(alpha: alpha),
      );
      canvas.drawArc(
        Rect.fromCircle(center: pos, radius: speckle),
        math.pi * 0.90,
        math.pi * 0.95,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.6, speckle * 0.55)
          ..color = Colors.white.withValues(alpha: alpha * 1.4),
      );
    }
    */
    // FB Changed (20261225): the fine craters come from the precomputed list
    // of 40 spots. The old loop with 64 spots is kept, commented, for history.
    /*
    final math.Random random = math.Random(20261225);
    for (int i = 0; i < 64; i++) {
      final double angle = random.nextDouble() * math.pi * 2.0;
      final double distance = math.sqrt(random.nextDouble()) * 0.93;
      final Offset pos = Offset(
        centre.dx + math.cos(angle) * distance * radius,
        centre.dy + math.sin(angle) * distance * radius,
      );
      final double speckle = math.max(
        0.5,
        radius * (0.004 + random.nextDouble() * 0.010),
      );
      final double alpha = 0.10 + random.nextDouble() * 0.16;
      canvas.drawCircle(
        pos,
        speckle,
        Paint()
          ..color = const Color(0xFF5F6874).withValues(alpha: alpha)
          ..maskFilter = ui.MaskFilter.blur(
            ui.BlurStyle.normal,
            math.max(0.2, speckle * 0.30),
          ),
      );
      canvas.drawCircle(
        pos.translate(-speckle * 0.40, -speckle * 0.40),
        speckle * 0.48,
        Paint()
          ..color = Colors.white.withValues(alpha: alpha * 0.85)
          ..maskFilter = ui.MaskFilter.blur(
            ui.BlurStyle.normal,
            math.max(0.2, speckle * 0.20),
          ),
      );
    }
    */
    for (final _SpeckleSpot spot in _speckleSpots) {
      final Offset pos = Offset(
        centre.dx + spot.x * radius,
        centre.dy + spot.y * radius,
      );
      final double speckle = math.max(0.5, radius * spot.size);
      final double alpha = spot.alpha;
      canvas.drawCircle(
        pos,
        speckle,
        Paint()
          ..color = const Color(0xFF5F6874).withValues(alpha: alpha)
          ..maskFilter = ui.MaskFilter.blur(
            ui.BlurStyle.normal,
            math.max(0.2, speckle * 0.30),
          ),
      );
      canvas.drawCircle(
        pos.translate(-speckle * 0.40, -speckle * 0.40),
        speckle * 0.48,
        Paint()
          ..color = Colors.white.withValues(alpha: alpha * 0.85)
          ..maskFilter = ui.MaskFilter.blur(
            ui.BlurStyle.normal,
            math.max(0.2, speckle * 0.20),
          ),
      );
    }
  }

  @override
  // FB Changed (20261225): compare the rounded phase, so a parent rebuild with
  // the same moon does not repaint the detailed disc. The old raw compare is
  // kept, commented, for history.
  // oldDelegate.phase != phase;
  // FB Changed (20261225): the picture also triggers a repaint when it loads
  // or changes. The old phase-only line is kept, commented, for history.
  // _moonPhasePaintKey(oldDelegate.phase) != _moonPhasePaintKey(phase);
  // FB Changed (20261225): the fallback mode also triggers a repaint. The old
  // phase and picture check is kept, commented, for history.
  // oldDelegate.surface != surface ||
  // _moonPhasePaintKey(oldDelegate.phase) != _moonPhasePaintKey(phase);
  bool shouldRepaint(covariant MoonDiscPainter oldDelegate) =>
      oldDelegate.surface != surface ||
      // FB Changed (20261225): a hemisphere change turns the Moon and repaints.
      oldDelegate.southern != southern ||
      oldDelegate.showDrawnFallback != showDrawnFallback ||
      _moonPhasePaintKey(oldDelegate.phase) != _moonPhasePaintKey(phase);
}
