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
    // FB Changed (20261226): one station can hold several devices. deviceIds
    // keeps every distinct device id so the account socket can listen to all
    // of them; deviceId stays the first id for compatibility.
    List<int>? deviceIds,
    this.timezone,
    // FB Changed (20261223): the station UTC offset in minutes from the
    // station list. Day checks use it to match the station local date.
    this.timezoneOffsetMinutes,
    // FB Changed (20261215): station elevation and device height above ground
    // from the station list, in metres. They let a socket report derive sea
    // level pressure when the station endpoint has not answered yet.
    this.elevation,
    this.deviceAgl,
  }) : deviceIds = deviceIds == null
           ? (deviceId == null ? const <int>[] : <int>[deviceId])
           : List<int>.unmodifiable(deviceIds);

  final int id;
  final String name;
  final double latitude;
  final double longitude;
  final int? deviceId;
  // FB Changed (20261226): every distinct device id of this station.
  final List<int> deviceIds;
  final String? timezone;
  // FB Changed (20261223): station UTC offset in minutes, e.g. -300 for a
  // station in EST. Null when the station list does not send it.
  final int? timezoneOffsetMinutes;
  // FB Changed (20261215): optional station elevation and device height, in
  // metres. Null when the station list does not send them.
  final double? elevation;
  final double? deviceAgl;

  static Station? fromJson(Map<String, dynamic> json) {
    final id = json['station_id'];
    final latitude = json['latitude'];
    final longitude = json['longitude'];
    if (id is! num || latitude is! num || longitude is! num) {
      return null;
    }
    // FB Changed (20261215): read the elevation and the device height from the
    // station list. The old loop is kept, commented, for history.
    double? elevation;
    final stationMeta = json['station_meta'];
    if (stationMeta is Map<String, dynamic> &&
        stationMeta['elevation'] is num) {
      elevation = (stationMeta['elevation'] as num).toDouble();
    }
    double? deviceAgl;
    int? deviceId;
    // FB Changed (20261226): collect every device id on the station, not only
    // the first one. The old loop broke after the first device; it is kept,
    // commented, for history.
    final deviceIds = <int>[];
    final devices = json['devices'];
    if (devices is List) {
      for (final device in devices) {
        /*
        if (device is Map<String, dynamic> && device['device_id'] is num) {
          deviceId = (device['device_id'] as num).toInt();
          break;
        }
        */
        if (device is! Map<String, dynamic> || device['device_id'] is! num) {
          continue;
        }
        final foundId = (device['device_id'] as num).toInt();
        if (deviceIds.contains(foundId)) {
          continue;
        }
        deviceIds.add(foundId);
        if (deviceId == null) {
          deviceId = foundId;
          final deviceMeta = device['device_meta'];
          if (deviceMeta is Map<String, dynamic> && deviceMeta['agl'] is num) {
            deviceAgl = (deviceMeta['agl'] as num).toDouble();
          }
        }
      }
    }
    // FB Changed (20261223): keep the station UTC offset in minutes from the
    // station list. It lets day checks use the station local date on a Pi that
    // runs in another timezone. The old code did not keep it.
    final rawOffset = json['timezone_offset_minutes'];
    final timezoneOffsetMinutes =
        rawOffset is num && rawOffset.abs() <= 24 * 60
        ? rawOffset.toInt()
        : null;
    return Station(
      id: id.toInt(),
      name: json['name'] is String ? json['name'] as String : 'Station $id',
      latitude: latitude.toDouble(),
      longitude: longitude.toDouble(),
      deviceId: deviceId,
      // FB Changed (20261226): pass all device ids of the station.
      deviceIds: deviceIds,
      timezone: json['timezone'] is String ? json['timezone'] as String : null,
      // FB Changed (20261223): pass the validated station UTC offset.
      timezoneOffsetMinutes: timezoneOffsetMinutes,
      // FB Changed (20261215): pass the parsed elevation and device height.
      elevation: elevation,
      deviceAgl: deviceAgl,
    );
  }

  /// FB Changed (20261226): parses one station from the TempestOne API
  /// `GET /metadata/network/stations` list. That schema uses `station_name`,
  /// `lat`, `lon`, `tz`, `elevation` and `capabilities[].device_id`, not the
  /// Tempest Home `devices[]` shape. The station keeps every capability device
  /// id so the account socket can listen to all of them.
  static Station? fromNetworkJson(Map<String, dynamic> json) {
    final id = json['station_id'];
    final latitude = json['lat'];
    final longitude = json['lon'];
    if (id is! num || latitude is! num || longitude is! num) {
      return null;
    }
    final lat = latitude.toDouble();
    final lon = longitude.toDouble();
    if (!lat.isFinite || !lon.isFinite || lat < -90 || lat > 90 || lon < -180 || lon > 180) {
      return null;
    }
    final deviceIds = <int>[];
    double? deviceAgl;
    final capabilities = json['capabilities'];
    if (capabilities is List) {
      for (final item in capabilities) {
        if (item is! Map<String, dynamic> || item['device_id'] is! num) {
          continue;
        }
        final foundId = (item['device_id'] as num).toInt();
        if (!deviceIds.contains(foundId)) {
          deviceIds.add(foundId);
        }
        if (deviceAgl == null && item['agl'] is num) {
          deviceAgl = (item['agl'] as num).toDouble();
        }
      }
    }
    final rawElevation = json['elevation'];
    final name = json['station_name'];
    return Station(
      id: id.toInt(),
      name: name is String && name.trim().isNotEmpty ? name.trim() : 'Station $id',
      latitude: lat,
      longitude: lon,
      deviceId: deviceIds.isEmpty ? null : deviceIds.first,
      deviceIds: deviceIds,
      timezone: json['tz'] is String ? json['tz'] as String : null,
      elevation: rawElevation is num ? rawElevation.toDouble() : null,
      deviceAgl: deviceAgl,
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
    // FB Changed (20261223): true when the payload carried the measured local
    // day rain field. A missing value is not the same as a dry 0 mm day.
    this.hasDayRain = true,
    required this.rainFinal,
    required this.dayRainFinal,
    // FB Changed (20261214): the station object also carries yesterday's rain
    // and the analysis type. They are optional so an old payload still parses.
    this.yesterdayRain,
    this.yesterdayRainFinal,
    this.precipAnalysisType = 0,
    // FB Changed (20261214): the station object carries the strike counts for
    // the last hour and the last three hours, plus the time of the last
    // strike. The obs_st array has no such fields, so they stay optional.
    this.strikesLast1h,
    this.strikesLast3h,
    this.lastStrikeTime,
    // FB Changed (20261215): sea level pressure when the station sends it.
    // The socket obs_st has only station pressure, so this stays null there.
    this.seaLevelPressure,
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
  // FB Changed (20261223): false when the report had no daily rain field.
  final bool hasDayRain;
  final double? rainFinal;
  final double? dayRainFinal;
  // FB Changed (20261214): yesterday's measured and nearcast totals, plus the
  // official precipitation analysis type. Type 0 means no nearcast value;
  // 1 and 2 mean a nearcast value with display on or off.
  final double? yesterdayRain;
  final double? yesterdayRainFinal;
  final int precipAnalysisType;
  // FB Changed (20261214): null means the payload did not send the lightning
  // field. A zero is a real count of no strikes.
  final int? strikesLast1h;
  final int? strikesLast3h;
  final DateTime? lastStrikeTime;
  // FB Changed (20261215): the official sea level pressure from the station
  // object, in millibars. Null when the report has no usable value.
  final double? seaLevelPressure;

  /// FB Changed (20261215): a copy with a new shown pressure. The controller
  /// keeps the last sea level pressure on a socket report, which has only
  /// station pressure, so the tile never flips between the two numbers.
  Observation withPressure(double pressure, {double? seaLevelPressure}) {
    return Observation(
      time: time,
      windLull: windLull,
      windAvg: windAvg,
      windGust: windGust,
      windDirection: windDirection,
      pressure: pressure,
      temperature: temperature,
      humidity: humidity,
      illuminance: illuminance,
      uv: uv,
      solarRadiation: solarRadiation,
      rainAccumulated: rainAccumulated,
      precipType: precipType,
      strikeDistance: strikeDistance,
      strikeCount: strikeCount,
      battery: battery,
      reportIntervalMinutes: reportIntervalMinutes,
      dayRain: dayRain,
      // FB Changed (20261223): keep the rain field presence on the shown copy.
      hasDayRain: hasDayRain,
      rainFinal: rainFinal,
      dayRainFinal: dayRainFinal,
      yesterdayRain: yesterdayRain,
      yesterdayRainFinal: yesterdayRainFinal,
      precipAnalysisType: precipAnalysisType,
      strikesLast1h: strikesLast1h,
      strikesLast3h: strikesLast3h,
      lastStrikeTime: lastStrikeTime,
      seaLevelPressure: seaLevelPressure ?? this.seaLevelPressure,
    );
  }

  /// FB Changed (20261223): a copy with the displayed wind speed and direction
  /// changed. The controller uses it when the live 3 second rapid wind stream
  /// is fresh, so the wind tile updates without changing the station report's
  /// gust, lull or other values.
  Observation withWind(double windAvg, double windDirection) {
    return Observation(
      time: time,
      windLull: windLull,
      windAvg: windAvg,
      windGust: windGust,
      windDirection: windDirection,
      pressure: pressure,
      temperature: temperature,
      humidity: humidity,
      illuminance: illuminance,
      uv: uv,
      solarRadiation: solarRadiation,
      rainAccumulated: rainAccumulated,
      precipType: precipType,
      strikeDistance: strikeDistance,
      strikeCount: strikeCount,
      battery: battery,
      reportIntervalMinutes: reportIntervalMinutes,
      dayRain: dayRain,
      hasDayRain: hasDayRain,
      rainFinal: rainFinal,
      dayRainFinal: dayRainFinal,
      yesterdayRain: yesterdayRain,
      yesterdayRainFinal: yesterdayRainFinal,
      precipAnalysisType: precipAnalysisType,
      strikesLast1h: strikesLast1h,
      strikesLast3h: strikesLast3h,
      lastStrikeTime: lastStrikeTime,
      seaLevelPressure: seaLevelPressure,
    );
  }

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
      // FB Changed (20261223): guard the optional rain indices, so a shorter
      // obs_st payload gives no rain total instead of throwing, and record
      // whether the measured local day field was present. The old lines are
      // kept, commented, for history.
      // dayRain: at(18),
      // rainFinal: obs[19] is num ? (obs[19] as num).toDouble() : null,
      // dayRainFinal: obs[20] is num ? (obs[20] as num).toDouble() : null,
      dayRain: obs.length > 18 && obs[18] is num
          ? (obs[18] as num).toDouble()
          : 0,
      hasDayRain: obs.length > 18 && obs[18] is num,
      rainFinal: obs.length > 19 && obs[19] is num
          ? (obs[19] as num).toDouble()
          : null,
      dayRainFinal: obs.length > 20 && obs[20] is num
          ? (obs[20] as num).toDouble()
          : null,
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

  // FB Changed (20261214): optional lightning counts and the last strike time.
  static int? _optionalInt(Object? value) =>
      value is num ? value.toInt() : null;

  static DateTime? _optionalTime(Object? value) {
    if (value is! num || value <= 0) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(value.toInt() * 1000, isUtc: true);
  }

  // FB Changed (20261215): the station object's sea level pressure, or null
  // when the field is missing or not a positive number.
  static double? _seaLevel(Map<String, dynamic> obs) {
    final value = _optionalNum(obs['sea_level_pressure']);
    return value != null && value > 0 ? value : null;
  }

  /// FB Changed (20261226): parses one observation row from the TempestOne API
  /// `/observations/stn/{station_id}` response. The documented `ob_fields`
  /// list names each column, so the row maps onto the same station fields the
  /// Tempest Home response uses and the rest of the app is unchanged.
  static Observation? fromObFields(List<dynamic> fields, List<dynamic> row) {
    final index = <String, int>{};
    for (var i = 0; i < fields.length; i++) {
      final name = fields[i];
      if (name is String) {
        index[name] = i;
      }
    }
    num? at(String name) {
      final position = index[name];
      if (position == null || position >= row.length) {
        return null;
      }
      final value = row[position];
      return value is num ? value : null;
    }

    final seconds = at('timestamp');
    if (seconds == null || seconds <= 0) {
      return null;
    }
    final map = <String, dynamic>{
      'timestamp': seconds,
      'report_interval': at('report_interval') ?? 1,
      'air_temperature': at('air_temp') ?? 0,
      'relative_humidity': at('rh') ?? 0,
      'brightness': at('illuminance') ?? 0,
      'uv': at('uv') ?? 0,
      'solar_radiation': at('solar_radiation') ?? 0,
      'precip': at('precip_accumulation') ?? 0,
      'station_pressure': at('station_pressure') ?? 0,
      'wind_lull': at('wind_lull') ?? 0,
      'wind_avg': at('wind_avg') ?? 0,
      'wind_gust': at('wind_gust') ?? 0,
      'wind_direction': at('wind_dir') ?? 0,
      'lightning_strike_count': at('strike_count') ?? 0,
      'lightning_strike_last_distance': at('strike_distance') ?? 0,
      'battery': 0,
    };
    final seaLevel = at('sea_level_pressure');
    if (seaLevel != null && seaLevel > 0) {
      map['sea_level_pressure'] = seaLevel;
    }
    final dayPrecip = at('local_day_precip_accumulation');
    if (dayPrecip != null) {
      map['precip_accum_local_day'] = dayPrecip;
    }
    return Observation.fromStationObs(map);
  }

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
      // FB Changed (20261215): show sea level pressure, the value the Tempest
      // app and PiConsole show. Station pressure is the fallback when the
      // station sends no sea level value. The old line is kept, commented,
      // for history.
      // pressure: at('station_pressure'),
      pressure: _seaLevel(obs) ?? at('station_pressure'),
      seaLevelPressure: _seaLevel(obs),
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
      // FB Changed (20261223): record whether the station sent the measured
      // local day rain field, so missing data is not shown as a false 0 mm.
      // The old line is kept, commented, for history.
      // dayRain: at('precip_accum_local_day'),
      dayRain: at('precip_accum_local_day'),
      hasDayRain: obs['precip_accum_local_day'] is num,
      rainFinal: null,
      dayRainFinal: dayFinal is num ? dayFinal.toDouble() : null,
      // FB Changed (20261214): read yesterday's measured and nearcast totals,
      // and the analysis type, when the station object sends them.
      yesterdayRain: _optionalNum(obs['precip_accum_local_yesterday']),
      yesterdayRainFinal: _optionalNum(
        obs['precip_accum_local_yesterday_final'],
      ),
      precipAnalysisType: atInt('precip_analysis_type'),
      // FB Changed (20261214): the live station object has the official one
      // hour and three hour strike counts and the last strike time.
      strikesLast1h: _optionalInt(obs['lightning_strike_count_last_1hr']),
      strikesLast3h: _optionalInt(obs['lightning_strike_count_last_3hr']),
      lastStrikeTime: _optionalTime(obs['lightning_strike_last_epoch']),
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
    // FB Changed (20261231): added the daily wind direction and precipitation
    // type for the forecast tile columns. The old closing lines are kept,
    // commented, for history.
    // this.conditions = '',
    // });
    this.conditions = '',
    // FB Changed (20261231): a null direction means no wind direction is known,
    // so the tile shows no false compass point. These lines are new.
    this.windDirectionDeg,
    this.precipType = '',
    // FB Changed (20261231): windKnown and precipKnown tell the forecast tile
    // when a zero wind speed or rain total is a real reading and not a missing
    // field, so a missing value shows a dash. Direct callers keep the default
    // true. These lines are new.
    this.windKnown = true,
    this.precipKnown = true,
    // FB Changed (20261231): the documented day_num tells which local day this
    // row is, so the last forecast day can find its hourly rows on a daylight
    // saving time change day. This line is new.
    this.localDay,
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
  // FB Changed (20261231): the wind direction in degrees and the daily
  // precipitation type from the documented forecast fields. A missing
  // direction stays null. These fields are new.
  final double? windDirectionDeg;
  final String precipType;
  // FB Changed (20261231): true when the day has a real wind speed or rain
  // total. A false flag makes the tile show a dash. These fields are new.
  final bool windKnown;
  final bool precipKnown;
  // FB Changed (20261231): the local day of month from day_num, or null when
  // the payload does not send it. This field is new.
  final int? localDay;
}

class ForecastHour {
  ForecastHour({
    required this.time,
    required this.temperature,
    required this.icon,
    required this.precipProbability,
    // FB Changed (20261231): the documented hourly wind and rain values give
    // the Tempest forecast tile a daily wind direction and a rain total when
    // the daily row has none. They are optional so an older payload parses.
    // The old closing lines are kept, commented, for history.
    // });
    this.windAvg,
    this.windDirection,
    this.precipMm,
    // FB Changed (20261231): the documented hourly local_day helps the last
    // forecast day find its hours on a daylight saving time change day. This
    // line is new.
    this.localDay,
  });

  final DateTime time;
  final double temperature;
  final String icon;
  final int precipProbability;
  // FB Changed (20261231): optional hourly wind speed in m/s, wind direction
  // in degrees and rain in millimetres. These fields are new.
  final double? windAvg;
  final double? windDirection;
  final double? precipMm;
  // FB Changed (20261231): the local day of month from local_day, or null when
  // the payload does not send it. This field is new.
  final int? localDay;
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
    // FB Changed (20261214): the forecast current block repeats the lightning
    // counts. They are a fallback when the station observation is old.
    this.lightningLast1h,
    this.lightningLast3h,
    this.lightningLastDistance,
    this.lightningLastTime,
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
  // FB Changed (20261214): the current lightning fields, kept optional so an
  // older forecast payload still parses.
  final int? lightningLast1h;
  final int? lightningLast3h;
  final double? lightningLastDistance;
  final DateTime? lightningLastTime;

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
      // FB Changed (20261214): read the current lightning values.
      lightningLast1h: _maybeInt(json['lightning_strike_count_last_1hr']),
      lightningLast3h: _maybeInt(json['lightning_strike_count_last_3hr']),
      lightningLastDistance: _maybeNum(
        json['lightning_strike_last_distance'],
      ),
      lightningLastTime: _maybeTime(json['lightning_strike_last_epoch']),
    );
  }

  static double _num(Object? value) => value is num ? value.toDouble() : 0;

  // FB Changed (20261213): an optional number keeps its null.
  static double? _maybeNum(Object? value) =>
      value is num ? value.toDouble() : null;

  // FB Changed (20261214): optional whole number for rain minutes.
  static int? _maybeInt(Object? value) => value is num ? value.toInt() : null;

  // FB Changed (20261214): epoch seconds to a UTC time. A zero or missing
  // value stays null, so the tile never shows 1970 as a strike time.
  static DateTime? _maybeTime(Object? value) {
    if (value is! num || value <= 0) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(value.toInt() * 1000, isUtc: true);
  }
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
            // FB Changed (20261231): the documented daily precipitation type,
            // such as rain, snow, sleet or storm, is read here. This line is
            // new.
            precipType: item['precip_type'] is String
                ? (item['precip_type'] as String)
                : '',
            // FB Changed (20261231): remember if the daily row held a wind
            // speed and a rain total. A missing value can then fall back to the
            // hourly rows or show a dash. These lines are new.
            windKnown: item['wind_avg'] is num,
            precipKnown: item['precip'] is num,
            // FB Changed (20261231): keep the documented local day number for
            // the last day hourly window on a daylight saving time change day.
            // This line is new.
            localDay: _maybeInt(item['day_num']),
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
            // FB Changed (20261231): the documented hourly wind and rain
            // fields fill the daily wind line and a missing daily rain total.
            // These lines are new.
            windAvg: _maybeNum(item['wind_avg']),
            windDirection: _maybeNum(item['wind_direction']),
            precipMm: _maybeNum(item['precip']),
            // FB Changed (20261231): keep the documented hourly local day for
            // the last day hourly window on a daylight saving time change day.
            // This line is new.
            localDay: _maybeInt(item['local_day']),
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
    // FB Changed (20261231): daily rows now get a wind direction and a wind and
    // rain fallback from the documented hourly rows. The old return line is
    // kept, commented, for history.
    // return Forecast(days: days, hours: hours, current: current);
    // FB Changed (20261231): the local name is dailyWithHourly, because daily
    // already names the forecast daily list above. The old line is kept,
    // commented, for history.
    // final daily = _daysWithHourlyValues(days, hours);
    final dailyWithHourly = _daysWithHourlyValues(days, hours);
    return Forecast(days: dailyWithHourly, hours: hours, current: current);
  }

  // FB Changed (20261231): adds the daily wind direction from the speed
  // weighted hourly wind directions. A daily wind speed or rain total of zero
  // uses the mean hourly wind speed or the hourly rain sum instead. The
  // hourly rows belong to a day when their time falls between the day start
  // and the next day start. This helper is new.
  static List<ForecastDay> _daysWithHourlyValues(
    List<ForecastDay> days,
    List<ForecastHour> hours,
  ) {
    if (days.isEmpty || hours.isEmpty) {
      return days;
    }
    final result = <ForecastDay>[];
    for (var i = 0; i < days.length; i++) {
      final day = days[i];
      final start = day.time.millisecondsSinceEpoch;
      // FB Changed (20261231): on the last forecast day, match the hourly rows
      // by the documented local_day when both sides carry it, so a 23 hour or
      // 25 hour daylight saving time day keeps all its hours and no others.
      // The old fixed 24 hour window is kept, commented, for history.
      // final end = i + 1 < days.length
      //     ? days[i + 1].time.millisecondsSinceEpoch
      //     : start + const Duration(days: 1).inMilliseconds;
      // FB Changed (20261231): the old window lines are kept, commented, for
      // history.
      // final bool lastDay = i + 1 >= days.length;
      // final int? nextDayStart = lastDay
      //     ? null
      //     : days[i + 1].time.millisecondsSinceEpoch;
      // final int end =
      //     nextDayStart ?? start + const Duration(hours: 26).inMilliseconds;
      final bool lastDay = i + 1 >= days.length;
      final int? dayNumber = lastDay ? day.localDay : null;
      final int end;
      if (!lastDay) {
        end = days[i + 1].time.millisecondsSinceEpoch;
      } else if (dayNumber != null) {
        // A 25 hour fall back day has 25 hourly rows from the day start.
        end = start + const Duration(hours: 25).inMilliseconds;
      } else {
        end = start + const Duration(hours: 24).inMilliseconds;
      }
      var windTotal = 0.0;
      var windCount = 0;
      var rainTotal = 0.0;
      var hasRain = false;
      // FB Changed (20261231): the speed weighted direction sums moved to the
      // shared helper. The old lines are kept, commented, for history.
      // var east = 0.0;
      // var north = 0.0;
      // var directionWeight = 0.0;
      // FB Changed (20261231): the speed weighted mean direction of this day.
      // This line is new.
      final directionAverage = WindDirectionAverage();
      for (final hour in hours) {
        final stamp = hour.time.millisecondsSinceEpoch;
        if (stamp < start || stamp >= end) {
          continue;
        }
        // FB Changed (20261231): the last day uses the local day number when
        // both the day and the hour have it. An hour without a local day
        // number keeps the old 24 hour window. The old lines are kept,
        // commented, for history.
        // if (lastDay) {
        //   final dayNumber = day.localDay;
        //   final hourDay = hour.localDay;
        //   if (dayNumber != null && hourDay != null) {
        //     if (hourDay != dayNumber) {
        //       continue;
        //     }
        //   } else if (stamp >=
        //       start + const Duration(hours: 24).inMilliseconds) {
        //     continue;
        //   }
        // }
        if (dayNumber != null) {
          final hourDay = hour.localDay;
          if (hourDay != null) {
            if (hourDay != dayNumber) {
              continue;
            }
          } else if (stamp >=
              start + const Duration(hours: 24).inMilliseconds) {
            continue;
          }
        }
        final speed = hour.windAvg;
        if (speed != null && speed.isFinite) {
          windTotal += speed;
          windCount++;
          // FB Changed (20261231): the speed weighted mean direction now uses
          // the shared helper, so the math lives in one place. The old lines
          // are kept, commented, for history.
          // final direction = hour.windDirection;
          // if (speed > 0 && direction != null && direction.isFinite) {
          //   final radians = direction * math.pi / 180;
          //   east += math.sin(radians) * speed;
          //   north += math.cos(radians) * speed;
          //   directionWeight += speed;
          // }
          directionAverage.add(speed, hour.windDirection);
        }
        final rain = hour.precipMm;
        if (rain != null && rain.isFinite) {
          rainTotal += rain;
          hasRain = true;
        }
      }
      // FB Changed (20261231): the known flags keep a real calm or dry daily
      // reading apart from a missing value. The old lines are kept, commented,
      // for history.
      // final windAvg = day.windAvg > 0
      //     ? day.windAvg
      //     : (windCount > 0 ? windTotal / windCount : day.windAvg);
      // final precipMm = day.precipMm > 0
      //     ? day.precipMm
      //     : (hasRain ? rainTotal : day.precipMm);
      final windAvg = day.windKnown && day.windAvg > 0
          ? day.windAvg
          : (windCount > 0 ? windTotal / windCount : day.windAvg);
      final windKnown = day.windKnown || windCount > 0;
      final precipMm = day.precipKnown && day.precipMm > 0
          ? day.precipMm
          : (hasRain ? rainTotal : day.precipMm);
      final precipKnown = day.precipKnown || hasRain;
      // FB Changed (20261231): the mean direction now comes from the shared
      // helper. The old lines are kept, commented, for history.
      // double? direction;
      // if (directionWeight > 0) {
      //   var degrees = math.atan2(east, north) * 180 / math.pi;
      //   degrees = (degrees + 360) % 360;
      //   direction = degrees;
      // }
      final direction = directionAverage.meanDeg;
      result.add(
        ForecastDay(
          time: day.time,
          min: day.min,
          max: day.max,
          icon: day.icon,
          precipProbability: day.precipProbability,
          precipMm: precipMm,
          windAvg: windAvg,
          sunrise: day.sunrise,
          sunset: day.sunset,
          uv: day.uv,
          solarRadiation: day.solarRadiation,
          cloudCover: day.cloudCover,
          conditions: day.conditions,
          // FB Changed (20261231): a set daily direction wins; else the hourly
          // mean direction. These lines are new.
          windDirectionDeg: day.windDirectionDeg ?? direction,
          precipType: day.precipType,
          // FB Changed (20261231): carry the known flags to the daily row.
          // These lines are new.
          windKnown: windKnown,
          precipKnown: precipKnown,
          // FB Changed (20261231): carry the local day number to the daily row.
          // This line is new.
          // FB Changed (20261231): the local day number is only needed while the
          // hourly rows are grouped, so it is not carried to the daily row. The
          // old line is kept, commented, for history.
          // localDay: day.localDay,
        ),
      );
    }
    return result;
  }

  static double _num(Object? value) => value is num ? value.toDouble() : 0;

  static int _int(Object? value) => value is num ? value.toInt() : 0;

  // FB Changed (20261231): optional whole number for the documented local day
  // fields day_num and local_day. This helper is new.
  static int? _maybeInt(Object? value) =>
      value is num && value.isFinite ? value.toInt() : null;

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

/// FB Changed (20261214): the official station statistics give a daily row, a
/// monthly row and a yearly row. The row carries its local date first, then the
/// documented stats_day values, so the strike count sits at index 24. A row
/// without a date uses the documented index 23. The counts are null when the
/// row is missing or belongs to an older month or year, so a stale offline
/// response can never look like the current total.
class LightningStats {
  const LightningStats({
    this.todayCount,
    this.monthCount,
    this.yearCount,
    this.lastDay,
    // FB Changed (20261214): the same stats rows carry the local rain total
    // for the period at index 28 (measured) and 29 (Rain Check final). The
    // rain tile shows the month and year totals, so both values are kept.
    this.rainMonth,
    this.rainMonthFinal,
    this.rainYear,
    this.rainYearFinal,
    // FB Changed (20261214): today's highest gust from the same daily row,
    // in m/s. The wind tile shows it as the max gust for the day.
    this.windGustToday,
  });

  final int? todayCount;
  final int? monthCount;
  final int? yearCount;
  final String? lastDay;
  // FB Changed (20261214): the measured and the final rain total for this
  // month and this year, in millimetres. A null total means no usable row.
  final double? rainMonth;
  final double? rainMonthFinal;
  final double? rainYear;
  final double? rainYearFinal;
  // FB Changed (20261214): the highest gust today, in m/s. Null when the
  // daily row is missing or is not today's row.
  final double? windGustToday;

  // FB Changed (20261223): the optional station UTC offset lets the row date
  // check use the station local day, not the device's day. The old signature
  // is kept, commented, for history.
  // static LightningStats? fromJson(Map<String, dynamic> json, {DateTime? now}) {
  static LightningStats? fromJson(
    Map<String, dynamic> json, {
    DateTime? now,
    int? timezoneOffsetMinutes,
  }) {
    final clock = now ?? DateTime.now();
    final dayRow = _lastRow(json['stats_day']);
    final monthRow = _lastRow(json['stats_month']);
    final yearRow = _lastRow(json['stats_year']);
    // FB Changed (20261223): check the row date in the station local day. The
    // old line is kept, commented, for history.
    // final todayKey = _dateKey(clock);
    final todayKey = _dateKey(
      clock,
      timezoneOffsetMinutes: timezoneOffsetMinutes,
    );
    final monthKey = todayKey.substring(0, 7);
    final yearKey = todayKey.substring(0, 4);
    final dayDate = _rowDate(dayRow);
    final monthDate = _rowDate(monthRow);
    final yearDate = _rowDate(yearRow);
    final result = LightningStats(
      // A day row dated yesterday is not today's count. The tile shows a dash
      // instead of a wrong total after midnight or while the feed is offline.
      todayCount: dayDate == null || dayDate == todayKey
          ? _strikeCount(dayRow)
          : null,
      monthCount: monthDate == null || monthDate.startsWith(monthKey)
          ? _strikeCount(monthRow)
          : null,
      yearCount: yearDate == null || yearDate.startsWith(yearKey)
          ? _strikeCount(yearRow)
          : null,
      // FB Changed (20261214): read the month and year rain totals with the
      // same period check, so a stale row never shows an old total.
      rainMonth: monthDate == null || monthDate.startsWith(monthKey)
          ? _rainTotal(monthRow)
          : null,
      rainMonthFinal: monthDate == null || monthDate.startsWith(monthKey)
          ? _rainTotal(monthRow, finalValue: true)
          : null,
      rainYear: yearDate == null || yearDate.startsWith(yearKey)
          ? _rainTotal(yearRow)
          : null,
      rainYearFinal: yearDate == null || yearDate.startsWith(yearKey)
          ? _rainTotal(yearRow, finalValue: true)
          : null,
      // FB Changed (20261214): today's highest gust uses the same day row and
      // the same period check, so a last row from yesterday never shows as
      // today's max gust.
      windGustToday: dayDate == null || dayDate == todayKey
          ? _windGust(dayRow)
          : null,
      lastDay: dayDate,
    );
    // FB Changed (20261214): a response with rows but stale dates is still a
    // valid answer. The counts stay null and the tile shows a dash, so the
    // health strip does not call a readable response an error. Only a response
    // with no rows at all is refused.
    if (dayRow == null && monthRow == null && yearRow == null) {
      return null;
    }
    return result;
  }

  static List<dynamic>? _lastRow(Object? value) {
    if (value is! List || value.isEmpty) {
      return null;
    }
    final last = value.last;
    return last is List ? last : null;
  }

  static String? _rowDate(List<dynamic>? row) {
    if (row == null || row.isEmpty || row.first is! String) {
      return null;
    }
    return row.first as String;
  }

  static int? _strikeCount(List<dynamic>? row) {
    if (row == null) {
      return null;
    }
    // The live response puts the local date at index 0. The written table
    // starts with pressure, so a row without a date needs one index less.
    final index = row.isNotEmpty && row.first is String ? 24 : 23;
    if (row.length <= index) {
      return null;
    }
    final value = row[index];
    return value is num ? value.toInt() : null;
  }

  /// FB Changed (20261214): the local rain total for the period. The written
  /// table puts the total at index 27 (measured) and 28 (final); a live row
  /// starts with the local date, so both move one place to the right.
  static double? _rainTotal(List<dynamic>? row, {bool finalValue = false}) {
    if (row == null) {
      return null;
    }
    final base = row.isNotEmpty && row.first is String ? 28 : 27;
    final index = finalValue ? base + 1 : base;
    if (row.length <= index) {
      return null;
    }
    final value = row[index];
    return value is num ? value.toDouble() : null;
  }

  /// FB Changed (20261214): today's highest gust in m/s. The written table
  /// puts it at index 19; a live row starts with the local date, so it moves
  /// to index 20.
  static double? _windGust(List<dynamic>? row) {
    if (row == null) {
      return null;
    }
    final index = row.isNotEmpty && row.first is String ? 20 : 19;
    if (row.length <= index) {
      return null;
    }
    final value = row[index];
    return value is num ? value.toDouble() : null;
  }

  // FB Changed (20261223): shift the instant by the station UTC offset when it
  // is known. The old helper is kept, commented, for history.
  // static String _dateKey(DateTime time) {
  //   final local = time.toLocal();
  static String _dateKey(DateTime time, {int? timezoneOffsetMinutes}) {
    // FB Changed (20261223): use the station local wall time when the offset
    // is known. The old line is kept, commented, for history.
    // final local = time.toLocal();
    final local = timezoneOffsetMinutes == null
        ? time.toLocal()
        : time.toUtc().add(Duration(minutes: timezoneOffsetMinutes));
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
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
