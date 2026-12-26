// Tempest Console
// FB Changed (20261226): created this file. One StationRuntime holds the live
// state of one Tempest station. The legacy single-station controller state is
// the runtime for the old station key, so the existing getters and tests keep
// working while several stations can run at the same time.

// FB Changed (20261226): async import not needed in this file.
// import 'dart:async';

import '../core/health.dart';
import '../data/weatherflow/models.dart';
import '../data/weatherflow/rain.dart';
import '../data/weatherflow/weatherflow_socket.dart';
import 'app_controller.dart'
    show
        DayExtreme,
        PressurePoint,
        addPressurePoint,
        seaLevelPressureFrom,
        temperatureChangeFromHistory,
        temperatureRateFromHistory;
import 'station_catalog.dart';

class StationRuntime {
  // FB Changed (20261226): the runtime gets the health ids, the clock and a
  // callback for the rain source choice. The legacy key keeps the old health
  // ids. The old single runtime had no such class; this constructor is new.
  StationRuntime({
    required this.key,
    required this.health,
    required this.now,
    String? stationDataHealthId,
    String? stationStatsHealthId,
    bool Function()? showNearcastRain,
  }) : _showNearcastRain = showNearcastRain ?? _noNearcastRain {
    final legacy = isLegacy;
    dataHealthId = stationDataHealthId ?? (legacy ? 'weatherflow' : 'weatherflow:${key.id}');
    statsHealthId = stationStatsHealthId ?? (legacy ? 'lightning' : 'lightning:${key.id}');
    health.ensure(
      dataHealthId,
      legacy ? 'WeatherFlow' : _stationLabel(station),
    );
    health.ensure(
      statsHealthId,
      legacy ? 'Station statistics' : '${_stationLabel(station)} statistics',
    );
    _rain = RainTracker();
  }

  static bool _noNearcastRain() => false;

  String _stationLabel(Station? value) {
    final name = value?.name.trim() ?? '';
    return name.isEmpty ? 'Station ${key.stationId}' : name;
  }

  final StationKey key;
  final HealthRegistry health;
  final DateTime Function() now;
  final bool Function() _showNearcastRain;

  // FB Changed (20261226): health ids for this station. The getters are set in
  // the constructor above.
  late final String dataHealthId;
  late final String statsHealthId;

  bool get isLegacy => key.sourceId.isEmpty;

  Station? station;
  Observation? observation;
  Forecast? forecast;
  DateTime? forecastTime;
  RapidWind? rapidWind;
  Strike? lastStrike;
  LightningStats? lightningStats;
  DateTime? lightningStatsTime;
  String? lightningStatsMessage;
  double? rainRate;
  bool sawRainTodayFlag = false;
  DateTime? sawRainDay;
  int? lastStrikes1h;
  int? lastStrikes3h;
  DateTime? lastStrikes1hAt;
  DateTime? lastStrikes3hAt;
  DateTime? lastStrikeAt;
  double? lastStrikeKm;
  double? lastSeaLevelPressure;
  final List<PressurePoint> pressureHistory = <PressurePoint>[];
  final List<PressurePoint> pressureDayHistory = <PressurePoint>[];
  final List<PressurePoint> temperatureHistory = <PressurePoint>[];
  double? temperature24hAgo;
  final List<PressurePoint> temperature24hSamples = <PressurePoint>[];
  DayExtreme? todayHighMeasured;
  DayExtreme? todayLowMeasured;
  SocketState socketState = SocketState.stopped;
  String? socketMessage;
  String? setupMessage;
  bool busyWeather = false;
  bool busyForecast = false;
  bool busyLightning = false;
  int historyRetryCount = 0;
  int statsRetryCount = 0;
  late final RainTracker _rain;

  // FB Changed (20261226): when the station list loads, show its name in the
  // health entries. A bound runtime is often made before its station is known.
  void setStation(Station? value) {
    station = value;
    if (!isLegacy && value != null) {
      final label = _stationLabel(value);
      health.relabel(dataHealthId, label);
      health.relabel(statsHealthId, '$label statistics');
    }
  }

  // FB Changed (20261226): the old controller private rain day fields forward
  // to the public sawRainTodayFlag and sawRainDay fields.

  // FB Changed (20261226): clears the live data, the histories and the retry
  // counters when the station changes. This is the body of the old station
  // change block in updateProfile.
  void clearForStationChange() {
    observation = null;
    rapidWind = null;
    forecast = null;
    forecastTime = null;
    rainRate = null;
    sawRainTodayFlag = false;
    sawRainDay = null;
    temperature24hAgo = null;
    todayHighMeasured = null;
    todayLowMeasured = null;
    temperatureHistory.clear();
    temperature24hSamples.clear();
    lastStrikes1h = null;
    lastStrikes3h = null;
    lastStrikes1hAt = null;
    lastStrikes3hAt = null;
    lastStrikeAt = null;
    lastStrikeKm = null;
    lastSeaLevelPressure = null;
    pressureHistory.clear();
    pressureDayHistory.clear();
    lightningStats = null;
    lightningStatsTime = null;
    lightningStatsMessage = null;
    historyRetryCount = 0;
    statsRetryCount = 0;
  }

  // FB Changed (20261226): body of the old controller _applyObservation. The
  // caller sends notifyListeners after this returns.
  void applyObservation(Observation observation) {
    var shown = observation;
    final seaLevel = observation.seaLevelPressure;
    if (seaLevel != null && seaLevel > 0) {
      lastSeaLevelPressure = seaLevel;
    } else if (observation.pressure > 0) {
      final derived = seaLevelPressureFrom(
        observation.pressure,
        station?.elevation,
        station?.deviceAgl,
      );
      if (derived != null) {
        lastSeaLevelPressure = derived;
      }
      final kept = derived ?? lastSeaLevelPressure;
      if (kept != null && kept > 0) {
        shown = observation.withPressure(kept, seaLevelPressure: kept);
      }
    }
    if (observation.strikesLast1h != null) {
      lastStrikes1h = observation.strikesLast1h;
      lastStrikes1hAt = observation.time;
    }
    if (observation.strikesLast3h != null) {
      lastStrikes3h = observation.strikesLast3h;
      lastStrikes3hAt = observation.time;
    }
    if (observation.lastStrikeTime != null) {
      lastStrikeAt = observation.lastStrikeTime;
      lastStrikeKm = observation.strikeDistance;
    }
    this.observation = shown;
    rainRate = _rain.add(observation.time, observation.rainAccumulated);
    if (observation.rainAccumulated > 0.02 || observation.precipType != 0) {
      sawRainTodayFlag = true;
      sawRainDay = observation.time;
    }
    addPressurePoint(pressureHistory, shown.time, shown.pressure);
    if (pressureDayHistory.isNotEmpty &&
        !_isToday(pressureDayHistory.last.time)) {
      pressureDayHistory.clear();
    }
    if (_isToday(shown.time)) {
      addPressurePoint(
        pressureDayHistory,
        shown.time,
        shown.pressure,
        keep: const Duration(hours: 26),
      );
    }
    if (observation.temperature.isFinite) {
      temperatureHistory.add(
        PressurePoint(observation.time, observation.temperature),
      );
    }
    while (temperatureHistory.length > 2000) {
      temperatureHistory.removeAt(0);
    }
    health.markOk(dataHealthId, message: 'Live');
  }

  void applyForecast(Forecast? value, DateTime at) {
    forecast = value;
    forecastTime = at;
  }

  DateTime _stationLocalTime(DateTime time) {
    final offset = station?.timezoneOffsetMinutes;
    if (offset == null) {
      return time.toLocal();
    }
    return time.toUtc().add(Duration(minutes: offset));
  }

  bool _isSameStationDay(DateTime a, DateTime b) {
    final left = _stationLocalTime(a);
    final right = _stationLocalTime(b);
    return left.year == right.year &&
        left.month == right.month &&
        left.day == right.day;
  }

  bool _isSameStationMonth(DateTime a, DateTime b) {
    final left = _stationLocalTime(a);
    final right = _stationLocalTime(b);
    return left.year == right.year && left.month == right.month;
  }

  bool _isSameStationYear(DateTime a, DateTime b) {
    final left = _stationLocalTime(a);
    final right = _stationLocalTime(b);
    return left.year == right.year;
  }

  bool _forecastIsCurrentStationDay() {
    final at = forecastTime;
    return forecast != null && at != null && _isSameStationDay(at, now());
  }

  double? _forecastMeasuredRainToday() {
    if (!_forecastIsCurrentStationDay()) {
      return null;
    }
    final current = forecast?.current;
    final value = current?.precipToday;
    if (current == null ||
        value == null ||
        !value.isFinite ||
        value < 0 ||
        current.precipTodayIsRainCheck) {
      return null;
    }
    return value;
  }

  bool get sawRainToday {
    if (_forecastIsCurrentStationDay() &&
        (forecast?.current?.precipMinutesToday ?? 0) > 0) {
      return true;
    }
    final day = sawRainDay;
    if (day == null || !sawRainTodayFlag) {
      return false;
    }
    return _isSameStationDay(day, now());
  }

  double? get measuredRainToday => _forecastMeasuredRainToday();

  double? get nearcastRainToday {
    final obs = observation;
    if (obs != null && _isSameStationDay(obs.time, now())) {
      final finalValue = obs.dayRainFinal;
      if (finalValue != null && finalValue.isFinite && finalValue >= 0) {
        return finalValue;
      }
      if (obs.hasDayRain && obs.dayRain.isFinite && obs.dayRain >= 0) {
        return obs.dayRain;
      }
    }
    final current = _forecastIsCurrentStationDay() ? forecast?.current : null;
    if (current != null && current.precipTodayIsRainCheck) {
      return current.precipToday;
    }
    return null;
  }

  bool get nearcastRainUsesMeasuredFallback {
    if (!_showNearcastRain()) {
      return false;
    }
    final obs = observation;
    if (obs == null || !_isSameStationDay(obs.time, now())) {
      return false;
    }
    final finalValue = obs.dayRainFinal;
    if (finalValue != null && finalValue.isFinite && finalValue >= 0) {
      return false;
    }
    return obs.hasDayRain && obs.dayRain.isFinite && obs.dayRain >= 0;
  }

  double? get rainToday =>
      _showNearcastRain() ? nearcastRainToday : measuredRainToday;

  double? get measuredRainYesterday {
    final current = _forecastIsCurrentStationDay() ? forecast?.current : null;
    if (current == null || current.precipYesterdayIsRainCheck) {
      return null;
    }
    return current.yesterdayRain;
  }

  double? get nearcastRainYesterday {
    final current = _forecastIsCurrentStationDay() ? forecast?.current : null;
    if (current != null && current.precipYesterdayIsRainCheck) {
      return current.yesterdayRain;
    }
    final obs = observation;
    final finalValue = obs?.yesterdayRainFinal;
    if (finalValue != null) {
      return finalValue;
    }
    if (current != null) {
      return current.yesterdayRain;
    }
    return obs?.yesterdayRain;
  }

  double? get rainYesterday =>
      _showNearcastRain() ? nearcastRainYesterday : measuredRainYesterday;

  double? get rainMonth {
    final stats = lightningStats;
    final at = lightningStatsTime;
    if (stats == null || at == null) {
      return null;
    }
    if (!_isSameStationMonth(at, now())) {
      return null;
    }
    return _showNearcastRain() ? stats.rainMonthFinal : stats.rainMonth;
  }

  double? get rainYear {
    final stats = lightningStats;
    final at = lightningStatsTime;
    if (stats == null || at == null) {
      return null;
    }
    if (!_isSameStationYear(at, now())) {
      return null;
    }
    return _showNearcastRain() ? stats.rainYearFinal : stats.rainYear;
  }

  int? get strikesLastHour =>
      lastStrikes1h ?? observation?.strikesLast1h ?? forecast?.current?.lightningLast1h;

  int? get strikesLastThreeHours =>
      lastStrikes3h ?? observation?.strikesLast3h ?? forecast?.current?.lightningLast3h;

  int? _liveStrikeWindowFloor({
    required int? savedCount,
    required DateTime? savedAt,
    required int? observedCount,
    required DateTime? observedAt,
    required DateTime now,
    required int minSeconds,
  }) {
    int? count;
    DateTime? at;
    if (savedCount != null && savedAt != null) {
      count = savedCount;
      at = savedAt;
    } else if (observedCount != null && observedAt != null) {
      count = observedCount;
      at = observedAt;
    }
    if (count == null || count < 0 || at == null) {
      return null;
    }
    if (!_isSameStationDay(at, now)) {
      return null;
    }
    final live = _stationLocalTime(at);
    final sinceMidnight = live.hour * 3600 + live.minute * 60 + live.second;
    if (sinceMidnight < minSeconds) {
      return null;
    }
    return count;
  }

  int? _liveStrikesTodayFloor(DateTime now) {
    final obs = observation;
    int? floor;
    final last1 = _liveStrikeWindowFloor(
      savedCount: lastStrikes1h,
      savedAt: lastStrikes1hAt,
      observedCount: obs?.strikesLast1h,
      observedAt: obs?.time,
      now: now,
      minSeconds: 3600,
    );
    if (last1 != null) {
      floor = last1;
    }
    final last3 = _liveStrikeWindowFloor(
      savedCount: lastStrikes3h,
      savedAt: lastStrikes3hAt,
      observedCount: obs?.strikesLast3h,
      observedAt: obs?.time,
      now: now,
      minSeconds: 10800,
    );
    if (last3 != null && (floor == null || last3 > floor)) {
      floor = last3;
    }
    return floor;
  }

  int? get lightningToday {
    final stats = lightningStats;
    final at = lightningStatsTime;
    if (stats == null || at == null) {
      return _liveStrikesTodayFloor(now());
    }
    final current = now();
    if (!_isSameStationDay(at, current)) {
      return _liveStrikesTodayFloor(current);
    }
    final official = stats.todayCount;
    final liveFloor = _liveStrikesTodayFloor(current);
    if (official == null) {
      return liveFloor;
    }
    return liveFloor != null && liveFloor > official ? liveFloor : official;
  }

  double? get windGustToday {
    final stats = lightningStats;
    final at = lightningStatsTime;
    if (stats == null || at == null) {
      return null;
    }
    final current = now();
    if (!_isSameStationDay(at, current)) {
      return null;
    }
    return stats.windGustToday;
  }

  int? get lightningMonth {
    final stats = lightningStats;
    final at = lightningStatsTime;
    if (stats == null || at == null) {
      return null;
    }
    final current = now();
    if (!_isSameStationMonth(at, current)) {
      return _liveStrikesTodayFloor(current);
    }
    final liveFloor = _liveStrikesTodayFloor(current);
    final official = stats.monthCount;
    if (official == null) {
      return liveFloor;
    }
    return liveFloor != null && liveFloor > official ? liveFloor : official;
  }

  int? get lightningYear {
    final stats = lightningStats;
    final at = lightningStatsTime;
    if (stats == null || at == null) {
      return null;
    }
    final current = now();
    if (!_isSameStationYear(at, current)) {
      return _liveStrikesTodayFloor(current);
    }
    final liveFloor = _liveStrikesTodayFloor(current);
    final official = stats.yearCount;
    if (official == null) {
      return liveFloor;
    }
    return liveFloor != null && liveFloor > official ? liveFloor : official;
  }

  DateTime? get lastLightningTime {
    final socket = lastStrike?.time;
    final observed = lastStrikeAt ?? observation?.lastStrikeTime;
    if (socket == null) {
      return observed;
    }
    if (observed == null) {
      return socket;
    }
    return socket.isAfter(observed) ? socket : observed;
  }

  double? get lastLightningDistance {
    final time = lastLightningTime;
    if (time == null) {
      return null;
    }
    final socket = lastStrike;
    if (socket != null && socket.time == time) {
      return socket.distanceKm;
    }
    return lastStrikeKm ?? observation?.strikeDistance;
  }

  double? get temperatureChange24h {
    final current = observation;
    if (current == null) {
      return null;
    }
    if (!current.temperature.isFinite) {
      return null;
    }
    final windowChange = temperatureChangeFromHistory(
      temperature24hSamples,
      current.time,
      current.temperature,
      const Duration(hours: 24),
      const Duration(minutes: 15),
    );
    if (windowChange != null) {
      return windowChange;
    }
    if (temperature24hAgo != null && temperature24hAgo!.isFinite) {
      return current.temperature - temperature24hAgo!;
    }
    final measured = temperatureChangeFromHistory(
      temperatureHistory,
      current.time,
      current.temperature,
      const Duration(hours: 24),
      const Duration(minutes: 20),
    );
    if (measured != null) {
      return measured;
    }
    final hours = forecast?.hours ?? const <ForecastHour>[];
    if (hours.isNotEmpty) {
      final target = current.time.subtract(const Duration(hours: 24));
      ForecastHour? closest;
      var best = Duration(days: 2);
      for (final hour in hours) {
        final gap = (hour.time.difference(target)).abs();
        if (gap < best) {
          best = gap;
          closest = hour;
        }
      }
      if (closest != null &&
          closest.temperature.isFinite &&
          best <= const Duration(hours: 3)) {
        return current.temperature - closest.temperature;
      }
    }
    return null;
  }

  double? get temperatureChange1h => _temperatureChangeOver(
        const Duration(hours: 1),
        const Duration(minutes: 10),
      );

  double? get temperatureChange10m => _temperatureChangeOver(
        const Duration(minutes: 10),
        const Duration(minutes: 6),
      );

  double? get temperatureRate3h {
    final current = observation;
    if (current == null) {
      return null;
    }
    return temperatureRateFromHistory(
      temperatureHistory,
      current.time,
      current.temperature,
      const Duration(hours: 3),
      const Duration(minutes: 5),
    );
  }

  double? _temperatureChangeOver(Duration span, Duration tolerance) {
    final current = observation;
    if (current == null) {
      return null;
    }
    return temperatureChangeFromHistory(
      temperatureHistory,
      current.time,
      current.temperature,
      span,
      tolerance,
    );
  }

  DayExtreme? get todayHigh {
    final measured = todayHighMeasured;
    final base = measured != null &&
            measured.value.isFinite &&
            _isToday(measured.time)
        ? measured
        : _hourlyHigh();
    final current = observation;
    if (current == null) {
      return base;
    }
    if (!current.temperature.isFinite) {
      return base;
    }
    if (base == null || current.temperature > base.value) {
      return DayExtreme(current.temperature, current.time);
    }
    return base;
  }

  DayExtreme? get todayLow {
    final measured = todayLowMeasured;
    final base = measured != null &&
            measured.value.isFinite &&
            _isToday(measured.time)
        ? measured
        : _hourlyLow();
    final current = observation;
    if (current == null) {
      return base;
    }
    if (!current.temperature.isFinite) {
      return base;
    }
    if (base == null || current.temperature < base.value) {
      return DayExtreme(current.temperature, current.time);
    }
    return base;
  }

  DayExtreme? _hourlyHigh() {
    final hours = _todayHours();
    if (hours.isEmpty) {
      return null;
    }
    ForecastHour? best;
    for (final hour in hours) {
      if (!hour.temperature.isFinite) {
        continue;
      }
      if (best == null || hour.temperature > best.temperature) {
        best = hour;
      }
    }
    if (best == null) {
      return null;
    }
    return DayExtreme(best.temperature, best.time);
  }

  DayExtreme? _hourlyLow() {
    final hours = _todayHours();
    if (hours.isEmpty) {
      return null;
    }
    ForecastHour? best;
    for (final hour in hours) {
      if (!hour.temperature.isFinite) {
        continue;
      }
      if (best == null || hour.temperature < best.temperature) {
        best = hour;
      }
    }
    if (best == null) {
      return null;
    }
    return DayExtreme(best.temperature, best.time);
  }

  bool _isToday(DateTime value) {
    final local = value.toLocal();
    final current = DateTime.now();
    return local.year == current.year &&
        local.month == current.month &&
        local.day == current.day;
  }

  List<ForecastHour> _todayHours() {
    final hours = forecast?.hours ?? const <ForecastHour>[];
    final current = DateTime.now();
    return hours
        .where((hour) {
          final local = hour.time.toLocal();
          return local.year == current.year &&
              local.month == current.month &&
              local.day == current.day;
        })
        .toList(growable: false);
  }

  RapidWind? get liveWind {
    final wind = rapidWind;
    if (wind == null) {
      return null;
    }
    if (!wind.speed.isFinite ||
        wind.speed < 0 ||
        !wind.direction.isFinite ||
        wind.direction < 0 ||
        wind.direction > 360) {
      return null;
    }
    final age = now().toUtc().difference(wind.time.toUtc());
    if (age > const Duration(minutes: 2) ||
        age < const Duration(minutes: -1)) {
      return null;
    }
    final current = observation;
    if (current != null && !wind.time.isAfter(current.time)) {
      return null;
    }
    return wind;
  }
}
