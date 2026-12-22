// Tempest Dashboard
// FB Changed (20261221): created this file. It is the one shared Earth picture
// with the day and night mask. The Sun tile and the ISS ground track map both
// use it, so the daylight edge, the mask refresh and the error handling live
// in one place. The base picture is the NASA Blue Marble image (public
// domain) in assets/earth/earth_day.jpg. The mask comes from the NOAA solar
// position in core/daylight.dart.

import 'dart:async';
import 'dart:ui' as ui;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/daylight.dart';
import '../../core/log.dart';

/// FB Changed (20261221): an equirectangular Earth picture with the current
/// day and night sides. Longitude -180 is the left edge and latitude 90 is
/// the top edge, the same layout as the Earth picture and the mask. An
/// optional [overlay] is drawn above the picture and the night shade but under
/// the thin border. The [maskKey] and [imageKey] let a parent test find the
/// two image layers. A bad or missing picture shows a small fallback, never a
/// red screen.
class DayNightEarth extends StatefulWidget {
  const DayNightEarth({
    super.key,
    this.overlay,
    this.semanticsLabel,
    this.tooltip,
    this.imageKey,
    this.maskKey,
    this.borderRadius = 6.0,
  });

  final Widget? overlay;
  final String? semanticsLabel;
  final String? tooltip;
  final Key? imageKey;
  final Key? maskKey;
  final double borderRadius;

  @override
  State<DayNightEarth> createState() => _DayNightEarthState();
}

class _DayNightEarthState extends State<DayNightEarth> {
  ui.Image? _mask;
  Timer? _timer;
  int _run = 0;
  bool _busy = false;
  bool _warned = false;

  @override
  void initState() {
    super.initState();
    // FB Changed (20261221): build the night mask now, then every two minutes
    // so the daylight edge stays current. The edge moves only a quarter degree
    // a minute. This is the same two minute refresh the Sun tile used.
    unawaited(_refreshMask());
    _timer = Timer.periodic(const Duration(minutes: 2), (_) {
      unawaited(_refreshMask());
    });
  }

  Future<void> _refreshMask() async {
    if (_busy) {
      return;
    }
    _busy = true;
    final run = ++_run;
    try {
      final pixels = daylightMaskPixels(DateTime.now().toUtc());
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        pixels,
        daylightMaskWidth,
        daylightMaskHeight,
        ui.PixelFormat.rgba8888,
        completer.complete,
      );
      final image = await completer.future;
      if (!mounted || run != _run) {
        image.dispose();
        return;
      }
      final old = _mask;
      setState(() => _mask = image);
      old?.dispose();
    } catch (error) {
      // FB Changed (20261221): the Earth still shows without the night shade.
      // The warning is logged once, so a repeated fault cannot fill the log.
      if (!_warned) {
        _warned = true;
        AppLog.instance.warn('Daylight mask failed: $error');
      }
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    _run++;
    _timer?.cancel();
    _timer = null;
    _mask?.dispose();
    _mask = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.borderRadius.isFinite && widget.borderRadius >= 0
        ? widget.borderRadius
        : 6.0;
    final border = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.18);
    final mask = _mask;
    Widget picture = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/earth/earth_day.jpg',
            key: widget.imageKey,
            fit: BoxFit.fill,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (context, error, stack) => Container(
              color: const Color(0xFF0B1826),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.public,
                          size: 18,
                          color: Colors.white.withValues(alpha: 0.4),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Earth image unavailable',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.white.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (mask != null)
            RawImage(
              key: widget.maskKey,
              image: mask,
              fit: BoxFit.fill,
              filterQuality: FilterQuality.low,
            ),
          if (widget.overlay != null) widget.overlay!,
          // FB Changed (20261221): a thin edge helps the picture sit on the
          // dark tile background.
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: border),
              ),
            ),
          ),
        ],
      ),
    );
    final label = widget.semanticsLabel;
    if (label != null) {
      picture = Semantics(label: label, image: true, child: picture);
    }
    final tip = widget.tooltip;
    if (tip != null) {
      picture = Tooltip(message: tip, child: picture);
    }
    return picture;
  }
}
