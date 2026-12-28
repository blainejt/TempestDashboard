// Tempest Console
// FB Changed (20261212): created this file. It reads active tropical cyclones
// from GDACS worldwide and from NHC in the Atlantic and Pacific, including the
// official track and cone KMZ files. Scraping is never used.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../../core/log.dart';
import '../../core/rate_limit.dart';
import 'registry.dart';

class Storm {
  Storm({
    required this.id,
    required this.name,
    required this.source,
    required this.latitude,
    required this.longitude,
    required this.windKph,
    required this.alertLevel,
    this.reportUrl,
    this.updated,
    this.country,
    this.classification,
    this.pressure,
    this.movementDirection,
    this.movementSpeed,
    this.trackKmz,
    this.coneKmz,
    this.nhcId,
  });

  final String id;
  final String name;
  final String source;
  final double latitude;
  final double longitude;
  final double windKph;
  final String alertLevel;
  final String? reportUrl;
  final DateTime? updated;
  final String? country;
  final String? classification;
  final double? pressure;
  final double? movementDirection;
  // FB Changed (20261212): NHC movement speed is kept as sent. The unit is not
  // documented in the JSON reference, so the app does not convert or display
  // it as km/h.
  final double? movementSpeed;
  final String? trackKmz;
  final String? coneKmz;
  final String? nhcId;

  String get category {
    if (windKph < 63) {
      return 'Tropical Depression';
    }
    if (windKph < 119) {
      return 'Tropical Storm';
    }
    if (windKph < 154) {
      return 'Category 1';
    }
    if (windKph < 178) {
      return 'Category 2';
    }
    if (windKph < 209) {
      return 'Category 3';
    }
    if (windKph < 252) {
      return 'Category 4';
    }
    return 'Category 5';
  }
}

class StormTrack {
  StormTrack(this.lines, this.points);

  final List<List<LatLng>> lines;
  final List<LatLng> points;
}

class CycloneClient {
  CycloneClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  // FB Changed (20261215): the user agent uses the Tempest Dashboard name now.
  // The old line is kept, commented, for history.
  // static const String _agent = 'TempestConsole/1.0';
  static const String _agent = 'TempestDashboard/1.0';

  /// GDACS lists the latest events of the last four days. It carries the
  /// current position and wind for every basin, including JTWC and RSMC data.
  Future<List<Storm>> fetchGdacs() async {
    final response = await _client
        .get(
          Uri.parse(
            'https://www.gdacs.org/gdacsapi/api/Events/geteventlist/EVENTS4APP',
          ),
          headers: const <String, String>{'User-Agent': _agent},
        )
        .timeout(const Duration(seconds: 45));
    if (response.statusCode == 204) {
      return const <Storm>[];
    }
    // FB Changed (20261212): honour Retry-After from GDACS.
    if (response.statusCode == 429) {
      throw RateLimited('GDACS asked us to slow down', retryAfterFrom(response));
    }
    if (response.statusCode != 200) {
      throw CycloneException('GDACS returned HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const CycloneException('GDACS sent an unexpected document');
    }
    final features = decoded['features'];
    if (features is! List) {
      return const <Storm>[];
    }
    final result = <Storm>[];
    for (final feature in features) {
      if (feature is! Map<String, dynamic>) {
        continue;
      }
      final properties = feature['properties'];
      final geometry = feature['geometry'];
      if (properties is! Map<String, dynamic> ||
          properties['eventtype'] != 'TC' ||
          geometry is! Map<String, dynamic>) {
        continue;
      }
      final coordinates = geometry['coordinates'];
      if (coordinates is! List || coordinates.length < 2) {
        continue;
      }
      final lon = coordinates[0];
      final lat = coordinates[1];
      if (lon is! num || lat is! num) {
        continue;
      }
      final severity = properties['severitydata'];
      final wind = severity is Map<String, dynamic> && severity['severity'] is num
          ? (severity['severity'] as num).toDouble()
          : 0.0;
      final urls = properties['url'];
      final report = urls is Map<String, dynamic> && urls['report'] is String
          ? urls['report'] as String
          : null;
      result.add(Storm(
        id: 'gdacs_${properties['eventid'] ?? result.length}',
        name: properties['eventname'] is String &&
                (properties['eventname'] as String).isNotEmpty
            ? properties['eventname'] as String
            : (properties['name'] is String
                ? properties['name'] as String
                : 'Tropical cyclone'),
        source: properties['source'] is String
            ? properties['source'] as String
            : 'GDACS',
        latitude: lat.toDouble(),
        longitude: lon.toDouble(),
        windKph: wind,
        alertLevel: properties['alertlevel'] is String
            ? properties['alertlevel'] as String
            : 'Green',
        reportUrl: report,
        updated: _parseTime(properties['datemodified']),
        country: properties['country'] is String &&
                (properties['country'] as String).isNotEmpty
            ? properties['country'] as String
            : null,
      ));
    }
    return result;
  }

  Future<List<Storm>> fetchNhc() async {
    final response = await _client
        .get(
          Uri.parse('https://www.nhc.noaa.gov/CurrentStorms.json'),
          headers: const <String, String>{'User-Agent': _agent},
        )
        .timeout(const Duration(seconds: 25));
    // FB Changed (20261212): honour Retry-After from NHC.
    if (response.statusCode == 429) {
      throw RateLimited('NHC asked us to slow down', retryAfterFrom(response));
    }
    if (response.statusCode != 200) {
      throw CycloneException('NHC returned HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const CycloneException('NHC sent an unexpected document');
    }
    final storms = decoded['activeStorms'];
    if (storms is! List) {
      return const <Storm>[];
    }
    final result = <Storm>[];
    for (final item in storms) {
      if (item is! Map<String, dynamic>) {
        continue;
      }
      final lat = item['latitudeNumeric'];
      final lon = item['longitudeNumeric'];
      if (lat is! num || lon is! num) {
        continue;
      }
      final knots = item['intensity'] is String
          ? double.tryParse(item['intensity'] as String) ?? 0
          : 0;
      final track = item['forecastTrack'];
      final cone = item['trackCone'];
      result.add(Storm(
        id: 'nhc_${item['id'] ?? result.length}',
        name: item['name'] is String ? item['name'] as String : 'Storm',
        source: 'NHC',
        latitude: lat.toDouble(),
        longitude: lon.toDouble(),
        windKph: knots * 1.852,
        alertLevel: 'NHC advisory',
        classification: item['classification'] is String
            ? item['classification'] as String
            : null,
        pressure: item['pressure'] is String
            ? double.tryParse(item['pressure'] as String)
            : null,
        movementDirection: item['movementDir'] is num
            ? (item['movementDir'] as num).toDouble()
            : null,
        movementSpeed: item['movementSpeed'] is num
            ? (item['movementSpeed'] as num).toDouble()
            : null,
        updated: _parseTime(item['lastUpdate']),
        reportUrl: item['publicAdvisory'] is Map<String, dynamic>
            ? (item['publicAdvisory'] as Map<String, dynamic>)['url'] as String?
            : null,
        trackKmz: track is Map<String, dynamic>
            ? track['kmzFile'] as String?
            : null,
        coneKmz: cone is Map<String, dynamic>
            ? cone['kmzFile'] as String?
            : null,
        nhcId: item['id'] is String ? item['id'] as String : null,
      ));
    }
    return result;
  }

  /// Read the official NHC track or cone KMZ and return its lines.
  Future<StormTrack?> fetchKmz(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.isScheme('https')) {
      return null;
    }
    final response = await _client
        .get(uri, headers: const <String, String>{'User-Agent': _agent})
        .timeout(const Duration(seconds: 25));
    // FB Changed (20261212): a 429 on a track file pauses storm work too.
    if (response.statusCode == 429) {
      throw RateLimited('NHC track file rate limit', retryAfterFrom(response));
    }
    if (response.statusCode != 200) {
      return null;
    }
    return parseKmzBytes(response.bodyBytes);
  }

  static StormTrack? parseKmzBytes(Uint8List bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes, verify: false);
      for (final file in archive) {
        if (!file.isFile || !file.name.toLowerCase().endsWith('.kml')) {
          continue;
        }
        final content = file.content;
        if (content is! List<int>) {
          continue;
        }
        final document = XmlDocument.parse(utf8.decode(content));
        final lines = <List<LatLng>>[];
        final points = <LatLng>[];
        for (final element
            in document.findAllElements('LineString', namespace: '*')) {
          final coordinates = element
              .findAllElements('coordinates', namespace: '*')
              .map((node) => node.innerText)
              .join(' ');
          final parsed = _parseCoordinates(coordinates);
          if (parsed.length >= 2) {
            lines.add(parsed);
          }
        }
        for (final element in document.findAllElements('Point', namespace: '*')) {
          final coordinates = element
              .findAllElements('coordinates', namespace: '*')
              .map((node) => node.innerText)
              .join(' ');
          final parsed = _parseCoordinates(coordinates);
          points.addAll(parsed);
        }
        return StormTrack(lines, points);
      }
      return null;
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name, so a
      // report shows the error belongs to the Cyclone tile. The old line is
      // kept, commented, for history.
      // AppLog.instance.warn('KMZ parse failed: $error');
      AppLog.instance.warn('Cyclone tile: storm track KMZ parse failed: $error');
      return null;
    }
  }

  static List<LatLng> _parseCoordinates(String text) {
    final result = <LatLng>[];
    for (final token in text.trim().split(RegExp(r'\s+'))) {
      final parts = token.split(',');
      if (parts.length < 2) {
        continue;
      }
      final lon = double.tryParse(parts[0]);
      final lat = double.tryParse(parts[1]);
      if (lon != null && lat != null) {
        result.add(LatLng(lat, lon));
      }
    }
    return result;
  }

  static DateTime? _parseTime(Object? value) {
    if (value is String) {
      return DateTime.tryParse(value)?.toUtc();
    }
    return null;
  }

  void close() {
    try {
      _client.close();
    } catch (_) {
      // A closed client is not an error.
    }
  }
}

class CycloneException implements Exception {
  const CycloneException(this.message);

  final String message;

  @override
  String toString() => message;
}
