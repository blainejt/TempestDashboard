// Tempest Dashboard
// FB Changed (20261225): created this file. It is the one shared globe view for
// the global maps. The Santa tracker and the ISS spotting map both use it. It
// draws the Earth as a sphere with an orthographic projection, so the layout
// has no stretch of a flat map: land shapes, distances and directions look as
// they do on a globe. The view can be centered on any latitude and longitude,
// including the North Pole from above. The land outlines come from the bundled
// Natural Earth 110m land file (public domain). The day and night shade comes
// from the NOAA solar position in core/solar.dart and the colours in
// core/daylight.dart. All work stays on the device; no network call is made.
// FB Changed (20261225): the land and border data come from the one shared
// MapDataCache, so the app controller loads them once for every globe.

import 'dart:math' as math;

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
// FB Changed (20261225): AssetBundle and DefaultAssetBundle are also provided
// by material.dart, so the separate services import is not needed. The old
// import line is kept, commented, for history.
// import 'package:flutter/services.dart';

import '../../core/daylight.dart';
import '../../core/log.dart';
import '../../core/solar.dart';
// FB Changed (20261225): the globe now reads land and country borders from the
// one shared map data cache that the app controller fills, so the old direct
// borders and land imports are no longer needed here. They are kept,
// commented, for history.
// import '../../data/map/borders.dart';
// import '../../data/map/land.dart';
import '../../data/map/map_data_cache.dart';
import '../../data/sources/registry.dart';

// FB Changed (20261225): fixed colours so the globe stays clear on the dark tile
// background in every theme.
const Color _globeBackgroundColour = Color(0xFF07131F);
const Color _globeOceanLight = Color(0xFF1B5B93);
const Color _globeOceanDark = Color(0xFF08243F);
const Color _globeLandColour = Color(0xFF5A8C63);
const Color _globeLandEdge = Color(0xFFB7D6B4);
const Color _globeGraticule = Color(0x1FFFFFFF);
// FB Changed (20261225): a light, soft line for the country borders. It shows
// on both the day and the night side without hiding the land shape.
const Color _globeBorderColour = Color(0x80DCE8D8);

// FB Changed (20261225): one warning only if the paint fails, so the log does
// not fill up on every tick.
bool _globeWarnedPaint = false;

double _radians(double degrees) => degrees * math.pi / 180.0;

/// FB Changed (20261225): the orthographic projection of a globe view. The
/// centre of the globe is [center] in the widget, with [radius] in pixels.
/// [centerLatitude] and [centerLongitude] are the point that faces the viewer.
class GlobeProjection {
  const GlobeProjection({
    required this.center,
    required this.radius,
    required this.centerLatitude,
    required this.centerLongitude,
  });

  final Offset center;
  final double radius;
  final double centerLatitude;
  final double centerLongitude;

  /// FB Changed (20261225): the point on the visible front of the globe, or
  /// null when the place is on the far side or the input is not finite.
  Offset? project(double latitude, double longitude) {
    final vector = _vector(latitude, longitude);
    if (vector == null || vector[2] < 0) {
      return null;
    }
    return Offset(
      center.dx + radius * vector[0],
      center.dy - radius * vector[1],
    );
  }

  /// FB Changed (20261225): a point for a land outline. A place on the far side
  /// is moved to the nearest point of the limb, so a continent that crosses
  /// the horizon still closes along the edge of the globe.
  Offset? projectToLimb(double latitude, double longitude) {
    final vector = _vector(latitude, longitude);
    if (vector == null) {
      return null;
    }
    final double x = vector[0];
    final double y = vector[1];
    if (vector[2] >= 0) {
      return Offset(center.dx + radius * x, center.dy - radius * y);
    }
    final double length = math.sqrt(x * x + y * y);
    if (length < 1e-9) {
      return null;
    }
    return Offset(
      center.dx + radius * x / length,
      center.dy - radius * y / length,
    );
  }

  /// FB Changed (20261225): the point in view space: x points east on the
  /// screen, y points north on the screen and z points at the viewer.
  List<double>? _vector(double latitude, double longitude) {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        !centerLatitude.isFinite ||
        !centerLongitude.isFinite) {
      return null;
    }
    final double lat = _radians(latitude.clamp(-90.0, 90.0).toDouble());
    final double lon = _radians(longitude);
    final double lat0 = _radians(centerLatitude.clamp(-90.0, 90.0).toDouble());
    final double lon0 = _radians(centerLongitude);
    final double sinLat = math.sin(lat);
    final double cosLat = math.cos(lat);
    final double sinLat0 = math.sin(lat0);
    final double cosLat0 = math.cos(lat0);
    final double dLon = lon - lon0;
    final double cosDLon = math.cos(dLon);
    final double sinDLon = math.sin(dLon);
    final double x = cosLat * sinDLon;
    final double y = cosLat0 * sinLat - sinLat0 * cosLat * cosDLon;
    final double z = sinLat0 * sinLat + cosLat0 * cosLat * cosDLon;
    return <double>[x, y, z];
  }
}

/// FB Changed (20261225): projects one land ring onto the globe as one or
/// more visible polygons. Hidden vertices are dropped. Each visible piece
/// closes along the shorter arc of the round frame between where the ring
/// goes behind the horizon and where it comes back. The old code clamped
/// every hidden vertex to the limb, which made a ring like Eurasia fill the
/// whole disk when the view was on the far side; it is kept, commented, for
/// history.
List<List<Offset>> projectGlobeLandPolygons(
  GlobeProjection projection,
  List<LatLng> ring,
) {
  final List<List<Offset>> polygons = <List<Offset>>[];
  if (ring.length < 3) {
    return polygons;
  }
  final Offset center = projection.center;
  final double radius = projection.radius;
  if (!center.dx.isFinite ||
      !center.dy.isFinite ||
      !radius.isFinite ||
      radius <= 0) {
    return polygons;
  }
  final List<List<double>> vectors = <List<double>>[];
  for (final point in ring) {
    final List<double>? vector = projection._vector(
      point.latitude,
      point.longitude,
    );
    if (vector == null) {
      continue;
    }
    vectors.add(vector);
  }
  if (vectors.length < 3) {
    return polygons;
  }
  var visibleCount = 0;
  for (final vector in vectors) {
    if (vector[2] >= 0) {
      visibleCount++;
    }
  }
  if (visibleCount == 0) {
    return polygons;
  }
  Offset toScreen(List<double> vector) => Offset(
    center.dx + radius * vector[0],
    center.dy - radius * vector[1],
  );
  if (visibleCount == vectors.length) {
    polygons.add(<Offset>[
      for (final vector in vectors) toScreen(vector),
    ]);
    return polygons;
  }
  // FB Changed (20261225): finds where an edge crosses the horizon. The edge
  // is interpolated between its two view vectors and the point is put on the
  // limb circle, so the closing piece follows the round Earth edge.
  Offset? crossing(List<double> a, List<double> b) {
    final double dz = a[2] - b[2];
    if (dz.abs() < 1e-12) {
      return null;
    }
    final double t = a[2] / dz;
    final double x = a[0] + (b[0] - a[0]) * t;
    final double y = a[1] + (b[1] - a[1]) * t;
    final double length = math.sqrt(x * x + y * y);
    if (!length.isFinite || length < 1e-9) {
      return null;
    }
    return Offset(
      center.dx + radius * x / length,
      center.dy - radius * y / length,
    );
  }

  final int count = vectors.length;
  // FB Changed (20261225): start on a hidden vertex, so every visible run
  // starts at a horizon crossing and ends at the next horizon crossing.
  final int start = vectors.indexWhere((vector) => vector[2] < 0);
  List<Offset>? run;
  for (int step = 0; step < count; step++) {
    final int i = (start + step) % count;
    final int j = (i + 1) % count;
    final List<double> a = vectors[i];
    final List<double> b = vectors[j];
    final bool aVisible = a[2] >= 0;
    final bool bVisible = b[2] >= 0;
    if (!aVisible && bVisible) {
      final Offset? enter = crossing(a, b);
      run = <Offset>[];
      if (enter != null) {
        run.add(enter);
      }
      run.add(toScreen(b));
    } else if (aVisible && bVisible) {
      // FB Changed (20261225): a null-aware assignment keeps the analyser
      // clean. The old if line is kept, commented, for history.
      // if (run == null) {
      //   run = <Offset>[toScreen(a)];
      // }
      run ??= <Offset>[toScreen(a)];
      run.add(toScreen(b));
    } else if (aVisible && !bVisible) {
      // FB Changed (20261225): a null-aware assignment keeps the analyser
      // clean. The old if line is kept, commented, for history.
      // if (run == null) {
      //   run = <Offset>[toScreen(a)];
      // }
      run ??= <Offset>[toScreen(a)];
      final Offset? exit = crossing(a, b);
      if (exit != null) {
        run.add(exit);
      }
      if (run.length >= 2) {
        final Offset entryPoint = run.first;
        final Offset exitPoint = run.last;
        final double exitAngle = math.atan2(
          exitPoint.dy - center.dy,
          exitPoint.dx - center.dx,
        );
        final double entryAngle = math.atan2(
          entryPoint.dy - center.dy,
          entryPoint.dx - center.dx,
        );
        double delta =
            (entryAngle - exitAngle + math.pi) % (2 * math.pi) - math.pi;
        if (!delta.isFinite) {
          delta = 0;
        }
        if (delta.abs() > 1e-6) {
          final int segments = math.max(
            2,
            (delta.abs() * radius / 4.0).ceil(),
          );
          for (int k = 1; k < segments; k++) {
            final double angle = exitAngle + delta * k / segments;
            run.add(
              Offset(
                center.dx + radius * math.cos(angle),
                center.dy + radius * math.sin(angle),
              ),
            );
          }
        }
      }
      if (run.length >= 3) {
        polygons.add(run);
      }
      run = null;
    }
  }
  if (run != null && run.length >= 3) {
    polygons.add(run);
  }
  return polygons;
}

/// FB Changed (20261225): projects an open line, like a country border, onto
/// the globe. Hidden parts are dropped and each visible run starts or ends at
/// the horizon crossing on the limb, so border lines reach the globe edge.
List<List<Offset>> projectGlobePolyline(
  GlobeProjection projection,
  List<LatLng> line,
) {
  final List<List<Offset>> runs = <List<Offset>>[];
  if (line.length < 2) {
    return runs;
  }
  final Offset center = projection.center;
  final double radius = projection.radius;
  if (!center.dx.isFinite ||
      !center.dy.isFinite ||
      !radius.isFinite ||
      radius <= 0) {
    return runs;
  }
  Offset toScreen(List<double> vector) => Offset(
    center.dx + radius * vector[0],
    center.dy - radius * vector[1],
  );
  // FB Changed (20261225): finds where an edge crosses the horizon and puts
  // the point on the limb circle.
  Offset? crossing(List<double> a, List<double> b) {
    final double dz = a[2] - b[2];
    if (dz.abs() < 1e-12) {
      return null;
    }
    final double t = a[2] / dz;
    final double x = a[0] + (b[0] - a[0]) * t;
    final double y = a[1] + (b[1] - a[1]) * t;
    final double length = math.sqrt(x * x + y * y);
    if (!length.isFinite || length < 1e-9) {
      return null;
    }
    return Offset(
      center.dx + radius * x / length,
      center.dy - radius * y / length,
    );
  }

  List<double>? previous;
  var current = <Offset>[];
  void flush() {
    if (current.length >= 2) {
      runs.add(current);
    }
    current = <Offset>[];
  }

  for (final LatLng point in line) {
    final List<double>? vector = projection._vector(
      point.latitude,
      point.longitude,
    );
    if (vector == null) {
      flush();
      previous = null;
      continue;
    }
    if (previous == null) {
      if (vector[2] >= 0) {
        current.add(toScreen(vector));
      }
      previous = vector;
      continue;
    }
    final List<double> a = previous;
    final List<double> b = vector;
    final bool aVisible = a[2] >= 0;
    final bool bVisible = b[2] >= 0;
    if (aVisible && bVisible) {
      if (current.isEmpty) {
        current.add(toScreen(a));
      }
      current.add(toScreen(b));
    } else if (aVisible && !bVisible) {
      if (current.isEmpty) {
        current.add(toScreen(a));
      }
      final Offset? edge = crossing(a, b);
      if (edge != null) {
        current.add(edge);
      }
      flush();
    } else if (!aVisible && bVisible) {
      final Offset? edge = crossing(a, b);
      if (edge != null) {
        current.add(edge);
      }
      current.add(toScreen(b));
    } else {
      flush();
    }
    previous = b;
  }
  flush();
  return runs;
}

/// FB Changed (20261225): projects one land ring for the globe. It returns null
/// when the whole ring is on the far side of the globe. The old body clamped
/// hidden points to the limb; it is kept, commented, for history. The helper
/// now returns the largest visible piece from projectGlobeLandPolygons.
List<Offset>? projectGlobeLandRing(
  GlobeProjection projection,
  List<LatLng> ring,
) {
  /*
  if (ring.length < 3) {
    return null;
  }
  final double inside = math.max(0.0, projection.radius - 0.001);
  final double insideSquared = inside * inside;
  final List<Offset> points = <Offset>[];
  var visible = false;
  for (final point in ring) {
    final Offset? offset = projection.projectToLimb(
      point.latitude,
      point.longitude,
    );
    if (offset == null) {
      continue;
    }
    final double dx = offset.dx - projection.center.dx;
    final double dy = offset.dy - projection.center.dy;
    if (dx * dx + dy * dy < insideSquared) {
      visible = true;
    }
    points.add(offset);
  }
  if (!visible || points.length < 3) {
    return null;
  }
  return points;
  */
  final List<List<Offset>> polygons = projectGlobeLandPolygons(
    projection,
    ring,
  );
  if (polygons.isEmpty) {
    return null;
  }
  List<Offset> largest = polygons.first;
  for (final List<Offset> polygon in polygons.skip(1)) {
    if (polygon.length > largest.length) {
      largest = polygon;
    }
  }
  return largest;
}

/// FB Changed (20261225): a globe map. The globe fills the largest circle that
/// fits the widget. [centerLatitude] and [centerLongitude] face the viewer;
/// [timeUtc] sets the day and night side. An optional [overlayBuilder] gets the
/// projection and can draw tracks and markers on top of the globe. A missing
/// land file or a paint error shows a plain ocean globe, never a red screen.
// FB Changed (20261225): added the optional zoom. A zoom above 1.0 enlarges
// the globe inside its round frame, so the frame shows only the area around
// the centre, about arcsin(1 / zoom) degrees wide, not the full hemisphere.
class GlobeMap extends StatefulWidget {
  const GlobeMap({
    super.key,
    required this.centerLatitude,
    required this.centerLongitude,
    required this.timeUtc,
    this.semanticsLabel,
    this.tooltip,
    this.borderRadius = 6.0,
    // FB Changed (20261225): the zoom of the globe inside its round frame.
    // 1.0 shows a full hemisphere; 2.0 shows about 30 degrees around the
    // centre point. The default keeps every other map unchanged.
    this.zoom = 1.0,
    this.overlayBuilder,
    // FB Changed (20261225): an optional cache lets a test or another owner
    // share one map data load. The default is the app-wide cache instance.
    this.mapCache,
  });

  final double centerLatitude;
  final double centerLongitude;
  final DateTime timeUtc;
  final String? semanticsLabel;
  final String? tooltip;
  final double borderRadius;
  // FB Changed (20261225): the zoom of the globe inside its round frame.
  final double zoom;
  final Widget Function(GlobeProjection projection)? overlayBuilder;
  // FB Changed (20261225): the shared map data cache for this globe. A null
  // value uses the app-wide cache instance.
  final MapDataCache? mapCache;

  @override
  State<GlobeMap> createState() => _GlobeMapState();
}

class _GlobeMapState extends State<GlobeMap> {
  // FB Changed (20261225): the globe now reads the one shared MapDataCache
  // that the app controller fills at startup, so the land and border files
  // are not loaded or parsed again for each globe. The old static cache
  // fields are kept, commented, for history.
  // static List<List<LatLng>>? _sharedRings;
  List<List<LatLng>> _rings = const <List<LatLng>>[];
  // FB Changed (20261225): the land polygon groups keep holes with their outer
  // ring, so a hole like the Caspian Sea stays water on the globe.
  // static List<List<List<LatLng>>>? _sharedPolygons;
  List<List<List<LatLng>>> _polygons = const <List<List<LatLng>>>[];
  // FB Changed (20261225): the country border lines come from the shared map
  // data cache now, next to the land outline.
  // static List<List<LatLng>>? _sharedBorders;
  List<List<LatLng>> _borders = const <List<LatLng>>[];
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // FB Changed (20261225): the globe now reads the shared MapDataCache. It
    // uses the data at once when the controller has loaded it, or waits on
    // the same cache load when it has not. The old cache checks, the earlier
    // land-only block and the separate border loader are kept, commented, for
    // history.
    /*
    final cached = _sharedRings;
    if (cached != null) {
      _rings = cached;
      return;
    }
    if (_started) {
      return;
    }
    _started = true;
    _loadLand(DefaultAssetBundle.of(context));
    */
    /*
    if (_started) {
      return;
    }
    _started = true;
    final AssetBundle bundle = DefaultAssetBundle.of(context);
    final List<List<LatLng>>? cachedRings = _sharedRings;
    final List<List<List<LatLng>>>? cachedPolygons = _sharedPolygons;
    if (cachedRings != null && cachedPolygons != null) {
      _rings = cachedRings;
      _polygons = cachedPolygons;
    } else {
      _loadLand(bundle);
    }
    final List<List<LatLng>>? cachedBorders = _sharedBorders;
    if (cachedBorders != null) {
      _borders = cachedBorders;
    } else {
      _loadBorders(bundle);
    }
    */
    if (_started) {
      return;
    }
    _started = true;
    // FB Changed (20261225): use the injected cache when one is given, and
    // the app-wide shared cache otherwise. The old line is kept, commented,
    // for history.
    // final MapDataCache cache = MapDataCache.instance;
    final MapDataCache cache = widget.mapCache ?? MapDataCache.instance;
    final MapData? loaded = cache.data;
    if (loaded != null) {
      _applyMapData(loaded);
      return;
    }
    final AssetBundle bundle = DefaultAssetBundle.of(context);
    _loadMapData(cache, bundle);
  }

  // FB Changed (20261225): copies the shared map data into the painter state.
  void _applyMapData(MapData data) {
    _rings = data.land.rings;
    _polygons = data.land.polygons;
    _borders = data.borders;
  }

  // FB Changed (20261225): waits for the shared map cache when the controller
  // has not loaded it yet. A failure keeps the globe running with ocean and
  // day and night sides only.
  Future<void> _loadMapData(MapDataCache cache, AssetBundle bundle) async {
    try {
      final MapData data = await cache.load(bundle);
      if (!mounted) {
        return;
      }
      setState(() => _applyMapData(data));
    } catch (error) {
      AppLog.instance.warn('Globe map data failed: $error');
    }
  }

  // FB Changed (20261225): the separate border and land loaders are replaced
  // by the shared map data cache above. The old methods are kept, commented,
  // for history.
  /*
  Future<void> _loadBorders(AssetBundle bundle) async {
    try {
      final CountryBorders outline = await CountryBorders.load(bundle);
      if (outline.lines.isNotEmpty) {
        _sharedBorders = outline.lines;
      }
      if (!mounted) {
        return;
      }
      setState(() => _borders = outline.lines);
    } catch (error) {
      AppLog.instance.warn('Globe country borders failed: $error');
    }
  }

  Future<void> _loadLand(AssetBundle bundle) async {
    try {
      final outline = await LandOutline.load(bundle);
      if (outline.rings.isNotEmpty) {
        _sharedRings = outline.rings;
      }
      // FB Changed (20261225): cache the polygon groups too, so every globe
      // keeps the holes as water.
      if (outline.polygons.isNotEmpty) {
        _sharedPolygons = outline.polygons;
      }
      if (!mounted) {
        return;
      }
      // FB Changed (20261225): the state now stores the polygon groups as
      // well as the flat rings. The old setState line is kept, commented, for
      // history.
      // setState(() => _rings = outline.rings);
      setState(() {
        _rings = outline.rings;
        _polygons = outline.polygons;
      });
    } catch (error) {
      // FB Changed (20261225): the globe still shows the ocean, graticule and
      // day and night sides without the land outlines.
      AppLog.instance.warn('Globe land outlines failed: $error');
    }
  }
  */

  @override
  Widget build(BuildContext context) {
    final double radiusValue =
        widget.borderRadius.isFinite && widget.borderRadius >= 0
        ? widget.borderRadius
        : 6.0;
    // FB Changed (20261225): zoom below 1 would try to show more than a
    // hemisphere and the value must be a real number, so a bad zoom falls
    // back to 1.0 and the map still draws a correct globe.
    final double zoomValue = widget.zoom.isFinite && widget.zoom >= 1.0
        ? widget.zoom
        : 1.0;
    final Color border = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.18);
    final double centerLat = widget.centerLatitude.isFinite
        ? widget.centerLatitude.clamp(-90.0, 90.0).toDouble()
        : 0.0;
    final double centerLon = widget.centerLongitude.isFinite
        ? widget.centerLongitude
        : 0.0;

    Widget content = LayoutBuilder(
      builder: (context, box) {
        final double width = box.maxWidth.isFinite && box.maxWidth > 0
            ? box.maxWidth
            : 200.0;
        final double height = box.maxHeight.isFinite && box.maxHeight > 0
            ? box.maxHeight
            : 200.0;
        final double radius = math.min(width, height) / 2.0;
        final projection = GlobeProjection(
          center: Offset(width / 2.0, height / 2.0),
          // FB Changed (20261225): zoom scales the projection inside the round
          // frame, so the frame radius stays the same and the visible area
          // shrinks to the cap around the centre point. The old line is kept,
          // commented, for history.
          // radius: radius,
          radius: radius * zoomValue,
          centerLatitude: centerLat,
          centerLongitude: centerLon,
        );
        return ClipRRect(
          borderRadius: BorderRadius.circular(radiusValue),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              CustomPaint(
                painter: _GlobePainter(
                  projection: projection,
                  timeUtc: widget.timeUtc,
                  rings: _rings,
                  // FB Changed (20261225): the painter gets the polygon groups
                  // with holes, so a hole stays water.
                  polygons: _polygons,
                  // FB Changed (20261225): the painter also gets the country
                  // border lines for reference.
                  borders: _borders,
                  borderRadius: radiusValue,
                  borderColour: border,
                  // FB Changed (20261225): the painter gets the round frame
                  // radius too, so a zoomed globe keeps its round edge.
                  diskRadius: radius,
                ),
              ),
              // FB Changed (20261225): the overlay is clipped to the round
              // frame, so a zoomed view does not draw markers or trails into
              // the corners outside the globe. The old lines are kept,
              // commented, for history.
              // if (widget.overlayBuilder != null)
              //   widget.overlayBuilder!(projection),
              if (widget.overlayBuilder != null)
                ClipPath(
                  clipper: _GlobeDiskClipper(
                    center: projection.center,
                    radius: radius,
                  ),
                  child: widget.overlayBuilder!(projection),
                ),
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radiusValue),
                    border: Border.all(color: border),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    final label = widget.semanticsLabel;
    if (label != null) {
      content = Semantics(label: label, image: true, child: content);
    }
    final tip = widget.tooltip;
    if (tip != null) {
      content = Tooltip(message: tip, child: content);
    }
    return content;
  }
}

// FB Changed (20261225): builds the visible night region on the globe. The
// night side is bounded by the visible part of the terminator and the night
// part of the limb. The terminator is a half circle of the great circle that
// faces the sun and the limb part is the half circle between the two horizon
// crossings, so the polygon follows the true night shape. A null result means
// the whole visible disk is day; a full ring means the whole disk is night.
List<Offset>? globeNightPolygon(
  GlobeProjection projection,
  SubsolarPoint sun,
) {
  final Offset center = projection.center;
  final double radius = projection.radius;
  if (!center.dx.isFinite ||
      !center.dy.isFinite ||
      !radius.isFinite ||
      radius <= 0 ||
      !sun.latitude.isFinite ||
      !sun.longitude.isFinite ||
      !projection.centerLatitude.isFinite ||
      !projection.centerLongitude.isFinite) {
    return null;
  }
  final double lat0 =
      _radians(projection.centerLatitude.clamp(-90.0, 90.0).toDouble());
  final double lon0 = _radians(projection.centerLongitude);
  final double dec =
      _radians(sun.latitude.clamp(-90.0, 90.0).toDouble());
  final double subLon = _radians(sun.longitude);
  final double sinLat0 = math.sin(lat0);
  final double cosLat0 = math.cos(lat0);
  final double sinLon0 = math.sin(lon0);
  final double cosLon0 = math.cos(lon0);
  // FB Changed (20261225): the sun vector and the view basis are in the
  // Earth-fixed frame. x points east, y points north and z points at the
  // viewer.
  final List<double> sunEarth = <double>[
    math.cos(dec) * math.cos(subLon),
    math.cos(dec) * math.sin(subLon),
    math.sin(dec),
  ];
  final List<double> east = <double>[-sinLon0, cosLon0, 0.0];
  final List<double> north = <double>[
    -sinLat0 * cosLon0,
    -sinLat0 * sinLon0,
    cosLat0,
  ];
  final List<double> viewer = <double>[
    cosLat0 * cosLon0,
    cosLat0 * sinLon0,
    sinLat0,
  ];
  final double sunX = sunEarth[0] * east[0] +
      sunEarth[1] * east[1] +
      sunEarth[2] * east[2];
  final double sunY = sunEarth[0] * north[0] +
      sunEarth[1] * north[1] +
      sunEarth[2] * north[2];
  final double sunZ = sunEarth[0] * viewer[0] +
      sunEarth[1] * viewer[1] +
      sunEarth[2] * viewer[2];
  if (!sunX.isFinite || !sunY.isFinite || !sunZ.isFinite) {
    return null;
  }
  if (sunZ >= 0.999) {
    return null;
  }
  if (sunZ <= -0.999) {
    final List<Offset> full = <Offset>[];
    const int steps = 72;
    for (int i = 0; i < steps; i++) {
      final double angle = 2.0 * math.pi * i / steps;
      full.add(
        Offset(
          center.dx + radius * math.cos(angle),
          center.dy + radius * math.sin(angle),
        ),
      );
    }
    return full;
  }
  final double h = math.sqrt(sunX * sunX + sunY * sunY);
  if (!h.isFinite || h < 1e-9) {
    return null;
  }
  // FB Changed (20261225): the two horns of the visible night shape are where
  // the terminator meets the limb. The vector from the centre to the first
  // horn is perpendicular to the sun direction in the view plane.
  final double ax = -sunY / h;
  final double ay = sunX / h;
  // Second vector of the terminator great circle, pointing at the viewer.
  double bx = -sunZ * ay;
  double by = sunZ * ax;
  double bz = sunX * ay - sunY * ax;
  if (bz < 0) {
    bx = -bx;
    by = -by;
    bz = -bz;
  }
  final List<Offset> points = <Offset>[];
  const int terminatorSteps = 72;
  for (int i = 0; i <= terminatorSteps; i++) {
    final double t = math.pi * i / terminatorSteps;
    final double ct = math.cos(t);
    final double st = math.sin(t);
    final double x = ct * ax + st * bx;
    final double y = ct * ay + st * by;
    points.add(Offset(center.dx + radius * x, center.dy - radius * y));
  }
  // FB Changed (20261225): then follow the night half of the limb from the
  // second horn back to the first horn.
  final double nightAngle = math.atan2(-sunY, -sunX);
  const int limbSteps = 48;
  for (int i = 1; i < limbSteps; i++) {
    final double angle =
        nightAngle + math.pi / 2 - math.pi * i / limbSteps;
    points.add(
      Offset(
        center.dx + radius * math.cos(angle),
        center.dy - radius * math.sin(angle),
      ),
    );
  }
  return points;
}

// FB Changed (20261225): clips an overlay to the round globe frame. The old
// overlay drew straight on the widget, which is fine for a full hemisphere but
// lets markers show in the corners of a zoomed globe.
class _GlobeDiskClipper extends CustomClipper<Path> {
  const _GlobeDiskClipper({required this.center, required this.radius});

  final Offset center;
  final double radius;

  @override
  Path getClip(Size size) {
    if (!radius.isFinite || radius <= 0) {
      return Path();
    }
    return Path()..addOval(Rect.fromCircle(center: center, radius: radius));
  }

  @override
  bool shouldReclip(covariant _GlobeDiskClipper oldClipper) =>
      oldClipper.center != center || oldClipper.radius != radius;
}

class _GlobePainter extends CustomPainter {
  _GlobePainter({
    required this.projection,
    required this.timeUtc,
    required this.rings,
    // FB Changed (20261225): each land polygon as its outer ring and holes.
    required this.polygons,
    // FB Changed (20261225): the country border lines drawn over the globe.
    required this.borders,
    required this.borderRadius,
    required this.borderColour,
    // FB Changed (20261225): the round frame radius, which does not grow with
    // the zoom.
    required this.diskRadius,
  });

  final GlobeProjection projection;
  final DateTime timeUtc;
  final List<List<LatLng>> rings;
  // FB Changed (20261225): each land polygon as its outer ring and holes.
  final List<List<List<LatLng>>> polygons;
  // FB Changed (20261225): the country border lines.
  final List<List<LatLng>> borders;
  final double borderRadius;
  final Color borderColour;
  // FB Changed (20261225): the radius of the visible round frame.
  final double diskRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }
    final double radius = projection.radius;
    if (!radius.isFinite || radius <= 0) {
      return;
    }
    // FB Changed (20261225): the visible round frame keeps the size of the
    // widget, while the projection can be enlarged by zoom. A bad frame radius
    // falls back to the projection radius.
    final double frameRadius =
        diskRadius.isFinite && diskRadius > 0 ? diskRadius : radius;
    try {
      _paintGlobe(canvas, size);
    } catch (error) {
      // FB Changed (20261225): a bad number or a bad land ring must never show
      // a red screen. The fallback is a plain ocean globe.
      if (!_globeWarnedPaint) {
        _globeWarnedPaint = true;
        AppLog.instance.warn('Globe map paint failed: $error');
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(borderRadius),
        ),
        Paint()..color = _globeBackgroundColour,
      );
      // FB Changed (20261225): a zoomed globe keeps the round frame radius in
      // the fallback too. The old radius lines are kept, commented, for
      // history.
      // canvas.drawCircle(
      //   projection.center,
      //   radius,
      //   Paint()..color = _globeOceanDark,
      // );
      // canvas.drawCircle(
      //   projection.center,
      //   radius,
      //   Paint()
      //     ..color = borderColour
      //     ..style = PaintingStyle.stroke
      //     ..strokeWidth = 1.0,
      // );
      canvas.drawCircle(
        projection.center,
        frameRadius,
        Paint()..color = _globeOceanDark,
      );
      canvas.drawCircle(
        projection.center,
        frameRadius,
        Paint()
          ..color = borderColour
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }
  }

  void _paintGlobe(Canvas canvas, Size size) {
    final Offset center = projection.center;
    final double radius = projection.radius;
    // FB Changed (20261225): the disk clip, ocean gradient and rim use the
    // round frame radius, not the zoomed projection radius.
    final double frameRadius =
        diskRadius.isFinite && diskRadius > 0 ? diskRadius : radius;
    final Rect bounds = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, Radius.circular(borderRadius)),
      Paint()..color = _globeBackgroundColour,
    );

    // FB Changed (20261225): the visible disk is the round frame, so a zoomed
    // globe keeps its round edge and shows only the area around the centre.
    // The old disk line is kept, commented, for history.
    // final Rect disk = Rect.fromCircle(center: center, radius: radius);
    final Rect disk = Rect.fromCircle(center: center, radius: frameRadius);
    canvas.save();
    canvas.clipPath(Path()..addOval(disk));

    // FB Changed (20261225): a radial gradient gives the ocean the look of a
    // ball, light in the middle and darker at the limb.
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          colors: const <Color>[_globeOceanLight, _globeOceanDark],
          stops: const <double>[0.0, 1.0],
        ).createShader(disk),
    );

    _drawGraticule(canvas);
    _drawLand(canvas);
    _drawNight(canvas);
    // FB Changed (20261225): country borders draw after the night shade, so
    // they stay visible for reference on the night side too.
    _drawBorders(canvas);
    canvas.restore();

    // FB Changed (20261225): a thin rim helps the globe sit on the tile
    // background, and the outer border matches the other tiles. The rim stays
    // on the round frame when zoom enlarges the projection. The old radius
    // line is kept, commented, for history.
    canvas.drawCircle(
      center,
      // radius,
      frameRadius,
      Paint()
        ..color = borderColour
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  void _drawGraticule(Canvas canvas) {
    final Paint line = Paint()
      ..color = _globeGraticule
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;
    final Path path = Path();
    for (int lat = -60; lat <= 60; lat += 30) {
      var started = false;
      for (int lon = -180; lon <= 180; lon += 6) {
        final Offset? point = projection.project(lat.toDouble(), lon.toDouble());
        if (point == null) {
          started = false;
          continue;
        }
        if (!started) {
          path.moveTo(point.dx, point.dy);
          started = true;
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
    }
    for (int lon = -150; lon <= 180; lon += 30) {
      var started = false;
      for (int lat = -90; lat <= 90; lat += 6) {
        final Offset? point = projection.project(lat.toDouble(), lon.toDouble());
        if (point == null) {
          started = false;
          continue;
        }
        if (!started) {
          path.moveTo(point.dx, point.dy);
          started = true;
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
    }
    canvas.drawPath(path, line);
  }

  void _drawLand(Canvas canvas) {
    if (rings.isEmpty) {
      return;
    }
    final Paint fill = Paint()..color = _globeLandColour;
    final Paint edge = Paint()
      ..color = _globeLandEdge.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;
    // FB Changed (20261225): each land ring is clipped at the horizon and can
    // give more than one visible piece. The old single clamped ring loop is
    // kept, commented, for history.
    // for (final ring in rings) {
    //   final List<Offset>? points = projectGlobeLandRing(projection, ring);
    //   if (points == null) {
    //     continue;
    //   }
    //   final Path path = Path()
    //     ..moveTo(points.first.dx, points.first.dy);
    //   for (final point in points.skip(1)) {
    //     path.lineTo(point.dx, point.dy);
    //   }
    //   path.close();
    //   canvas.drawPath(path, fill);
    //   canvas.drawPath(path, edge);
    // }
    // FB Changed (20261225): each polygon group is filled with the even-odd
    // rule, so a hole ring stays water. The old single ring loop is kept,
    // commented, for history.
    /*
    for (final ring in rings) {
      final List<List<Offset>> polygons = projectGlobeLandPolygons(
        projection,
        ring,
      );
      for (final List<Offset> points in polygons) {
        if (points.length < 3) {
          continue;
        }
        final Path path = Path()
          ..moveTo(points.first.dx, points.first.dy);
        for (final point in points.skip(1)) {
          path.lineTo(point.dx, point.dy);
        }
        path.close();
        canvas.drawPath(path, fill);
        canvas.drawPath(path, edge);
      }
    }
    */
    final List<List<List<LatLng>>> groups = polygons.isNotEmpty
        ? polygons
        : <List<List<LatLng>>>[
            for (final ring in rings) <List<LatLng>>[ring],
          ];
    for (final List<List<LatLng>> group in groups) {
      if (group.isEmpty) {
        continue;
      }
      final Path fillPath = Path()..fillType = PathFillType.evenOdd;
      final List<Path> edgePaths = <Path>[];
      for (final List<LatLng> ring in group) {
        for (final List<Offset> points in projectGlobeLandPolygons(
          projection,
          ring,
        )) {
          if (points.length < 3) {
            continue;
          }
          final Path path = Path()
            ..moveTo(points.first.dx, points.first.dy);
          for (final point in points.skip(1)) {
            path.lineTo(point.dx, point.dy);
          }
          path.close();
          fillPath.addPath(path, Offset.zero);
          edgePaths.add(path);
        }
      }
      if (edgePaths.isEmpty) {
        continue;
      }
      canvas.drawPath(fillPath, fill);
      for (final Path edgePath in edgePaths) {
        canvas.drawPath(edgePath, edge);
      }
    }
  }

  // FB Changed (20261225): draws the country border lines with the globe
  // projection. A border that passes behind the globe breaks at the horizon.
  void _drawBorders(Canvas canvas) {
    if (borders.isEmpty) {
      return;
    }
    final Paint line = Paint()
      ..color = _globeBorderColour
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.55
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // FB Changed (20261225): border lines now clip at the horizon with a
    // crossing point, so they reach the edge of the globe. The old loop is
    // kept, commented, for history.
    /*
    for (final border in borders) {
      final Path path = Path();
      var started = false;
      for (final point in border) {
        final Offset? offset = projection.project(
          point.latitude,
          point.longitude,
        );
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
      canvas.drawPath(path, line);
    }
    */
    for (final List<LatLng> border in borders) {
      for (final List<Offset> run in projectGlobePolyline(projection, border)) {
        if (run.length < 2) {
          continue;
        }
        final Path path = Path()
          ..moveTo(run.first.dx, run.first.dy);
        for (final Offset point in run.skip(1)) {
          path.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(path, line);
      }
    }
  }

  // FB Changed (20261225): the night side is now built by globeNightPolygon,
  // which follows the terminator and the night limb. The old convex-hull code
  // turned the night side into a shape that covered too much of the day side
  // (a daytime station could sit on the edge of night); it is kept, commented,
  // for history.
  /*
  void _drawNight(Canvas canvas) {
    SubsolarPoint sun;
    try {
      sun = Solar.subsolarPoint(timeUtc);
    } catch (_) {
      sun = const SubsolarPoint(0, 0);
    }
    final double lat0 = _radians(projection.centerLatitude);
    final double lon0 = _radians(projection.centerLongitude);
    final double dec = _radians(sun.latitude);
    final double subLon = _radians(sun.longitude);
    final double sinLat0 = math.sin(lat0);
    final double cosLat0 = math.cos(lat0);
    final double sinLon0 = math.sin(lon0);
    final double cosLon0 = math.cos(lon0);

    // FB Changed (20261225): the sun vector and the view basis are in the
    // Earth-fixed frame. x points east, y points north and z points at the
    // viewer.
    final List<double> sunEarth = <double>[
      math.cos(dec) * math.cos(subLon),
      math.cos(dec) * math.sin(subLon),
      math.sin(dec),
    ];
    final List<double> east = <double>[-sinLon0, cosLon0, 0.0];
    final List<double> north = <double>[
      -sinLat0 * cosLon0,
      -sinLat0 * sinLon0,
      cosLat0,
    ];
    final List<double> viewer = <double>[
      cosLat0 * cosLon0,
      cosLat0 * sinLon0,
      sinLat0,
    ];
    final double sunX = _dot(sunEarth, east);
    final double sunY = _dot(sunEarth, north);
    final double sunZ = _dot(sunEarth, viewer);

    final Offset center = projection.center;
    final double radius = projection.radius;
    final Color nightColour = Color.fromRGBO(
      daylightNightRed,
      daylightNightGreen,
      daylightNightBlue,
      daylightNightAlpha / 255.0,
    );
    final Paint nightPaint = Paint()
      ..color = nightColour
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0);

    // FB Changed (20261225): when the sun is overhead or underfoot the whole
    // visible disk is day or night, so no boundary needs to be built.
    if (sunZ >= 0.999) {
      return;
    }
    if (sunZ <= -0.999) {
      canvas.drawCircle(center, radius, nightPaint);
      return;
    }

    // FB Changed (20261225): the visible part of the night side is convex.
    // Its boundary is the visible part of the terminator plus the night part
    // of the limb. A convex hull of points on both pieces closes the shade.
    final List<Offset> boundary = <Offset>[];
    final List<double> axis = sunEarth[2].abs() < 0.9
        ? <double>[0.0, 0.0, 1.0]
        : <double>[1.0, 0.0, 0.0];
    final List<double> u = _normalise(_cross(sunEarth, axis));
    final List<double> w = _cross(sunEarth, u);
    for (int step = 0; step < 180; step++) {
      final double t = step * 2.0 * math.pi / 180.0;
      final List<double> point = <double>[
        math.cos(t) * u[0] + math.sin(t) * w[0],
        math.cos(t) * u[1] + math.sin(t) * w[1],
        math.cos(t) * u[2] + math.sin(t) * w[2],
      ];
      final double z = _dot(point, viewer);
      if (z < 0) {
        continue;
      }
      boundary.add(
        Offset(
          center.dx + radius * _dot(point, east),
          center.dy - radius * _dot(point, north),
        ),
      );
    }
    for (int step = 0; step < 180; step++) {
      final double t = step * 2.0 * math.pi / 180.0;
      final double cosT = math.cos(t);
      final double sinT = math.sin(t);
      if (cosT * sunX + sinT * sunY >= 0) {
        continue;
      }
      boundary.add(
        Offset(center.dx + radius * cosT, center.dy - radius * sinT),
      );
    }
    final List<Offset> hull = _convexHull(boundary);
    if (hull.length < 3) {
      return;
    }
    final Path path = Path()..moveTo(hull.first.dx, hull.first.dy);
    for (final point in hull.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    path.close();
    canvas.drawPath(path, nightPaint);
  }
  */
  void _drawNight(Canvas canvas) {
    SubsolarPoint sun;
    try {
      sun = Solar.subsolarPoint(timeUtc);
    } catch (_) {
      sun = const SubsolarPoint(0, 0);
    }
    final List<Offset>? night = globeNightPolygon(projection, sun);
    if (night == null || night.length < 3) {
      return;
    }
    final Paint nightPaint = Paint()
      ..color = Color.fromRGBO(
        daylightNightRed,
        daylightNightGreen,
        daylightNightBlue,
        daylightNightAlpha / 255.0,
      )
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0);
    final Path path = Path()..moveTo(night.first.dx, night.first.dy);
    for (final Offset point in night.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    path.close();
    canvas.drawPath(path, nightPaint);
  }

  @override
  bool shouldRepaint(covariant _GlobePainter oldDelegate) {
    // FB Changed (20261225): the day and night edge moves only a quarter
    // degree a minute, so a full repaint waits until the minute changes. A new
    // centre, size or land set repaints at once.
    if (oldDelegate.projection.center != projection.center ||
        oldDelegate.projection.radius != projection.radius ||
        oldDelegate.projection.centerLatitude != projection.centerLatitude ||
        oldDelegate.projection.centerLongitude != projection.centerLongitude ||
        oldDelegate.rings != rings ||
        // FB Changed (20261225): repaint when the land polygon groups load.
        oldDelegate.polygons != polygons ||
        // FB Changed (20261225): repaint when the country borders load.
        oldDelegate.borders != borders ||
        // FB Changed (20261225): repaint when the round frame radius changes.
        oldDelegate.diskRadius != diskRadius ||
        oldDelegate.borderColour != borderColour) {
      return true;
    }
    return oldDelegate.timeUtc.difference(timeUtc).inMinutes.abs() >= 1;
  }
}

// FB Changed (20261225): the old dot, cross, normalise and convex hull
// helpers are no longer used by the globe painter; the night shape now comes
// from globeNightPolygon. They are kept, commented, for history.
/*
double _dot(List<double> a, List<double> b) =>
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2];

List<double> _cross(List<double> a, List<double> b) => <double>[
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0],
];

List<double> _normalise(List<double> v) {
  final double length = math.sqrt(_dot(v, v));
  if (length < 1e-9) {
    return <double>[1.0, 0.0, 0.0];
  }
  return <double>[v[0] / length, v[1] / length, v[2] / length];
}

// FB Changed (20261225): the convex hull of screen points, using the monotone
// chain method. A short result of fewer than three points means no fill.
List<Offset> _convexHull(List<Offset> points) {
  if (points.length < 3) {
    return const <Offset>[];
  }
  final List<Offset> sorted = List<Offset>.from(points)
    ..sort((a, b) {
      final int byX = a.dx.compareTo(b.dx);
      return byX != 0 ? byX : a.dy.compareTo(b.dy);
    });
  double turn(Offset o, Offset a, Offset b) =>
      (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
  final List<Offset> lower = <Offset>[];
  for (final point in sorted) {
    while (lower.length >= 2 &&
        turn(lower[lower.length - 2], lower.last, point) <= 0) {
      lower.removeLast();
    }
    lower.add(point);
  }
  final List<Offset> upper = <Offset>[];
  for (final point in sorted.reversed) {
    while (upper.length >= 2 &&
        turn(upper[upper.length - 2], upper.last, point) <= 0) {
      upper.removeLast();
    }
    upper.add(point);
  }
  lower.removeLast();
  upper.removeLast();
  return <Offset>[...lower, ...upper];
}
*/
