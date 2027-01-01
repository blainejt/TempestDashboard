// Tempest Dashboard
// FB Changed (20261231): created this file. It loads the bundled MeteoAlarm
// EMMA_ID warning area polygons, which are built from the official MeteoAlarm
// Geocodes document by tool/build_meteoalarm_areas.py. Most MeteoAlarm Atom
// feeds name their warning areas by EMMA_ID geocode and do not send polygon
// coordinates, so the app uses these official area shapes to keep only the
// warnings that cover a location point.

import 'dart:convert';

import 'package:flutter/services.dart';

import '../../core/log.dart';
import 'registry.dart';

// FB Changed (20261231): the bundled area file path for the app asset bundle.
// This constant is new.
const String meteoAlarmAreasAssetPath = 'assets/map/meteoalarm_areas.json';

// FB Changed (20261231): one EMMA_ID warning area with its country, name and
// simplified polygons. The first ring of a polygon is the outer edge and any
// later rings are holes. This class is new.
class MeteoAlarmRegion {
  MeteoAlarmRegion({
    required this.code,
    required this.country,
    required this.name,
    required this.polygons,
    required this.bounds,
  });

  final String code;
  final String country;
  final String name;
  final List<List<List<LatLng>>> polygons;
  final LatLngBounds bounds;

  // FB Changed (20261231): true when the point is inside this area. The
  // even-odd rule over all rings of one polygon removes hole rings. A bad
  // point or a point outside the bounding box never matches. This method is
  // new.
  bool contains(LatLng point) {
    if (!point.latitude.isFinite || !point.longitude.isFinite) {
      return false;
    }
    if (!bounds.contains(point)) {
      return false;
    }
    for (final polygon in polygons) {
      var inside = false;
      for (final ring in polygon) {
        if (ring.length < 3) {
          continue;
        }
        for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
          final a = ring[i];
          final b = ring[j];
          if ((a.latitude > point.latitude) !=
              (b.latitude > point.latitude)) {
            final crossing =
                (b.longitude - a.longitude) *
                    (point.latitude - a.latitude) /
                    (b.latitude - a.latitude) +
                a.longitude;
            if (point.longitude < crossing) {
              inside = !inside;
            }
          }
        }
      }
      if (inside) {
        return true;
      }
    }
    return false;
  }
}

// FB Changed (20261231): all bundled MeteoAlarm warning areas. A small empty
// index keeps alert polling quiet when the asset is missing or bad. The index
// can be built from JSON in tests, and loaded from the app asset bundle once
// per app run through the controller cache. This class is new.
class MeteoAlarmAreaIndex {
  MeteoAlarmAreaIndex(this.regions);

  final List<MeteoAlarmRegion> regions;

  // FB Changed (20261231): the shared empty index for a failed load. This
  // field is new.
  static final MeteoAlarmAreaIndex empty = MeteoAlarmAreaIndex(
    const <MeteoAlarmRegion>[],
  );

  // FB Changed (20261231): true when no area shape is loaded. This getter is
  // new.
  bool get isEmpty => regions.isEmpty;

  // FB Changed (20261231): every warning area that holds the point. The
  // bounding box check keeps the common case quick across all areas of
  // Europe. This method is new.
  List<MeteoAlarmRegion> regionsAt(LatLng point) {
    if (!point.latitude.isFinite || !point.longitude.isFinite) {
      return const <MeteoAlarmRegion>[];
    }
    return regions
        .where((region) => region.contains(point))
        .toList(growable: false);
  }

  // FB Changed (20261231): loads and parses the bundled area file. A missing,
  // broken or unexpected file is logged and gives the empty index, so the app
  // and alert polling still run. This method is new.
  static Future<MeteoAlarmAreaIndex> load(AssetBundle bundle) async {
    try {
      final text = await bundle.loadString(meteoAlarmAreasAssetPath);
      return MeteoAlarmAreaIndex.fromJson(jsonDecode(text));
    } catch (error) {
      AppLog.instance.warn('MeteoAlarm areas did not load ($error)');
      return empty;
    }
  }

  // FB Changed (20261231): parses the compact area document. The document
  // must have the expected schema and a list of areas; a bad document throws
  // FormatException and the caller decides how to fall back. A single bad
  // area row is skipped so one strange shape cannot lose all of Europe. This
  // method is new.
  static MeteoAlarmAreaIndex fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('MeteoAlarm areas document is not an object');
    }
    if (value['schema'] != 'tempest.meteoalarm-areas/1') {
      throw const FormatException('MeteoAlarm areas schema is not supported');
    }
    final rawAreas = value['areas'];
    if (rawAreas is! List) {
      throw const FormatException('MeteoAlarm areas list is missing');
    }
    final regions = <MeteoAlarmRegion>[];
    for (final raw in rawAreas) {
      final region = _parseRegion(raw);
      if (region != null) {
        regions.add(region);
      }
    }
    return MeteoAlarmAreaIndex(regions);
  }

  // FB Changed (20261231): reads one compact area row: code, country, name
  // and the polygon list. A row without a valid code, country or usable
  // polygon returns null. This helper is new.
  static MeteoAlarmRegion? _parseRegion(Object? value) {
    if (value is! List || value.length < 4) {
      return null;
    }
    final rawCode = value[0];
    final rawCountry = value[1];
    final rawName = value[2];
    final rawPolygons = value[3];
    if (rawCode is! String || rawCountry is! String) {
      return null;
    }
    final code = rawCode.trim().toUpperCase();
    final country = rawCountry.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{2,12}$').hasMatch(code) ||
        !RegExp(r'^[A-Z]{2}$').hasMatch(country)) {
      return null;
    }
    final name = rawName is String ? rawName.trim() : '';
    if (rawPolygons is! List) {
      return null;
    }
    final polygons = <List<List<LatLng>>>[];
    var south = 90.0;
    var north = -90.0;
    var west = 180.0;
    var east = -180.0;
    for (final rawPolygon in rawPolygons) {
      if (rawPolygon is! List) {
        continue;
      }
      final rings = <List<LatLng>>[];
      for (final rawRing in rawPolygon) {
        if (rawRing is! List) {
          continue;
        }
        final ring = <LatLng>[];
        for (final rawPoint in rawRing) {
          if (rawPoint is! List || rawPoint.length < 2) {
            continue;
          }
          final rawLat = rawPoint[0];
          final rawLon = rawPoint[1];
          if (rawLat is! num || rawLon is! num) {
            continue;
          }
          final lat = rawLat.toDouble();
          final lon = rawLon.toDouble();
          if (!lat.isFinite ||
              !lon.isFinite ||
              lat < -90 ||
              lat > 90 ||
              lon < -180 ||
              lon > 180) {
            continue;
          }
          ring.add(LatLng(lat, lon));
          if (lat < south) south = lat;
          if (lat > north) north = lat;
          if (lon < west) west = lon;
          if (lon > east) east = lon;
        }
        if (ring.length >= 3) {
          rings.add(ring);
        }
      }
      if (rings.isNotEmpty) {
        polygons.add(rings);
      }
    }
    if (polygons.isEmpty || south > north || west > east) {
      return null;
    }
    return MeteoAlarmRegion(
      code: code,
      country: country,
      name: name,
      polygons: polygons,
      bounds: LatLngBounds(
        south: south,
        west: west,
        north: north,
        east: east,
      ),
    );
  }
}
