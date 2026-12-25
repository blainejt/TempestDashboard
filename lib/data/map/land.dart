// Tempest Console
// FB Changed (20261212): created this file. It reads the bundled Natural Earth
// 110m land polygons (public domain) and keeps them as rings of coordinates.

import 'dart:convert';

import 'package:flutter/services.dart';

// FB Changed (20261225): a missing land file is logged like the other map
// layers, so the owner can tell a missing file from a data problem.
import '../../core/log.dart';
import '../sources/registry.dart';

class LandOutline {
  // FB Changed (20261225): the bundled land file path now has a public name,
  // like the country and state border files, so the cache tests and other map
  // code use one name. The old inline path in load is kept, commented, for
  // history.
  static const String assetName = 'assets/map/ne_110m_land.geojson';

  // FB Changed (20261225): the outline also keeps each land polygon as its
  // outer ring plus its hole rings, so the globe can keep holes like the
  // Caspian Sea as water. The old constructor line is kept, commented, for
  // history.
  // LandOutline(this.rings);
  LandOutline(
    this.rings, {
    this.polygons = const <List<List<LatLng>>>[],
  });

  final List<List<LatLng>> rings;
  // FB Changed (20261225): each entry is an outer ring followed by its holes.
  final List<List<List<LatLng>>> polygons;

  static Future<LandOutline> load(AssetBundle bundle) async {
    try {
      // FB Changed (20261225): load uses the public asset name now. The old
      // line is kept, commented, for history.
      // final text = await bundle.loadString('assets/map/ne_110m_land.geojson');
      final text = await bundle.loadString(assetName);
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        return LandOutline(const []);
      }
      final features = decoded['features'];
      if (features is! List) {
        return LandOutline(const []);
      }
      // FB Changed (20261225): the flat rings list keeps its list type. The
      // old line with the wrong element type is kept, commented, for history.
      // final rings = <LatLng>[];
      final rings = <List<LatLng>>[];
      // FB Changed (20261225): the polygon groups keep the holes with their
      // outer ring. The old flat rings list is still filled for older maps.
      final polygons = <List<List<LatLng>>>[];
      for (final feature in features) {
        if (feature is! Map<String, dynamic>) {
          continue;
        }
        final geometry = feature['geometry'];
        if (geometry is! Map<String, dynamic>) {
          continue;
        }
        final type = geometry['type'];
        final coordinates = geometry['coordinates'];
        if (type == 'Polygon' && coordinates is List) {
          // FB Changed (20261225): the old call is kept, commented, for
          // history.
          // _addPolygon(coordinates, rings);
          _addPolygon(coordinates, rings, polygons);
        } else if (type == 'MultiPolygon' && coordinates is List) {
          for (final polygon in coordinates) {
            if (polygon is List) {
              // FB Changed (20261225): the old call is kept, commented, for
              // history.
              // _addPolygon(polygon, rings);
              _addPolygon(polygon, rings, polygons);
            }
          }
        }
      }
      // FB Changed (20261225): the old return line is kept, commented, for
      // history.
      // return LandOutline(rings);
      return LandOutline(rings, polygons: polygons);
    // FB Changed (20261225): a failed land load is logged now and still gives
    // empty land, so the dashboard can run. The old catch line is kept,
    // commented, for history.
    // } catch (_) {
    } catch (error) {
      AppLog.instance.warn('Land outline file did not load ($error)');
      // A missing map asset must not stop the dashboard.
      return LandOutline(const []);
    }
  }

  // FB Changed (20261225): keeps the outer ring and its holes as one polygon
  // group and still adds every ring to the flat rings list. The old method is
  // kept, commented, for history.
  /*
  static void _addPolygon(List<dynamic> polygon, List<List<LatLng>> rings) {
    for (final ring in polygon) {
      if (ring is! List || ring.length < 3) {
        continue;
      }
      final points = <LatLng>[];
      for (final point in ring) {
        if (point is List && point.length >= 2) {
          final lon = point[0];
          final lat = point[1];
          if (lon is num && lat is num) {
            points.add(LatLng(lat.toDouble(), lon.toDouble()));
          }
        }
      }
      if (points.length >= 3) {
        rings.add(points);
      }
    }
  }
  */
  static void _addPolygon(
    List<dynamic> polygon,
    List<List<LatLng>> rings,
    List<List<List<LatLng>>> polygons,
  ) {
    final group = <List<LatLng>>[];
    for (final ring in polygon) {
      if (ring is! List || ring.length < 3) {
        continue;
      }
      final points = <LatLng>[];
      for (final point in ring) {
        if (point is List && point.length >= 2) {
          final lon = point[0];
          final lat = point[1];
          if (lon is num && lat is num) {
            points.add(LatLng(lat.toDouble(), lon.toDouble()));
          }
        }
      }
      if (points.length >= 3) {
        rings.add(points);
        group.add(points);
      }
    }
    if (group.isNotEmpty) {
      polygons.add(group);
    }
  }
}
