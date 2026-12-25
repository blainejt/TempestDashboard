// Tempest Dashboard
// FB Changed (20261221): created this file. It draws the ISS ground track on
// the bundled NASA Blue Marble Earth picture, with the day and night mask
// from core/daylight.dart. It marks the station now, the observer point, the
// orbit path in the past and the near future, and the visible part of the path
// when a pass is near. All work stays on the device; no network call is made.

// FB Changed (20261221): the day and night mask moved to the shared
// DayNightEarth widget, so this file no longer needs the mask timer or the ui
// image types. The old import lines are kept, commented, for history.
// import 'dart:async';
// import 'dart:ui' as ui;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

// FB Changed (20261221): the shared Earth picture owns the night mask. The old
// daylight import is kept, commented, for history.
// import '../../core/daylight.dart';
import '../../core/iss_orbit.dart';
import '../../core/log.dart';
import '../../data/sources/registry.dart';
// FB Changed (20261225): the ISS map is a globe now and uses the shared
// GlobeMap widget. The old DayNightEarth import is kept, commented, for
// history.
// import '../earth/day_night_earth.dart';
import '../earth/globe_map.dart';

// FB Changed (20261221): the map line colours. They are fixed values, so the
// track stays clear on both the light day side and the dark night side.
const Color issGlobePastTrackColour = Color(0x99FFFFFF);
const Color issGlobeFutureTrackColour = Color(0xFF9AD8FF);
const Color issGlobeVisibleTrackColour = Color(0xFFFFD166);
const Color issGlobeObserverColour = Color(0xFF7CF2B0);

// FB Changed (20261225): the map is an orthographic globe now, centered on the
// station. The old world map description below is kept for history.
/// FB Changed (20261221): a small world map for the ISS spotting tile. The
/// map is the same Blue Marble picture and day and night mask as the Sun
/// tile, in an equirectangular view. It shows the station where it is now,
/// its ground track from 45 minutes ago to 50 minutes ahead, the observer
/// point, and the visible pass in yellow when [highlightPass] is set.
class IssGlobe extends StatefulWidget {
  const IssGlobe({
    super.key,
    required this.nowUtc,
    this.tle,
    this.observer,
    this.highlightPass,
  });

  final DateTime nowUtc;
  final IssTle? tle;
  final LatLng? observer;
  final IssPass? highlightPass;

  @override
  State<IssGlobe> createState() => _IssGlobeState();
}

class _IssGlobeState extends State<IssGlobe> {
  // FB Changed (20261221): the mask image, its timer and the mask refresh now
  // live in the shared DayNightEarth widget, so the Sun tile and this map use
  // one owner. The old fields and methods are kept, commented, for history.
  /*
  ui.Image? _mask;
  Timer? _timer;
  int _run = 0;
  bool _busy = false;
  bool _warnedMask = false;
  bool _warnedTrack = false;

  @override
  void initState() {
    super.initState();
    // FB Changed (20261221): build the night mask now, then every two minutes
    // so the daylight edge stays current. This matches the Sun tile.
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
      // FB Changed (20261221): the map still shows without the night shade.
      // The warning is logged once, so a repeated fault cannot fill the log.
      if (!_warnedMask) {
        _warnedMask = true;
        AppLog.instance.warn('ISS map daylight mask failed: $error');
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
  */
  bool _warnedTrack = false;

  IssSatellite? _satellite;
  String? _satelliteKey;
  DateTime? _trackAt;
  List<IssGroundPoint> _pastTrack = const <IssGroundPoint>[];
  List<IssGroundPoint> _futureTrack = const <IssGroundPoint>[];
  String? _passKey;
  List<IssGroundPoint> _passTrack = const <IssGroundPoint>[];

  /// FB Changed (20261221): builds the satellite helper and the ground track
  /// caches for this frame. A bad orbit record leaves the map usable, with
  /// the day and night picture and no track.
  void _updateCaches() {
    final tle = widget.tle;
    IssSatellite? satellite;
    if (tle != null) {
      final key = '${tle.line1}|${tle.line2}';
      try {
        if (_satelliteKey != key || _satellite == null) {
          _satellite = IssSatellite(tle);
          _satelliteKey = key;
          _trackAt = null;
          _passKey = null;
          _passTrack = const <IssGroundPoint>[];
          _pastTrack = const <IssGroundPoint>[];
          _futureTrack = const <IssGroundPoint>[];
        }
        satellite = _satellite;
      } catch (error) {
        if (!_warnedTrack) {
          _warnedTrack = true;
          AppLog.instance.warn('ISS map orbit record failed ($error)');
        }
        _satellite = null;
        _satelliteKey = null;
      }
    } else {
      _satellite = null;
      _satelliteKey = null;
    }
    if (satellite == null) {
      return;
    }
    final now = widget.nowUtc.toUtc();
    final last = _trackAt;
    if (last == null ||
        now.difference(last).inSeconds.abs() >= 30 ||
        now.isBefore(last)) {
      try {
        _pastTrack = issGroundTrack(
          satellite: satellite,
          startUtc: now.subtract(const Duration(minutes: 45)),
          endUtc: now,
          step: const Duration(seconds: 30),
        );
        _futureTrack = issGroundTrack(
          satellite: satellite,
          startUtc: now,
          endUtc: now.add(const Duration(minutes: 50)),
          step: const Duration(seconds: 30),
        );
      } catch (error) {
        if (!_warnedTrack) {
          _warnedTrack = true;
          AppLog.instance.warn('ISS map ground track failed ($error)');
        }
        _pastTrack = const <IssGroundPoint>[];
        _futureTrack = const <IssGroundPoint>[];
      }
      _trackAt = now;
    }
    final pass = widget.highlightPass;
    if (pass == null) {
      _passKey = null;
      _passTrack = const <IssGroundPoint>[];
      return;
    }
    final key =
        '${pass.riseUtc.millisecondsSinceEpoch}|'
        '${pass.setUtc.millisecondsSinceEpoch}|${_satelliteKey ?? ''}';
    if (_passKey != key) {
      try {
        _passTrack = issGroundTrack(
          satellite: satellite,
          startUtc: pass.riseUtc,
          endUtc: pass.setUtc,
          step: const Duration(seconds: 5),
        );
      } catch (error) {
        if (!_warnedTrack) {
          _warnedTrack = true;
          AppLog.instance.warn('ISS map pass track failed ($error)');
        }
        _passTrack = const <IssGroundPoint>[];
      }
      _passKey = key;
    }
  }

  String _semanticsLabel(IssGroundPoint? station, bool hasPass) {
    final buffer = StringBuffer('ISS ground track map');
    if (station != null) {
      final northSouth = station.latitudeDeg >= 0 ? 'N' : 'S';
      final eastWest = station.longitudeDeg >= 0 ? 'E' : 'W';
      buffer.write(
        '. Station at ${station.latitudeDeg.abs().toStringAsFixed(1)}° '
        '$northSouth, ${station.longitudeDeg.abs().toStringAsFixed(1)}° '
        '$eastWest',
      );
    }
    if (hasPass) {
      buffer.write('. The yellow line is the visible pass');
    }
    buffer.write('. Light is day, dark is night.');
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    _updateCaches();
    final satellite = _satellite;
    final now = widget.nowUtc.toUtc();
    IssGroundPoint? station;
    if (satellite != null) {
      try {
        station = issSubSatellitePoint(satellite.stateAtUtc(now), now);
      } catch (error) {
        if (!_warnedTrack) {
          _warnedTrack = true;
          AppLog.instance.warn('ISS map station point failed ($error)');
        }
        station = null;
      }
    }
    final hasPass = widget.highlightPass != null && _passTrack.isNotEmpty;
    // FB Changed (20261221): the base Earth picture, the night mask, the thin
    // border and the tooltip now come from the shared DayNightEarth widget.
    // The old inline picture and stack are kept, commented, for history.
    /*
    final border = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.18);
    final mask = _mask;
    return Semantics(
      label: _semanticsLabel(station, hasPass),
      image: true,
      child: Tooltip(
        message: 'ISS ground track · light is day, dark is night',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LayoutBuilder(
            builder: (context, box) {
              final showChip =
                  hasPass &&
                  box.maxWidth.isFinite &&
                  box.maxWidth >= 130.0;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    'assets/earth/earth_day.jpg',
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (context, error, stack) => Container(
                      color: const Color(0xFF0B1826),
                      child: Center(
                        child: Icon(
                          Icons.public,
                          size: 18,
                          color: Colors.white.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                  ),
                  if (mask != null)
                    RawImage(
                      key: const ValueKey('iss-globe-mask'),
                      image: mask,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.low,
                    ),
                  CustomPaint(
                    key: const ValueKey('iss-ground-track'),
                    painter: _IssTrackPainter(
                      past: satellite == null
                          ? const <IssGroundPoint>[]
                          : _pastTrack,
                      future: satellite == null
                          ? const <IssGroundPoint>[]
                          : _futureTrack,
                      highlight: hasPass
                          ? _passTrack
                          : const <IssGroundPoint>[],
                      station: station,
                      observer: widget.observer,
                    ),
                  ),
                  if (showChip)
                    Positioned(
                      left: 4,
                      bottom: 4,
                      child: ExcludeSemantics(
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: const Text(
                              'Visible path',
                              style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w700,
                                color: issGlobeVisibleTrackColour,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: border),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    */
    // FB Changed (20261225): the flat equirectangular map is a globe now. The
    // shared GlobeMap widget centers the view on the station (or the observer
    // when there is no station point), draws the day and night sides and keeps
    // the same track, observer and station markers on top. The old DayNightEarth
    // map block is kept, commented, for history.
    /*
    return DayNightEarth(
      semanticsLabel: _semanticsLabel(station, hasPass),
      tooltip: 'ISS ground track · light is day, dark is night',
      maskKey: const ValueKey('iss-globe-mask'),
      overlay: LayoutBuilder(
        builder: (context, box) {
          final showChip =
              hasPass && box.maxWidth.isFinite && box.maxWidth >= 130.0;
          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                key: const ValueKey('iss-ground-track'),
                painter: _IssTrackPainter(
                  past: satellite == null
                      ? const <IssGroundPoint>[]
                      : _pastTrack,
                  future: satellite == null
                      ? const <IssGroundPoint>[]
                      : _futureTrack,
                  highlight: hasPass
                      ? _passTrack
                      : const <IssGroundPoint>[],
                  station: station,
                  observer: widget.observer,
                ),
              ),
              if (showChip)
                Positioned(
                  left: 4,
                  bottom: 4,
                  child: ExcludeSemantics(
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const Text(
                          'Visible path',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                            color: issGlobeVisibleTrackColour,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
    */
    final double globeCenterLat =
        station?.latitudeDeg ?? widget.observer?.latitude ?? 20.0;
    final double globeCenterLon =
        station?.longitudeDeg ?? widget.observer?.longitude ?? 0.0;
    return GlobeMap(
      centerLatitude: globeCenterLat,
      centerLongitude: globeCenterLon,
      timeUtc: now,
      semanticsLabel: _semanticsLabel(station, hasPass),
      tooltip: 'ISS ground track · light is day, dark is night',
      overlayBuilder: (projection) => LayoutBuilder(
        builder: (context, box) {
          final showChip =
              hasPass && box.maxWidth.isFinite && box.maxWidth >= 130.0;
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              CustomPaint(
                key: const ValueKey('iss-ground-track'),
                painter: _IssTrackPainter(
                  past: satellite == null
                      ? const <IssGroundPoint>[]
                      : _pastTrack,
                  future: satellite == null
                      ? const <IssGroundPoint>[]
                      : _futureTrack,
                  highlight: hasPass
                      ? _passTrack
                      : const <IssGroundPoint>[],
                  station: station,
                  observer: widget.observer,
                  projection: projection,
                ),
              ),
              if (showChip)
                Positioned(
                  left: 4,
                  bottom: 4,
                  child: ExcludeSemantics(
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const Text(
                          'Visible path',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                            color: issGlobeVisibleTrackColour,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// FB Changed (20261221): draws the ground tracks, the observer point and the
/// station marker on the equirectangular Earth picture. Longitude -180 is the
/// left edge and +180 the right edge. Latitude 90 is the top edge and -90 the
/// bottom edge, the same layout as the Earth picture and the day/night mask.
// FB Changed (20261225): the painter now uses the shared globe projection, so
// the tracks and markers sit on the sphere. The old constructor is kept,
// commented, for history.
class _IssTrackPainter extends CustomPainter {
  /*
  _IssTrackPainter({
    required this.past,
    required this.future,
    required this.highlight,
    required this.station,
    required this.observer,
  });
  */
  _IssTrackPainter({
    required this.past,
    required this.future,
    required this.highlight,
    required this.station,
    required this.observer,
    required this.projection,
  });

  final List<IssGroundPoint> past;
  final List<IssGroundPoint> future;
  final List<IssGroundPoint> highlight;
  final IssGroundPoint? station;
  final LatLng? observer;
  final GlobeProjection projection;

  Offset? _project(double latitude, double longitude, Size size) {
    // FB Changed (20261225): the globe projection returns null for a place on
    // the far side, so the track lines break there. The old flat map lines are
    // kept, commented, for history.
    // if (!latitude.isFinite || !longitude.isFinite) {
    //   return null;
    // }
    // final lat = latitude.clamp(-90.0, 90.0).toDouble();
    // final lon = longitude.clamp(-180.0, 180.0).toDouble();
    // return Offset(
    //   (lon + 180.0) / 360.0 * size.width,
    //   (90.0 - lat) / 180.0 * size.height,
    // );
    return projection.project(latitude, longitude);
  }

  void _drawSegments(
    Canvas canvas,
    Size size,
    List<IssGroundPoint> points,
    Paint paint,
  ) {
    if (points.length < 2) {
      return;
    }
    for (final segment in issTrackSegments(points)) {
      final path = Path();
      var started = false;
      for (final point in segment) {
        final offset = _project(
          point.latitudeDeg,
          point.longitudeDeg,
          size,
        );
        // FB Changed (20261225): a point on the far side of the globe breaks
        // the line, so the track does not jump across the front. The old skip
        // is kept, commented, for history.
        // if (offset == null) {
        //   continue;
        // }
        if (offset == null) {
          started = false;
          continue;
        }
        if (!started) {
          path.moveTo(offset.dx, offset.dy);
          started = true;
        } else {
          path.lineTo(offset.dx, offset.dy);
        }
      }
      if (started) {
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // FB Changed (20261225): keep the tracks and the markers inside the globe
    // disk.
    if (projection.radius > 0) {
      canvas.clipPath(
        Path()
          ..addOval(
            Rect.fromCircle(
              center: projection.center,
              radius: projection.radius,
            ),
          ),
      );
    }

    // The past path is dim, the future path is brighter, and the visible pass
    // sits on top in yellow. A dark under-stroke keeps each line readable on
    // the pale day side of the Earth picture.
    _drawSegments(
      canvas,
      size,
      past,
      Paint()
        ..color = issGlobePastTrackColour
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final under = Paint()
      ..color = Colors.black.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    _drawSegments(canvas, size, future, under);
    _drawSegments(
      canvas,
      size,
      future,
      Paint()
        ..color = issGlobeFutureTrackColour
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    if (highlight.length >= 2) {
      _drawSegments(canvas, size, highlight, under);
      _drawSegments(
        canvas,
        size,
        highlight,
        Paint()
          ..color = issGlobeVisibleTrackColour
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    final observerPoint = observer;
    if (observerPoint != null) {
      final offset = _project(
        observerPoint.latitude,
        observerPoint.longitude,
        size,
      );
      if (offset != null) {
        canvas.drawCircle(
          offset,
          4.2,
          Paint()..color = Colors.black.withValues(alpha: 0.55),
        );
        canvas.drawCircle(
          offset,
          3.2,
          Paint()
            ..color = issGlobeObserverColour
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3,
        );
        canvas.drawCircle(offset, 1.0, Paint()..color = issGlobeObserverColour);
      }
    }

    final stationPoint = station;
    if (stationPoint != null) {
      final offset = _project(
        stationPoint.latitudeDeg,
        stationPoint.longitudeDeg,
        size,
      );
      if (offset != null) {
        canvas.drawCircle(
          offset,
          5.4,
          Paint()..color = Colors.black.withValues(alpha: 0.55),
        );
        canvas.drawCircle(
          offset,
          4.2,
          Paint()..color = issGlobeVisibleTrackColour.withValues(alpha: 0.45),
        );
        canvas.drawCircle(offset, 2.3, Paint()..color = Colors.white);
        canvas.drawCircle(
          offset,
          3.3,
          Paint()
            ..color = issGlobeVisibleTrackColour
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _IssTrackPainter oldDelegate) {
    // FB Changed (20261221): the tile rebuilds each second with a new station
    // point, so a fresh paint is the safe and simple choice.
    return true;
  }
}
