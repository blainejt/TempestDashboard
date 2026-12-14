// Tempest Console
// FB Changed (20261212): created this file. It reads the bundled Natural Earth
// 110m land polygons (public domain) and keeps them as rings of coordinates.

import 'dart:convert';

import 'package:flutter/services.dart';

import '../sources/registry.dart';

class LandOutline {
  LandOutline(this.rings);

  final List<List<LatLng>> rings;

  static Future<LandOutline> load(AssetBundle bundle) async {
    try {
      final text = await bundle.loadString('assets/map/ne_110m_land.geojson');
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        return LandOutline(const []);
      }
      final features = decoded['features'];
      if (features is! List) {
        return LandOutline(const []);
      }
      final rings = <List<LatLng>>[];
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
          _addPolygon(coordinates, rings);
        } else if (type == 'MultiPolygon' && coordinates is List) {
          for (final polygon in coordinates) {
            if (polygon is List) {
              _addPolygon(polygon, rings);
            }
          }
        }
      }
      return LandOutline(rings);
    } catch (_) {
      // A missing map asset must not stop the dashboard.
      return LandOutline(const []);
    }
  }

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
}
