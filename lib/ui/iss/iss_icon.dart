// Tempest Dashboard
// FB Changed (20261221): created this file. It draws a small replica of the
// International Space Station for the top right corner of the ISS spotting
// tile. The station drifts on a slow arc across its small box, so it looks
// like the station is passing overhead. It works on the device with no
// network call and no new package.

import 'dart:math' as math;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

// FB Changed (20261221): the share of the pass used for the fade in at the
// start and the fade out at the end. With the 7 second pass that is about
// 1 second each. The station is fully clear in between, and it is clear at
// the wrap point, so the loop restart is not seen.
// FB Changed (20261221): the owner asked for a slower pass. The pass is now
// 14 seconds, so each fade is about 2 seconds.
const double issIconFadeFraction = 0.15;

// FB Changed (20261221): the length of one pass across the box. The fade
// time at each end is this length times issIconFadeFraction.
// FB Changed (20261221): the pass is doubled to 14 seconds, as asked. The old
// 7 second line is kept, commented, for history.
// const Duration issIconPassDuration = Duration(seconds: 7);
const Duration issIconPassDuration = Duration(seconds: 14);

// FB Changed (20261221): the opacity of the station at a pass point t, from
// 0.0 at the start to 1.0 in the middle and back to 0.0 at the end. The fade
// hides the jump from the right end of the box to the left start.
double issIconOpacity(double t) {
  final v = t.clamp(0.0, 1.0).toDouble();
  final fadeIn = (v / issIconFadeFraction).clamp(0.0, 1.0).toDouble();
  final fadeOut = ((1.0 - v) / issIconFadeFraction).clamp(0.0, 1.0).toDouble();
  return math.min(fadeIn, fadeOut);
}

/// FB Changed (20261221): a small drawn ISS that passes across its box. The
/// drawing is a truss, four pairs of solar wings, radiators and the central
/// modules. When the system asks for reduced motion, the icon stays still in
/// the middle of its box.
/// FB Changed (20261221): the station fades in at the start, moves across and
/// fades out at the end, so the loop restart is not seen. The small size
/// growth stays in the middle of the pass.
/// FB Changed (20261228): on Android the pass always runs, so the icon keeps
/// its motion when the platform animation scale is off. Only the iOS Reduce
/// Motion setting stops the station in the middle of its box.
class IssPassingIcon extends StatefulWidget {
  const IssPassingIcon({
    super.key,
    this.width = 64.0,
    this.height = 30.0,
  });

  final double width;
  final double height;

  @override
  State<IssPassingIcon> createState() => _IssPassingIconState();
}

class _IssPassingIconState extends State<IssPassingIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      // FB Changed (20261228): the pass keeps its 14 second length on every
      // platform, even when Android reports animations disabled, so the
      // station pass does not turn into a short flicker. This line is new.
      animationBehavior: AnimationBehavior.preserve,
      // FB Changed (20261221): the pass length now has a name, so the fade
      // comment can point to it. The old line is kept, commented, for history.
      // duration: const Duration(seconds: 7),
      duration: issIconPassDuration,
    );
    _controller.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // FB Changed (20261221): respect the system reduced motion choice. The
    // station still shows, at the middle of the arc, without any movement.
    // FB Changed (20261228): the stop now checks reduceMotion, the iOS Reduce
    // Motion flag. On Android disableAnimations also follows the developer
    // transition animation scale and stopped the icon on the tablet with
    // Remove animations off, so the pass now always runs on Android. The old
    // line is kept, commented, for history.
    // final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final reduced = MediaQuery.maybeOf(context)?.reduceMotion ?? false;
    if (reduced) {
      _controller.stop();
      _controller.value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.width.isFinite && widget.width > 0
        ? widget.width
        : 64.0;
    final height = widget.height.isFinite && widget.height > 0
        ? widget.height
        : 30.0;
    return Semantics(
      label: 'International Space Station passing overhead',
      image: true,
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(width, height),
          painter: _IssPassingIconPainter(progress: _controller),
        ),
      ),
    );
  }
}

/// FB Changed (20261221): paints the station at the point of its slow pass.
/// The shape is kept simple so it stays clear at about 64 by 30 pixels.
class _IssPassingIconPainter extends CustomPainter {
  _IssPassingIconPainter({required this.progress})
    : super(repaint: progress);

  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }
    // FB Changed (20261221): t is a plain double now, for issIconOpacity. The
    // old line is kept, commented, for history.
    // final t = progress.value.clamp(0.0, 1.0);
    final t = progress.value.clamp(0.0, 1.0).toDouble();
    final travel = size.width * 0.20;
    final dx = (t - 0.5) * 2.0 * travel;
    final lift = math.sin(t * math.pi);
    final dy = -lift * size.height * 0.14;
    final scale = 0.86 + 0.18 * lift;
    // FB Changed (20261221): the station drawing is about a quarter smaller
    // inside the same box, so it sits lighter on the tile. The old size lines
    // are kept, commented, for history.
    // final w = size.width * 0.74;
    // final h = size.height * 0.62;
    final w = size.width * 0.56;
    final h = size.height * 0.47;

    // FB Changed (20261221): the station fades in at the start and fades out
    // at the end, so the loop restart is not seen. It starts at the small
    // size and fades in there; the size growth stays in the middle. The old
    // lines with no fade are kept, commented, for history.
    // canvas.save();
    // canvas.clipRect(Offset.zero & size);
    final opacity = issIconOpacity(t);
    if (opacity <= 0.0) {
      return;
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // FB Changed (20261221): the whole icon, the dark pad too, fades as one
    // layer, so the pad does not stay behind when the station fades out.
    final layered = opacity < 1.0;
    if (layered) {
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Color.fromRGBO(0, 0, 0, opacity),
      );
    }
    canvas.translate(size.width / 2.0 + dx, size.height / 2.0 + dy);
    canvas.scale(scale);

    // A soft dark pad behind the station keeps it readable on the pale day
    // side of the map and on the dark tile surface.
    final pad = Paint()..color = const Color(0x4D000000);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: const Offset(0.0, 0.0),
          width: w * 1.08,
          height: h * 0.98,
        ),
        Radius.circular(h * 0.30),
      ),
      pad,
    );

    // The main truss runs across the whole station.
    final trussPaint = Paint()..color = const Color(0xFFCBD8E6);
    final truss = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: const Offset(0.0, 0.0),
        width: w,
        height: h * 0.10,
      ),
      Radius.circular(h * 0.05),
    );
    canvas.drawRRect(truss, trussPaint);

    // Four pairs of solar wings sit on the truss, two on each side.
    final panelFill = Paint()..color = const Color(0xFF2F6FD6);
    final panelEdge = Paint()
      ..color = const Color(0xFFD9A441)
      ..style = PaintingStyle.stroke
      // FB Changed (20261221): the outline widths shrink with the station, so
      // the smaller drawing keeps the same share of gold and blue as before.
      // The old fixed widths are kept, commented, for history.
      // ..strokeWidth = 0.9;
      ..strokeWidth = (w * 0.0184).clamp(0.6, 0.9).toDouble();
    final panelCell = Paint()
      ..color = const Color(0xFF173E86)
      // FB Changed (20261221): the old fixed width is kept, commented, for
      // history.
      // ..strokeWidth = 0.6;
      ..strokeWidth = (w * 0.0123).clamp(0.45, 0.6).toDouble();
    final wingWidth = w * 0.085;
    final wingHeight = h * 0.42;
    for (final fraction in const <double>[-0.43, -0.31, 0.31, 0.43]) {
      final x = w * fraction;
      for (final sign in const <double>[-1.0, 1.0]) {
        final rect = Rect.fromCenter(
          center: Offset(x, sign * h * 0.28),
          width: wingWidth,
          height: wingHeight,
        );
        canvas.drawRect(rect, panelFill);
        canvas.drawRect(rect, panelEdge);
        // Two cell rows make the wing read as a solar array.
        canvas.drawLine(
          Offset(rect.left, rect.top + rect.height / 3.0),
          Offset(rect.right, rect.top + rect.height / 3.0),
          panelCell,
        );
        canvas.drawLine(
          Offset(rect.left, rect.top + rect.height * 2.0 / 3.0),
          Offset(rect.right, rect.top + rect.height * 2.0 / 3.0),
          panelCell,
        );
      }
    }

    // Radiators are the pale panels near the centre.
    final radiator = Paint()..color = const Color(0xFFE6EEF6);
    for (final fraction in const <double>[-0.21, 0.21]) {
      final x = w * fraction;
      for (final sign in const <double>[-1.0, 1.0]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(x, sign * h * 0.24),
              width: w * 0.045,
              height: h * 0.28,
            ),
            Radius.circular(w * 0.015),
          ),
          radiator,
        );
      }
    }

    // The pressurised modules are the white shapes at the centre.
    final moduleFill = Paint()..color = const Color(0xFFF2F6FA);
    final moduleEdge = Paint()
      ..color = const Color(0xFF9FB3C8)
      ..style = PaintingStyle.stroke
      // FB Changed (20261221): the old fixed width is kept, commented, for
      // history.
      // ..strokeWidth = 0.8;
      ..strokeWidth = (w * 0.0164).clamp(0.5, 0.8).toDouble();
    final horizontal = RRect.fromRectAndRadius(
      Rect.fromCenter(
        // FB Changed (20261221): the offsets use the live icon size, so they
        // cannot be const. The old line is kept, commented, for history.
        // center: const Offset(0.0, -h * 0.02),
        center: Offset(0.0, -h * 0.02),
        width: w * 0.32,
        height: h * 0.20,
      ),
      Radius.circular(h * 0.08),
    );
    canvas.drawRRect(horizontal, moduleFill);
    canvas.drawRRect(horizontal, moduleEdge);
    final vertical = RRect.fromRectAndRadius(
      Rect.fromCenter(
        // FB Changed (20261221): the offsets use the live icon size, so they
        // cannot be const. The old line is kept, commented, for history.
        // center: const Offset(-w * 0.06, h * 0.12),
        center: Offset(-w * 0.06, h * 0.12),
        width: w * 0.10,
        height: h * 0.34,
      ),
      Radius.circular(h * 0.05),
    );
    canvas.drawRRect(vertical, moduleFill);
    canvas.drawRRect(vertical, moduleEdge);
    // One small blue window mark gives the modules a sense of scale.
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(w * 0.06, -h * 0.02),
        width: w * 0.035,
        height: h * 0.055,
      ),
      Paint()..color = const Color(0xFF173E86),
    );

    canvas.restore();
    // FB Changed (20261221): close the fade layer, when one is open.
    if (layered) {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _IssPassingIconPainter oldDelegate) => false;
}
