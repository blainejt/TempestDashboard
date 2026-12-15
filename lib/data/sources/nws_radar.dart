// Tempest Console
// FB Changed (20261213): created this file. It finds the nearest official NOAA
// NWS radar station and builds a local radar source for the owner's station.
// The national mosaic stays available as its own source.

import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../../core/rate_limit.dart';
import 'registry.dart';

/// The documented NWS API list of radar stations. It is free and needs no key.
const String nwsRadarStationsUrl = 'https://api.weather.gov/radar/stations';

/// The official RIDGE loop for one radar station. Each file is an animated GIF.
/// The NWS calls these files "Local Standard Radar" and describes them as the
/// low-bandwidth images. They are not the super-resolution product.
const String noaaRidgeBase = 'https://radar.weather.gov/ridge/standard';

/// The official NWS GeoServer. It serves the per-station SR_BREF layer: the
/// super-resolution (0.25 km) base reflectivity at the 0.5 degree tilt. The
/// NWS cloud GIS page lists this server as the radar WMS service.
const String nwsRadarGeoServerBase =
    'https://opengeo.ncep.noaa.gov/geoserver';

/// One NWS radar station and its position.
class RadarSite {
  const RadarSite({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
  });

  final String id;
  final String name;
  final double latitude;
  final double longitude;
}

class NwsRadarException implements Exception {
  NwsRadarException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads the GeoJSON from api.weather.gov/radar/stations. Bad rows are skipped,
/// so one changed record cannot hide the whole list.
List<RadarSite> radarSitesFromGeoJson(Object? decoded) {
  if (decoded is! Map<String, dynamic>) {
    return const <RadarSite>[];
  }
  final features = decoded['features'];
  if (features is! List) {
    return const <RadarSite>[];
  }
  final sites = <RadarSite>[];
  for (final feature in features) {
    if (feature is! Map<String, dynamic>) {
      continue;
    }
    final properties = feature['properties'];
    final geometry = feature['geometry'];
    if (properties is! Map<String, dynamic> ||
        geometry is! Map<String, dynamic>) {
      continue;
    }
    // TDWR terminals are not on the RIDGE loop page. Keep WSR-88D only, but
    // accept a record that does not name its type.
    final type = properties['stationType'];
    if (type is String && type.isNotEmpty && type != 'WSR-88D') {
      continue;
    }
    final coordinates = geometry['coordinates'];
    if (coordinates is! List || coordinates.length < 2) {
      continue;
    }
    final longitude = coordinates[0];
    final latitude = coordinates[1];
    if (latitude is! num || longitude is! num) {
      continue;
    }
    final rawId = properties['id'] ?? properties['stationIdentifier'];
    if (rawId is! String || rawId.trim().isEmpty) {
      continue;
    }
    final name = properties['name'] is String
        ? properties['name'] as String
        : rawId;
    sites.add(
      RadarSite(
        id: rawId.trim().toUpperCase(),
        name: name,
        latitude: latitude.toDouble(),
        longitude: longitude.toDouble(),
      ),
    );
  }
  return sites;
}

/// Downloads the official radar station list.
class NwsRadarClient {
  NwsRadarClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  // FB Changed (20261215): the user agent uses the Tempest Dashboard name now.
  // The old line is kept, commented, for history.
  // static const String _userAgent = 'TempestConsole/1.0';
  static const String _userAgent = 'TempestDashboard/1.0';

  Future<List<RadarSite>> fetchStations() async {
    final response = await _client
        .get(
          Uri.parse(nwsRadarStationsUrl),
          headers: const <String, String>{
            'User-Agent': _userAgent,
            'Accept': 'application/geo+json',
          },
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 429) {
      throw RateLimited(
        'The NWS radar list asked us to slow down',
        retryAfterFrom(response),
      );
    }
    if (response.statusCode != 200) {
      throw NwsRadarException(
        'The NWS radar list returned HTTP ${response.statusCode}',
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw NwsRadarException('The NWS radar list is not JSON');
    }
    final sites = radarSitesFromGeoJson(decoded);
    if (sites.isEmpty) {
      throw NwsRadarException('The NWS radar list has no stations');
    }
    return sites;
  }

  void close() {
    try {
      _client.close();
    } catch (_) {
      // A closed client is not an error.
    }
  }
}

/// The nearest station by great-circle distance. Null for an empty list.
RadarSite? nearestRadarSite(Iterable<RadarSite> sites, LatLng point) {
  RadarSite? best;
  var bestKm = double.infinity;
  for (final site in sites) {
    final km = radarDistanceKm(
      point.latitude,
      point.longitude,
      site.latitude,
      site.longitude,
    );
    if (km < bestKm) {
      bestKm = km;
      best = site;
    }
  }
  return best;
}

/// Great-circle distance in kilometres.
double radarDistanceKm(
  double lat1,
  double lon1,
  double lat2,
  double lon2,
) {
  const earthKm = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLon = (lon2 - lon1) * math.pi / 180;
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  // FB Changed (20261213): round-off can push a past 1, which would make the
  // square root of 1 - a negative. Keep the value in the valid range.
  final clamped = a.clamp(0.0, 1.0);
  return earthKm * 2 * math.atan2(math.sqrt(clamped), math.sqrt(1 - clamped));
}

/// Builds a super-resolution local radar source for one station. It uses the
/// official NWS GeoServer WMS layer `{station}_sr_bref`, not the low-bandwidth
/// RIDGE GIF. The image is a transparent overlay, so the tile draws its own
/// land outline under it. The controller asks for a short loop of recent
/// scans, because the layer carries a time dimension.
SourceSpec superResolutionRadarSourceFor(RadarSite site, LatLng point) {
  final code = site.id.replaceAll(RegExp('[^A-Z0-9]'), '');
  if (code.isEmpty) {
    throw NwsRadarException('The NWS station has no usable code');
  }
  final workspace = code.toLowerCase();
  final layer = '${workspace}_sr_bref';
  return SourceSpec(
    id: 'noaa_sr_$workspace',
    kind: 'radar',
    name: 'NOAA $code super-resolution (${site.name})',
    adapter: 'wms',
    enabled: true,
    // Centre the local view on the owner's station, not on the radar dish.
    bounds: LatLngBounds(
      south: (point.latitude - 2.4).clamp(-85, 85),
      west: point.longitude - 3.2,
      north: (point.latitude + 2.4).clamp(-85, 85),
      east: point.longitude + 3.2,
    ),
    urlTemplate:
        '$nwsRadarGeoServerBase/$workspace/ows?service=WMS&version=1.1.1'
        '&request=GetMap&layers=$layer&styles=&srs=EPSG:4326'
        '&bbox={bbox}&width={width}&height={height}'
        '&format=image/png&transparent=true&time={time}',
    attribution: 'NOAA/NWS $code SR_BREF (super resolution)',
    licence: 'Public domain',
    licenceUrl: 'https://www.weather.gov/disclaimer',
    // The layer publishes a new scan about every four minutes.
    refreshSeconds: 240,
    frames: 4,
    // FB Changed (20261213): old lines kept for history. The layer publishes
    // about every four minutes; a five minute step and an eight minute lag
    // dropped the newest scan.
    // frameStepMinutes: 5,
    // options: const <String, dynamic>{'latencyMinutes': 8},
    frameStepMinutes: 4,
    options: const <String, dynamic>{'latencyMinutes': 2},
  );
}

/// The official NWS state boundary layer. It is a transparent line overlay
/// with black lines, which the dark tile recolours to white. It gives the
/// super-resolution local radar a map, because the app's land file only holds
/// coastlines and Oklahoma has no coastline.
SourceSpec nwsStateBoundarySource() {
  return SourceSpec(
    id: 'nws_state_boundary',
    // A map kind gets its own small cache budget. It must not evict the
    // rolling radar frames, which change every few minutes.
    kind: 'map',
    name: 'NWS state boundaries',
    adapter: 'wms',
    enabled: true,
    urlTemplate:
        '$nwsRadarGeoServerBase/ows?service=WMS&version=1.1.1'
        '&request=GetMap&layers=nws:state_boundary&styles=boundary_src'
        '&srs=EPSG:4326&bbox={bbox}&width={width}&height={height}'
        '&format=image/png&transparent=true',
    attribution: 'NOAA/NWS',
    licence: 'Public domain',
    licenceUrl: 'https://www.weather.gov/disclaimer',
    // State borders do not move. One fetch a day is enough.
    refreshSeconds: 86400,
    frames: 1,
  );
}

/// Builds a local radar source for one station. The URL pattern is the one the
/// NWS RIDGE page uses for its own loop images. This is the fallback when the
/// super-resolution WMS cannot answer; it is the lower quality image.
SourceSpec ridgeSourceFor(RadarSite site) {
  final code = site.id.replaceAll(RegExp('[^A-Z0-9]'), '');
  if (code.isEmpty) {
    throw NwsRadarException('The NWS station has no usable code');
  }
  return SourceSpec(
    id: 'noaa_ridge_${code.toLowerCase()}',
    kind: 'radar',
    name: 'NOAA $code loop (${site.name})',
    adapter: 'image',
    enabled: true,
    // The RIDGE image covers the station's own area, so the box only labels
    // the region and is not used to crop the image.
    bounds: LatLngBounds(
      south: (site.latitude - 3.2).clamp(-85, 85),
      west: site.longitude - 4.0,
      north: (site.latitude + 3.2).clamp(-85, 85),
      east: site.longitude + 4.0,
    ),
    urlTemplate: '$noaaRidgeBase/${code}_loop.gif',
    attribution: 'NOAA/NWS $code',
    licence: 'Public domain',
    licenceUrl: 'https://www.weather.gov/disclaimer',
    refreshSeconds: 300,
    frames: 1,
  );
}

/// The smallest enabled map source that covers the station. It is the fallback
/// when the NWS API is not reachable or the station is outside NWS coverage.
SourceSpec? smallestLocalRadarSource(
  Iterable<SourceSpec> sources,
  LatLng point,
) {
  SourceSpec? best;
  var bestArea = double.infinity;
  for (final source in sources) {
    if (!source.enabled) {
      continue;
    }
    if (source.adapter != 'image' && source.adapter != 'wms') {
      continue;
    }
    final bounds = source.bounds;
    if (bounds == null || !bounds.contains(point)) {
      continue;
    }
    final area =
        (bounds.north - bounds.south).abs() *
        (bounds.east - bounds.west).abs();
    if (area < bestArea) {
      best = source;
      bestArea = area;
    }
  }
  return best;
}
