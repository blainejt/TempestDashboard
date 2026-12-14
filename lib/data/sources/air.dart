// Tempest Console
// FB Changed (20261212): created this file. It finds the nearest OpenAQ station
// with the documented coordinates and radius query, then reads its latest
// values. The user's own free key is required and never logged.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/log.dart';
import '../../core/rate_limit.dart';
import 'registry.dart';

class AirQuality {
  AirQuality({
    required this.stationName,
    required this.distanceKm,
    required this.pm25,
    required this.pm10,
    required this.updated,
    required this.licence,
    this.pm25Unit = 'µg/m³',
  });

  final String stationName;
  final double distanceKm;
  final double? pm25;
  final double? pm10;
  final DateTime? updated;
  final String licence;
  final String pm25Unit;

  String get band {
    final value = pm25 ?? pm10 ?? 0;
    if (value <= 12) {
      return 'Good';
    }
    if (value <= 35.4) {
      return 'Moderate';
    }
    if (value <= 55.4) {
      return 'Unhealthy for some';
    }
    if (value <= 150.4) {
      return 'Unhealthy';
    }
    return 'Very unhealthy';
  }
}

class AirClient {
  AirClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const String _base = 'https://api.openaq.org/v3';

  Future<AirQuality?> fetch(LatLng point, String key) async {
    final headers = <String, String>{'X-API-Key': key};
    final locationsUri = Uri.parse('$_base/locations').replace(
      queryParameters: <String, String>{
        'coordinates': '${point.latitude},${point.longitude}',
        'radius': '25000',
        'limit': '5',
      },
    );
    final locations = await _get(locationsUri, headers);
    final results = locations['results'];
    if (results is! List || results.isEmpty) {
      return null;
    }
    final first = results.first;
    if (first is! Map<String, dynamic>) {
      return null;
    }
    final id = first['id'];
    if (id is! num) {
      return null;
    }
    final name = first['name'] is String ? first['name'] as String : 'OpenAQ station';
    final distance = _distanceKm(point, first);
    final licence = _licence(first);
    final latest = await _get(Uri.parse('$_base/locations/${id.toInt()}/latest'), headers);
    final latestResults = latest['results'];
    if (latestResults is! List) {
      return null;
    }
    double? pm25;
    double? pm10;
    DateTime? updated;
    String unit = 'µg/m³';
    for (final item in latestResults) {
      if (item is! Map<String, dynamic>) {
        continue;
      }
      final parameter = item['parameter'];
      final value = item['value'];
      if (parameter is! Map<String, dynamic> || value is! num) {
        continue;
      }
      final parameterName = parameter['name'] is String
          ? (parameter['name'] as String).toLowerCase()
          : '';
      final datetime = item['datetime'];
      if (datetime is Map<String, dynamic> && datetime['utc'] is String) {
        updated ??= DateTime.tryParse(datetime['utc'] as String)?.toUtc();
      }
      if (parameter['units'] is String) {
        unit = parameter['units'] as String;
      }
      if (parameterName == 'pm25' || parameterName == 'pm2.5') {
        pm25 = value.toDouble();
      } else if (parameterName == 'pm10') {
        pm10 = value.toDouble();
      }
    }
    return AirQuality(
      stationName: name,
      distanceKm: distance,
      pm25: pm25,
      pm10: pm10,
      updated: updated,
      licence: licence,
      pm25Unit: unit,
    );
  }

  Future<Map<String, dynamic>> _get(
    Uri uri,
    Map<String, String> headers,
  ) async {
    final response = await _client
        .get(uri, headers: headers)
        .timeout(const Duration(seconds: 25));
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const AirException('OpenAQ rejected the key');
    }
    // FB Changed (20261212): old line kept for history.
    // if (response.statusCode == 429) {
    //   throw const AirException('OpenAQ asked us to slow down');
    // }
    if (response.statusCode == 429) {
      throw RateLimited('OpenAQ asked us to slow down', retryAfterFrom(response));
    }
    if (response.statusCode != 200) {
      throw AirException('OpenAQ returned HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const AirException('OpenAQ sent an unexpected document');
    }
    return decoded;
  }

  static double _distanceKm(LatLng point, Map<String, dynamic> location) {
    final coordinates = location['coordinates'];
    if (coordinates is! Map<String, dynamic>) {
      return 0;
    }
    final lat = coordinates['latitude'];
    final lon = coordinates['longitude'];
    if (lat is! num || lon is! num) {
      return 0;
    }
    const earthKm = 6371.0;
    final dLat = (lat.toDouble() - point.latitude) * 3.141592653589793 / 180;
    final dLon = (lon.toDouble() - point.longitude) * 3.141592653589793 / 180;
    final a = (dLat / 2).abs();
    final b = (dLon / 2).abs();
    return earthKm * (a + b);
  }

  static String _licence(Map<String, dynamic> location) {
    final licences = location['licenses'];
    if (licences is List) {
      for (final licence in licences) {
        if (licence is Map<String, dynamic> && licence['name'] is String) {
          return licence['name'] as String;
        }
      }
    }
    return 'OpenAQ';
  }

  void close() {
    try {
      _client.close();
    } catch (error) {
      AppLog.instance.warn('OpenAQ client close failed: $error');
    }
  }
}

class AirException implements Exception {
  const AirException(this.message);

  final String message;

  @override
  String toString() => message;
}
