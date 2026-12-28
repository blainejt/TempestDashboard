// Tempest Console
// FB Changed (20261212): created this file. It finds the nearest OpenAQ station
// with the documented coordinates and radius query, then reads its latest
// values. The user's own free key is required and never logged.
// FB Changed (20261227): the client now picks the nearest station by the
// distance the API returns, maps each latest reading to its sensor parameter,
// and keeps the PM2.5 and PM10 units separate. The old lines are kept,
// commented, for history.

import 'dart:async';
import 'dart:convert';
// FB Changed (20261227): math is used by the haversine distance fallback.
import 'dart:math' as math;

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
    // FB Changed (20261227): PM10 has its own unit now. The old constructor
    // end line is kept, commented, for history.
    // });
    this.pm10Unit = 'µg/m³',
  });

  final String stationName;
  final double distanceKm;
  final double? pm25;
  final double? pm10;
  final DateTime? updated;
  final String licence;
  final String pm25Unit;
  // FB Changed (20261227): the unit of the PM10 reading.
  final String pm10Unit;

  // FB Changed (20261227): the band uses the PM2.5 breakpoints for PM2.5 and
  // the PM10 breakpoints for PM10. With no PM value it says "No reading"
  // instead of "Good". The old body is kept, commented, for history.
  // String get band {
  //   final value = pm25 ?? pm10 ?? 0;
  //   if (value <= 12) {
  //     return 'Good';
  //   }
  //   if (value <= 35.4) {
  //     return 'Moderate';
  //   }
  //   if (value <= 55.4) {
  //     return 'Unhealthy for some';
  //   }
  //   if (value <= 150.4) {
  //     return 'Unhealthy';
  //   }
  //   return 'Very unhealthy';
  // }
  String get band {
    final fine = pm25;
    if (fine != null) {
      if (fine <= 12) {
        return 'Good';
      }
      if (fine <= 35.4) {
        return 'Moderate';
      }
      if (fine <= 55.4) {
        return 'Unhealthy for some';
      }
      if (fine <= 150.4) {
        return 'Unhealthy';
      }
      return 'Very unhealthy';
    }
    final coarse = pm10;
    if (coarse != null) {
      if (coarse <= 54) {
        return 'Good';
      }
      if (coarse <= 154) {
        return 'Moderate';
      }
      if (coarse <= 254) {
        return 'Unhealthy for some';
      }
      if (coarse <= 354) {
        return 'Unhealthy';
      }
      return 'Very unhealthy';
    }
    return 'No reading';
  }
}

class AirClient {
  // FB Changed (20261227): the clock can be replaced in tests so the reading
  // age limit is checked with a known time. The old constructor line is kept,
  // commented, for history.
  // AirClient({http.Client? client}) : _client = client ?? http.Client();
  AirClient({http.Client? client, DateTime Function()? now})
      : _client = client ?? http.Client(),
        _now = now ?? DateTime.now;

  final http.Client _client;
  // FB Changed (20261227): the clock used for the reading age check.
  final DateTime Function() _now;
  static const String _base = 'https://api.openaq.org/v3';
  // FB Changed (20261227): try at most this many nearest PM stations for a
  // current reading.
  static const int _maxStationTries = 3;
  // FB Changed (20261227): a PM reading older than this is not shown as a
  // current reading.
  static const Duration _maxReadingAge = Duration(hours: 24);

  // FB Changed (20261227): the fetch body is replaced with one that picks the
  // nearest station and maps the sensor id of each latest reading to the
  // parameter on the location. The old body is kept, commented, for history.
  /*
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
  */
  // FB Changed (20261227): picks the nearest station with a PM sensor, reads
  // its latest values, and gets each parameter name and unit from the sensor
  // list of the location.
  Future<AirQuality?> fetch(LatLng point, String key) async {
    final headers = <String, String>{'X-API-Key': key};
    final locationsUri = Uri.parse('$_base/locations').replace(
      queryParameters: <String, String>{
        'coordinates': '${point.latitude},${point.longitude}',
        'radius': '25000',
        // FB Changed (20261227): the API sorts locations by id, so read the
        // default page of 100 stations before choosing the nearest one. The
        // old line is kept, commented, for history.
        // 'limit': '5',
        'limit': '100',
      },
    );
    final locations = await _get(locationsUri, headers);
    final results = locations['results'];
    if (results is! List || results.isEmpty) {
      return null;
    }
    // FB Changed (20261227): keep every location with its distance and its
    // sensor parameters. The old first-result lines are kept, commented, for
    // history.
    // final first = results.first;
    // if (first is! Map<String, dynamic>) {
    //   return null;
    // }
    // final id = first['id'];
    // if (id is! num) {
    //   return null;
    // }
    // final name = first['name'] is String ? first['name'] as String : 'OpenAQ station';
    // final distance = _distanceKm(point, first);
    // final licence = _licence(first);
    final candidates = <_AirLocation>[];
    for (final item in results) {
      if (item is! Map<String, dynamic>) {
        continue;
      }
      final id = item['id'];
      if (id is! num) {
        continue;
      }
      candidates.add(
        _AirLocation(
          id: id.toInt(),
          name: item['name'] is String
              ? item['name'] as String
              : 'OpenAQ station',
          licence: _licence(item),
          distanceKm: _distanceKm(point, item),
          parameters: _sensorParameters(item),
        ),
      );
    }
    if (candidates.isEmpty) {
      return null;
    }
    // FB Changed (20261227): try the nearest stations that have a PM sensor,
    // in distance order, up to a small limit. A station with a current PM
    // value wins. If none has one, use the nearest station so the tile can
    // show its name and "No reading". The old selection and single-station
    // read are kept, commented, for history.
    // candidates.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    // var chosen = candidates.first;
    // for (final candidate in candidates) {
    //   if (candidate.hasParticulateSensor) {
    //     chosen = candidate;
    //     break;
    //   }
    // }
    // final latest = await _get(
    //   Uri.parse('$_base/locations/${chosen.id}/latest'),
    //   headers,
    // );
    // final latestResults = latest['results'];
    // if (latestResults is! List) {
    //   return null;
    // }
    // double? pm25;
    // double? pm10;
    // // FB Changed (20261227): each pollutant keeps its own unit. The old unit
    // // lines are kept, commented, for history.
    // // String unit = 'µg/m³';
    // String pm25Unit = 'µg/m³';
    // String pm10Unit = 'µg/m³';
    // DateTime? updated;
    // for (final item in latestResults) {
    //   if (item is! Map<String, dynamic>) {
    //     continue;
    //   }
    //   // FB Changed (20261227): a latest result has sensorsId and no parameter
    //   // map. Look up the sensor id on the chosen location. An item that
    //   // carries its own parameter map still works. The old lines are kept,
    //   // commented, for history.
    //   // final parameter = item['parameter'];
    //   // final value = item['value'];
    //   // if (parameter is! Map<String, dynamic> || value is! num) {
    //   //   continue;
    //   // }
    //   // final parameterName = parameter['name'] is String
    //   //     ? (parameter['name'] as String).toLowerCase()
    //   //     : '';
    //   // final datetime = item['datetime'];
    //   // if (datetime is Map<String, dynamic> && datetime['utc'] is String) {
    //   //   updated ??= DateTime.tryParse(datetime['utc'] as String)?.toUtc();
    //   // }
    //   // if (parameter['units'] is String) {
    //   //   unit = parameter['units'] as String;
    //   // }
    //   // if (parameterName == 'pm25' || parameterName == 'pm2.5') {
    //   //   pm25 = value.toDouble();
    //   // } else if (parameterName == 'pm10') {
    //   //   pm10 = value.toDouble();
    //   // }
    //   final sensorId = item['sensorsId'];
    //   final value = item['value'];
    //   if (sensorId is! num || value is! num) {
    //     continue;
    //   }
    //   final itemParameter = item['parameter'];
    //   final parameter = itemParameter is Map<String, dynamic>
    //       ? _AirParameter.fromJson(itemParameter)
    //       : chosen.parameters[sensorId.toInt()];
    //   if (parameter == null) {
    //     continue;
    //   }
    //   final parameterName = parameter.name;
    //   if (parameterName == 'pm25' || parameterName == 'pm2.5') {
    //     pm25 = value.toDouble();
    //     if (parameter.units != null) {
    //       pm25Unit = parameter.units!;
    //     }
    //     updated = _newestTime(updated, item);
    //   } else if (parameterName == 'pm10') {
    //     pm10 = value.toDouble();
    //     if (parameter.units != null) {
    //       pm10Unit = parameter.units!;
    //     }
    //     updated = _newestTime(updated, item);
    //   }
    // }
    // return AirQuality(
    //   stationName: chosen.name,
    //   distanceKm: chosen.distanceKm,
    //   pm25: pm25,
    //   pm10: pm10,
    //   updated: updated,
    //   licence: chosen.licence,
    //   pm25Unit: pm25Unit,
    //   pm10Unit: pm10Unit,
    // );
    candidates.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    final attempts = <_AirLocation>[];
    for (final candidate in candidates) {
      if (candidate.hasParticulateSensor) {
        attempts.add(candidate);
        if (attempts.length >= _maxStationTries) {
          break;
        }
      }
    }
    if (attempts.isEmpty) {
      attempts.add(candidates.first);
    }
    AirQuality? fallback;
    for (final candidate in attempts) {
      final latest = await _get(
        Uri.parse('$_base/locations/${candidate.id}/latest'),
        headers,
      );
      final latestResults = latest['results'];
      if (latestResults is! List) {
        continue;
      }
      final reading = _readingFrom(candidate, latestResults);
      final air = AirQuality(
        stationName: candidate.name,
        distanceKm: candidate.distanceKm,
        pm25: reading.pm25,
        pm10: reading.pm10,
        updated: reading.updated,
        licence: candidate.licence,
        pm25Unit: reading.pm25Unit,
        pm10Unit: reading.pm10Unit,
      );
      fallback ??= air;
      if (reading.hasValue) {
        return air;
      }
    }
    return fallback;
  }

  // FB Changed (20261227): reads the PM2.5 and PM10 values of one station.
  // A value older than _maxReadingAge is dropped so an old reading is not
  // shown as current. Each pollutant keeps its own unit.
  _AirReading _readingFrom(
    _AirLocation location,
    List<dynamic> latestResults,
  ) {
    double? pm25;
    double? pm10;
    String pm25Unit = 'µg/m³';
    String pm10Unit = 'µg/m³';
    DateTime? updated;
    final oldest = _now().toUtc().subtract(_maxReadingAge);
    for (final item in latestResults) {
      if (item is! Map<String, dynamic>) {
        continue;
      }
      final sensorId = item['sensorsId'];
      final value = item['value'];
      if (sensorId is! num || value is! num) {
        continue;
      }
      final itemParameter = item['parameter'];
      final parameter = itemParameter is Map<String, dynamic>
          ? _AirParameter.fromJson(itemParameter)
          : location.parameters[sensorId.toInt()];
      if (parameter == null) {
        continue;
      }
      final measured = _timeOf(item);
      if (measured == null || measured.isBefore(oldest)) {
        continue;
      }
      final parameterName = parameter.name;
      if (parameterName == 'pm25' || parameterName == 'pm2.5') {
        pm25 = value.toDouble();
        if (parameter.units != null) {
          pm25Unit = parameter.units!;
        }
        updated = _newestTime(updated, item);
      } else if (parameterName == 'pm10') {
        pm10 = value.toDouble();
        if (parameter.units != null) {
          pm10Unit = parameter.units!;
        }
        updated = _newestTime(updated, item);
      }
    }
    return _AirReading(
      pm25: pm25,
      pm10: pm10,
      pm25Unit: pm25Unit,
      pm10Unit: pm10Unit,
      updated: updated,
    );
  }

  // FB Changed (20261227): the UTC time of one latest result, or null when it
  // is missing or cannot be read.
  static DateTime? _timeOf(Map<String, dynamic> item) {
    final datetime = item['datetime'];
    if (datetime is! Map<String, dynamic>) {
      return null;
    }
    final utc = datetime['utc'];
    if (utc is! String) {
      return null;
    }
    return DateTime.tryParse(utc)?.toUtc();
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

  // FB Changed (20261227): use the distance in meters from the locations
  // response when it is present. If it is missing, use the haversine
  // distance. The old body is kept, commented, for history.
  /*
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
  */
  static double _distanceKm(LatLng point, Map<String, dynamic> location) {
    final apiDistance = location['distance'];
    if (apiDistance is num && apiDistance.isFinite && apiDistance >= 0) {
      return apiDistance.toDouble() / 1000;
    }
    final coordinates = location['coordinates'];
    if (coordinates is! Map<String, dynamic>) {
      return 0;
    }
    final lat = coordinates['latitude'];
    final lon = coordinates['longitude'];
    if (lat is! num || lon is! num) {
      return 0;
    }
    final latRad = _radians(lat.toDouble());
    final pointRad = _radians(point.latitude);
    final dLat = latRad - pointRad;
    final dLon = _radians(lon.toDouble() - point.longitude);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(pointRad) *
            math.cos(latRad) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final clamped = a > 1 ? 1.0 : (a < 0 ? 0.0 : a);
    const earthKm = 6371.0;
    return earthKm *
        2 *
        math.atan2(math.sqrt(clamped), math.sqrt(1 - clamped));
  }

  // FB Changed (20261227): converts degrees to radians for the distance
  // fallback.
  static double _radians(double degrees) => degrees * math.pi / 180;

  // FB Changed (20261227): reads the sensor list of one location. Each sensor
  // has an id and a parameter with the name and units the latest values omit.
  static Map<int, _AirParameter> _sensorParameters(
    Map<String, dynamic> location,
  ) {
    final parameters = <int, _AirParameter>{};
    final sensors = location['sensors'];
    if (sensors is! List) {
      return parameters;
    }
    for (final sensor in sensors) {
      if (sensor is! Map<String, dynamic>) {
        continue;
      }
      final id = sensor['id'];
      final parameter = sensor['parameter'];
      if (id is! num || parameter is! Map<String, dynamic>) {
        continue;
      }
      final parsed = _AirParameter.fromJson(parameter);
      if (parsed != null) {
        parameters[id.toInt()] = parsed;
      }
    }
    return parameters;
  }

  // FB Changed (20261227): keeps the newest UTC time of the values used.
  static DateTime? _newestTime(
    DateTime? current,
    Map<String, dynamic> item,
  ) {
    final datetime = item['datetime'];
    if (datetime is! Map<String, dynamic>) {
      return current;
    }
    final utc = datetime['utc'];
    if (utc is! String) {
      return current;
    }
    final parsed = DateTime.tryParse(utc)?.toUtc();
    if (parsed == null || (current != null && !parsed.isAfter(current))) {
      return current;
    }
    return parsed;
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
      // FB Changed (20261228): the warning now starts with the tile name, so a
      // report shows the error belongs to the Air tile. The old line is kept,
      // commented, for history.
      // AppLog.instance.warn('OpenAQ client close failed: $error');
      AppLog.instance.warn('Air tile: OpenAQ client close failed: $error');
    }
  }
}

// FB Changed (20261227): the PM readings and times of one station.
class _AirReading {
  const _AirReading({
    required this.pm25,
    required this.pm10,
    required this.pm25Unit,
    required this.pm10Unit,
    required this.updated,
  });

  final double? pm25;
  final double? pm10;
  final String pm25Unit;
  final String pm10Unit;
  final DateTime? updated;

  bool get hasValue => pm25 != null || pm10 != null;
}

// FB Changed (20261227): the parameter name and units of one sensor.
class _AirParameter {
  const _AirParameter(this.name, this.units);

  final String name;
  final String? units;

  static _AirParameter? fromJson(Map<String, dynamic> json) {
    final rawName = json['name'];
    if (rawName is! String || rawName.trim().isEmpty) {
      return null;
    }
    final rawUnits = json['units'];
    final units = rawUnits is String && rawUnits.trim().isNotEmpty
        ? rawUnits.trim()
        : null;
    return _AirParameter(rawName.trim().toLowerCase(), units);
  }
}

// FB Changed (20261227): one station from the locations response, with its
// distance and the parameter of each sensor id.
class _AirLocation {
  const _AirLocation({
    required this.id,
    required this.name,
    required this.licence,
    required this.distanceKm,
    required this.parameters,
  });

  final int id;
  final String name;
  final String licence;
  final double distanceKm;
  final Map<int, _AirParameter> parameters;

  bool get hasParticulateSensor => parameters.values.any(
        (parameter) =>
            parameter.name == 'pm25' ||
            parameter.name == 'pm2.5' ||
            parameter.name == 'pm10',
      );
}

class AirException implements Exception {
  const AirException(this.message);

  final String message;

  @override
  String toString() => message;
}
