// Tempest Console
// FB Changed (20261212): created this file. It maps WeatherFlow REST and socket
// payloads to typed models, using the documented obs_st index order.

import 'dart:math' as math;

import '../../core/units.dart';

class Station {
  Station({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.deviceId,
    this.timezone,
  });

  final int id;
  final String name;
  final double latitude;
  final double longitude;
  final int? deviceId;
  final String? timezone;

  static Station? fromJson(Map<String, dynamic> json) {
    final id = json['station_id'];
    final latitude = json['latitude'];
    final longitude = json['longitude'];
    if (id is! num || latitude is! num || longitude is! num) {
      return null;
    }
    int? deviceId;
    final devices = json['devices'];
    if (devices is List) {
      for (final device in devices) {
        if (device is Map<String, dynamic> && device['device_id'] is num) {
          deviceId = (device['device_id'] as num).toInt();
          break;
        }
      }
    }
    return Station(
      id: id.toInt(),
      name: json['name'] is String ? json['name'] as String : 'Station $id',
      latitude: latitude.toDouble(),
      longitude: longitude.toDouble(),
      deviceId: deviceId,
      timezone: json['timezone'] is String ? json['timezone'] as String : null,
    );
  }
}

class Observation {
  Observation({
    required this.time,
    required this.windLull,
    required this.windAvg,
    required this.windGust,
    required this.windDirection,
    required this.pressure,
    required this.temperature,
    required this.humidity,
    required this.illuminance,
    required this.uv,
    required this.solarRadiation,
    required this.rainAccumulated,
    required this.precipType,
    required this.strikeDistance,
    required this.strikeCount,
    required this.battery,
    required this.reportIntervalMinutes,
    required this.dayRain,
    required this.rainFinal,
    required this.dayRainFinal,
    // FB Changed (20261214): the station object also carries yesterday's rain
    // and the analysis type. They are optional so an old payload still parses.
    this.yesterdayRain,
    this.yesterdayRainFinal,
    this.precipAnalysisType = 0,
  });

  final DateTime time;
  final double windLull;
  final double windAvg;
  final double windGust;
  final double windDirection;
  final double pressure;
  final double temperature;
  final double humidity;
  final double illuminance;
  final double uv;
  final double solarRadiation;
  final double rainAccumulated;
  final int precipType;
  final double strikeDistance;
  final int strikeCount;
  final double battery;
  final int reportIntervalMinutes;
  final double dayRain;
  final double? rainFinal;
  final double? dayRainFinal;
  // FB Changed (20261214): yesterday's measured and nearcast totals, plus the
  // official precipitation analysis type. Type 0 means no nearcast value;
  // 1 and 2 mean a nearcast value with display on or off.
  final double? yesterdayRain;
  final double? yesterdayRainFinal;
  final int precipAnalysisType;

  double get dewPoint {
    const a = 17.27;
    const b = 237.7;
    final alpha =
        (a * temperature) / (b + temperature) + math.log(humidity / 100.0);
    return (b * alpha) / (a - alpha);
  }

  double get feelsLike {
    if (temperature <= 10) {
      return Units.windChill(temperature, windAvg);
    }
    if (temperature >= 27) {
      return Units.heatIndex(temperature, humidity);
    }
    return temperature;
  }

  /// The official obs_st order. Rain Check values 19 and 20 may be null and
  /// are never used for the live rain rate.
  static Observation? fromObsSt(List<dynamic> obs) {
    if (obs.length < 18) {
      return null;
    }
    double at(int index) {
      final value = obs[index];
      return value is num ? value.toDouble() : 0;
    }

    int atInt(int index) {
      final value = obs[index];
      return value is num ? value.toInt() : 0;
    }

    final seconds = atInt(0);
    if (seconds <= 0) {
      return null;
    }
    return Observation(
      time: DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true),
      windLull: at(1),
      windAvg: at(2),
      windGust: at(3),
      windDirection: at(4),
      pressure: at(6),
      temperature: at(7),
      humidity: at(8),
      illuminance: at(9),
      uv: at(10),
      solarRadiation: at(11),
      rainAccumulated: at(12),
      precipType: atInt(13),
      strikeDistance: at(14),
      strikeCount: atInt(15),
      battery: at(16),
      reportIntervalMinutes: atInt(17) == 0 ? 1 : atInt(17),
      dayRain: at(18),
      rainFinal: obs[19] is num ? (obs[19] as num).toDouble() : null,
      dayRainFinal: obs[20] is num ? (obs[20] as num).toDouble() : null,
      // FB Changed (20261214): index 21 is the precipitation analysis type.
      // The obs_st array has no yesterday field.
      yesterdayRain: null,
      yesterdayRainFinal: null,
      precipAnalysisType: obs.length > 21 ? atInt(21) : 0,
    );
  }

  // FB Changed (20261214): an optional number keeps its null. The station
  // object may omit yesterday's rain fields.
  static double? _optionalNum(Object? value) =>
      value is num ? value.toDouble() : null;

  /// FB Changed (20261213): the station endpoint now returns one object per
  /// report instead of the obs_st array. Read the named fields it sends.
  static Observation? fromStationObs(Map<String, dynamic> obs) {
    double at(String key) {
      final value = obs[key];
      return value is num ? value.toDouble() : 0;
    }

    int atInt(String key) {
      final value = obs[key];
      return value is num ? value.toInt() : 0;
    }

    final seconds = atInt('timestamp');
    if (seconds <= 0) {
      return null;
    }
    final interval = atInt('report_interval');
    final dayFinal = obs['precip_accum_local_day_final'];
    return Observation(
      time: DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true),
      windLull: at('wind_lull'),
      windAvg: at('wind_avg'),
      windGust: at('wind_gust'),
      windDirection: at('wind_direction'),
      pressure: at('station_pressure'),
      temperature: at('air_temperature'),
      humidity: at('relative_humidity'),
      illuminance: at('brightness'),
      uv: at('uv'),
      solarRadiation: at('solar_radiation'),
      rainAccumulated: at('precip'),
      precipType: 0,
      strikeDistance: at('lightning_strike_last_distance'),
      strikeCount: atInt('lightning_strike_count'),
      battery: at('battery'),
      reportIntervalMinutes: interval <= 0 ? 1 : interval,
      dayRain: at('precip_accum_local_day'),
      rainFinal: null,
      dayRainFinal: dayFinal is num ? dayFinal.toDouble() : null,
      // FB Changed (20261214): read yesterday's measured and nearcast totals,
      // and the analysis type, when the station object sends them.
      yesterdayRain: _optionalNum(obs['precip_accum_local_yesterday']),
      yesterdayRainFinal: _optionalNum(
        obs['precip_accum_local_yesterday_final'],
      ),
      precipAnalysisType: atInt('precip_analysis_type'),
    );
  }
}

class ForecastDay {
  ForecastDay({
    required this.time,
    required this.min,
    required this.max,
    required this.icon,
    required this.precipProbability,
    required this.precipMm,
    required this.windAvg,
    // FB Changed (20261213): added the official daily sun, UV, radiation and
    // sky fields. They are optional so an older forecast still parses.
    this.sunrise,
    this.sunset,
    this.uv,
    this.solarRadiation,
    this.cloudCover,
    this.conditions = '',
  });

  final DateTime time;
  final double min;
  final double max;
  final String icon;
  final int precipProbability;
  final double precipMm;
  final double windAvg;
  // FB Changed (20261213): null means the forecast did not send the field.
  final DateTime? sunrise;
  final DateTime? sunset;
  final double? uv;
  final double? solarRadiation;
  final double? cloudCover;
  final String conditions;
}

class ForecastHour {
  ForecastHour({
    required this.time,
    required this.temperature,
    required this.icon,
    required this.precipProbability,
  });

  final DateTime time;
  final double temperature;
  final String icon;
  final int precipProbability;
}

/// FB Changed (20261213): the current sky gives the rain tile the live icon
/// and the solar tile a fallback UV and radiation value before the station
/// sends its next observation.
class CurrentConditions {
  CurrentConditions({
    required this.icon,
    required this.conditions,
    required this.uv,
    required this.solarRadiation,
    // FB Changed (20261213): yesterday's rain total is optional, because an
    // old cached forecast does not have it.
    this.yesterdayRain,
    // FB Changed (20261214): the current block also gives the measured local
    // day total and tells us if WeatherFlow replaced it with a nearcast value.
    this.precipToday,
    this.precipTodayIsRainCheck = false,
    this.precipMinutesToday,
    // FB Changed (20261214): yesterday has its own Rain Check flag.
    this.precipYesterdayIsRainCheck = false,
  });

  final String icon;
  final String conditions;
  final double uv;
  final double solarRadiation;
  final double? yesterdayRain;
  // FB Changed (20261214): the measured daily total and the official flag.
  // When the flag is true, the value is nearcast, not measured rain.
  final double? precipToday;
  final bool precipTodayIsRainCheck;
  final int? precipMinutesToday;
  // FB Changed (20261214): true means the yesterday value is nearcast.
  final bool precipYesterdayIsRainCheck;

  static CurrentConditions? fromJson(Map<String, dynamic> json) {
    return CurrentConditions(
      icon: json['icon'] is String ? json['icon'] as String : 'unknown',
      conditions: json['conditions'] is String
          ? json['conditions'] as String
          : '',
      uv: _num(json['uv']),
      solarRadiation: _num(json['solar_radiation']),
      // FB Changed (20261213): the official current conditions carry
      // yesterday's local rain total. A missing value stays null.
      // yesterdayRain: null,
      yesterdayRain: _maybeNum(json['precip_accum_local_yesterday']),
      // FB Changed (20261214): read the measured daily total, its flag and the
      // rain minutes. A missing value stays null instead of a false zero.
      precipToday: _maybeNum(json['precip_accum_local_day']),
      precipTodayIsRainCheck: json['is_precip_local_day_rain_check'] == true,
      precipMinutesToday: _maybeInt(json['precip_minutes_local_day']),
      // FB Changed (20261214): read yesterday's flag when the response has it.
      precipYesterdayIsRainCheck:
          json['is_precip_local_yesterday_rain_check'] == true,
    );
  }

  static double _num(Object? value) => value is num ? value.toDouble() : 0;

  // FB Changed (20261213): an optional number keeps its null.
  static double? _maybeNum(Object? value) =>
      value is num ? value.toDouble() : null;

  // FB Changed (20261214): optional whole number for rain minutes.
  static int? _maybeInt(Object? value) => value is num ? value.toInt() : null;
}

class Forecast {
  // FB Changed (20261213): the current sky is optional for old cached data.
  Forecast({required this.days, required this.hours, this.current});

  final List<ForecastDay> days;
  final List<ForecastHour> hours;
  final CurrentConditions? current;

  static Forecast fromJson(Map<String, dynamic> json) {
    final forecast = json['forecast'];
    if (forecast is! Map<String, dynamic>) {
      return Forecast(days: const [], hours: const []);
    }
    final days = <ForecastDay>[];
    final daily = forecast['daily'];
    if (daily is List) {
      for (final item in daily) {
        if (item is! Map<String, dynamic>) {
          continue;
        }
        final timestamp = item['day_start_local'];
        final time = timestamp is num
            ? DateTime.fromMillisecondsSinceEpoch(timestamp.toInt() * 1000)
            : DateTime.now();
        days.add(
          ForecastDay(
            time: time,
            min: _num(item['air_temp_low']),
            max: _num(item['air_temp_high']),
            icon: item['icon'] is String ? item['icon'] as String : 'unknown',
            precipProbability: _int(item['precip_probability']),
            precipMm: _num(item['precip']),
            windAvg: _num(item['wind_avg']),
            // FB Changed (20261213): read the documented daily fields. A missing
            // or zero timestamp becomes null instead of 1970.
            sunrise: _time(item['sunrise']),
            sunset: _time(item['sunset']),
            uv: _maybeNum(item['uv']),
            solarRadiation: _maybeNum(item['solar_radiation']),
            cloudCover: _maybeNum(item['cloud_cover']),
            conditions: item['conditions'] is String
                ? item['conditions'] as String
                : '',
          ),
        );
      }
    }
    final hours = <ForecastHour>[];
    final hourly = forecast['hourly'];
    if (hourly is List) {
      for (final item in hourly) {
        if (item is! Map<String, dynamic>) {
          continue;
        }
        final timestamp = item['time'];
        final time = timestamp is num
            ? DateTime.fromMillisecondsSinceEpoch(timestamp.toInt() * 1000)
            : DateTime.now();
        hours.add(
          ForecastHour(
            time: time,
            temperature: _num(item['air_temperature']),
            icon: item['icon'] is String ? item['icon'] as String : 'unknown',
            precipProbability: _int(item['precip_probability']),
          ),
        );
      }
    }
    // FB Changed (20261213): old line kept for history. The current sky is
    // now passed to the tiles.
    // return Forecast(days: days, hours: hours);
    final currentJson = json['current_conditions'];
    CurrentConditions? current;
    if (currentJson is Map<String, dynamic>) {
      current = CurrentConditions.fromJson(currentJson);
    }
    return Forecast(days: days, hours: hours, current: current);
  }

  static double _num(Object? value) => value is num ? value.toDouble() : 0;

  static int _int(Object? value) => value is num ? value.toInt() : 0;

  // FB Changed (20261213): helpers for optional numbers and epoch seconds.
  static double? _maybeNum(Object? value) =>
      value is num ? value.toDouble() : null;

  static DateTime? _time(Object? value) {
    if (value is! num || value <= 0) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(value.toInt() * 1000);
  }
}

class RapidWind {
  RapidWind({required this.time, required this.speed, required this.direction});

  final DateTime time;
  final double speed;
  final double direction;
}

class Strike {
  Strike({required this.time, required this.distanceKm});

  final DateTime time;
  final double distanceKm;
}
