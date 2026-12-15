// Tempest Console
// FB Changed (20261212): created this file. It reads active alerts from NWS in
// the US and from the ECCC GeoMet weather-alerts collection in Canada. Both
// feeds are free and need no key.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/log.dart';
import '../../core/rate_limit.dart';
import 'registry.dart';

class WeatherAlert {
  WeatherAlert({
    required this.id,
    required this.title,
    required this.severity,
    required this.source,
    this.onset,
    this.sent,
    this.ends,
    this.url,
    this.area,
  });

  final String id;
  final String title;
  final String severity;
  final String source;
  final DateTime? onset;
  // FB Changed (20261212): sent is when the office issued the alert. onset is
  // when the hazard starts. They are different, so both are kept.
  final DateTime? sent;
  final DateTime? ends;
  final String? url;
  final String? area;
}

class AlertsClient {
  AlertsClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  // FB Changed (20261215): the user agent uses the Tempest Dashboard name
  // now. The old lines are kept, commented, for history.
  // static const String _userAgent =
  //     'TempestConsole/1.0 (weather dashboard; contact: station owner)';
  static const String _userAgent =
      'TempestDashboard/1.0 (weather dashboard; contact: station owner)';

  Future<List<WeatherAlert>> fetchNws(LatLng point) async {
    final uri = Uri.parse(
      'https://api.weather.gov/alerts/active',
    ).replace(queryParameters: <String, String>{
      'point': '${point.latitude.toStringAsFixed(4)},${point.longitude.toStringAsFixed(4)}',
    });
    final response = await _client.get(uri, headers: const <String, String>{
      'User-Agent': _userAgent,
      'Accept': 'application/geo+json',
    }).timeout(const Duration(seconds: 20));
    // FB Changed (20261212): old line kept for history.
    // if (response.statusCode == 429) {
    //   throw const AlertsException('NWS asked us to slow down');
    // }
    if (response.statusCode == 429) {
      throw RateLimited('NWS asked us to slow down', retryAfterFrom(response));
    }
    if (response.statusCode != 200) {
      throw AlertsException('NWS returned HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const AlertsException('NWS sent an unexpected document');
    }
    return _parseFeatures(decoded, 'NWS', urlKey: 'id');
  }

  Future<List<WeatherAlert>> fetchEccc(LatLngBounds bounds) async {
    final uri = Uri.parse(
      'https://api.weather.gc.ca/collections/weather-alerts/items',
    ).replace(queryParameters: <String, String>{
      'f': 'json',
      'bbox': '${bounds.west},${bounds.south},${bounds.east},${bounds.north}',
      'limit': '50',
    });
    final response = await _client.get(uri, headers: const <String, String>{
      'User-Agent': _userAgent,
      'Accept': 'application/geo+json',
    }).timeout(const Duration(seconds: 20));
    // FB Changed (20261212): old line kept for history.
    // if (response.statusCode == 429) {
    //   throw const AlertsException('ECCC asked us to slow down');
    // }
    if (response.statusCode == 429) {
      throw RateLimited('ECCC asked us to slow down', retryAfterFrom(response));
    }
    if (response.statusCode != 200) {
      throw AlertsException('ECCC returned HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const AlertsException('ECCC sent an unexpected document');
    }
    return _parseFeatures(decoded, 'ECCC');
  }

  List<WeatherAlert> _parseFeatures(
    Map<String, dynamic> document,
    String source, {
    String? urlKey,
  }) {
    final features = document['features'];
    if (features is! List) {
      return const <WeatherAlert>[];
    }
    final result = <WeatherAlert>[];
    for (final feature in features) {
      if (feature is! Map<String, dynamic>) {
        continue;
      }
      final properties = feature['properties'];
      if (properties is! Map<String, dynamic>) {
        continue;
      }
      final title = _firstString(properties, <String>[
        'headline',
        'event',
        'alert_type',
        'title',
        'description',
      ]);
      if (title == null) {
        continue;
      }
      final id = _firstString(properties, <String>[
            'id',
            'identifier',
            'alert_id',
          ]) ??
          '${source}_${result.length}';
      result.add(WeatherAlert(
        id: id,
        title: title,
        severity: _firstString(properties, <String>['severity', 'priority']) ??
            'Unknown',
        source: source,
        onset: _parseTime(properties['onset'] ?? properties['validity_datetime']),
        // FB Changed (20261212): read the issue time from the official fields.
        sent: _parseTime(
          properties['sent'] ??
              properties['publication_datetime'] ??
              properties['issue_datetime'],
        ),
        ends: _parseTime(properties['ends'] ?? properties['expires']),
        // FB Changed (20261212): also accept a plain url or identifier that
        // starts with https, so ECCC alerts can link to the official page.
        url: _alertUrl(properties, urlKey),
        area: _firstString(properties, <String>['areaDesc', 'area_name']),
      ));
    }
    return result;
  }

  static String? _alertUrl(Map<String, dynamic> json, String? urlKey) {
    final keys = <String>[
      if (urlKey != null) urlKey,
      'url',
      'identifier',
    ];
    for (final key in keys) {
      final value = json[key];
      if (value is String && value.startsWith('https://')) {
        return value;
      }
    }
    return null;
  }

  static String? _firstString(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }
    return null;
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
    } catch (error) {
      AppLog.instance.warn('Alerts client close failed: $error');
    }
  }
}

class AlertsException implements Exception {
  const AlertsException(this.message);

  final String message;

  @override
  String toString() => message;
}
