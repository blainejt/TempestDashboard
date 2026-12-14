// Tempest Console
// FB Changed (20261213): created this file. It reads the bundled Natural Earth
// 110m country boundary lines (public domain) and keeps them as open line
// paths. The satellite tile draws these lines itself, so they always line up
// with the satellite image and need no network request.

import 'dart:convert';

import 'package:flutter/services.dart';

import '../../core/log.dart';
import '../sources/registry.dart';

class CountryBorders {
  CountryBorders(this.lines);

  final List<List<LatLng>> lines;

  /// The Natural Earth 110m admin 0 boundary lines. The app already bundles
  /// the Natural Earth land polygons, so the two files share one source.
  /// Data: Natural Earth, public domain (naturalearthdata.com). The file is
  /// the `ne_110m_admin_0_boundary_lines_land` layer from the Natural Earth
  /// vector set, kept as GeoJSON like the land file.
  static const String assetName =
      'assets/map/ne_110m_admin_0_boundary_lines_land.geojson';

  static Future<CountryBorders> load(AssetBundle bundle) async {
    try {
      final text = await bundle.loadString(assetName);
      return CountryBorders(countryLinesFromGeoJson(jsonDecode(text)));
    } catch (error) {
      // A missing map asset must not stop the dashboard, but the owner should
      // be able to tell a missing layer from a data problem.
      AppLog.instance.warn('Country border file did not load ($error)');
      return CountryBorders(const <List<LatLng>>[]);
    }
  }
}

/// FB Changed (20261213): US state and other admin 1 lines for the satellite
/// tile. The set is global, so a satellite view outside the US still gets the
/// province lines that country borders alone would not show.
class StateBorders {
  StateBorders(this.lines);

  final List<List<LatLng>> lines;

  static const String assetName =
      'assets/map/ne_110m_admin_1_states_provinces_lines.geojson';

  static Future<StateBorders> load(AssetBundle bundle) async {
    try {
      final text = await bundle.loadString(assetName);
      return StateBorders(countryLinesFromGeoJson(jsonDecode(text)));
    } catch (error) {
      AppLog.instance.warn('State border file did not load ($error)');
      return StateBorders(const <List<LatLng>>[]);
    }
  }
}

/// Reads a GeoJSON FeatureCollection of LineString and MultiLineString
/// features. Bad features are skipped, so one changed row cannot hide the map.
List<List<LatLng>> countryLinesFromGeoJson(Object? decoded) {
  if (decoded is! Map<String, dynamic>) {
    return const <List<LatLng>>[];
  }
  final features = decoded['features'];
  if (features is! List) {
    return const <List<LatLng>>[];
  }
  final lines = <List<LatLng>>[];
  for (final feature in features) {
    if (feature is! Map<String, dynamic>) {
      continue;
    }
    final geometry = feature['geometry'];
    if (geometry is! Map<String, dynamic>) {
      continue;
    }
    final coordinates = geometry['coordinates'];
    if (coordinates is! List) {
      continue;
    }
    switch (geometry['type']) {
      case 'LineString':
        _addLine(coordinates, lines);
      case 'MultiLineString':
        for (final line in coordinates) {
          if (line is List) {
            _addLine(line, lines);
          }
        }
    }
  }
  return lines;
}

void _addLine(List<dynamic> line, List<List<LatLng>> lines) {
  final points = <LatLng>[];
  for (final point in line) {
    if (point is List && point.length >= 2) {
      final longitude = point[0];
      final latitude = point[1];
      if (longitude is num && latitude is num) {
        points.add(LatLng(latitude.toDouble(), longitude.toDouble()));
      }
    }
  }
  if (points.length >= 2) {
    lines.add(points);
  }
}
