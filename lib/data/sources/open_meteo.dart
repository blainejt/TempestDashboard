// Tempest Dashboard
// FB Changed (20261228): created this file. It reads the daily forecast from
// the official Open-Meteo forecast API and maps the WMO weather code to a
// short text and a precipitation type. No API key is needed. The data is
// offered under CC BY 4.0, so the tile shows the Open-Meteo credit.

import 'dart:async';
import 'dart:convert';
// FB Changed (20261228): the socket and TLS error types give clear messages.
import 'dart:io';
// FB Changed (20261231): the daily wind values are now the average hourly wind
// speed and the speed weighted mean direction, the same meaning as the Tempest
// forecast tile. This import line is new.
// FB Changed (20261231): the wind direction math moved to the shared helper in
// core/units.dart, so dart:math is no longer used here. The old import line is
// kept, commented, for history.
// import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../../core/rate_limit.dart';
// FB Changed (20261231): the speed weighted mean wind direction comes from the
// shared helper. This import line is new.
import '../../core/units.dart';
import 'registry.dart';

/// FB Changed (20261228): the official Open-Meteo forecast endpoint.
const String openMeteoForecastEndpoint =
    'https://api.open-meteo.com/v1/forecast';

/// FB Changed (20261228): the official Open-Meteo home page, opened from the
/// credit line on the tile.
const String openMeteoHomeUrl = 'https://open-meteo.com/';

/// FB Changed (20261228): the exact credit line shown on the tile, as the
/// Open-Meteo licence asks for a link next to displayed data.
const String openMeteoAttribution = 'Forecast powered by Open-Meteo';

/// FB Changed (20261228): the number of daily forecast rows the app asks for.
/// The Open-Meteo forecast endpoint allows up to 16 days.
const int openMeteoForecastDays = 7;

/// FB Changed (20261228): one daily Open-Meteo forecast row. Temperatures are
/// Celsius and wind speed is metres per second, the units the app stores.
class OpenMeteoDay {
  const OpenMeteoDay({
    required this.date,
    this.tempMaxC,
    this.tempMinC,
    this.windMaxMps,
    this.windDirectionDeg,
    // FB Changed (20261231): the daily wind speed is the hourly average now.
    // This line is new.
    this.windAvgMps,
    this.precipProbabilityMax,
    this.rainSumMm,
    this.showersSumMm,
    this.snowfallSumCm,
    this.precipitationSumMm,
    this.weatherCode,
  });

  final DateTime date;
  final double? tempMaxC;
  final double? tempMinC;
  final double? windMaxMps;
  final double? windDirectionDeg;
  // FB Changed (20261231): the average hourly wind speed in m/s from the hourly
  // rows, with the same meaning as the Tempest daily wind. This field is new.
  // FB Changed (20261231): a day with no hourly wind rows falls back to the
  // daily maximum wind speed. This line is new.
  final double? windAvgMps;
  final double? precipProbabilityMax;
  final double? rainSumMm;
  final double? showersSumMm;
  final double? snowfallSumCm;
  final double? precipitationSumMm;
  final int? weatherCode;

  /// FB Changed (20261228): the precipitation type in a short form.
  String get precipitationType => openMeteoPrecipitationType(
    weatherCode: weatherCode,
    rainSumMm: rainSumMm,
    showersSumMm: showersSumMm,
    snowfallSumCm: snowfallSumCm,
    precipitationSumMm: precipitationSumMm,
    probabilityMax: precipProbabilityMax,
  );

  /// FB Changed (20261228): the official WMO weather description.
  String get conditions => openMeteoWeatherText(weatherCode);
}

/// FB Changed (20261228): the parsed Open-Meteo daily forecast of one point.
class OpenMeteoForecast {
  const OpenMeteoForecast({required this.days});

  final List<OpenMeteoDay> days;
}

/// FB Changed (20261228): a plain Open-Meteo error for health and tile text.
class OpenMeteoException implements Exception {
  const OpenMeteoException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// FB Changed (20261228): the official WMO weather interpretation text.
String openMeteoWeatherText(int? code) {
  switch (code) {
    case 0:
      return 'Clear sky';
    case 1:
      return 'Mainly clear';
    case 2:
      return 'Partly cloudy';
    case 3:
      return 'Overcast';
    case 45:
      return 'Fog';
    case 48:
      return 'Depositing rime fog';
    case 51:
      return 'Light drizzle';
    case 53:
      return 'Moderate drizzle';
    case 55:
      return 'Dense drizzle';
    case 56:
      return 'Light freezing drizzle';
    case 57:
      return 'Dense freezing drizzle';
    case 61:
      return 'Slight rain';
    case 63:
      return 'Moderate rain';
    case 65:
      return 'Heavy rain';
    case 66:
      return 'Light freezing rain';
    case 67:
      return 'Heavy freezing rain';
    case 71:
      return 'Slight snowfall';
    case 73:
      return 'Moderate snowfall';
    case 75:
      return 'Heavy snowfall';
    case 77:
      return 'Snow grains';
    case 80:
      return 'Slight rain showers';
    case 81:
      return 'Moderate rain showers';
    case 82:
      return 'Violent rain showers';
    case 85:
      return 'Slight snow showers';
    case 86:
      return 'Heavy snow showers';
    case 95:
      return 'Thunderstorm';
    case 96:
      return 'Thunderstorm with slight hail';
    case 97:
      return 'Heavy thunderstorm';
    case 99:
      return 'Thunderstorm with heavy hail';
    default:
      return 'Unknown';
  }
}

/// FB Changed (20261228): the precipitation type from the daily WMO weather
/// code. When the code is dry but the probability or a precipitation sum is
/// above zero, the sums pick snow, rain or a mix. That covers days where the
/// most severe code is cloud and a later hour has rain.
String openMeteoPrecipitationType({
  int? weatherCode,
  double? rainSumMm,
  double? showersSumMm,
  double? snowfallSumCm,
  double? precipitationSumMm,
  double? probabilityMax,
}) {
  if (weatherCode != null) {
    switch (weatherCode) {
      case 51:
      case 53:
      case 55:
        return 'Drizzle';
      case 56:
      case 57:
      case 66:
      case 67:
        return 'Freezing rain';
      case 61:
      case 63:
      case 65:
        return 'Rain';
      case 71:
      case 73:
      case 75:
      case 77:
        return 'Snow';
      case 80:
      case 81:
      case 82:
        return 'Rain showers';
      case 85:
      case 86:
        return 'Snow showers';
      case 95:
      case 96:
      case 97:
      case 99:
        return 'Thunderstorm';
    }
  }
  final rain = (rainSumMm ?? 0) + (showersSumMm ?? 0);
  final snow = snowfallSumCm ?? 0;
  if (snow > 0 && rain > 0) {
    return 'Mix';
  }
  if (snow > 0) {
    return 'Snow';
  }
  if (rain > 0 || (precipitationSumMm ?? 0) > 0) {
    return 'Rain';
  }
  // FB Changed (20261228): a small chance with no precipitation sum has no
  // precipitation type. The old fallback showed Rain on a dry overcast day.
  // The old lines are kept, commented, for history.
  // if ((probabilityMax ?? 0) > 0) {
  //   return 'Rain';
  // }
  return 'None';
}

/// FB Changed (20261231): maps the WMO weather code to the sky icon name used
/// by the Open-Meteo forecast tile. Clear and mainly clear days use the clear
/// look, partly cloudy and overcast days use the cloudy look, fog uses the
/// cloudy look, drizzle and rain use the rain look, snow uses the snow look,
/// and thunderstorms use the rain look. A missing or unknown code uses the
/// unknown look. This helper is new.
String openMeteoWeatherIcon(int? code) {
  switch (code) {
    case 0:
    case 1:
      return 'clear-day';
    case 2:
      return 'partly-cloudy-day';
    case 3:
      return 'cloudy';
    case 45:
    case 48:
      return 'fog';
    case 51:
    case 53:
    case 55:
      return 'drizzle';
    case 56:
    case 57:
      return 'freezing-rain';
    case 61:
    case 63:
    case 65:
    case 66:
    case 67:
      return 'rain';
    case 71:
    case 73:
    case 75:
    case 77:
      return 'snow';
    case 80:
    case 81:
    case 82:
      return 'rain-showers';
    case 85:
    case 86:
      return 'snow-showers';
    case 95:
    case 96:
    case 97:
    case 99:
      return 'thunderstorm';
    default:
      return 'unknown';
  }
}

// FB Changed (20261231): one day of hourly wind values, used to build the daily
// average wind speed and the speed weighted mean direction. This class is new.
class _OpenMeteoWindStats {
  double speedTotal = 0;
  int speedCount = 0;
  // FB Changed (20261231): the direction sums moved to the shared helper. The
  // old lines are kept, commented, for history.
  // double east = 0;
  // double north = 0;
  // double weight = 0;
  // FB Changed (20261231): the speed weighted mean direction of this day. This
  // line is new.
  final WindDirectionAverage direction = WindDirectionAverage();
}

/// FB Changed (20261228): reads the Open-Meteo daily forecast for one point.
/// The client is read-only and never throws to the caller without a short
/// Open-MeteoException, except for an HTTP 429 RateLimited pause.
class OpenMeteoClient {
  OpenMeteoClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  bool _closed = false;

  Future<OpenMeteoForecast> fetch(LatLng point) async {
    if (_closed) {
      throw const OpenMeteoException('Open-Meteo client is closed');
    }
    final uri = Uri.parse(openMeteoForecastEndpoint).replace(
      queryParameters: <String, String>{
        'latitude': point.latitude.toStringAsFixed(5),
        'longitude': point.longitude.toStringAsFixed(5),
        'daily': 'weather_code,temperature_2m_max,temperature_2m_min,'
            'wind_speed_10m_max,wind_direction_10m_dominant,'
            'precipitation_probability_max,rain_sum,showers_sum,'
            'snowfall_sum,precipitation_sum',
        // FB Changed (20261231): ask for the hourly wind speed and direction,
        // so the tile can show the daily average wind and the speed weighted
        // mean direction, like the Tempest forecast tile. These lines are new.
        'hourly': 'wind_speed_10m,wind_direction_10m',
        'timezone': 'auto',
        'forecast_days': '$openMeteoForecastDays',
        'temperature_unit': 'celsius',
        'wind_speed_unit': 'ms',
        'precipitation_unit': 'mm',
      },
    );
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: const <String, String>{
              'Accept': 'application/json',
              'User-Agent': 'TempestDashboard',
            },
          )
          .timeout(const Duration(seconds: 25));
    } on TimeoutException {
      throw const OpenMeteoException('Open-Meteo took too long to answer');
    } on HandshakeException {
      // FB Changed (20261228): name the secure connection failure. This catch
      // is new.
      throw const OpenMeteoException(
        'Could not make a secure connection to Open-Meteo',
      );
    } on SocketException {
      // FB Changed (20261228): a network loss is named as such. This catch is
      // new.
      throw const OpenMeteoException('No internet connection');
    } on http.ClientException {
      throw const OpenMeteoException('No internet connection');
    } catch (error) {
      throw const OpenMeteoException('Open-Meteo request failed');
    }
    if (response.statusCode == 429) {
      throw RateLimited(
        'Open-Meteo asked us to slow down',
        retryAfterFrom(response),
      );
    }
    if (response.statusCode != 200) {
      String? reason;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic> && decoded['reason'] is String) {
          reason = (decoded['reason'] as String).trim();
        }
      } catch (_) {
        reason = null;
      }
      throw OpenMeteoException(
        reason == null || reason.isEmpty
            ? 'Open-Meteo returned HTTP ${response.statusCode}'
            : 'Open-Meteo: $reason',
      );
    }
    Map<String, dynamic> decoded;
    try {
      final raw = jsonDecode(response.body);
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('Not a JSON object');
      }
      decoded = raw;
    } catch (_) {
      throw const OpenMeteoException('Open-Meteo sent an unexpected document');
    }
    final daily = decoded['daily'];
    if (daily is! Map<String, dynamic>) {
      throw const OpenMeteoException('Open-Meteo sent no daily forecast');
    }
    final times = daily['time'];
    if (times is! List || times.isEmpty) {
      throw const OpenMeteoException('Open-Meteo sent no forecast days');
    }
    final maxTemps = _listOf(daily['temperature_2m_max']);
    final minTemps = _listOf(daily['temperature_2m_min']);
    final windSpeeds = _listOf(daily['wind_speed_10m_max']);
    final windDirs = _listOf(daily['wind_direction_10m_dominant']);
    final precipProbs = _listOf(daily['precipitation_probability_max']);
    final rainSums = _listOf(daily['rain_sum']);
    final showerSums = _listOf(daily['showers_sum']);
    final snowSums = _listOf(daily['snowfall_sum']);
    final precipSums = _listOf(daily['precipitation_sum']);
    final codes = _listOf(daily['weather_code']);
    // FB Changed (20261231): read the hourly wind rows and group them by local
    // date. The daily row now shows the mean hourly wind speed and the speed
    // weighted mean direction, the same meaning as the Tempest forecast tile.
    // The daily maximum wind stays parsed below for history. These lines are
    // new.
    // FB Changed (20261231): the daily maximum wind is the fallback for a day
    // with no hourly wind rows. This line is new.
    final hourly = decoded['hourly'];
    final hourlyMap = hourly is Map<String, dynamic> ? hourly : null;
    final hourTimes = _listOf(hourlyMap?['time']);
    final hourSpeeds = _listOf(hourlyMap?['wind_speed_10m']);
    final hourDirs = _listOf(hourlyMap?['wind_direction_10m']);
    final hourlyWind = <DateTime, _OpenMeteoWindStats>{};
    for (var i = 0; i < hourTimes.length; i++) {
      final date = _dateOf(hourTimes[i]);
      if (date == null) {
        continue;
      }
      final speed = _doubleAt(hourSpeeds, i);
      if (speed == null) {
        continue;
      }
      final stats = hourlyWind.putIfAbsent(date, _OpenMeteoWindStats.new);
      stats.speedTotal += speed;
      stats.speedCount++;
      // FB Changed (20261231): the speed weighted mean direction now uses the
      // shared helper, so the math lives in one place. The old lines are kept,
      // commented, for history.
      // final direction = _doubleAt(hourDirs, i);
      // if (speed > 0 && direction != null) {
      //   final radians = direction * math.pi / 180;
      //   stats.east += math.sin(radians) * speed;
      //   stats.north += math.cos(radians) * speed;
      //   stats.weight += speed;
      // }
      stats.direction.add(speed, _doubleAt(hourDirs, i));
    }
    final days = <OpenMeteoDay>[];
    for (var i = 0; i < times.length; i++) {
      final date = _dateOf(times[i]);
      if (date == null) {
        continue;
      }
      // FB Changed (20261231): the daily wind now uses the hourly average
      // speed and the speed weighted mean direction, so it has the same meaning
      // as the Tempest forecast tile. The daily maximum and dominant wind stay
      // as a fallback when there are no hourly wind rows. These lines are new.
      // FB Changed (20261231): the daily dominant direction is also the
      // fallback when hourly speeds exist but have no directions. The old
      // comment line above is kept for history. This line is new.
      final windStats = hourlyWind[date];
      // FB Changed (20261231): when the hourly wind rows are missing, the
      // daily maximum wind speed is the fallback, so the tile shows the daily
      // value instead of a dash. The old lines are kept, commented, for
      // history.
      // final windAvg = windStats != null && windStats.speedCount > 0
      //     ? windStats.speedTotal / windStats.speedCount
      //     : null;
      // final hasHourlyWind = windStats != null && windStats.speedCount > 0;
      // final windAvg = hasHourlyWind
      //     ? windStats.speedTotal / windStats.speedCount
      //     : _doubleAt(windSpeeds, i);
      final dailyWind = _doubleAt(windSpeeds, i);
      // FB Changed (20261231): an hourly wind stats entry only exists after a
      // finite speed was added, so a non-null entry means hourly wind exists.
      // The old line is kept, commented, for history.
      // final hasHourlyWind = windStats != null && windStats.speedCount > 0;
      final hasHourlyWind = windStats != null;
      final windAvg = hasHourlyWind
          ? windStats.speedTotal / windStats.speedCount
          : dailyWind;
      // FB Changed (20261231): the mean direction now comes from the shared
      // helper. The old lines are kept, commented, for history.
      // double? meanDirection;
      // if (windStats != null && windStats.weight > 0) {
      //   var degrees =
      //       math.atan2(windStats.east, windStats.north) * 180 / math.pi;
      //   degrees = (degrees + 360) % 360;
      //   meanDirection = degrees;
      // }
      final meanDirection = windStats?.direction.meanDeg;
      days.add(
        OpenMeteoDay(
          date: date,
          tempMaxC: _doubleAt(maxTemps, i),
          tempMinC: _doubleAt(minTemps, i),
          // FB Changed (20261231): the daily maximum wind is looked up once and
          // also used as the fallback wind speed. The old line is kept,
          // commented, for history.
          // windMaxMps: _doubleAt(windSpeeds, i),
          windMaxMps: dailyWind,
          // FB Changed (20261231): the daily wind speed is the hourly average
          // now. This line is new.
          windAvgMps: windAvg,
          // FB Changed (20261231): the direction follows the hourly wind rows
          // with the speed weighted mean, like the Tempest forecast tile. The
          // daily dominant direction stays as a fallback when there are no
          // hourly wind rows. The old line is kept, commented, for history.
          // windDirectionDeg: _doubleAt(windDirs, i),
          // FB Changed (20261231): the speed weighted mean direction is used
          // when the hourly rows give one. Otherwise the daily dominant
          // direction is the fallback, also when the hourly rows have no
          // directions. These lines are new.
          // windDirectionDeg:
          //     hasHourlyWind ? meanDirection : _doubleAt(windDirs, i),
          windDirectionDeg: meanDirection ?? _doubleAt(windDirs, i),
          precipProbabilityMax: _doubleAt(precipProbs, i),
          rainSumMm: _doubleAt(rainSums, i),
          showersSumMm: _doubleAt(showerSums, i),
          snowfallSumCm: _doubleAt(snowSums, i),
          precipitationSumMm: _doubleAt(precipSums, i),
          weatherCode: _intAt(codes, i),
        ),
      );
    }
    if (days.isEmpty) {
      throw const OpenMeteoException('Open-Meteo sent no forecast days');
    }
    // FB Changed (20261228): the unused timezone field was removed from the
    // forecast object. The old lines are kept, commented, for history.
    // final timezone = decoded['timezone'];
    // return OpenMeteoForecast(
    //   days: List<OpenMeteoDay>.unmodifiable(days),
    //   timezone: timezone is String ? timezone : null,
    // );
    return OpenMeteoForecast(
      days: List<OpenMeteoDay>.unmodifiable(days),
    );
  }

  static List<dynamic> _listOf(Object? value) {
    return value is List ? value : const <dynamic>[];
  }

  static double? _doubleAt(List<dynamic> values, int index) {
    if (index >= values.length) {
      return null;
    }
    final value = values[index];
    if (value is! num) {
      return null;
    }
    final number = value.toDouble();
    return number.isFinite ? number : null;
  }

  static int? _intAt(List<dynamic> values, int index) {
    if (index >= values.length) {
      return null;
    }
    final value = values[index];
    if (value is! num || !value.isFinite) {
      return null;
    }
    return value.round();
  }

  static DateTime? _dateOf(Object? value) {
    if (value is! String) {
      return null;
    }
    final parsed = DateTime.tryParse(value.trim());
    if (parsed == null) {
      return null;
    }
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  void close() {
    if (_closed) {
      return;
    }
    _closed = true;
    try {
      _client.close();
    } catch (_) {
      // Closing a client that is already closed is not an app error.
    }
  }
}
