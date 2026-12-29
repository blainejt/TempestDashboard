// Tempest Console
// FB Changed (20261212): created this file. It calls the documented WeatherFlow
// REST endpoints and turns HTTP failures into typed errors. A 401 or 403 is
// marked fatal so the app does not retry a rejected token.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/log.dart';
import '../../core/rate_limit.dart';
// FB Changed (20261226): the Tempest model constants pick the station list
// endpoint for the account.
import '../../core/weather_station_source.dart';
import 'models.dart';

class WeatherFlowException implements Exception {
  WeatherFlowException(this.message, {this.status, this.fatal = false});

  final String message;
  final int? status;
  final bool fatal;

  @override
  String toString() => message;
}

/// One station temperature at a known time, in °C.
class TemperatureSample {
  // FB Changed (20261213): old line kept for history.
  // const TemperatureSample(this.time, this.value);
  // FB Changed (20261215): old constructor kept for history.
  // const TemperatureSample(this.time, this.value, {this.pressure});
  // FB Changed (20261215): a history row can say that its pressure is raw
  // station pressure, so the controller can reduce it to sea level like the
  // live value instead of mixing the two.
  const TemperatureSample(
    this.time,
    this.value, {
    this.pressure,
    this.pressureIsStation = false,
  });

  final DateTime time;
  final double value;
  // FB Changed (20261213): the same station history row can carry pressure, so
  // the pressure trend has data as soon as the app starts.
  final double? pressure;
  // FB Changed (20261215): true when pressure came from the station_pressure
  // column and still needs the sea level reduction.
  final bool pressureIsStation;
}

class WeatherFlowClient {
  // FB Changed (20261226): stationModel picks the REST endpoint group for the
  // Tempest model. The default stays Tempest Home, so existing callers and
  // tests keep the `/stations` path.
  WeatherFlowClient({
    required this.token,
    http.Client? client,
    this.stationModel = tempestHomeModel,
  }) : _client = client ?? http.Client();

  final String token;
  final String stationModel;
  final http.Client _client;

  static const String baseUrl = 'https://swd.weatherflow.com/swd/rest';
  // FB Changed (20261215): the user agent uses the Tempest Dashboard name now.
  // The old line is kept, commented, for history.
  // static const String _userAgent = 'TempestConsole/1.0';
  static const String _userAgent = 'TempestDashboard/1.0';

  Future<Map<String, dynamic>> _get(String path, Map<String, String> query) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: <String, String>{
      ...query,
      'token': token,
    });
    final response = await _client
        .get(uri, headers: const <String, String>{'User-Agent': _userAgent})
        .timeout(const Duration(seconds: 20));
    final status = response.statusCode;
    if (status == 401 || status == 403) {
      throw WeatherFlowException(
        'WeatherFlow rejected the token. Add a current token in Settings.',
        status: status,
        fatal: true,
      );
    }
    // FB Changed (20261212): old line kept for history.
    // if (status == 429) {
    //   throw WeatherFlowException('WeatherFlow asked us to slow down.',
    //       status: status);
    // }
    if (status == 429) {
      throw RateLimited(
        'WeatherFlow asked us to slow down',
        retryAfterFrom(response),
      );
    }
    if (status != 200) {
      throw WeatherFlowException('WeatherFlow returned HTTP $status',
          status: status);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw WeatherFlowException('WeatherFlow sent an unexpected document');
    }
    return decoded;
  }

  Future<List<Station>> stations() async {
    // FB Changed (20261226): each Tempest model lists only stations from its
    // own official REST endpoint. Tempest One uses the TempestOne API
    // `/metadata/network/stations`; Tempest Home keeps `/stations` below.
    if (stationModel == tempestOneModel) {
      return _stationsTempestOne();
    }
    final json = await _get('/stations', const <String, String>{});
    final raw = json['stations'];
    final source = raw is List ? raw : (json.containsKey('station_id') ? <dynamic>[json] : const <dynamic>[]);
    final result = <Station>[];
    for (final item in source) {
      if (item is Map<String, dynamic>) {
        final station = Station.fromJson(item);
        if (station != null) {
          result.add(station);
        }
      }
    }
    return result;
  }

  /// FB Changed (20261226): reads the TempestOne API network station list. The
  /// response is paged by `next_cursor`; each page is parsed with the
  /// documented TempestOne fields. A repeated cursor, an empty cursor or the
  /// page cap stops the loop, so bad data cannot loop forever.
  Future<List<Station>> _stationsTempestOne() async {
    final result = <Station>[];
    final seenIds = <int>{};
    final seenCursors = <String>{};
    String? cursor;
    const int maxPages = 50;
    for (var page = 0; page < maxPages; page++) {
      final query = <String, String>{};
      if (cursor != null) {
        query['next_cursor'] = cursor;
      }
      final json = await _get('/metadata/network/stations', query);
      final raw = json['stations'];
      if (raw is List) {
        for (final item in raw) {
          if (item is! Map<String, dynamic>) {
            continue;
          }
          final station = Station.fromNetworkJson(item);
          if (station != null && seenIds.add(station.id)) {
            result.add(station);
          }
        }
      }
      final next = json['next_cursor'];
      if (next is! String || next.trim().isEmpty || !seenCursors.add(next)) {
        break;
      }
      cursor = next;
    }
    return result;
  }

  Future<Observation?> latestObservation(int stationId) async {
    // FB Changed (20261226): Tempest One reads its latest station observation
    // from the TempestOne API `/observations/stn/{station_id}` endpoint. The
    // Tempest Home call stays below.
    if (stationModel == tempestOneModel) {
      final json = await _get(
        '/observations/stn/$stationId',
        const <String, String>{},
      );
      return _latestFromStnJson(json);
    }
    final json = await _get(
      '/observations/station/$stationId',
      const <String, String>{},
    );
    // FB Changed (20261213): old lines kept for history. The station endpoint
    // now sends objects, so the array cast threw and the poll failed.
    // final obs = json['obs'];
    // if (obs is! List || obs.isEmpty) {
    //   return null;
    // }
    // return Observation.fromObsSt(obs.first as List<dynamic>);
    final obs = json['obs'];
    if (obs == null) {
      return null;
    }
    if (obs is Map<String, dynamic>) {
      return Observation.fromStationObs(obs);
    }
    if (obs is! List || obs.isEmpty) {
      return null;
    }
    final first = obs.first;
    if (first is List) {
      return Observation.fromObsSt(first);
    }
    if (first is Map<String, dynamic>) {
      return Observation.fromStationObs(first);
    }
    return null;
  }

  /// FB Changed (20261226): reads the latest station observation from a
  /// TempestOne `/observations/stn/{station_id}` response. That response sends
  /// `ob_fields` plus `obs` rows; the last row is the newest one.
  Observation? _latestFromStnJson(Map<String, dynamic> json) {
    final obs = json['obs'];
    if (obs == null) {
      return null;
    }
    if (obs is Map<String, dynamic>) {
      return Observation.fromStationObs(obs);
    }
    if (obs is! List || obs.isEmpty) {
      return null;
    }
    final fields = json['ob_fields'];
    final last = obs.last;
    if (last is Map<String, dynamic>) {
      return Observation.fromStationObs(last);
    }
    if (last is List) {
      if (fields is List) {
        final parsed = Observation.fromObFields(fields, last);
        if (parsed != null) {
          return parsed;
        }
      }
      // FB Changed (20261226): a bare obs_st row is the Tempest sensor array;
      // keep the old parser as the last fallback.
      return Observation.fromObsSt(last);
    }
    return null;
  }

  /// FB Changed (20261213): read station temperatures between two times. The
  /// history endpoint uses the short `stn` path and returns an `ob_fields`
  /// list plus one row per bucket. The token stays in the query string as the
  /// API requires, and it is never logged.
  // FB Changed (20261214): the caller now picks the bucket. The official
  // station history page lists 1, 5, 30, 180 and 1440 minutes, and a bucket 1
  // request may cover at most one day. The default stays at five minutes, so
  // the trend and pressure history keep the old call. The old signature is
  // kept for history.
  // Future<List<TemperatureSample>> temperaturesBetween(
  //   int stationId,
  //   DateTime start,
  //   DateTime end,
  // ) async {
  // FB Changed (20261214): the caller may also send a field list. Without
  // one the station leaves station_pressure out, so the pressure trend could
  // never seed from the history. The old signature is kept for history.
  // Future<List<TemperatureSample>> temperaturesBetween(
  //   int stationId,
  //   DateTime start,
  //   DateTime end, {
  //   int bucket = 5,
  // }) async {
  Future<List<TemperatureSample>> temperaturesBetween(
    int stationId,
    DateTime start,
    DateTime end, {
    int bucket = 5,
    // FB Changed (20261214): the name does not clash with the response field
    // list below. The old name was fields and the analyzer refused it.
    List<String>? wantedFields,
  }) async {
    final from = start.toUtc().millisecondsSinceEpoch ~/ 1000;
    final to = end.toUtc().millisecondsSinceEpoch ~/ 1000;
    final json = await _get(
      '/observations/stn/$stationId',
      <String, String>{
        'time_start': '$from',
        'time_end': '$to',
        // FB Changed (20261214): the bucket comes from the caller. The old
        // fixed line is kept for history.
        // 'bucket': '5',
        'bucket': '$bucket',
        // // FB Changed (20261214): the optional field list uses the documented
        // // obs_fields parameter. No list means the station's default fields.
        // FB Changed (20261216): the official station history page and schema
        // name the query parameter ob_fields. No list means the station's
        // default fields. The old obs_fields line is kept, commented, for
        // history.
        // if (wantedFields != null) 'obs_fields': wantedFields.join(','),
        if (wantedFields != null) 'ob_fields': wantedFields.join(','),
      },
    );
    final fields = json['ob_fields'];
    final obs = json['obs'];
    if (fields is! List || obs is! List || obs.isEmpty) {
      return const <TemperatureSample>[];
    }
    final timeIndex = fields.indexOf('timestamp');
    final tempIndex = fields.indexOf('air_temp');
    if (timeIndex < 0 || tempIndex < 0) {
      return const <TemperatureSample>[];
    }
    // FB Changed (20261213): use the same row for the pressure history. The
    // documented field is station_pressure; accept the other pressure names
    // when a station or an older bucket uses them.
    // FB Changed (20261215): sea level pressure is the shown value now, so it
    // wins when the response has a positive value in that column. Station
    // pressure is the fallback, then pressure. The old order is kept,
    // commented, for history.
    // var pressureIndex = fields.indexOf('station_pressure');
    // if (pressureIndex < 0) {
    //   pressureIndex = fields.indexOf('sea_level_pressure');
    // }
    // if (pressureIndex < 0) {
    //   pressureIndex = fields.indexOf('pressure');
    // }
    bool hasPositive(int index) {
      if (index < 0) {
        return false;
      }
      for (final row in obs) {
        if (row is List &&
            row.length > index &&
            row[index] is num &&
            (row[index] as num) > 0) {
          return true;
        }
      }
      return false;
    }

    // FB Changed (20261215): remember when the chosen pressure column is raw
    // station pressure, so the controller can reduce it to sea level. The old
    // lines are kept, commented, for history.
    // var pressureIndex = fields.indexOf('sea_level_pressure');
    // if (!hasPositive(pressureIndex)) {
    //   pressureIndex = fields.indexOf('station_pressure');
    // }
    var pressureIndex = fields.indexOf('sea_level_pressure');
    var pressureIsStation = false;
    if (!hasPositive(pressureIndex)) {
      pressureIndex = fields.indexOf('station_pressure');
      pressureIsStation = pressureIndex >= 0;
    }
    if (!hasPositive(pressureIndex)) {
      pressureIndex = fields.indexOf('pressure');
      pressureIsStation = false;
    }
    if (!hasPositive(pressureIndex)) {
      pressureIndex = -1;
      pressureIsStation = false;
    }
    final result = <TemperatureSample>[];
    for (final row in obs) {
      if (row is! List || row.length <= timeIndex || row.length <= tempIndex) {
        continue;
      }
      final seconds = row[timeIndex];
      final value = row[tempIndex];
      if (seconds is num && value is num) {
        // FB Changed (20261215): a zero or negative pressure is not a
        // reading, so keep it null. The old lines are kept, commented, for
        // history.
        // final pressureValue =
        //     pressureIndex >= 0 &&
        //         row.length > pressureIndex &&
        //         row[pressureIndex] is num
        //     ? (row[pressureIndex] as num).toDouble()
        //     : null;
        final rawPressure =
            pressureIndex >= 0 && row.length > pressureIndex
            ? row[pressureIndex]
            : null;
        final pressureValue = rawPressure is num && rawPressure > 0
            ? rawPressure.toDouble()
            : null;
        // FB Changed (20261215): carry whether the pressure still needs the
        // sea level reduction. The old argument list is kept above.
        result.add(TemperatureSample(
          DateTime.fromMillisecondsSinceEpoch(seconds.toInt() * 1000,
              isUtc: true),
          value.toDouble(),
          pressure: pressureValue,
          pressureIsStation: pressureIsStation && pressureValue != null,
        ));
      }
    }
    return result;
  }

  Future<Forecast?> forecast(int stationId) async {
    final json = await _get(
      '/better_forecast',
      <String, String>{'station_id': '$stationId'},
    );
    return Forecast.fromJson(json);
  }

  /// FB Changed (20261214): official station statistics. The response gives a
  /// daily, a monthly and a yearly row, so the lightning tile can show real
  /// month and year totals. The call uses the same token as every other call.
  // FB Changed (20261223): pass the station UTC offset to the stats parser, so
  // its day check uses the station local date. The old signature is kept,
  // commented, for history.
  // Future<LightningStats?> stationStats(int stationId) async {
  Future<LightningStats?> stationStats(
    int stationId, {
    int? timezoneOffsetMinutes,
  }) async {
    final json = await _get(
      '/stats/station/$stationId',
      const <String, String>{},
    );
    // FB Changed (20261223): the stats parser now takes the station UTC offset.
    // The old line is kept, commented, for history.
    // return LightningStats.fromJson(json);
    return LightningStats.fromJson(
      json,
      timezoneOffsetMinutes: timezoneOffsetMinutes,
    );
  }

  void close() {
    try {
      _client.close();
    } catch (error) {
      // FB Changed (20261228): the warning now names the tiles the client
      // serves. The old line is kept, commented, for history.
      // AppLog.instance.warn('WeatherFlow client close failed: $error');
      // FB Changed (20261228): the warning uses the shared tile label now, so
      // every station log line uses one label. The old lines are kept,
      // commented, for history.
      // AppLog.instance.warn(
      //   'Tempest station tiles: WeatherFlow client close failed: $error',
      // );
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel: WeatherFlow client close failed: $error',
      );
    }
  }
}
