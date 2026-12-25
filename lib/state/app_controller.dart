// Tempest Console
// FB Changed (20261212): created this file. It owns the app state: loaded
// config, profile, WeatherFlow live data, alerts, radar, satellite, storms and
// air quality. Each worker has its own timer, its own guard and its own health
// entry, so one slow source cannot stop the rest.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
// FB Changed (20261220): the radar decode and the ISS pass search run in a
// background isolate.
import 'dart:isolate';
// FB Changed (20261215): the sea level pressure reduction uses powers.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

// FB Changed (20261215): the start log line uses the app name.
import '../core/app_info.dart';
import '../core/health.dart';
// FB Changed (20261220): the ISS pass list is calculated on the device.
import '../core/iss_orbit.dart';
import '../core/log.dart';
import '../core/paths.dart';
import '../core/profile.dart';
import '../core/rate_limit.dart';
// FB Changed (20261225): the Santa tracker route and position maths.
import '../core/santa.dart';
import '../core/secrets.dart';
import '../core/time_format.dart';
import '../core/units.dart';
import '../data/map/land.dart';
// FB Changed (20261225): the controller now gets the bundled border data from
// the shared map data cache, so the direct border loader import is no longer
// needed here. The old note and import line are kept, commented, for history.
// // FB Changed (20261213): the satellite tile draws the bundled country lines.
// import '../data/map/borders.dart';
// FB Changed (20261225): one shared cache holds the bundled map data for the
// controller and the globe widgets.
import '../data/map/map_data_cache.dart';
// FB Changed (20261221): the local radar map draws county lines for
// reference. They come from the US Census TIGERweb service. The city labels
// were removed on request because the list was too small; the old import line
// is kept, commented, for history.
// import '../data/map/us_cities.dart';
import '../data/sources/counties.dart';
// FB Changed (20261213): the local radar tile adds the US Census road image.
import '../data/sources/roads.dart';
import '../data/sources/air.dart';
import '../data/sources/alerts.dart';
import '../data/sources/cyclone.dart';
import '../data/sources/image_source.dart';
// FB Changed (20261213): the local radar tile finds the nearest NWS station.
import '../data/sources/nws_radar.dart';
// FB Changed (20261220): the ISS orbit record and the NEXRAD Level 2 reader.
import '../data/sources/iss_tle.dart';
// FB Changed (20261225): the Santa tracker feed client.
import '../data/sources/santa_feed.dart';
import '../data/sources/nexrad_level2.dart';
import '../data/sources/registry.dart';
import '../data/sources/wms.dart';
import '../data/weatherflow/models.dart';
import '../data/weatherflow/rain.dart';
import '../data/weatherflow/weatherflow_client.dart';
import '../data/weatherflow/weatherflow_socket.dart';
// FB Changed (20261217): the update check reads the latest GitHub release and
// keeps its answer in a small cache file.
import '../data/update/update_cache.dart';
import '../data/update/update_client.dart';
// FB Changed (20261218): the update install downloads, checks, unpacks and
// starts an update.
import '../data/update/update_installer.dart';
import '../ui/layout/layout_spec.dart';
import '../ui/theme/theme_spec.dart';

// FB Changed (20261222): the setup banner for a missing station and a missing
// location. The station lookup fills the latitude and longitude when they are
// empty, so a saved location clears this banner.
const String _stationSetupMessage =
    'Add your station number and WeatherFlow token, or your latitude and '
    'longitude, in Settings.';

class AppController extends ChangeNotifier {
  // FB Changed (20261215): a test can pass a fake WeatherFlow client factory,
  // so the station change test needs no network. The default builds the real
  // client from the token. The old constructor line is kept, commented, for
  // history.
  // AppController({required this.paths, required this.bundle});
  // FB Changed (20261217): a test can also pass an update client, an update
  // cache file and a clock, so the update check needs no network and the
  // once-a-day rule can be tested. The old constructor is kept, commented,
  // for history.
  // AppController({
  //   required this.paths,
  //   required this.bundle,
  //   WeatherFlowClient Function(String token)? weatherFlowClientFor,
  // }) : _weatherFlowClientFor =
  //          weatherFlowClientFor ??
  //          ((token) => WeatherFlowClient(token: token));
  // FB Changed (20261218): a test can also pass an update installer, so the
  // install flow needs no network, helper script or app exit. The old
  // constructor is kept, commented, for history.
  // AppController({
  //   required this.paths,
  //   required this.bundle,
  //   WeatherFlowClient Function(String token)? weatherFlowClientFor,
  //   UpdateClient? updateClient,
  //   UpdateCache? updateCache,
  //   DateTime Function()? now,
  // }) : _weatherFlowClientFor =
  //          weatherFlowClientFor ??
  //          ((token) => WeatherFlowClient(token: token)),
  //      _updateClient = updateClient ?? UpdateClient(),
  //      _injectedUpdateCache = updateCache,
  //      _now = now ?? DateTime.now;
  AppController({
    required this.paths,
    required this.bundle,
    WeatherFlowClient Function(String token)? weatherFlowClientFor,
    UpdateClient? updateClient,
    UpdateCache? updateCache,
    DateTime Function()? now,
    UpdateInstallService? updateInstaller,
    // FB Changed (20261222): a test can pass a fake alert client, so the
    // station change alert reset needs no network. The old constructor stays
    // the same apart from this optional value.
    AlertsClient? alertsClient,
    // FB Changed (20261225): a test can pass its own map data cache, so the
    // test can show the controller and the globes share one load. The app uses
    // the one shared cache instance by default.
    MapDataCache? mapCache,
  }) : _weatherFlowClientFor =
           weatherFlowClientFor ??
           ((token) => WeatherFlowClient(token: token)),
       _updateClient = updateClient ?? UpdateClient(),
       _injectedUpdateCache = updateCache,
       _now = now ?? DateTime.now,
       // FB Changed (20261222): the old initializer line is kept, commented,
       // for history. The comma joins it to the new injected alert client.
       // _updateInstaller = updateInstaller ?? UpdateInstallService();
       _updateInstaller = updateInstaller ?? UpdateInstallService(),
       // FB Changed (20261225): the map data cache owner joins the initializer
       // list. The old last initializer line is kept, commented, for history.
       // The comma joins it to the new map cache field.
       // _injectedAlertsClient = alertsClient;
       _injectedAlertsClient = alertsClient,
       _mapCache = mapCache ?? MapDataCache.instance;

  // FB Changed (20261215): builds the WeatherFlow client for a token.
  final WeatherFlowClient Function(String token) _weatherFlowClientFor;

  // FB Changed (20261217): the update check and its saved answer. Tests can
  // replace both; the real cache file sits in the updates folder under the
  // cache folder.
  final UpdateClient _updateClient;
  final UpdateCache? _injectedUpdateCache;
  final DateTime Function() _now;
  // FB Changed (20261218): the update installer. Tests can replace it.
  final UpdateInstallService _updateInstaller;
  // FB Changed (20261222): the alert client from a test, when one is given.
  final AlertsClient? _injectedAlertsClient;
  UpdateCache get _updateCache =>
      _injectedUpdateCache ??
      UpdateCache(File('${paths.cacheDir.path}/updates/update_check.json'));

  final AppPaths paths;
  final AssetBundle bundle;
  // FB Changed (20261225): the owner of the shared bundled map data cache.
  // The controller fills it at startup and the globe widgets read it.
  final MapDataCache _mapCache;

  final HealthRegistry health = HealthRegistry();
  final SecretStore _secrets = SecretStore();
  final RainTracker _rain = RainTracker();

  Profile profile = Profile();
  String? token;
  String? openAqKey;

  LayoutSpec? layout;
  ThemeSpec? theme;
  LandOutline land = LandOutline(const []);
  // FB Changed (20261213): country lines for the satellite tile. The file is
  // bundled, so this never waits on the network.
  List<List<LatLng>> borders = const <List<LatLng>>[];
  // FB Changed (20261213): state and province lines for the satellite tile.
  // They come from the same bundled Natural Earth set.
  List<List<LatLng>> stateBorders = const <List<LatLng>>[];
  // FB Changed (20261221): the city labels were removed on request because the
  // list was too small. The old field is kept, commented, for history.
  // List<CityReference> usCities = const <CityReference>[];

  List<LayoutSpec> layouts = <LayoutSpec>[];
  List<ThemeSpec> themes = <ThemeSpec>[];
  final Map<String, SourceRegistry> registries = <String, SourceRegistry>{};

  Observation? observation;
  Forecast? forecast;
  RapidWind? rapidWind;
  Strike? lastStrike;
  // FB Changed (20261214): the official daily, monthly and yearly strike
  // totals, plus when they were read. The live counts come from the station.
  LightningStats? lightningStats;
  DateTime? lightningStatsTime;
  String? lightningStatsMessage;
  // FB Changed (20261214): when the last good forecast arrived. The forecast
  // tile shows it in the frame as its update time.
  DateTime? forecastTime;
  double? rainRate;
  // FB Changed (20261213): a day that saw rain or snow keeps that fact, so a
  // wet day below the measurable amount can still say Trace when it is dry
  // again. The flag drops when the local date changes.
  bool _sawRainToday = false;
  DateTime? _sawRainDay;
  // FB Changed (20261214): the live socket sends obs_st, which has no lightning
  // fields. Keep the last values from the REST station report here, so a socket
  // report cannot erase the last strike time, its distance or the 1h/3h counts.
  int? _lastStrikes1h;
  int? _lastStrikes3h;
  // FB Changed (20261223): the time of the REST report that gave the 1h and
  // 3h strike counts. The daily total check uses it to see if those windows
  // are inside today, so a missed midnight rollover cannot make today too low.
  // FB Changed (20261223): each live count now keeps its own report time, so a
  // report with only one count cannot pair the other with an older count or a
  // forecast fallback. The old single time is kept, commented, for history.
  // DateTime? _lastStrikesAt;
  DateTime? _lastStrikes1hAt;
  DateTime? _lastStrikes3hAt;
  DateTime? _lastStrikeAt;
  double? _lastStrikeKm;
  // FB Changed (20261215): the last sea level pressure from the station
  // endpoint. A socket obs_st has only station pressure, so this value stays
  // in use until the next station report gives a new one.
  double? _lastSeaLevelPressure;
  // FB Changed (20261223): the measured rain total now comes only from the
  // REST forecast current block. The WebSocket daily rain baseline is gone.
  // The old fields are kept, commented, for history.
  // // FB Changed (20261223): the station measured day rain when the loaded
  // // forecast arrived, plus the forecast time it belongs to. Live reports add
  // // only rain above this baseline, so the measured total starts at the
  // // forecast value that the Tempest apps show and still follows live rain.
  // double? _forecastMeasuredRainBaseMm;
  // DateTime? _forecastMeasuredRainBaseAt;

  /// FB Changed (20261213): true when the station saw rain or snow today,
  /// even if the day total is zero.
  bool get sawRainToday {
    // FB Changed (20261214): the forecast current block gives the measured
    // rain minutes for today. It says a trace day was wet even when every
    // one-minute step was too small to mark in this run.
    // FB Changed (20261223): use the rain minutes only when the forecast is from
    // the current station day, so yesterday's forecast does not mark today wet.
    // The old line is kept, commented, for history.
    // if ((forecast?.current?.precipMinutesToday ?? 0) > 0) {
    if (_forecastIsCurrentStationDay() &&
        (forecast?.current?.precipMinutesToday ?? 0) > 0) {
      return true;
    }
    final day = _sawRainDay;
    if (day == null || !_sawRainToday) {
      return false;
    }
    // FB Changed (20261223): compare the wet day in station local time with the
    // controller clock, the same day rule as the live rain total. The old line
    // is kept, commented, for history.
    // return _isToday(day);
    return _isSameStationDay(day, _now());
  }

  // FB Changed (20261214): the station API now sends Rain Check (nearcast)
  // rain totals. The measured value is in the forecast current block, with a
  // flag that says if WeatherFlow replaced it with a nearcast value. The rain
  // tile asks for one of these two totals through the profile switch.
  // FB Changed (20261223): NOTE: the measured rain total must come only from
  // the REST forecast current block. The WebSocket obs_st daily rain field
  // (obs_st index 18) can show nearcast data and is wrong for the measured
  // total, so do not use it here again. The old baseline-blend doc lines are
  // kept, commented, for history.
  // // FB Changed (20261223): the measured forecast current total is the total the
  // // Tempest apps show, so it is the starting value when its Rain Check flag is
  // // false. Live station rain above the forecast baseline is added on top, so
  // // the tile still follows live rain. The old live-first doc lines are kept,
  // // commented, for history.
  // // // FB Changed (20261223): the live station report also carries the measured
  // // // local day rain total (obs_st index 18 / precip_accum_local_day). That live
  // // // value now comes first, and the forecast block is the fallback. The old doc
  // // // lines are kept, commented, for history.
  // // // // FB Changed (20261214): the station API now sends Rain Check (nearcast)
  // // // // rain totals. The measured value is in the forecast current block, with a
  // // // // flag that says if WeatherFlow replaced it with a nearcast value. The rain
  // // // // tile asks for one of these two totals through the profile switch.
  // FB Changed (20261223): the measured local day total from the loaded REST
  // forecast, only when it belongs to the current station day and WeatherFlow
  // does not mark it as Rain Check. Null when the REST value is not usable.
  // The WebSocket daily rain value is never a fallback. The old line is kept,
  // commented, for history.
  // not usable, so the live station total is the fallback.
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

  // FB Changed (20261223): the WebSocket rain blending helpers and the live
  // fallback are no longer used, because the WebSocket daily rain value is
  // wrong for the measured total. They are kept, commented, for history.
  /*
  // FB Changed (20261223): the live measured day total when the report has the
  // field, a finite non-negative value, and belongs to the current station day.
  // Null means the live measured total is not usable.
  double? _liveMeasuredRainToday(DateTime now) {
    final live = observation;
    if (live == null ||
        !live.hasDayRain ||
        !live.dayRain.isFinite ||
        live.dayRain < 0 ||
        !_isSameStationDay(live.time, now)) {
      return null;
    }
    return live.dayRain;
  }

  // FB Changed (20261223): capture the station measured day total for the
  // loaded forecast. One baseline exists per forecast time, so a new forecast
  // starts a new baseline instead of counting old rain twice.
  void _captureForecastMeasuredRainBaseline() {
    final at = forecastTime;
    if (at == null ||
        _forecastMeasuredRainToday() == null ||
        _forecastMeasuredRainBaseAt == at) {
      return;
    }
    final liveValue = _liveMeasuredRainToday(_now());
    if (liveValue == null) {
      return;
    }
    _forecastMeasuredRainBaseMm = liveValue;
    _forecastMeasuredRainBaseAt = at;
  }

  // FB Changed (20261223): add live station rain above the forecast baseline.
  // At the forecast total the value matches the Tempest apps; a later live
  // report that shows more rain raises the shown total at once.
  double _forecastMeasuredRainWithLive(double forecastValue) {
    _captureForecastMeasuredRainBaseline();
    final at = forecastTime;
    final liveValue = _liveMeasuredRainToday(_now());
    if (at == null ||
        _forecastMeasuredRainBaseAt != at ||
        _forecastMeasuredRainBaseMm == null ||
        liveValue == null) {
      return forecastValue;
    }
    final rise = liveValue - _forecastMeasuredRainBaseMm!;
    if (!rise.isFinite || rise <= 0) {
      return forecastValue;
    }
    return forecastValue + rise;
  }
  */

  double? get measuredRainToday {
    // FB Changed (20261223): return only the REST forecast measured total.
    // The WebSocket rain blend and live fallback are kept, commented, for
    // history.
    /*
    // FB Changed (20261223): the forecast current block gives the measured
    // total used by the Tempest apps when its Rain Check flag is false. Use it
    // first and add only new live rain above the baseline captured when the
    // forecast arrived.
    // // FB Changed (20261223): the live station report has the measured local day
    // // rain total (obs_st index 18 / precip_accum_local_day) and updates every
    // // minute. Use it first, so the daily total no longer waits for the 15
    // // minute forecast poll or looks wrong until the app restarts. The forecast
    // // measured value is still the fallback.
    // // final current = forecast?.current;
    // // final value = current?.precipToday;
    // // if (current == null || value == null) {
    // //   return null;
    // // }
    // // if (current.precipTodayIsRainCheck) {
    // //   return null;
    // // }
    // // return value;
    final forecastValue = _forecastMeasuredRainToday();
    if (forecastValue != null) {
      return _forecastMeasuredRainWithLive(forecastValue);
    }
    // final live = observation;
    // if (live != null &&
    //     live.hasDayRain &&
    //     live.dayRain.isFinite &&
    //     live.dayRain >= 0 &&
    //     _isSameStationDay(live.time, _now())) {
    //   return live.dayRain;
    // }
    final liveValue = _liveMeasuredRainToday(_now());
    if (liveValue != null) {
      return liveValue;
    }
    final current = _forecastIsCurrentStationDay() ? forecast?.current : null;
    final value = current?.precipToday;
    if (current == null || value == null) {
      return null;
    }
    if (current.precipTodayIsRainCheck) {
      return null;
    }
    return value;
    */
    return _forecastMeasuredRainToday();
  }

  double? get nearcastRainToday {
    // FB Changed (20261223): the live Nearcast daily field is dayRainFinal. If
    // it is missing, or the station report is not from today, use the live
    // measured daily field on the same report, so the Nearcast total still
    // updates every minute instead of waiting for the forecast poll. The
    // forecast Rain Check value stays the fallback when no live total is
    // usable. The old lines are kept, commented, for history.
    // final obs = observation;
    // final finalValue = obs?.dayRainFinal;
    // if (finalValue != null) {
    //   return finalValue;
    // }
    // final current = forecast?.current;
    // if (current != null && current.precipTodayIsRainCheck) {
    //   return current.precipToday;
    // }
    // return obs?.dayRain;
    final obs = observation;
    if (obs != null && _isSameStationDay(obs.time, _now())) {
      final finalValue = obs.dayRainFinal;
      if (finalValue != null && finalValue.isFinite && finalValue >= 0) {
        return finalValue;
      }
      if (obs.hasDayRain && obs.dayRain.isFinite && obs.dayRain >= 0) {
        return obs.dayRain;
      }
    }
    // FB Changed (20261223): the forecast Rain Check value must come from the
    // current station day, so yesterday's total does not show after midnight.
    // The old line is kept, commented, for history.
    // final current = forecast?.current;
    final current = _forecastIsCurrentStationDay() ? forecast?.current : null;
    if (current != null && current.precipTodayIsRainCheck) {
      return current.precipToday;
    }
    return null;
  }

  // FB Changed (20261223): true when the Nearcast setting is on but the live
  // Rain Check daily field is missing, so the shown total is the live measured
  // station total. The rain tile uses this to show a label that matches the
  // source instead of saying Nearcast.
  bool get nearcastRainUsesMeasuredFallback {
    if (!profile.showNearcastRain) {
      return false;
    }
    final obs = observation;
    if (obs == null || !_isSameStationDay(obs.time, _now())) {
      return false;
    }
    final finalValue = obs.dayRainFinal;
    if (finalValue != null && finalValue.isFinite && finalValue >= 0) {
      return false;
    }
    return obs.hasDayRain && obs.dayRain.isFinite && obs.dayRain >= 0;
  }

  double? get rainToday =>
      profile.showNearcastRain ? nearcastRainToday : measuredRainToday;

  // FB Changed (20261214): yesterday follows the same rule. Its flag is
  // separate from today's, so a Rain Check yesterday never passes as measured.
  // The old getters are kept for history.
  // double? get measuredRainYesterday => forecast?.current?.yesterdayRain;
  //
  // double? get nearcastRainYesterday {
  //   final obs = observation;
  //   final finalValue = obs?.yesterdayRainFinal;
  //   if (finalValue != null) {
  //     return finalValue;
  //   }
  //   final current = forecast?.current;
  //   if (current != null) {
  //     return current.yesterdayRain;
  //   }
  //   return obs?.yesterdayRain;
  // }
  double? get measuredRainYesterday {
    // FB Changed (20261223): the forecast yesterday value must come from the
    // current station day, so yesterday's forecast does not describe today's
    // yesterday after midnight. The old line is kept, commented, for history.
    // final current = forecast?.current;
    final current = _forecastIsCurrentStationDay() ? forecast?.current : null;
    if (current == null || current.precipYesterdayIsRainCheck) {
      return null;
    }
    return current.yesterdayRain;
  }

  double? get nearcastRainYesterday {
    // FB Changed (20261223): the forecast yesterday value must come from the
    // current station day, so yesterday's forecast does not describe today's
    // yesterday after midnight. The old line is kept, commented, for history.
    // final current = forecast?.current;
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
      profile.showNearcastRain ? nearcastRainYesterday : measuredRainYesterday;

  // FB Changed (20261214): the official statistics give the local rain total
  // for this month and this year. The rain source switch picks the measured or
  // the Rain Check value, the same way as for today's total. A total from an
  // older month or year is null, so a stale response never looks current.
  // The old lines are kept for history.
  // double? get rainMonth => lightningStats?.rainMonth;
  // double? get rainYear => lightningStats?.rainYear;
  double? get rainMonth {
    final stats = lightningStats;
    final at = lightningStatsTime;
    if (stats == null || at == null) {
      return null;
    }
    // FB Changed (20261223): use the controller clock and the station local
    // month, the same period rule as the stats parser. The old device month
    // check is kept, commented, for history.
    // final now = DateTime.now();
    // if (at.year != now.year || at.month != now.month) {
    //   return null;
    // }
    final now = _now();
    if (!_isSameStationMonth(at, now)) {
      return null;
    }
    return profile.showNearcastRain ? stats.rainMonthFinal : stats.rainMonth;
  }

  double? get rainYear {
    final stats = lightningStats;
    final at = lightningStatsTime;
    if (stats == null || at == null) {
      return null;
    }
    // FB Changed (20261223): use the controller clock and the station local
    // year, the same period rule as the stats parser. The old device year
    // check is kept, commented, for history.
    // final now = DateTime.now();
    // if (at.year != now.year) {
    //   return null;
    // }
    final now = _now();
    if (!_isSameStationYear(at, now)) {
      return null;
    }
    return profile.showNearcastRain ? stats.rainYearFinal : stats.rainYear;
  }

  // FB Changed (20261214): the live station object has the official one hour
  // and three hour strike counts. The forecast current block is a fallback for
  // an older station payload. A zero is a real count of no strikes.
  int? get strikesLastHour =>
      _lastStrikes1h ??
      observation?.strikesLast1h ??
      forecast?.current?.lightningLast1h;

  int? get strikesLastThreeHours =>
      _lastStrikes3h ??
      observation?.strikesLast3h ??
      forecast?.current?.lightningLast3h;

  // FB Changed (20261223): the single strike count time is retired. Each count
  // now has its own report time and the window check below uses each one. The
  // old getter is kept, commented, for history.
  // DateTime? get _strikeCountsTime {
  //   final saved = _lastStrikesAt;
  //   if (saved != null) {
  //     return saved;
  //   }
  //   final obs = observation;
  //   if (obs == null) {
  //     return null;
  //   }
  //   if (obs.strikesLast1h != null || obs.strikesLast3h != null) {
  //     return obs.time;
  //   }
  //   return null;
  // }

  // FB Changed (20261223): WeatherFlow stats rows use the station local date.
  // Shift an instant by the station UTC offset in minutes, so a Pi in UTC
  // still shows the right day for a station in another timezone. With no
  // station offset, keep the device local time.
  DateTime _stationLocalTime(DateTime time) {
    final offset = station?.timezoneOffsetMinutes;
    if (offset == null) {
      return time.toLocal();
    }
    return time.toUtc().add(Duration(minutes: offset));
  }

  // FB Changed (20261223): true when two instants fall on the same local day
  // at the station.
  bool _isSameStationDay(DateTime a, DateTime b) {
    final left = _stationLocalTime(a);
    final right = _stationLocalTime(b);
    return left.year == right.year &&
        left.month == right.month &&
        left.day == right.day;
  }

  // FB Changed (20261223): true when two instants fall in the same station
  // local month and year. Month stats use the same station period rule.
  bool _isSameStationMonth(DateTime a, DateTime b) {
    final left = _stationLocalTime(a);
    final right = _stationLocalTime(b);
    return left.year == right.year && left.month == right.month;
  }

  // FB Changed (20261223): true when two instants fall in the same station
  // local year.
  bool _isSameStationYear(DateTime a, DateTime b) {
    final left = _stationLocalTime(a);
    final right = _stationLocalTime(b);
    return left.year == right.year;
  }

  // FB Changed (20261223): true when the loaded forecast belongs to the current
  // station local day. Forecast rain fields describe today, so a forecast from
  // yesterday must not feed today's rain values after midnight.
  bool _forecastIsCurrentStationDay() {
    final at = forecastTime;
    return forecast != null && at != null && _isSameStationDay(at, _now());
  }

  // FB Changed (20261223): one live strike window count is a lower bound for
  // the current station day only when its own report is from today and the
  // whole window is inside today. Forecast fallback counts are not used here.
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

  // FB Changed (20261223): the live 1h and 3h counts are a lower bound for
  // today's total only when their whole window is inside today. The 1h count
  // needs at least one hour since local midnight and the 3h count needs three
  // hours. A report from before midnight, or a window that crosses midnight,
  // is ignored so the new day can start at zero.
  int? _liveStrikesTodayFloor(DateTime now) {
    // FB Changed (20261223): use each count only with its own report time, and
    // ignore forecast fallback counts. The old single report time block is
    // kept, commented, for history.
    // final measured = _strikeCountsTime;
    // if (measured == null) {
    //   return null;
    // }
    // final live = _stationLocalTime(measured);
    // final localNow = _stationLocalTime(now);
    // if (live.year != localNow.year ||
    //     live.month != localNow.month ||
    //     live.day != localNow.day) {
    //   return null;
    // }
    // final sinceMidnight = live.hour * 3600 + live.minute * 60 + live.second;
    // int? floor;
    // final last1 = strikesLastHour;
    // final last3 = strikesLastThreeHours;
    // if (sinceMidnight >= 3600 && last1 != null && last1 >= 0) {
    //   floor = last1;
    // }
    // if (sinceMidnight >= 10800 && last3 != null && last3 >= 0) {
    //   if (floor == null || last3 > floor) {
    //     floor = last3;
    //   }
    // }
    // return floor;
    final obs = observation;
    int? floor;
    final last1 = _liveStrikeWindowFloor(
      savedCount: _lastStrikes1h,
      savedAt: _lastStrikes1hAt,
      observedCount: obs?.strikesLast1h,
      observedAt: obs?.time,
      now: now,
      minSeconds: 3600,
    );
    if (last1 != null) {
      floor = last1;
    }
    final last3 = _liveStrikeWindowFloor(
      savedCount: _lastStrikes3h,
      savedAt: _lastStrikes3hAt,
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

  // FB Changed (20261214): the official statistics totals. A total is null
  // when the stats are missing or were read in an older day, month or year, so
  // a total from before midnight cannot pass as today's count. The next poll
  // fills the new period.
  int? get lightningToday {
    final stats = lightningStats;
    final at = lightningStatsTime;
    if (stats == null || at == null) {
      // FB Changed (20261223): show the live lower bound if valid instead of
      // blank when the official stats have not loaded yet. The old line is
      // kept, commented, for history.
      // return null;
      return _liveStrikesTodayFloor(_now());
    }
    // FB Changed (20261223): use the controller clock, so a test can set the
    // time around midnight.
    // final now = DateTime.now();
    final now = _now();
    // FB Changed (20261223): compare in the station local day, so a Pi in UTC
    // still matches a US station's stats row. The old device day check is kept,
    // commented, for history.
    // if (at.year != now.year || at.month != now.month || at.day != now.day) {
    //   return null;
    // }
    if (!_isSameStationDay(at, now)) {
      return _liveStrikesTodayFloor(now);
    }
    // FB Changed (20261223): the live station counts can be ahead of the
    // daily stats row during a storm. When the 1h or 3h window is wholly
    // inside today, the live count is a lower bound for today's total, so the
    // tile never shows a daily total below it. The old return line is kept,
    // commented, for history.
    // return stats.todayCount;
    final official = stats.todayCount;
    // FB Changed (20261223): compute the live lower bound before the missing
    // daily row check, so it can fill a blank total. The old null check and old
    // liveFloor line are kept, commented, for history.
    // if (official == null) {
    //   return null;
    // }
    // final liveFloor = _liveStrikesTodayFloor(now);
    final liveFloor = _liveStrikesTodayFloor(now);
    if (official == null) {
      return liveFloor;
    }
    return liveFloor != null && liveFloor > official ? liveFloor : official;
  }

  // FB Changed (20261223): today's highest gust gets the same day check as the
  // strike counts, so a stats object loaded before midnight cannot show
  // yesterday's gust after midnight.
  double? get windGustToday {
    final stats = lightningStats;
    final at = lightningStatsTime;
    if (stats == null || at == null) {
      return null;
    }
    final now = _now();
    // FB Changed (20261223): compare in the station local day, the same day
    // the stats row uses. The old line is kept, commented, for history.
    // if (at.year != now.year || at.month != now.month || at.day != now.day) {
    //   return null;
    // }
    if (!_isSameStationDay(at, now)) {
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
    // FB Changed (20261223): use the controller clock and the station local
    // month, the same period rule as the stats parser. The old device month
    // check is kept, commented, for history.
    // final now = DateTime.now();
    // if (at.year != now.year || at.month != now.month) {
    //   return null;
    // }
    final now = _now();
    if (!_isSameStationMonth(at, now)) {
      // FB Changed (20261223): the live strike floor is also a lower bound for
      // this month, which includes today. The old line returned null; it is
      // kept, commented, for history.
      // return null;
      return _liveStrikesTodayFloor(now);
    }
    // FB Changed (20261223): the live strike floor is also a lower bound for
    // this month, which includes today. The old return line is kept, commented,
    // for history.
    // return stats.monthCount;
    final liveFloor = _liveStrikesTodayFloor(now);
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
    // FB Changed (20261223): use the controller clock and the station local
    // year, the same period rule as the stats parser. The old device year
    // check is kept, commented, for history.
    // final now = DateTime.now();
    // if (at.year != now.year) {
    //   return null;
    // }
    final now = _now();
    if (!_isSameStationYear(at, now)) {
      // FB Changed (20261223): the live strike floor is also a lower bound for
      // this year, which includes today. The old line returned null; it is
      // kept, commented, for history.
      // return null;
      return _liveStrikesTodayFloor(now);
    }
    // FB Changed (20261223): the live strike floor is also a lower bound for
    // this year, which includes today. The old return line is kept, commented,
    // for history.
    // return stats.yearCount;
    final liveFloor = _liveStrikesTodayFloor(now);
    final official = stats.yearCount;
    if (official == null) {
      return liveFloor;
    }
    return liveFloor != null && liveFloor > official ? liveFloor : official;
  }

  /// FB Changed (20261214): the latest strike time from the live socket event
  /// or the station report, whichever is newer.
  DateTime? get lastLightningTime {
    final socket = lastStrike?.time;
    final observed = _lastStrikeAt ?? observation?.lastStrikeTime;
    if (socket == null) {
      return observed;
    }
    if (observed == null) {
      return socket;
    }
    return socket.isAfter(observed) ? socket : observed;
  }

  /// FB Changed (20261214): the distance of the latest strike, in km. A zero
  /// from the station means a strike at or very near the station.
  double? get lastLightningDistance {
    final time = lastLightningTime;
    if (time == null) {
      return null;
    }
    final socket = lastStrike;
    if (socket != null && socket.time == time) {
      return socket.distanceKm;
    }
    return _lastStrikeKm ?? observation?.strikeDistance;
  }

  List<WeatherAlert> alerts = <WeatherAlert>[];
  List<Storm> storms = <Storm>[];
  final Map<String, StormTrack> stormTracks = <String, StormTrack>{};
  AirQuality? air;

  List<ImageFrame> radarFrames = <ImageFrame>[];
  List<ImageFrame> satelliteFrames = <ImageFrame>[];
  LatLngBounds? radarBounds;
  LatLngBounds? satelliteBounds;
  // FB Changed (20261213): the local radar tile keeps its own frame and label,
  // so it can show the nearest station while the national mosaic stays too.
  List<ImageFrame> localRadarFrames = <ImageFrame>[];
  // FB Changed (20261213): the white state line overlay for the super-res
  // local radar. A GIF with its own map does not use it.
  ImageFrame? localRadarBorder;
  // FB Changed (20261213): the white major road overlay for the local radar.
  // The US Census service supplies it; it is kept until the station changes.
  ImageFrame? localRadarRoads;
  // FB Changed (20261221): the county line overlay for the US local radar.
  // The Census service supplies it; it is kept until the station changes.
  ImageFrame? localRadarCounties;
  LatLngBounds? localRadarBounds;
  String? localRadarLabel;
  final List<PressurePoint> pressureHistory = <PressurePoint>[];
  // FB Changed (20261214): today's pressure rows, so the tile can show the
  // day's high and low with the time each happened.
  final List<PressurePoint> pressureDayHistory = <PressurePoint>[];
  // FB Changed (20261213): keep the temperature too, so the temperature tile
  // can show a measured 24-hour change even before the forecast loads.
  final List<PressurePoint> temperatureHistory = <PressurePoint>[];
  double? temperature24hAgo;
  // FB Changed (20261216): the station rows from the hour around the same
  // time yesterday. The 24 hour difference picks the row nearest the current
  // reading time minus 24 hours, so it keeps the right minute between the half
  // hour history refreshes. The old single value above stays as the fallback.
  final List<PressurePoint> temperature24hSamples = <PressurePoint>[];
  DayExtreme? todayHighMeasured;
  DayExtreme? todayLowMeasured;

  // FB Changed (20261214): each image tile shows the last successful fetch and
  // warns when the newest image has not changed. A small hash of the newest
  // frame tells a real new scan from a repeated copy.
  ImageFreshness radarFreshness = const ImageFreshness();
  ImageFreshness localRadarFreshness = const ImageFreshness();
  ImageFreshness satelliteFreshness = const ImageFreshness();
  int? _radarImageHash;
  int? _localRadarImageHash;
  int? _satelliteImageHash;
  String? radarMessage;
  String? satelliteMessage;
  // FB Changed (20261213): a message just for the local radar tile.
  String? localRadarMessage;
  // FB Changed (20261220): the ISS spotting tile. The passes are calculated
  // on this device from the saved CelesTrak orbit record for the station
  // location or the custom point in the ISS dialog.
  List<IssPass> issPasses = <IssPass>[];
  DateTime? issPassesAt;
  DateTime? issTleEpochUtc;
  String? issMessage;
  bool issBusy = false;
  IssTle? _issTle;
  DateTime? _issTleFetchedAt;
  bool _busyIss = false;
  int _issRun = 0;
  bool _issPending = false;
  // FB Changed (20261220): one-shot timer that calculates the pass list again
  // after the next pass sets. It uses the saved orbit record, so this needs
  // no network call.
  Timer? _issRecompute;
  // FB Changed (20261225): the Santa tracker tile. The route comes from the
  // Google Santa Tracker feed and is saved for six hours. Santa's position and
  // presents are calculated on this device from the route.
  DateTime? santaFetchedAtUtc;
  String? santaMessage;
  bool santaBusy = false;
  bool santaUsingFallback = false;
  List<SantaStop> _santaRawStops = const <SantaStop>[];
  bool _busySanta = false;
  int _santaRun = 0;
  String? alertsMessage;
  String? stormMessage;
  String? airMessage;

  SocketState socketState = SocketState.stopped;
  String? socketMessage;
  String? setupMessage;
  bool ready = false;
  // FB Changed (20261217): the update state shown by the orange dot in the
  // top bar and the Updates section in Settings. availableUpdate is the newer
  // release found for this platform. updateLastCheckedUtc is the time of the
  // last try, so the app asks GitHub no more than once in 24 hours.
  // updateError holds the last failure in plain words and is cleared by the
  // next good check. _disposed stops a late answer from notifying listeners
  // after the app closes.
  // FB Changed (20261220): updateLastCheckedUtc is the time of the last check
  // and now only feeds the Settings line. Checks run at launch and every 12
  // hours after that.
  UpdateInfo? availableUpdate;
  bool updateChecking = false;
  String? updateError;
  DateTime? updateLastCheckedUtc;
  // FB Changed (20261220): the repeat update check runs every 12 hours while
  // the app stays open. Before this the app checked only at start, so a Pi
  // that stays on never checked again. The timer is separate from the data
  // timers in _timers, so a config reload does not cancel it.
  Timer? _updateTimer;
  bool _disposed = false;
  // FB Changed (20261218): the update install state shown in the update
  // dialog and the Updates section. updateInstalling is true while a
  // download, check or unpack runs. updateInstallStage is the short stage
  // text, updateInstallProgress is 0..1 for the download, and
  // updateInstallError is the last failure in plain words.
  bool updateInstalling = false;
  String? updateInstallStage;
  double? updateInstallProgress;
  String? updateInstallError;
  bool updateInstallRestarting = false;
  String? updateInstallMessage;
  UpdateInstallCancelToken? _installCancel;

  Station? station;

  WeatherFlowClient? _wf;
  WeatherFlowSocket? _socket;
  // FB Changed (20261222): the alert client from a test or the real client.
  // The injected value is kept so bootstrap can choose it.
  AlertsClient? _alertsClient;
  CycloneClient? _cycloneClient;
  AirClient? _airClient;
  ImageSourceLoader? _images;
  // FB Changed (20261213): the official NWS radar station list client.
  NwsRadarClient? _nwsRadar;
  List<RadarSite> _radarSites = <RadarSite>[];
  DateTime? _radarSitesTime;
  // FB Changed (20261220): the official NEXRAD Level 2 client, the saved
  // tilt 1 loop and the last volume key and target. A new scan adds to the
  // loop; the same key reuses it without a download.
  NexradLevel2Client? _nexradClient;
  final List<ImageFrame> _nexradLoop = <ImageFrame>[];
  String? _nexradLastKey;
  String? _nexradStation;
  String? _nexradBoundsKey;
  // FB Changed (20261220): the CelesTrak orbit record client for the ISS.
  IssTleClient? _issClient;
  // FB Changed (20261225): the Santa Tracker route client.
  SantaRouteClient? _santaClient;

  final List<Timer> _timers = <Timer>[];
  // FB Changed (20261215): a retry for the one minute history rows when a
  // five minute fallback row took their place. Three retries at most, five
  // minutes apart, so the tile returns to one minute rows sooner than the
  // half hour refresh.
  Timer? _historyRetry;
  int _historyRetryCount = 0;
  // FB Changed (20261223): a short retry for the station statistics. A failed
  // first load at startup used to wait for the 30 minute timer, so the
  // lightning tile stayed blank or at zero. This retry loads the stats again
  // after 1, 2 and then 5 minutes between tries.
  Timer? _statsRetry;
  int _statsRetryCount = 0;
  // FB Changed (20261212): a source that answers 429 is not called again
  // before the time it gave in Retry-After.
  final Map<String, DateTime> _pauseUntil = <String, DateTime>{};
  DateTime? _configStamp;
  // FB Changed (20261224): guard so the 5 second config check cannot start a
  // second config load while the first one is still reading files. This field
  // is new.
  bool _busyConfig = false;
  bool _busyWeather = false;
  bool _busyForecast = false;
  bool _busyAlerts = false;
  // FB Changed (20261222): each station change starts a new alert run. An
  // answer from an old point checks this number and is thrown away.
  int _alertsRun = 0;
  bool _busyRadar = false;
  bool _busySatellite = false;
  // FB Changed (20261214): guard for the station statistics call.
  bool _busyLightning = false;
  bool _busyStorms = false;
  bool _busyAir = false;
  // FB Changed (20261222): each location change starts a new air run. An
  // answer from an old point checks this number and is thrown away.
  int _airRun = 0;
  // FB Changed (20261213): a source change invalidates an in-flight image
  // request. One pending request runs after the old one finishes.
  int _radarRun = 0;
  int _satelliteRun = 0;
  bool _radarPending = false;
  bool _satellitePending = false;
  // FB Changed (20261213): guards for the local radar worker.
  bool _busyLocalRadar = false;
  int _localRadarRun = 0;
  // FB Changed (20261213): a failed road fetch waits 30 minutes, so a broken
  // Census service is not called again on every four-minute radar poll.
  DateTime? _roadsFailedAt;
  // FB Changed (20261221): the same 30 minute wait for a failed county line
  // fetch.
  DateTime? _countiesFailedAt;
  bool _localRadarPending = false;

  // FB Changed (20261222): this unused getter treated a saved latitude and
  // longitude as a station, which is wrong. The station tiles use the new
  // hasTempestStation getter. The old getter is kept, commented, for history.
  // bool get hasStation =>
  //     (profile.latitude != null && profile.longitude != null) ||
  //     station != null;

  // FB Changed (20261222): true when a Tempest station number and token are
  // saved. A saved latitude and longitude alone does not count. The station
  // data tiles read this to say they need a Tempest station when it is not set.
  bool get hasTempestStation =>
      (token ?? '').trim().isNotEmpty && profile.stationId.trim().isNotEmpty;

  LatLng? get stationPoint {
    final lat = profile.latitude ?? station?.latitude;
    final lon = profile.longitude ?? station?.longitude;
    if (lat == null || lon == null) {
      return null;
    }
    return LatLng(lat, lon);
  }

  Future<void> bootstrap() async {
    await paths.seedBuiltins(bundle);
    AppLog.instance.attach(paths.logsDir);
    // FB Changed (20261215): the app name is Tempest Dashboard now. The old
    // log text is kept, commented, for history.
    // AppLog.instance.info('Tempest Console starting');
    // FB Changed (20261216): the log line now includes the release stage.
    // The old line is kept, commented, for history.
    // AppLog.instance.info('$appName starting $appVersionLabel');
    AppLog.instance.info('$appName starting $appVersionWithStage');
    profile = await Profile.load(File('${paths.supportDir.path}/profile.json'));
    token = await _secrets.read(paths.tokenFile);
    openAqKey = await _secrets.read(paths.openAqKeyFile);
    // FB Changed (20261225): the controller now loads the bundled map data
    // through the shared MapDataCache, so the globe widgets reuse the same
    // parsed land and border data without loading the files again. The old
    // direct load lines and their notes are kept, commented, for history.
    // land = await LandOutline.load(bundle);
    // // FB Changed (20261213): load the country boundary lines once, with the
    // // land outline. A missing file leaves an empty list, not an error.
    // borders = (await CountryBorders.load(bundle)).lines;
    // // FB Changed (20261213): the state and province lines load with the
    // // country lines, so the satellite tile never waits on a map service.
    // stateBorders = (await StateBorders.load(bundle)).lines;
    // FB Changed (20261225): the injected cache is used now, so a test can
    // pass its own cache and show the controller and the globes share one
    // load. The old line is kept, commented, for history.
    // final MapData mapData = await MapDataCache.instance.load(bundle);
    final MapData mapData = await _mapCache.load(bundle);
    land = mapData.land;
    borders = mapData.borders;
    stateBorders = mapData.stateBorders;
    // FB Changed (20261221): the city labels were removed on request. The old
    // load line is kept, commented, for history.
    // usCities = (await UsCities.load(bundle)).cities;
    // FB Changed (20261213): old lines kept for history. The config result was
    // reported before its health entry existed, so the strip said "waiting".
    // await _loadConfig();
    // _registerHealth();
    _registerHealth();
    await _loadConfig();
    _registerHealth();
    _images = ImageSourceLoader();
    // FB Changed (20261222): use the injected alert client in tests when one
    // is given. The old line is kept, commented, for history.
    // _alertsClient = AlertsClient();
    _alertsClient = _injectedAlertsClient ?? AlertsClient();
    _cycloneClient = CycloneClient();
    _airClient = AirClient();
    _nwsRadar = NwsRadarClient();
    // FB Changed (20261220): the clients for the NEXRAD Level 2 radar and the
    // ISS orbit record.
    _nexradClient = NexradLevel2Client();
    _issClient = IssTleClient();
    // FB Changed (20261225): the Santa Tracker route client.
    _santaClient = SantaRouteClient();
    ready = true;
    notifyListeners();
    if (token == null || profile.stationId.isEmpty) {
      // FB Changed (20261222): the station banner shows only when no latitude
      // and longitude is saved too. A saved location serves the location
      // tiles, so the banner stays hidden. The old lines are kept, commented,
      // for history.
      // setupMessage =
      //     'Add your station number and WeatherFlow token in Settings.';
      setupMessage = stationPoint == null ? _stationSetupMessage : null;
      health.markDisabled('weatherflow', 'No token or station yet');
      // FB Changed (20261222): the station statistics need a station too, so
      // the health entry says so at once instead of waiting on an empty feed.
      health.markDisabled('lightning', 'No station yet');
    } else {
      await _startWeather();
    }
    // FB Changed (20261212): old line kept for history.
    // _startTimers();
    _startTimers(initial: true);
    // FB Changed (20261217): load the saved update answer and ask GitHub
    // quietly when that answer is a day old or older. The whole update start
    // runs after the call returns, so it never blocks the app start and never
    // shows an error banner.
    unawaited(startUpdateCheck());
  }

  void _registerHealth() {
    health.ensure('weatherflow', 'WeatherFlow');
    // FB Changed (20261214): the lightning statistics feed has its own entry.
    // FB Changed (20261214): the same feed gives the rain month and year
    // totals, so the label names the statistics, not only lightning.
    // health.ensure('lightning', 'Lightning');
    health.ensure('lightning', 'Station statistics');
    health.ensure('alerts', 'Alerts');
    health.ensure('radar', 'Radar');
    health.ensure('satellite', 'Satellite');
    health.ensure('cyclone', 'Tropical storms');
    health.ensure('air', 'Air quality');
    // FB Changed (20261224): the local Config files check does not go stale with
    // time; it reloads when a file changes. The old line is kept, commented,
    // for history.
    // health.ensure('config', 'Config files');
    health.ensure('config', 'Config files', monitorStale: false);
    // FB Changed (20261220): old line kept for history. Like the local radar
    // entry, the ISS health entry is added only when the tile asks for it, so
    // the status strip stays clean for owners without the tile.
    // health.ensure('iss', 'ISS passes');
    for (final source in registries.values.expand(
      (registry) => registry.sources,
    )) {
      if (!source.enabled) {
        health.markDisabled(source.id, source.disabledReason ?? 'Off');
      }
    }
  }

  Future<void> _loadConfig() async {
    // FB Changed (20261224): skip a new config load while one is still running,
    // so the 5 second check cannot overlap slow file reads. This check is new.
    if (_busyConfig) {
      return;
    }
    _busyConfig = true;
    final newLayouts = <LayoutSpec>[];
    final newThemes = <ThemeSpec>[];
    final newRegistries = <String, SourceRegistry>{};
    // FB Changed (20261224): the catch now names the bad config file, so the
    // footer error says which file to fix. This local is new; the loops below
    // set it before each file is read.
    String? loadingFile;
    try {
      for (final file in _jsonFiles(paths.layoutsDir)) {
        // FB Changed (20261224): remember the relative config path for a clear
        // error message. This line is new.
        loadingFile = _configFileLabel(file);
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          newLayouts.add(LayoutSpec.fromJson(decoded));
        }
      }
      for (final file in _jsonFiles(paths.themesDir)) {
        // FB Changed (20261224): remember the file that is being read. This
        // line is new.
        loadingFile = _configFileLabel(file);
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          newThemes.add(ThemeSpec.fromJson(decoded));
        }
      }
      for (final file in _jsonFiles(paths.sourcesDir)) {
        // FB Changed (20261224): remember the file that is being read. This
        // line is new.
        loadingFile = _configFileLabel(file);
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          final registry = SourceRegistry.fromJson(decoded);
          newRegistries[registry.kind] = registry;
        }
      }
      health.markOk(
        'config',
        message:
            '${newLayouts.length} layouts, '
            '${newThemes.length} themes, ${newRegistries.length} source files',
      );
    } catch (error) {
      AppLog.instance.error('Config load failed', error);
      // FB Changed (20261224): name the bad config file in the error message,
      // so the footer bar and Settings point to the file to fix. The old line
      // is kept, commented, for history.
      // health.markError('config', 'A config file is wrong: $error');
      final where = loadingFile == null
          ? 'A config file is wrong'
          : 'Config file $loadingFile is wrong';
      health.markError('config', '$where: $error');
      // FB Changed (20261224): release the config load guard after a failed
      // load. This line is new.
      _busyConfig = false;
      return;
    }
    if (newLayouts.isNotEmpty) {
      layouts = newLayouts;
      layout = _pickLayout(newLayouts, profile.layoutId);
    }
    if (newThemes.isNotEmpty) {
      themes = newThemes;
      theme = _pickTheme(newThemes, profile.themeId);
    }
    if (newRegistries.isNotEmpty) {
      registries
        ..clear()
        ..addAll(newRegistries);
    }
    _configStamp = _newestStamp();
    // FB Changed (20261212): a new registry can change a poll interval.
    if (_timers.isNotEmpty) {
      _startTimers();
      // FB Changed (20261213): a new layout may add or remove the local radar
      // tile, so start or stop that worker now.
      unawaited(pollLocalRadar());
      // FB Changed (20261220): a new layout may add or remove the ISS tile.
      unawaited(pollIss());
      // FB Changed (20261225): a new layout may add or remove the Santa tile.
      unawaited(pollSanta());
    }
    // FB Changed (20261224): release the config load guard after a good load.
    // This line is new.
    _busyConfig = false;
    notifyListeners();
    // FB Changed (20261214): a new layout may add or remove the lightning
    // tile, so start or stop the statistics worker now.
    // FB Changed (20261214): the rain tile reads the month and year rain
    // totals from the same statistics, so the worker runs for either tile.
    // The old block is kept for history.
    // if (lightningWanted) {
    //   unawaited(_loadLightningStats());
    // } else {
    //   health.ensure('lightning', 'Lightning');
    //   health.markDisabled('lightning', 'No lightning tile');
    // }
    if (statsWanted) {
      unawaited(_loadLightningStats());
    } else {
      // FB Changed (20261223): a layout without stats tiles stops a pending
      // stats retry too. The old lines below still mark the source disabled.
      _statsRetry?.cancel();
      _statsRetry = null;
      _statsRetryCount = 0;
      health.ensure('lightning', 'Station statistics');
      health.markDisabled('lightning', 'No lightning or rain tile');
    }
  }

  LayoutSpec _pickLayout(List<LayoutSpec> list, String id) {
    for (final item in list) {
      if (item.id == id) {
        return item;
      }
    }
    return list.first;
  }

  ThemeSpec _pickTheme(List<ThemeSpec> list, String id) {
    for (final item in list) {
      if (item.id == id) {
        return item;
      }
    }
    return list.first;
  }

  // FB Changed (20261224): a short config path for error messages, such as
  // layouts/main.json, instead of the full computer path. This helper is new.
  String _configFileLabel(File file) {
    final root = paths.supportDir.path.replaceAll('\\', '/');
    final prefix = root.endsWith('/') ? root : '$root/';
    final path = file.path.replaceAll('\\', '/');
    if (path.startsWith(prefix) && path.length > prefix.length) {
      return path.substring(prefix.length);
    }
    return file.uri.pathSegments.isEmpty
        ? file.path
        : file.uri.pathSegments.last;
  }

  List<File> _jsonFiles(Directory dir) {
    try {
      return dir
          .listSync()
          .whereType<File>()
          .where((file) => file.path.toLowerCase().endsWith('.json'))
          .toList(growable: false);
    } on FileSystemException {
      return const <File>[];
    }
  }

  DateTime? _newestStamp() {
    DateTime? newest;
    for (final dir in <Directory>[
      paths.layoutsDir,
      paths.themesDir,
      paths.sourcesDir,
    ]) {
      for (final file in _jsonFiles(dir)) {
        try {
          final stamp = file.lastModifiedSync();
          if (newest == null || stamp.isAfter(newest)) {
            newest = stamp;
          }
        } on FileSystemException {
          continue;
        }
      }
    }
    return newest;
  }

  Future<void> _startWeather() async {
    _wf?.close();
    // FB Changed (20261215): the client factory builds the real client in the
    // app and the fake client in a test. The old line is kept, commented, for
    // history.
    // _wf = WeatherFlowClient(token: token!);
    _wf = _weatherFlowClientFor(token!);
    final stationId = int.tryParse(profile.stationId);
    if (stationId == null) {
      setupMessage = 'The station number must be digits only.';
      health.markError('weatherflow', setupMessage!);
      notifyListeners();
      return;
    }
    try {
      final list = await _wf!.stations();
      Station? found;
      for (final item in list) {
        if (item.id == stationId) {
          found = item;
          break;
        }
      }
      // FB Changed (20261212): never fall back to another station. A typo in
      // the station number must say so, not show a neighbour's weather.
      if (found == null) {
        throw WeatherFlowException(
          'Station ${profile.stationId} is not on this token. Check the number.',
        );
      }
      // FB Changed (20261222): the station fills the latitude and longitude
      // only when the owner has not set them. If the saved point came from the
      // previous station and the owner did not change it, a new station moves
      // the point to the new station location. The old lines are kept,
      // commented, for history.
      // station = found;
      // profile
      //   ..stationName = found.name
      //   ..latitude = found.latitude
      //   ..longitude = found.longitude;
      final previousStation = station;
      final locationFromStation =
          previousStation != null &&
          profile.latitude == previousStation.latitude &&
          profile.longitude == previousStation.longitude;
      station = found;
      profile.stationName = found.name;
      if ((profile.latitude == null && profile.longitude == null) ||
          locationFromStation) {
        profile
          ..latitude = found.latitude
          ..longitude = found.longitude;
      }
      await _saveProfile();
      health.markOk('weatherflow', message: found.name);
      setupMessage = null;
      notifyListeners();
      _startSocket(found);
      unawaited(pollWeather());
      unawaited(pollForecast());
      unawaited(_loadTemperatureHistory());
      // FB Changed (20261214): read the official strike totals for today, this
      // month and this year.
      unawaited(_loadLightningStats());
    } on WeatherFlowException catch (error) {
      AppLog.instance.warn('Station lookup failed: $error');
      health.markError('weatherflow', error.message);
      setupMessage = error.message;
      notifyListeners();
    } catch (error) {
      AppLog.instance.error('Station lookup failed', error);
      health.markError('weatherflow', 'Could not read the station list');
    }
  }

  void _startSocket(Station found) {
    final deviceId = found.deviceId;
    if (deviceId == null || token == null) {
      socketState = SocketState.stopped;
      return;
    }
    _socket?.stop();
    // FB Changed (20261223): the socket construction moved to _makeSocket, so a
    // focused test can use the real controller callbacks without a network
    // connection. The old construction block is kept, commented, for history.
    // _socket = WeatherFlowSocket(
    //   token: token!,
    //   deviceId: deviceId,
    //   onObservation: (observation) {
    //     _applyObservation(observation);
    //   },
    //   onRapidWind: (wind) {
    //     rapidWind = wind;
    //     notifyListeners();
    //   },
    //   onStrike: (strike) {
    //     lastStrike = strike;
    //     notifyListeners();
    //   },
    //   onState: (state, message) {
    //     socketState = state;
    //     socketMessage = message;
    //     notifyListeners();
    //   },
    // );
    _socket = _makeSocket(deviceId);
    _socket!.start();
  }

  // FB Changed (20261223): build a socket wired to the same controller
  // callbacks that production uses. The test hook below calls this without
  // opening a network connection.
  WeatherFlowSocket _makeSocket(int deviceId) {
    return WeatherFlowSocket(
      token: token!,
      deviceId: deviceId,
      onObservation: (observation) {
        _applyObservation(observation);
      },
      onRapidWind: (wind) {
        rapidWind = wind;
        notifyListeners();
      },
      onStrike: (strike) {
        lastStrike = strike;
        notifyListeners();
      },
      onState: (state, message) {
        socketState = state;
        socketMessage = message;
        notifyListeners();
      },
    );
  }

  // FB Changed (20261223): test hook. When a station and token are ready, build
  // the real socket object and keep it on the controller, but do not connect.
  // The test sends raw frames through the socket's real message handler.
  @visibleForTesting
  WeatherFlowSocket? prepareSocketForTest(Station found) {
    final deviceId = found.deviceId;
    if (deviceId == null || token == null) {
      return null;
    }
    _socket?.stop();
    _socket = _makeSocket(deviceId);
    return _socket;
  }

  void _applyObservation(Observation observation) {
    // FB Changed (20261215): the station endpoint gives sea level pressure.
    // The socket obs_st has only station pressure. Keep the last sea level
    // pressure and use it on a socket report, so the tile never flips between
    // the two numbers. With no sea level value yet, the station pressure is
    // the fallback.
    var shown = observation;
    final seaLevel = observation.seaLevelPressure;
    if (seaLevel != null && seaLevel > 0) {
      _lastSeaLevelPressure = seaLevel;
    } else if (observation.pressure > 0) {
      // FB Changed (20261215): a socket obs_st has only station pressure.
      // Derive sea level pressure from it with the station elevation and the
      // device height, the way PiConsole does. Keep the last station sea
      // level value when the station list has no elevation. Station pressure
      // is the last fallback.
      final derived = seaLevelPressureFrom(
        observation.pressure,
        station?.elevation,
        station?.deviceAgl,
      );
      if (derived != null) {
        _lastSeaLevelPressure = derived;
      }
      final kept = derived ?? _lastSeaLevelPressure;
      if (kept != null && kept > 0) {
        shown = observation.withPressure(kept, seaLevelPressure: kept);
      }
    }
    // FB Changed (20261214): keep the station lightning values when a socket
    // obs_st (which has no lightning fields) replaces the REST observation.
    // FB Changed (20261223): remember which report gave the 1h and 3h counts,
    // so the daily total check knows if those windows are inside today. The
    // old lines are kept, commented, for history.
    // if (observation.strikesLast1h != null) {
    //   _lastStrikes1h = observation.strikesLast1h;
    // }
    // if (observation.strikesLast3h != null) {
    //   _lastStrikes3h = observation.strikesLast3h;
    // }
    // FB Changed (20261223): each count keeps its own report time, so a report
    // with only one count cannot pair the other with an older value. The old
    // lines are kept, commented, for history.
    // if (observation.strikesLast1h != null) {
    //   _lastStrikes1h = observation.strikesLast1h;
    // }
    // if (observation.strikesLast3h != null) {
    //   _lastStrikes3h = observation.strikesLast3h;
    // }
    // if (observation.strikesLast1h != null ||
    //     observation.strikesLast3h != null) {
    //   _lastStrikesAt = observation.time;
    // }
    if (observation.strikesLast1h != null) {
      _lastStrikes1h = observation.strikesLast1h;
      _lastStrikes1hAt = observation.time;
    }
    if (observation.strikesLast3h != null) {
      _lastStrikes3h = observation.strikesLast3h;
      _lastStrikes3hAt = observation.time;
    }
    if (observation.lastStrikeTime != null) {
      _lastStrikeAt = observation.lastStrikeTime;
      _lastStrikeKm = observation.strikeDistance;
    }
    // FB Changed (20261215): the shown copy may carry the kept sea level
    // pressure. The old line is kept, commented, for history.
    // this.observation = observation;
    this.observation = shown;
    // FB Changed (20261223): the REST forecast is now the only measured rain
    // source, so no live rain baseline is captured from the socket report. The
    // old call is kept, commented, for history.
    // _captureForecastMeasuredRainBaseline();
    rainRate = _rain.add(observation.time, observation.rainAccumulated);
    // FB Changed (20261213): a measured rate or a precipitation type marks
    // the day as wet, so the tile can say Trace after the rain stops.
    if (observation.rainAccumulated > 0.02 || observation.precipType != 0) {
      _sawRainToday = true;
      _sawRainDay = observation.time;
    }
    // FB Changed (20261215): keep one minute pressure rows for the three hour
    // trend and the line graph. The old 120 row cap is kept, commented, for
    // history.
    // pressureHistory.add(PressurePoint(observation.time, observation.pressure));
    // while (pressureHistory.length > 120) {
    //   pressureHistory.removeAt(0);
    // }
    addPressurePoint(pressureHistory, shown.time, shown.pressure);
    // FB Changed (20261214): add the live report to today's rows. A row from
    // an earlier day clears the list, so the day starts clean.
    if (pressureDayHistory.isNotEmpty &&
        !_isToday(pressureDayHistory.last.time)) {
      pressureDayHistory.clear();
    }
    // FB Changed (20261215): the day check uses the shown report. The old
    // line is kept, commented, for history.
    // if (_isToday(observation.time)) {
    if (_isToday(shown.time)) {
      // FB Changed (20261215): a second reading in the same minute replaces
      // the first, so the day rows stay one per minute. The old line is
      // kept, commented, for history.
      // pressureDayHistory.add(
      //   PressurePoint(observation.time, observation.pressure),
      // );
      addPressurePoint(
        pressureDayHistory,
        shown.time,
        shown.pressure,
        keep: const Duration(hours: 26),
      );
    }
    // FB Changed (20261215): a bad temperature value must not enter the trend
    // history and poison the tile. The old line is kept, commented, for
    // history.
    // temperatureHistory.add(
    //   PressurePoint(observation.time, observation.temperature),
    // );
    if (observation.temperature.isFinite) {
      temperatureHistory.add(
        PressurePoint(observation.time, observation.temperature),
      );
    }
    while (temperatureHistory.length > 2000) {
      temperatureHistory.removeAt(0);
    }
    health.markOk('weatherflow', message: 'Live');
    notifyListeners();
  }

  /// FB Changed (20261215): send a live report through the same path as the
  /// socket and the station poll. Visible for tests, so the sea level
  /// pressure merge is checked without a network connection.
  @visibleForTesting
  void applyObservationForTest(Observation observation) {
    _applyObservation(observation);
  }

  /// The difference from the same time yesterday, as a signed value in °C.
  /// FB Changed (20261215): the station history value from one minute rows
  /// wins, then the five minute fallback from that fetch, then a measured
  /// value from this session. The nearest forecast hour is the last fallback.
  /// The old doc lines are kept, commented, for history.
  // The forecast hour nearest to 24 hours ago is used first. A measured
  // value is used when this run has watched the station for 23 hours.
  double? get temperatureChange24h {
    final current = observation;
    if (current == null) {
      return null;
    }
    // FB Changed (20261215): a bad current temperature gives no 24 hour change
    // instead of a NaN on the tile.
    if (!current.temperature.isFinite) {
      return null;
    }
    // FB Changed (20261213): the station history gives a real value from 24
    // hours ago. It is the best choice when the request succeeds.
    // FB Changed (20261215): ignore a bad stored value instead of returning
    // NaN. The old if block is kept, commented, for history.
    // if (temperature24hAgo != null) {
    //   return current.temperature - temperature24hAgo!;
    // }
    // FB Changed (20261216): pick the station row nearest the current reading
    // time minus 24 hours from the full yesterday window first, so the
    // difference follows the clock between half hour refreshes. An empty or
    // short window falls back to the saved single value below.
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
    // FB Changed (20261215): a measured value from this session comes before
    // the forecast estimate. The old order is kept, commented, for history.
    /*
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
      if (closest != null && best <= const Duration(hours: 3)) {
        return current.temperature - closest.temperature;
      }
    }
    if (temperatureHistory.isEmpty) {
      return null;
    }
    final first = temperatureHistory.first;
    if (current.time.difference(first.time) >= const Duration(hours: 23)) {
      return current.temperature - first.value;
    }
    return null;
    */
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
      // FB Changed (20261215): a bad forecast value gives no change, not NaN.
      // The old if line is kept, commented, for history.
      // if (closest != null && best <= const Duration(hours: 3)) {
      if (closest != null &&
          closest.temperature.isFinite &&
          best <= const Duration(hours: 3)) {
        return current.temperature - closest.temperature;
      }
    }
    return null;
  }

  /// FB Changed (20261214): the measured change over the last hour and the
  /// last ten minutes. The history is filled from the station and from each
  /// live report, so the value is real station data, not a forecast estimate.
  // FB Changed (20261215): the history uses the station's one minute rows, so
  // the trend has the most granular data the station offers.
  double? get temperatureChange1h => _temperatureChangeOver(
    const Duration(hours: 1),
    // A five minute history bucket sits within a few minutes of the target. A
    // 10 minute window no longer calls a 40 minute old sample a one hour trend.
    const Duration(minutes: 10),
  );

  double? get temperatureChange10m => _temperatureChangeOver(
    const Duration(minutes: 10),
    const Duration(minutes: 6),
  );

  // FB Changed (20261216): the PiConsole method. It uses the reading nearest
  // to three hours ago (within five minutes) and divides the change by the
  // actual hours between that reading and now. The result is in °C per hour.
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

  /// Today's high. The station history covers the hours before now and the
  /// hourly forecast covers the rest of today, so the time is real. The live
  /// reading can also set a new high between history refreshes.
  DayExtreme? get todayHigh {
    final measured = todayHighMeasured;
    // FB Changed (20261215): ignore a measured high with a bad value. The old
    // condition is kept, commented, for history.
    // final base = measured != null && _isToday(measured.time)
    final base = measured != null &&
            measured.value.isFinite &&
            _isToday(measured.time)
        ? measured
        : _hourlyHigh();
    final current = observation;
    if (current == null) {
      return base;
    }
    // FB Changed (20261215): a bad live reading must not become the high.
    if (!current.temperature.isFinite) {
      return base;
    }
    if (base == null || current.temperature > base.value) {
      return DayExtreme(current.temperature, current.time);
    }
    return base;
  }

  /// Today's low, with the same history plus forecast coverage.
  DayExtreme? get todayLow {
    final measured = todayLowMeasured;
    // FB Changed (20261215): ignore a measured low with a bad value. The old
    // condition is kept, commented, for history.
    // final base = measured != null && _isToday(measured.time)
    final base = measured != null &&
            measured.value.isFinite &&
            _isToday(measured.time)
        ? measured
        : _hourlyLow();
    final current = observation;
    if (current == null) {
      return base;
    }
    // FB Changed (20261215): a bad live reading must not become the low.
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
    // FB Changed (20261215): skip a forecast hour with a bad temperature. The
    // old loop is kept, commented, for history.
    /*
    var best = hours.first;
    for (final hour in hours) {
      if (hour.temperature > best.temperature) {
        best = hour;
      }
    }
    return DayExtreme(best.temperature, best.time);
    */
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
    // FB Changed (20261215): skip a forecast hour with a bad temperature. The
    // old loop is kept, commented, for history.
    /*
    var best = hours.first;
    for (final hour in hours) {
      if (hour.temperature < best.temperature) {
        best = hour;
      }
    }
    return DayExtreme(best.temperature, best.time);
    */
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

  /// A measured high or low from an earlier day must not show after midnight.
  bool _isToday(DateTime value) {
    final local = value.toLocal();
    final now = DateTime.now();
    return local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
  }

  List<ForecastHour> _todayHours() {
    final hours = forecast?.hours ?? const <ForecastHour>[];
    final now = DateTime.now();
    return hours
        .where((hour) {
          final local = hour.time.toLocal();
          return local.year == now.year &&
              local.month == now.month &&
              local.day == now.day;
        })
        .toList(growable: false);
  }

  Future<void> pollWeather() async {
    // FB Changed (20261212): skip while a 429 pause is active.
    if (_busyWeather || _wf == null || _isPaused('weatherflow')) {
      return;
    }
    _busyWeather = true;
    try {
      final stationId = int.tryParse(profile.stationId);
      if (stationId != null) {
        final latest = await _wf!.latestObservation(stationId);
        if (latest != null) {
          _applyObservation(latest);
        }
      }
    } on RateLimited catch (error) {
      _pauseFor('weatherflow', error);
    } on WeatherFlowException catch (error) {
      health.markError('weatherflow', error.message);
      if (error.fatal) {
        setupMessage = error.message;
      }
    } catch (error) {
      AppLog.instance.error('Observation poll failed', error);
      health.markError('weatherflow', 'Observation request failed');
    } finally {
      _busyWeather = false;
    }
  }

  // FB Changed (20261223): install a loaded REST forecast. The measured rain
  // total reads only this forecast current block, so no live WebSocket rain
  // baseline is captured. The old baseline block is kept, commented, for
  // history.
  void _applyForecast(Forecast? value, DateTime at) {
    /*
    final previousValue = _forecastMeasuredRainToday();
    final previousAt = forecastTime;
    final previousBaselineMm = _forecastMeasuredRainBaseMm;
    final previousBaselineAt = _forecastMeasuredRainBaseAt;
    forecast = value;
    forecastTime = at;
    _forecastMeasuredRainBaseMm = null;
    _forecastMeasuredRainBaseAt = null;
    _captureForecastMeasuredRainBaseline();
    final newValue = _forecastMeasuredRainToday();
    if (newValue != null &&
        previousValue != null &&
        newValue == previousValue &&
        previousBaselineMm != null &&
        previousBaselineAt == previousAt &&
        _forecastMeasuredRainBaseMm != null) {
      _forecastMeasuredRainBaseMm = previousBaselineMm;
      _forecastMeasuredRainBaseAt = at;
    }
    */
    forecast = value;
    forecastTime = at;
  }

  // FB Changed (20261223): test hook for the forecast install path, so a
  // forecast refresh can be checked without a network connection.
  @visibleForTesting
  void applyForecastForTest(Forecast? value, {DateTime? at}) {
    _applyForecast(value, at ?? _now());
  }

  Future<void> pollForecast() async {
    // FB Changed (20261212): skip while a 429 pause is active.
    if (_busyForecast || _wf == null || _isPaused('forecast')) {
      return;
    }
    _busyForecast = true;
    try {
      final stationId = int.tryParse(profile.stationId);
      if (stationId != null) {
        // FB Changed (20261223): the shared forecast path sets the REST
        // forecast and its time. It no longer sets a WebSocket rain baseline,
        // because the measured rain total uses REST only. The old comment and
        // assignment block are kept, commented, for history.
        // // FB Changed (20261223): the shared forecast path now sets the forecast,
        // // its time and the rain baseline. The old assignment block is kept,
        // // commented, for history.
        // forecast = await _wf!.forecast(stationId);
        // // FB Changed (20261214): keep the time of the last good forecast for
        // // the tile frame.
        // // FB Changed (20261223): record the forecast time with the controller
        // // clock, so the station day check uses the same clock. The old line is
        // // kept, commented, for history.
        // // forecastTime = DateTime.now();
        // forecastTime = _now();
        // // FB Changed (20261223): a new forecast starts a new live rain baseline,
        // // so the forecast measured total is the starting point and the old
        // // forecast's baseline is dropped.
        // _forecastMeasuredRainBaseMm = null;
        // _forecastMeasuredRainBaseAt = null;
        // _captureForecastMeasuredRainBaseline();
        final loaded = await _wf!.forecast(stationId);
        _applyForecast(loaded, _now());
        notifyListeners();
      }
    } on RateLimited catch (error) {
      _pauseFor('forecast', error);
    } catch (error) {
      AppLog.instance.warn('Forecast poll failed: $error');
    } finally {
      _busyForecast = false;
    }
  }

  Future<void> pollAlerts() async {
    // FB Changed (20261212): skip while a 429 pause is active.
    if (_busyAlerts || _alertsClient == null || _isPaused('alerts')) {
      return;
    }
    final point = stationPoint;
    if (point == null) {
      return;
    }
    // FB Changed (20261222): remember which station run this poll belongs to.
    // A station change bumps the number and makes this answer old.
    final run = _alertsRun;
    _busyAlerts = true;
    try {
      final registry = registries['alerts'];
      final collected = <WeatherAlert>[];
      var used = 0;
      // FB Changed (20261212): remember a 429 so the coverage message does not
      // replace the pause reason below.
      var paused = false;
      if (registry != null) {
        for (final source in registry.enabled) {
          if (source.bounds != null && !source.bounds!.contains(point)) {
            continue;
          }
          try {
            if (source.adapter == 'nws') {
              // FB Changed (20261222): throw away an answer for an old station.
              // The old lines are kept, commented, for history.
              // collected.addAll(await _alertsClient!.fetchNws(point));
              // used++;
              final fetched = await _alertsClient!.fetchNws(point);
              if (run != _alertsRun) {
                return;
              }
              collected.addAll(fetched);
              used++;
            } else if (source.adapter == 'eccc') {
              final box =
                  source.bounds ??
                  LatLngBounds(
                    south: point.latitude - 2,
                    west: point.longitude - 2,
                    north: point.latitude + 2,
                    east: point.longitude + 2,
                  );
              // FB Changed (20261222): check the station run after this await
              // too. The old lines are kept, commented, for history.
              // collected.addAll(await _alertsClient!.fetchEccc(box));
              // used++;
              final fetched = await _alertsClient!.fetchEccc(box);
              if (run != _alertsRun) {
                return;
              }
              collected.addAll(fetched);
              used++;
            }
          } on RateLimited catch (error) {
            // FB Changed (20261222): an old station's pause must not affect
            // the new station. The old code ran below without this check.
            if (run != _alertsRun) {
              return;
            }
            AppLog.instance.warn('Alert source ${source.id} paused: $error');
            _pauseFor('alerts', error);
            paused = true;
            break;
          } catch (error) {
            // FB Changed (20261222): an old station's failure is not logged
            // against the new station. The old code ran below without a check.
            if (run != _alertsRun) {
              return;
            }
            AppLog.instance.warn('Alert source ${source.id} failed: $error');
          }
        }
      }
      // FB Changed (20261222): a station change while the sources ran makes
      // this list old, so it is not written over the new station's alerts.
      if (run != _alertsRun) {
        return;
      }
      alerts = collected;
      // FB Changed (20261212): old lines kept for history. A 429 message stays.
      // alertsMessage = used == 0 ? 'No alert feed covers this station' : null;
      // if (used > 0) {
      //   health.markOk('alerts', message: '${collected.length} active');
      // } else {
      //   health.markDisabled('alerts', 'No feed for this region');
      // }
      if (!paused) {
        alertsMessage = used == 0 ? 'No alert feed covers this station' : null;
        if (used > 0) {
          health.markOk('alerts', message: '${collected.length} active');
        } else {
          health.markDisabled('alerts', 'No feed for this region');
        }
      }
      notifyListeners();
    } finally {
      // FB Changed (20261222): an old run after a station change must not
      // clear the busy flag of the new run. The old line is kept, commented,
      // for history.
      // _busyAlerts = false;
      if (run == _alertsRun) {
        _busyAlerts = false;
      }
    }
  }

  Future<void> pollStorms() async {
    // FB Changed (20261212): skip while a 429 pause is active.
    if (_busyStorms || _cycloneClient == null || _isPaused('cyclone')) {
      return;
    }
    _busyStorms = true;
    try {
      // FB Changed (20261212): fetch the two storm sources separately. A GDACS
      // timeout must not throw away a good NHC answer, and the other way round.
      var gdacs = const <Storm>[];
      var nhc = const <Storm>[];
      String? firstError;
      // FB Changed (20261212): remember a 429 so a good answer from the other
      // feed does not hide the pause reason.
      var paused = false;
      try {
        gdacs = await _cycloneClient!.fetchGdacs();
      } on RateLimited catch (error) {
        firstError = error.message;
        _pauseFor('cyclone', error);
        paused = true;
      } catch (error) {
        firstError = '$error';
        AppLog.instance.warn('GDACS storm poll failed: $error');
      }
      try {
        nhc = await _cycloneClient!.fetchNhc();
      } on RateLimited catch (error) {
        firstError ??= error.message;
        _pauseFor('cyclone', error);
        paused = true;
      } catch (error) {
        firstError ??= '$error';
        AppLog.instance.warn('NHC storm poll failed: $error');
      }
      final combined = <Storm>[...nhc];
      for (final storm in gdacs) {
        final duplicate = nhc.any(
          (other) =>
              (other.latitude - storm.latitude).abs() < 3 &&
              (other.longitude - storm.longitude).abs() < 3,
        );
        if (!duplicate) {
          combined.add(storm);
        }
      }
      final point = stationPoint;
      if (point != null) {
        combined.sort(
          (a, b) => _distance(point, a).compareTo(_distance(point, b)),
        );
      }
      storms = combined;
      // FB Changed (20261212): do not replace a 429 message with a count.
      if (!paused) {
        stormMessage = combined.isEmpty ? 'No active tropical storms' : null;
      }
      stormTracks.clear();
      for (final storm
          in combined.where((storm) => storm.nhcId != null).take(2)) {
        if (storm.trackKmz != null) {
          final track = await _cycloneClient!.fetchKmz(storm.trackKmz!);
          if (track != null) {
            stormTracks[storm.id] = track;
          }
        }
      }
      // FB Changed (20261212): a pause reason stays on screen and in health.
      if (!paused) {
        if (combined.isEmpty && firstError != null) {
          health.markError('cyclone', firstError);
          stormMessage = firstError;
        } else {
          health.markOk('cyclone', message: '${combined.length} active');
        }
      }
      notifyListeners();
    } on RateLimited catch (error) {
      // A track file can pause the source after the storm list was read.
      _pauseFor('cyclone', error);
    } catch (error) {
      AppLog.instance.error('Storm poll failed', error);
      health.markError('cyclone', 'Storm request failed');
    } finally {
      _busyStorms = false;
    }
  }

  Future<void> pollAir() async {
    // FB Changed (20261212): skip while a 429 pause is active.
    if (_busyAir || _airClient == null || _isPaused('air')) {
      return;
    }
    final point = stationPoint;
    final key = openAqKey;
    if (key == null) {
      airMessage = 'Add a free OpenAQ key in Settings';
      health.markDisabled('air', airMessage!);
      return;
    }
    if (point == null) {
      return;
    }
    // FB Changed (20261222): remember which location run this poll belongs to.
    // A location change bumps the number and makes this answer old.
    final run = ++_airRun;
    _busyAir = true;
    try {
      air = await _airClient!.fetch(point, key);
      // FB Changed (20261222): throw away an answer for an old location.
      if (run != _airRun) {
        return;
      }
      airMessage = air == null ? 'No OpenAQ station within 25 km' : null;
      if (air != null) {
        health.markOk('air', message: air!.stationName);
      } else {
        health.markDisabled('air', airMessage!);
      }
      notifyListeners();
    } on RateLimited catch (error) {
      // FB Changed (20261222): an old location's pause must not affect the new
      // location.
      if (run != _airRun) {
        return;
      }
      _pauseFor('air', error);
    } on AirException catch (error) {
      // FB Changed (20261222): an old location's error must not show for the
      // new location.
      if (run != _airRun) {
        return;
      }
      health.markError('air', error.message);
      airMessage = error.message;
      notifyListeners();
    } catch (error) {
      // FB Changed (20261222): an old location's failure is not shown for the
      // new location.
      if (run != _airRun) {
        return;
      }
      AppLog.instance.error('Air poll failed', error);
      health.markError('air', 'Air request failed');
    } finally {
      // FB Changed (20261222): an old run after a location change must not
      // clear the busy flag of the new run. The old line is kept, commented,
      // for history.
      // _busyAir = false;
      if (run == _airRun) {
        _busyAir = false;
      }
    }
  }

  Future<void> pollRadar() async {
    // FB Changed (20261212): skip while a 429 pause is active.
    if (_images == null || _isPaused('radar')) {
      return;
    }
    if (_busyRadar) {
      // Invalidate the old source's answer and run again when it finishes.
      _radarRun++;
      _radarPending = true;
      return;
    }
    final point = stationPoint;
    if (point == null) {
      return;
    }
    // FB Changed (20261212): old block kept for history. The radar tile can
    // now name a source in its options; otherwise the first source that
    // covers the station is used.
    // final registry = registries['radar'];
    // SourceSpec? source;
    // if (registry != null) {
    //   for (final item in registry.enabled) {
    //     if (item.bounds == null || item.bounds!.contains(point)) {
    //       source = item;
    //       break;
    //     }
    //   }
    // }
    final source = _sourceFor('radar', wanted: _layoutSourceOf('radar'));
    if (source == null) {
      radarFrames = <ImageFrame>[];
      // FB Changed (20261214): no source means no fetch state to show.
      radarFreshness = const ImageFreshness();
      _radarImageHash = null;
      radarMessage = 'Not available in this region';
      health.markDisabled('radar', radarMessage!);
      notifyListeners();
      return;
    }
    if (source.adapter == 'edr-geotiff') {
      radarFrames = <ImageFrame>[];
      // FB Changed (20261214): a disabled source has no fetch state.
      radarFreshness = const ImageFreshness();
      _radarImageHash = null;
      radarMessage = 'OPERA composite needs a free MeteoGate key';
      health.markDisabled('radar', radarMessage!);
      notifyListeners();
      return;
    }
    final run = ++_radarRun;
    _busyRadar = true;
    try {
      final bounds = LatLngBounds(
        south: (point.latitude - 2.4).clamp(-85, 85),
        west: point.longitude - 3.2,
        north: (point.latitude + 2.4).clamp(-85, 85),
        east: point.longitude + 3.2,
      );
      final frames = <ImageFrame>[];
      final count = source.frames <= 1 ? 1 : source.frames;
      final times = WmsUrl.frames(
        count: count,
        stepMinutes: source.frameStepMinutes,
        latency: Duration.zero,
      );
      for (final time in times) {
        try {
          final frame = await _images!.load(
            source: source,
            bounds: bounds,
            width: 900,
            height: 620,
            time: source.urlTemplate.contains('{time}') ? time : null,
          );
          frames.add(frame);
        } on RateLimited {
          // FB Changed (20261212): a 429 from a frame must reach the outer
          // catch so the pause is recorded. It used to be logged and lost.
          rethrow;
        } catch (error) {
          AppLog.instance.warn('Radar frame failed: $error');
          break;
        }
      }
      if (frames.isEmpty) {
        throw SourceHttpException('${source.name} sent no frame');
      }
      if (run != _radarRun) {
        return;
      }
      radarFrames = frames;
      // FB Changed (20261212): a plain image source has no map box, so do not
      // draw the land layer over it; only a geo-referenced WMS frame gets one.
      radarBounds = source.adapter == 'image' ? null : bounds;
      radarMessage = null;
      // FB Changed (20261214): record when the poll succeeded and when the
      // newest image last changed. The same bytes mean the source has no new
      // scan, even if the requested frame time moved forward.
      final freshness = _freshnessAfterFetch(
        radarFreshness,
        _radarImageHash,
        frames.last,
        source.refreshSeconds,
      );
      radarFreshness = freshness.$1;
      _radarImageHash = freshness.$2;
      health.markOk('radar', message: source.name);
      notifyListeners();
    } on RateLimited catch (error) {
      if (run == _radarRun) {
        _pauseFor('radar', error);
      }
    } catch (error) {
      if (run == _radarRun) {
        // FB Changed (20261214): keep the last image but mark the failed
        // fetch, so the tile does not look live.
        radarFreshness = radarFreshness.copyWith(fetchFailed: true);
        radarMessage = '$error';
        health.markError('radar', radarMessage!);
        notifyListeners();
      }
    } finally {
      _busyRadar = false;
      if (_radarPending) {
        _radarPending = false;
        unawaited(pollRadar());
      }
    }
  }

  /// FB Changed (20261214): true when the current layout has a lightning tile.
  /// The statistics worker stays idle for an owner who does not show one.
  bool get lightningWanted {
    final current = layout;
    if (current == null) {
      return false;
    }
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type == 'lightning') {
          return true;
        }
      }
    }
    return false;
  }

  /// FB Changed (20261214): true when the current layout has a rain tile. The
  /// same station statistics carry the month and year rain totals.
  bool get rainWanted {
    final current = layout;
    if (current == null) {
      return false;
    }
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type == 'rain') {
          return true;
        }
      }
    }
    return false;
  }

  /// FB Changed (20261214): true when the current layout has a wind tile. The
  /// same station statistics carry today's highest gust.
  bool get windWanted {
    final current = layout;
    if (current == null) {
      return false;
    }
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type == 'wind') {
          return true;
        }
      }
    }
    return false;
  }

  /// FB Changed (20261214): the statistics worker runs for a lightning tile, a
  /// rain tile or a wind tile, because all three read the same official stats
  /// response. The old line covered lightning and rain only.
  // bool get statsWanted => lightningWanted || rainWanted;
  bool get statsWanted => lightningWanted || rainWanted || windWanted;

  // FB Changed (20261223): the fresh 3 second rapid wind reading for the wind
  // tile. The socket sends rapid_wind every 3 seconds. Older or invalid values
  // are ignored, so a stopped socket falls back to the minute observation.
  RapidWind? get liveWind {
    final wind = rapidWind;
    if (wind == null) {
      return null;
    }
    // FB Changed (20261223): a wind direction outside 0 to 360 is not valid, so
    // it falls back to the station report. The old guard is kept, commented,
    // for history.
    // if (!wind.speed.isFinite || wind.speed < 0 || !wind.direction.isFinite) {
    if (!wind.speed.isFinite ||
        wind.speed < 0 ||
        !wind.direction.isFinite ||
        wind.direction < 0 ||
        wind.direction > 360) {
      return null;
    }
    final age = _now().toUtc().difference(wind.time.toUtc());
    if (age > const Duration(minutes: 2) ||
        age < const Duration(minutes: -1)) {
      return null;
    }
    // FB Changed (20261223): a minute observation newer than the rapid report
    // wins, so an old rapid value cannot hide the fresh station report.
    final current = observation;
    if (current != null && !wind.time.isAfter(current.time)) {
      return null;
    }
    return wind;
  }

  // FB Changed (20261223): returns the newest of several optional data times.
  // The lightning tile uses it to show when its live data last changed.
  DateTime? _newestTime(Iterable<DateTime?> times) {
    DateTime? newest;
    for (final time in times) {
      if (time == null) {
        continue;
      }
      if (newest == null || time.isAfter(newest)) {
        newest = time;
      }
    }
    return newest;
  }

  /// FB Changed (20261214): the time of the data a tile holds. The tile frame
  /// prints it as "Updated HH:MM". The image tiles already print their own
  /// fetch time, and the clock has no data source, so those return null.
  DateTime? updatedForTile(String type) {
    switch (type) {
      case 'radar':
      case 'localRadar':
      case 'satellite':
      case 'clock':
        return null;
      case 'forecast':
        return forecastTime ?? observation?.time;
      case 'alerts':
        return health.lastSuccessOf('alerts') ?? observation?.time;
      case 'cyclone':
        return health.lastSuccessOf('cyclone') ?? observation?.time;
      case 'air':
        return health.lastSuccessOf('air') ?? observation?.time;
      // FB Changed (20261225): the Santa tile shows when its route was fetched.
      case 'santa':
        return santaFetchedAtUtc;
      // FB Changed (20261220): the ISS tile shows when its pass list was
      // calculated in the last seconds.
      case 'iss':
        return issPassesAt;
      // FB Changed (20261214): the wind tile's max gust comes from the
      // statistics, which refresh every 30 minutes. The frame says when those
      // arrived, not the live wind time. The old fall through to the default
      // is kept for history.
      // (no case, fell through to the default)
      // FB Changed (20261223): the frame time must show the live data time,
      // not the 30 minute stats poll time. The wind tile reads live obs_st wind
      // values, and the lightning tile has live strike and observation data
      // too. The old cases are kept, commented, for history.
      // case 'wind':
      //   return lightningStatsTime ?? observation?.time;
      // case 'lightning':
      //   return lightningStatsTime ?? observation?.time;
      // FB Changed (20261223): when the tile shows the live rapid wind stream,
      // its frame time must follow that stream too. The old line is kept,
      // commented, for history.
      // case 'wind':
      //   return observation?.time ?? lightningStatsTime;
      case 'wind':
        return _newestTime(<DateTime?>[
              observation?.time,
              liveWind?.time,
            ]) ??
            lightningStatsTime;
      case 'lightning':
        return _newestTime(<DateTime?>[
              observation?.time,
              lastStrike?.time,
            ]) ??
            lightningStatsTime;
      default:
        return observation?.time;
    }
  }

  /// FB Changed (20261214): a tile can pick its own unit, so two tiles can show
  /// the same weather in different units. An empty or unknown option keeps the
  /// profile choice, so every old layout reads exactly as before and a new
  /// tile follows the owner's default until they change it.
  Units unitsFor(TileSpec tile) {
    return profile.units.copyWith(
      temp: _tempUnitOption(tile),
      wind: _windUnitOption(tile),
      rain: _rainUnitOption(tile),
      pressureUnit: _pressureUnitOption(tile),
    );
  }

  /// Null means the tile has no choice and the profile value stays.
  static TempUnit? _tempUnitOption(TileSpec tile) {
    switch (tile.optionString('tempUnit', '')) {
      case 'c':
        return TempUnit.celsius;
      case 'f':
        return TempUnit.fahrenheit;
      default:
        return null;
    }
  }

  static WindUnit? _windUnitOption(TileSpec tile) {
    switch (tile.optionString('windUnit', '')) {
      case 'mph':
        return WindUnit.mph;
      case 'kph':
        return WindUnit.kph;
      case 'ms':
        return WindUnit.ms;
      default:
        return null;
    }
  }

  static RainUnit? _rainUnitOption(TileSpec tile) {
    switch (tile.optionString('rainUnit', '')) {
      case 'in':
        return RainUnit.inch;
      case 'mm':
        return RainUnit.mm;
      case 'cm':
        return RainUnit.cm;
      default:
        return null;
    }
  }

  static PressureUnit? _pressureUnitOption(TileSpec tile) {
    switch (tile.optionString('pressureUnit', '')) {
      case 'mbar':
        return PressureUnit.mbar;
      case 'hpa':
        return PressureUnit.hpa;
      case 'inhg':
        return PressureUnit.inhg;
      case 'mmhg':
        return PressureUnit.mmhg;
      default:
        return null;
    }
  }

  /// True when the current layout has a local radar tile. The worker stays
  /// idle for every owner who does not use the tile, so no extra data is used.
  bool get localRadarWanted {
    final current = layout;
    if (current == null) {
      return false;
    }
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type == 'localRadar') {
          return true;
        }
      }
    }
    return false;
  }

  /// FB Changed (20261213): loads the official NWS super-resolution base
  /// reflectivity (SR_BREF) for the radar station nearest to the owner's
  /// station. The older RIDGE GIF stays as the first fallback, then the
  /// smallest regional source in the radar registry. The national mosaic tile
  /// does not change.
  // FB Changed (20261220): the primary source is now the official NOAA/NWS
  /// NEXRAD Level 2 volume file for the nearest station. The controller
  /// downloads it, decodes the super-resolution base reflectivity at tilt 1
  /// (the lowest elevation cut) and draws the frames itself. If that fails,
  /// the RIDGE GIF and the smallest regional registry source stay as the
  /// fallbacks. The national mosaic tile does not change.
  Future<void> pollLocalRadar() async {
    if (_images == null || _isPaused('localRadar') || !localRadarWanted) {
      return;
    }
    if (_busyLocalRadar) {
      _localRadarRun++;
      _localRadarPending = true;
      return;
    }
    final point = stationPoint;
    if (point == null) {
      return;
    }
    final run = ++_localRadarRun;
    _busyLocalRadar = true;
    try {
      SourceSpec? source;
      String? label;
      RadarSite? site;
      if (_inNwsCoverage(point)) {
        try {
          final sites = await _radarSitesNow();
          // FB Changed (20261213): old line kept for history. The site is
          // needed again for the RIDGE fallback below.
          // final site = nearestRadarSite(sites, point);
          site = nearestRadarSite(sites, point);
          if (site != null &&
              radarDistanceKm(
                    point.latitude,
                    point.longitude,
                    site.latitude,
                    site.longitude,
                  ) <=
                  460) {
            // FB Changed (20261213): old line kept for history. The RIDGE GIF
            // is the low-bandwidth image, not the super-resolution product.
            // source = ridgeSourceFor(site);
            // label = '${site.id} · ${site.name}';
            // FB Changed (20261220): old lines kept for history. The WMS
            // layer was replaced by the official NEXRAD Level 2 file, which
            // the app decodes and draws at tilt 1.
            // source = superResolutionRadarSourceFor(site, point);
            // label = '${site.id} · ${site.name} · super resolution';
            source = nexradLevel2SourceFor(site, point);
            label = '${site.id} · ${site.name} · NEXRAD Level 2 tilt 1';
          }
        } catch (error) {
          // The registry fallback below is still a usable local view.
          AppLog.instance.warn(
            'NWS radar station list failed (${error.runtimeType})',
          );
        }
      }
      source ??= smallestLocalRadarSource(
        registries['radar']?.enabled ?? const <SourceSpec>[],
        point,
      );
      if (source == null) {
        localRadarFrames = <ImageFrame>[];
        localRadarBorder = null;
        localRadarRoads = null;
        // FB Changed (20261221): the county lines go with the other overlays.
        localRadarCounties = null;
        localRadarBounds = null;
        localRadarLabel = null;
        // FB Changed (20261214): no source means no fetch state to show.
        localRadarFreshness = const ImageFreshness();
        _localRadarImageHash = null;
        localRadarMessage = 'No local radar covers this station';
        health.ensure('localRadar', 'Local radar');
        health.markDisabled('localRadar', localRadarMessage!);
        notifyListeners();
        return;
      }
      var bounds = _localRadarBoundsFor(source, point);
      // FB Changed (20261213): old block kept for history. It loaded one RIDGE
      // image and had one fallback. The new block loads a four-frame
      // super-resolution loop, then tries the RIDGE GIF and the regional
      // registry source in turn. Each failure is logged; the last error is
      // raised only if every source fails.
      // ImageFrame frame;
      // try {
      //   frame = await _images!.load(
      //     source: source,
      //     bounds: bounds,
      //     width: 900,
      //     height: 620,
      //   );
      // } on RateLimited {
      //   rethrow;
      // } catch (error) {
      //   final fallback = smallestLocalRadarSource(
      //     registries['radar']?.enabled ?? const <SourceSpec>[],
      //     point,
      //   );
      //   if (fallback == null || fallback.id == source.id) {
      //     rethrow;
      //   }
      //   AppLog.instance.warn(
      //     'Local radar ${source.id} failed (${error.runtimeType}); '
      //     'using ${fallback.id}',
      //   );
      //   source = fallback;
      //   label = null;
      //   bounds = source.bounds ?? bounds;
      //   frame = await _images!.load(
      //     source: source,
      //     bounds: bounds,
      //     width: 900,
      //     height: 620,
      //   );
      // }
      final primary = source;
      final candidates = <SourceSpec>[primary];
      final labels = <String, String>{primary.id: label ?? primary.name};
      if (site != null) {
        final ridge = ridgeSourceFor(site);
        candidates.add(ridge);
        labels[ridge.id] = '${site.id} · ${site.name}';
      }
      final regional = smallestLocalRadarSource(
        registries['radar']?.enabled ?? const <SourceSpec>[],
        point,
      );
      if (regional != null &&
          !candidates.any((item) => item.id == regional.id)) {
        candidates.add(regional);
        labels[regional.id] = regional.name;
      }
      List<ImageFrame>? frames;
      SourceSpec? chosen;
      Object? lastError;
      for (final candidate in candidates) {
        final candidateBounds = _localRadarBoundsFor(candidate, point);
        try {
          // FB Changed (20261220): old line kept for history. The Level 2
          // source is downloaded, decoded and drawn in this app.
          // frames = await _loadLocalRadarFrames(candidate, candidateBounds);
          frames = candidate.adapter == 'nexrad-l2' && site != null
              ? await _loadNexradLocalRadarFrames(
                  candidate,
                  candidateBounds,
                  site.id,
                )
              : await _loadLocalRadarFrames(candidate, candidateBounds);
          chosen = candidate;
          bounds = candidateBounds;
          break;
        } on RateLimited {
          rethrow;
        } catch (error) {
          lastError = error;
          AppLog.instance.warn(
            'Local radar ${candidate.id} failed (${error.runtimeType})',
          );
        }
      }
      if (frames == null || frames.isEmpty || chosen == null) {
        throw lastError ??
            SourceHttpException('No local radar source answered');
      }
      // FB Changed (20261213): the super-resolution layer has no map. The
      // official NWS state boundary image is drawn over it and recoloured to
      // white. A failure here must not hide the radar, so it is only logged.
      ImageFrame? border;
      // FB Changed (20261220): old line kept for history. Both
      // super-resolution views get the map overlays.
      // if (chosen.id.startsWith('noaa_sr_') && _inNwsCoverage(point)) {
      if (_isNexradOverlaySource(chosen.id) && _inNwsCoverage(point)) {
        // State lines do not move. Keep the first copy until the station
        // changes; a failed first fetch is tried again on the next poll.
        border = localRadarBorder;
        if (border == null) {
          try {
            border = await _images!.load(
              source: nwsStateBoundarySource(),
              bounds: bounds,
              width: 900,
              height: _radarFrameHeight(bounds),
            );
          } catch (error) {
            AppLog.instance.warn('Local radar state lines failed ($error)');
          }
        }
      }
      if (run != _localRadarRun) {
        return;
      }
      localRadarFrames = frames;
      localRadarBorder = border;
      // A plain RIDGE GIF carries its own map, so no land layer is drawn.
      localRadarBounds = chosen.adapter == 'image' ? null : bounds;
      localRadarMessage = null;
      localRadarLabel = labels[chosen.id] ?? chosen.name;
      // FB Changed (20261214): record the fetch and the newest image for the
      // local radar tile, with the same no-new-image rule as the radar tile.
      final freshness = _freshnessAfterFetch(
        localRadarFreshness,
        _localRadarImageHash,
        frames.last,
        chosen.refreshSeconds,
      );
      localRadarFreshness = freshness.$1;
      _localRadarImageHash = freshness.$2;
      health.ensure('localRadar', 'Local radar');
      health.markOk('localRadar', message: localRadarLabel);
      // FB Changed (20261213): show the radar loop before the optional road
      // image starts. A slow Census call must not delay the weather.
      notifyListeners();
      // FB Changed (20261213): major roads from the official US Census
      // TIGERweb service. The lines are white on the dark radar, and roads do
      // not move, so the first copy is kept until the station changes. A
      // failure is only logged and is retried after 30 minutes, not on every
      // four-minute radar poll.
      // FB Changed (20261220): old line kept for history. Both
      // super-resolution views get the map overlays.
      // if (chosen.id.startsWith('noaa_sr_') && _inNwsCoverage(point)) {
      if (_isNexradOverlaySource(chosen.id) && _inNwsCoverage(point)) {
        var roads = localRadarRoads;
        if (roads == null && !_roadsPaused) {
          try {
            roads = await _images!.load(
              source: censusRoadsSourceFor(bounds),
              bounds: bounds,
              width: 900,
              height: _radarFrameHeight(bounds),
            );
            _roadsFailedAt = null;
          } catch (error) {
            _roadsFailedAt = DateTime.now();
            AppLog.instance.warn('Local radar roads failed ($error)');
          }
        }
        if (run == _localRadarRun && roads != null) {
          localRadarRoads = roads;
          notifyListeners();
        }
        // FB Changed (20261221): county lines from the official US Census
        // TIGERweb service, drawn under the state lines. The lines do not
        // move, so the first copy is kept until the station changes. A
        // failure is logged and retried after 30 minutes, like the roads.
        var counties = localRadarCounties;
        if (run == _localRadarRun && counties == null && !_countiesPaused) {
          try {
            counties = await _images!.load(
              source: censusCountiesSourceFor(bounds),
              bounds: bounds,
              width: 900,
              height: _radarFrameHeight(bounds),
            );
            if (run == _localRadarRun) {
              _countiesFailedAt = null;
            }
          } catch (error) {
            // FB Changed (20261221): a failure from an old radar run does not
            // pause the county fetch for the new station.
            if (run == _localRadarRun) {
              _countiesFailedAt = DateTime.now();
            }
            AppLog.instance.warn('Local radar counties failed ($error)');
          }
        }
        // FB Changed (20261221): notify only when a new county copy arrives,
        // not on every poll that reuses the cached copy.
        if (run == _localRadarRun &&
            counties != null &&
            !identical(counties, localRadarCounties)) {
          localRadarCounties = counties;
          notifyListeners();
        }
      }
    } on RateLimited catch (error) {
      if (run == _localRadarRun) {
        health.ensure('localRadar', 'Local radar');
        _pauseFor('localRadar', error);
      }
    } catch (error) {
      if (run == _localRadarRun) {
        AppLog.instance.warn('Local radar failed (${error.runtimeType})');
        // FB Changed (20261213): do not keep an old frame on screen after a
        // failure. The tile shows the message instead of stale weather.
        localRadarFrames = <ImageFrame>[];
        localRadarBorder = null;
        localRadarRoads = null;
        // FB Changed (20261221): the county lines go with the other overlays.
        localRadarCounties = null;
        localRadarBounds = null;
        localRadarLabel = null;
        // FB Changed (20261214): keep the last successful fetch time and mark
        // the fetch as failed, so the tile still says when it last worked.
        localRadarFreshness = localRadarFreshness.copyWith(fetchFailed: true);
        _localRadarImageHash = null;
        localRadarMessage = 'Local radar is not available';
        health.ensure('localRadar', 'Local radar');
        health.markError('localRadar', localRadarMessage!);
        notifyListeners();
      }
    } finally {
      _busyLocalRadar = false;
      if (_localRadarPending) {
        _localRadarPending = false;
        unawaited(pollLocalRadar());
      }
    }
  }

  /// The map box for a local radar source. A source with its own bounds wins;
  /// otherwise the box is centred on the owner's station.
  LatLngBounds _localRadarBoundsFor(SourceSpec source, LatLng point) {
    final bounds = source.bounds;
    if (bounds != null) {
      return bounds;
    }
    return LatLngBounds(
      south: (point.latitude - 2.4).clamp(-85, 85),
      west: point.longitude - 3.2,
      north: (point.latitude + 2.4).clamp(-85, 85),
      east: point.longitude + 3.2,
    );
  }

  /// The frame height that matches a map box. A 900 px width is the base, so
  /// the longitude and latitude scales stay equal.
  int _radarFrameHeight(LatLngBounds bounds) {
    final spanX = (bounds.east - bounds.west).abs();
    final spanY = (bounds.north - bounds.south).abs();
    return (900 *
            (spanY < 0.0001 ? 0.0001 : spanY) /
            (spanX < 0.0001 ? 0.0001 : spanX))
        .round()
        .clamp(320, 1200)
        .toInt();
  }

  /// Loads every frame of a local radar loop. A WMS source uses the frame
  /// times from its registry entry; a GIF source has one fixed URL. The frame
  /// height follows the map box, so the image is not stretched.
  Future<List<ImageFrame>> _loadLocalRadarFrames(
    SourceSpec source,
    LatLngBounds bounds,
  ) async {
    final loader = _images;
    if (loader == null) {
      throw StateError('The image loader is not ready');
    }
    final count = source.frames <= 1 ? 1 : source.frames;
    final times = source.adapter == 'image'
        ? const <DateTime?>[null]
        : WmsUrl.frames(
            count: count,
            stepMinutes: source.frameStepMinutes,
            latency: Duration(
              minutes: source.options['latencyMinutes'] is num
                  ? (source.options['latencyMinutes'] as num).toInt()
                  : 8,
            ),
          );
    // FB Changed (20261213): old lines kept for history. The height is now
    // shared with the state line overlay, so one helper owns the maths.
    // final spanX = (bounds.east - bounds.west).abs();
    // final spanY = (bounds.north - bounds.south).abs();
    // final height = (900 * (spanY < 0.0001 ? 0.0001 : spanY) /
    //         (spanX < 0.0001 ? 0.0001 : spanX))
    //     .round()
    //     .clamp(320, 1200)
    //     .toInt();
    final height = _radarFrameHeight(bounds);
    final frames = <ImageFrame>[];
    for (final time in times) {
      try {
        frames.add(
          await loader.load(
            source: source,
            bounds: bounds,
            width: 900,
            height: height,
            time: time,
          ),
        );
      } on RateLimited {
        rethrow;
      } catch (error) {
        if (frames.isEmpty) {
          rethrow;
        }
        AppLog.instance.warn('Local radar frame failed: $error');
        break;
      }
    }
    if (frames.isEmpty) {
      throw SourceHttpException('${source.name} sent no frame');
    }
    return frames;
  }

  /// FB Changed (20261220): true when the local radar source in use is drawn
  /// by the NEXRAD Level 2 reader. Both super-resolution views get the state
  /// line and road overlays.
  bool _isNexradOverlaySource(String id) =>
      id.startsWith('noaa_sr_') || id.startsWith('noaa_l2_');

  /// FB Changed (20261220): downloads the newest official NEXRAD Level 2
  /// volume file for the station and draws the super-resolution reflectivity
  /// at tilt 1 in a background isolate. The last four decoded scans are kept
  /// for the loop. When the bucket has no newer file, the saved loop comes
  /// back without a new download or decode.
  Future<List<ImageFrame>> _loadNexradLocalRadarFrames(
    SourceSpec source,
    LatLngBounds bounds,
    String stationCode,
  ) async {
    final client = _nexradClient;
    if (client == null) {
      throw StateError('The NEXRAD Level 2 client is not ready');
    }
    final code = stationCode.trim().toUpperCase();
    final ref = await client.latestVolumeRef(code);
    if (ref == null) {
      throw NexradLevel2Exception('No NEXRAD Level 2 file for $code');
    }
    final boundsKey =
        '${bounds.south},${bounds.west},${bounds.north},${bounds.east}';
    final sameTarget = _nexradStation == code && _nexradBoundsKey == boundsKey;
    if (sameTarget && _nexradLastKey == ref.key && _nexradLoop.isNotEmpty) {
      return List<ImageFrame>.from(_nexradLoop);
    }
    final bytes = await client.fetchVolume(ref);
    final height = _radarFrameHeight(bounds);
    final result = await Isolate.run(
      () => decodeAndRenderNexradTilt1(
        NexradRenderRequest(
          key: ref.key,
          bytes: bytes,
          south: bounds.south,
          west: bounds.west,
          north: bounds.north,
          east: bounds.east,
          width: nexradFrameWidth,
          height: height,
        ),
      ),
    );
    final frame = ImageFrame(
      bytes: result.pngBytes,
      time: result.scanUtc,
      sourceId: source.id,
      attribution: source.attribution,
      licence: source.licence,
    );
    if (!sameTarget) {
      _nexradLoop.clear();
      _nexradStation = code;
      _nexradBoundsKey = boundsKey;
    }
    _nexradLastKey = ref.key;
    _nexradLoop.add(frame);
    while (_nexradLoop.length > 4) {
      _nexradLoop.removeAt(0);
    }
    return List<ImageFrame>.from(_nexradLoop);
  }

  /// FB Changed (20261220): true when the current layout has an ISS spotting
  /// tile. The worker stays idle for every owner who does not use the tile.
  bool get issWanted {
    final current = layout;
    if (current == null) {
      return false;
    }
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type == 'iss') {
          return true;
        }
      }
    }
    return false;
  }

  /// FB Changed (20261225): the current time in UTC from the controller clock.
  /// The Santa tile reads the clock here, so a test can set the time and check
  /// the before, during and after trip views.
  DateTime get nowUtc => _now().toUtc();

  /// FB Changed (20261225): a test can put a live route on the controller
  /// without a network call.
  @visibleForTesting
  void setSantaRouteForTest(List<SantaStop> stops) {
    _santaRawStops = List<SantaStop>.unmodifiable(stops);
    santaFetchedAtUtc = _now().toUtc();
    santaUsingFallback = false;
  }

  /// FB Changed (20261225): true when the current layout has a Santa tile.
  /// The worker stays idle for every owner who does not use the tile.
  bool get santaWanted {
    final current = layout;
    if (current == null) {
      return false;
    }
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type == 'santa') {
          return true;
        }
      }
    }
    return false;
  }

  /// FB Changed (20261220): the point used for the ISS pass list. The custom
  /// point in the ISS dialog wins; otherwise the weather station location.
  LatLng? _issPoint() {
    final lat = profile.issLatitude;
    final lon = profile.issLongitude;
    if (lat != null &&
        lon != null &&
        lat.isFinite &&
        lon.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lon >= -180 &&
        lon <= 180) {
      return LatLng(lat, lon);
    }
    return stationPoint;
  }

  /// FB Changed (20261220): true when the ISS list uses a custom point.
  bool get issUsesCustomPoint {
    final lat = profile.issLatitude;
    final lon = profile.issLongitude;
    return lat != null &&
        lon != null &&
        lat.isFinite &&
        lon.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lon >= -180 &&
        lon <= 180;
  }

  /// FB Changed (20261220): the point the ISS pass list is calculated for.
  LatLng? get issLocationPoint => _issPoint();

  /// FB Changed (20261221): the saved orbit record, so the ISS tile map can
  /// show where the station is and the ground track. The field stays private
  /// because only this controller loads and replaces the record.
  IssTle? get issTle => _issTle;

  /// FB Changed (20261220): passes that have not ended yet. The tile and the
  /// dialog use this list, so an ended pass is never shown as the next pass.
  List<IssPass> get issUpcomingPasses {
    final now = DateTime.now().toUtc();
    return issPasses
        .where((pass) => pass.setUtc.isAfter(now))
        .toList(growable: false);
  }

  /// FB Changed (20261220): the next visible pass, or the one in progress.
  IssPass? get issNextPass {
    final upcoming = issUpcomingPasses;
    return upcoming.isEmpty ? null : upcoming.first;
  }

  File get _issTleFile => File('${paths.supportDir.path}/iss_tle.txt');

  Future<CachedIssTle?> _readIssTleCache() async {
    try {
      final file = _issTleFile;
      if (!await file.exists()) {
        return null;
      }
      return decodeCachedIssTle(await file.readAsString());
    } catch (error) {
      AppLog.instance.warn('ISS orbit cache read failed (${error.runtimeType})');
      return null;
    }
  }

  Future<void> _saveIssTleCache(DateTime fetchedAtUtc, IssTle tle) async {
    try {
      await _issTleFile.writeAsString(
        encodeCachedIssTle(fetchedAtUtc, tle),
        flush: true,
      );
    } catch (error) {
      AppLog.instance.warn('ISS orbit cache save failed (${error.runtimeType})');
    }
  }

  /// FB Changed (20261220): calculates the visible ISS passes on the device
  /// for the station location, or for the custom point in the ISS dialog.
  /// The CelesTrak orbit record is saved for six hours, so the app asks for
  /// it at most once per six hours as CelesTrak asks.
  Future<void> pollIss() async {
    if (_issClient == null || _isPaused('iss') || !issWanted) {
      return;
    }
    if (_busyIss) {
      _issRun++;
      _issPending = true;
      return;
    }
    final point = _issPoint();
    if (point == null) {
      issPasses = <IssPass>[];
      // FB Changed (20261222): the message names the latitude and longitude
      // fields now, because the ISS tile works without a station. The old line
      // is kept, commented, for history.
      // issMessage =
      //     'Add your station location in Settings to calculate ISS passes';
      issMessage =
          'Add your latitude and longitude in Settings to calculate ISS passes';
      health.ensure('iss', 'ISS passes');
      health.markDisabled('iss', issMessage!);
      notifyListeners();
      return;
    }
    final run = ++_issRun;
    _busyIss = true;
    issBusy = true;
    notifyListeners();
    try {
      final now = DateTime.now().toUtc();
      var tle = _issTle;
      var fetchedAt = _issTleFetchedAt;
      if (tle == null || fetchedAt == null) {
        final cached = await _readIssTleCache();
        if (cached != null) {
          tle = cached.tle;
          fetchedAt = cached.fetchedAtUtc;
          _issTle = tle;
          _issTleFetchedAt = fetchedAt;
        }
      }
      var note = '';
      final stale =
          fetchedAt == null || now.difference(fetchedAt) >= issTleRefresh;
      if (stale) {
        try {
          final fresh = await _issClient!.fetch();
          if (run != _issRun) {
            return;
          }
          tle = fresh;
          fetchedAt = now;
          _issTle = fresh;
          _issTleFetchedAt = now;
          await _saveIssTleCache(now, fresh);
        } on RateLimited catch (error) {
          AppLog.instance.warn('ISS orbit refresh paused: ${error.message}');
          if (tle == null) {
            rethrow;
          }
          note = 'Orbit data could not refresh; using the saved record.';
        } on IssTleException catch (error) {
          AppLog.instance.warn('ISS orbit refresh failed: ${error.message}');
          if (tle == null) {
            rethrow;
          }
          note = 'Orbit data could not refresh; using the saved record.';
        } catch (error) {
          AppLog.instance.warn(
            'ISS orbit refresh failed (${error.runtimeType})',
          );
          if (tle == null) {
            throw IssTleException('The ISS orbit data is not available');
          }
          note = 'Orbit data could not refresh; using the saved record.';
        }
      }
      if (tle == null) {
        throw IssTleException('The ISS orbit data is not available');
      }
      final tleText = '${tle.name}\n${tle.line1}\n${tle.line2}';
      final days = profile.issDays.clamp(1, 14).toInt();
      final startUtc = DateTime.now().toUtc();
      final passes = await Isolate.run(
        () => calculateIssPassesFor(
          tleText: tleText,
          latitudeDeg: point.latitude,
          longitudeDeg: point.longitude,
          startUtcMs: startUtc.millisecondsSinceEpoch,
          days: days,
        ),
      );
      if (run != _issRun) {
        return;
      }
      final finishedAt = DateTime.now().toUtc();
      issPasses = passes;
      issPassesAt = finishedAt;
      issTleEpochUtc = tle.epochUtc;
      issMessage = note.isEmpty ? null : note;
      health.ensure('iss', 'ISS passes');
      health.markOk(
        'iss',
        message: passes.isEmpty
            ? 'No visible passes in $days days'
            : '${passes.length} visible '
                  '${passes.length == 1 ? 'pass' : 'passes'} in $days days',
      );
      _scheduleIssRecompute(passes, finishedAt);
    } on RateLimited catch (error) {
      if (run == _issRun) {
        AppLog.instance.warn('ISS passes paused: ${error.message}');
        _pauseFor('iss', error);
        // FB Changed (20261220): a slow down answer is a failure, not an empty
        // pass list. Tell the tile when there is nothing to show.
        if (issPasses.isEmpty) {
          issMessage =
              'CelesTrak asked us to slow down. ISS passes will retry later.';
          health.ensure('iss', 'ISS passes');
          health.markError('iss', issMessage!);
        }
      }
    } catch (error) {
      if (run == _issRun) {
        AppLog.instance.warn('ISS passes failed (${error.runtimeType})');
        issPasses = <IssPass>[];
        issMessage = 'ISS passes are not available';
        health.ensure('iss', 'ISS passes');
        health.markError('iss', issMessage!);
      }
    } finally {
      _busyIss = false;
      // FB Changed (20261220): old block kept for history. The busy flag is
      // now cleared on every exit, so a queued call that stops at the guard
      // (tile removed or source paused) cannot leave the dialog busy.
      // if (run == _issRun) {
      //   issBusy = false;
      //   notifyListeners();
      // }
      issBusy = false;
      if (!_disposed) {
        notifyListeners();
      }
      if (_issPending) {
        _issPending = false;
        unawaited(pollIss());
      }
    }
  }

  /// FB Changed (20261220): sets one timer for the end of the current or next
  /// pass, so the list moves on to the next pass without waiting for the six
  /// hour orbit record refresh. With no pass in sight it waits for the orbit
  /// refresh, which also runs the search again.
  void _scheduleIssRecompute(List<IssPass> passes, DateTime now) {
    _issRecompute?.cancel();
    _issRecompute = null;
    final upcoming = passes
        .where((pass) => pass.setUtc.isAfter(now))
        .toList(growable: false);
    var wait = issTleRefresh;
    if (upcoming.isNotEmpty) {
      wait = upcoming.first.setUtc.difference(now) + const Duration(seconds: 30);
      if (wait < const Duration(minutes: 1)) {
        wait = const Duration(minutes: 1);
      }
      if (wait > issTleRefresh) {
        wait = issTleRefresh;
      }
    }
    _issRecompute = Timer(wait, () {
      _issRecompute = null;
      unawaited(pollIss());
    });
  }

  File get _santaRouteFile => File('${paths.supportDir.path}/santa_route.txt');

  Future<CachedSantaRoute?> _readSantaRouteCache() async {
    try {
      final file = _santaRouteFile;
      if (!await file.exists()) {
        return null;
      }
      return decodeSantaRouteCache(await file.readAsString());
    } catch (error) {
      AppLog.instance.warn(
        'Santa route cache read failed (${error.runtimeType})',
      );
      return null;
    }
  }

  Future<void> _saveSantaRouteCache(
    DateTime fetchedAtUtc,
    List<SantaStop> stops,
  ) async {
    try {
      await _santaRouteFile.writeAsString(
        encodeSantaRouteCache(fetchedAtUtc, stops),
        flush: true,
      );
    } catch (error) {
      AppLog.instance.warn(
        'Santa route cache save failed (${error.runtimeType})',
      );
    }
  }

  /// FB Changed (20261225): the route stops for a year's trip window, already
  /// moved to that year's dates. The live route is used when there is one.
  /// Otherwise the built-in fallback route keeps the tile working.
  List<SantaStop> santaStopsForYear(int year) {
    final raw = _santaRawStops;
    if (raw.length >= 2) {
      return skewSantaStops(
        raw,
        fromUtc: santaStartUtc(year),
        toUtc: santaEndUtc(year),
      );
    }
    return fallbackSantaStops(year);
  }

  /// FB Changed (20261225): downloads the Santa tracker route and saves it for
  /// six hours. When the feed cannot be reached the saved route is used. With
  /// no saved route the tile uses the built-in fallback route.
  Future<void> pollSanta() async {
    if (_santaClient == null || _isPaused('santa') || !santaWanted) {
      return;
    }
    if (_busySanta) {
      return;
    }
    final run = ++_santaRun;
    _busySanta = true;
    santaBusy = true;
    if (!_disposed) {
      notifyListeners();
    }
    try {
      final now = DateTime.now().toUtc();
      var raw = _santaRawStops;
      var fetchedAt = santaFetchedAtUtc;
      if (raw.length < 2 || fetchedAt == null) {
        final cached = await _readSantaRouteCache();
        if (run != _santaRun) {
          return;
        }
        if (cached != null) {
          raw = cached.stops;
          fetchedAt = cached.fetchedAtUtc;
          _santaRawStops = raw;
          santaFetchedAtUtc = fetchedAt;
        }
      }
      final stale =
          raw.length < 2 ||
          fetchedAt == null ||
          now.difference(fetchedAt) >= santaRouteRefresh;
      if (!stale) {
        santaUsingFallback = false;
        santaMessage = null;
        health.ensure('santa', 'Santa tracker');
        health.markOk('santa', message: _santaHealthMessage(raw.length));
        return;
      }
      try {
        final fresh = await _santaClient!.fetch();
        if (run != _santaRun) {
          return;
        }
        _santaRawStops = fresh;
        santaFetchedAtUtc = now;
        santaUsingFallback = false;
        santaMessage = null;
        await _saveSantaRouteCache(now, fresh);
        health.ensure('santa', 'Santa tracker');
        health.markOk('santa', message: _santaHealthMessage(fresh.length));
      } on RateLimited catch (error) {
        AppLog.instance.warn('Santa tracker refresh paused: ${error.message}');
        _pauseFor('santa', error);
        if (run == _santaRun) {
          _santaAfterFailure(raw);
        }
      } on SantaFeedException catch (error) {
        AppLog.instance.warn('Santa tracker refresh failed: ${error.message}');
        if (run == _santaRun) {
          _santaAfterFailure(raw);
        }
      } catch (error) {
        AppLog.instance.warn(
          'Santa tracker refresh failed (${error.runtimeType})',
        );
        if (run == _santaRun) {
          _santaAfterFailure(raw);
        }
      }
    } finally {
      _busySanta = false;
      santaBusy = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  // FB Changed (20261225): the short state line for the Santa health entry.
  String _santaHealthMessage(int stops) => 'Live route · $stops stops';

  // FB Changed (20261225): keeps the tile working after a failed refresh. A
  // saved or earlier route stays in use; with no route at all the tile uses the
  // built-in fallback route and the health entry shows the error.
  void _santaAfterFailure(List<SantaStop> raw) {
    health.ensure('santa', 'Santa tracker');
    if (raw.length >= 2) {
      santaUsingFallback = false;
      santaMessage =
          'The Santa tracker could not refresh; using the saved route.';
      health.markOk('santa', message: santaMessage!);
      return;
    }
    santaUsingFallback = true;
    santaMessage =
        'Live Santa tracking is not available. The tile uses the built-in route.';
    health.markError('santa', santaMessage!);
  }

  /// FB Changed (20261220): saves the ISS spotting choices and calculates the
  /// pass list again now. A bad latitude or longitude is rejected with a
  /// FormatException that the dialog shows.
  // FB Changed (20261224): listView sets the default ISS tile view. The old
  // signature is kept, commented, for history.
  // Future<void> updateIssSettings({
  //   int? days,
  //   double? latitude,
  //   double? longitude,
  //   bool useStationLocation = false,
  // }) async {
  Future<void> updateIssSettings({
    int? days,
    double? latitude,
    double? longitude,
    bool useStationLocation = false,
    bool? listView,
  }) async {
    if (days != null) {
      profile.issDays = days.clamp(1, 14);
    }
    // FB Changed (20261224): save the default ISS tile view choice.
    if (listView != null) {
      profile.issListView = listView;
    }
    if (useStationLocation) {
      profile.issLatitude = null;
      profile.issLongitude = null;
    } else if (latitude != null || longitude != null) {
      if (latitude == null ||
          longitude == null ||
          !latitude.isFinite ||
          !longitude.isFinite ||
          latitude < -90 ||
          latitude > 90 ||
          longitude < -180 ||
          longitude > 180) {
        throw const FormatException(
          'Enter a latitude from -90 to 90 and a longitude from -180 to 180.',
        );
      }
      profile.issLatitude = latitude;
      profile.issLongitude = longitude;
    }
    await _saveProfile();
    notifyListeners();
    await pollIss();
  }

  /// The NWS API covers the United States and its territories. The site
  /// distance check still rejects a point that is far from every station.
  // FB Changed (20261213): skip the road call for 30 minutes after a failure.
  bool get _roadsPaused {
    final at = _roadsFailedAt;
    return at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 30);
  }

  // FB Changed (20261221): skip the county line call for 30 minutes after a
  // failure, the same rule as the road overlay.
  bool get _countiesPaused {
    final at = _countiesFailedAt;
    return at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 30);
  }

  bool _inNwsCoverage(LatLng point) =>
      point.latitude >= 17 &&
      point.latitude <= 72 &&
      point.longitude >= -180 &&
      point.longitude <= -60;

  /// The station list changes rarely, so keep it for six hours.
  Future<List<RadarSite>> _radarSitesNow() async {
    final now = DateTime.now().toUtc();
    final stamp = _radarSitesTime;
    if (_radarSites.isNotEmpty &&
        stamp != null &&
        now.difference(stamp) < const Duration(hours: 6)) {
      return _radarSites;
    }
    final client = _nwsRadar;
    if (client == null) {
      throw NwsRadarException('The radar station client is not ready');
    }
    final sites = await client.fetchStations();
    _radarSites = sites;
    _radarSitesTime = now;
    return sites;
  }

  // FB Changed (20261213): a real satellite frame is over 1 MB, while a time
  // with no imagery yet comes back as a flat placeholder of about 4 kB. A
  // frame below this floor is dropped, so the loop never ends on a blank.
  static const int _satelliteBlankBytes = 20000;

  Future<void> pollSatellite() async {
    // FB Changed (20261212): skip while a 429 pause is active.
    if (_images == null || _isPaused('satellite')) {
      return;
    }
    if (_busySatellite) {
      _satelliteRun++;
      _satellitePending = true;
      return;
    }
    final point = stationPoint;
    if (point == null) {
      return;
    }
    // FB Changed (20261212): old block kept for history. The satellite tile
    // can name a source; otherwise the first source that covers the station
    // is used.
    // final registry = registries['satellite'];
    // SourceSpec? source;
    // if (registry != null) {
    //   for (final item in registry.enabled) {
    //     if (item.bounds == null || item.bounds!.contains(point)) {
    //       source = item;
    //       break;
    //     }
    //   }
    // }
    final source = _sourceFor(
      'satellite',
      wanted: _layoutSourceOf('satellite'),
    );
    if (source == null) {
      satelliteFrames = <ImageFrame>[];
      // FB Changed (20261214): no source means no fetch state to show.
      satelliteFreshness = const ImageFreshness();
      _satelliteImageHash = null;
      satelliteMessage = 'No satellite view covers this station';
      health.markDisabled('satellite', satelliteMessage!);
      notifyListeners();
      return;
    }
    final run = ++_satelliteRun;
    _busySatellite = true;
    try {
      final bounds = LatLngBounds(
        south: (point.latitude - 9).clamp(-75, 75),
        west: point.longitude - 13,
        north: (point.latitude + 9).clamp(-75, 75),
        east: point.longitude + 13,
      );
      final count = source.frames <= 1 ? 1 : source.frames;
      final latency = source.options['latencyMinutes'] is num
          ? Duration(minutes: (source.options['latencyMinutes'] as num).toInt())
          : const Duration(minutes: 45);
      final times = WmsUrl.frames(
        count: count,
        stepMinutes: source.frameStepMinutes,
        latency: latency,
      );
      final frames = <ImageFrame>[];
      for (final time in times) {
        try {
          final frame = await _images!.load(
            source: source,
            bounds: bounds,
            width: 960,
            height: 640,
            time: time,
          );
          // FB Changed (20261213): drop a placeholder frame. The old line is
          // kept for history.
          // frames.add(frame);
          if (frame.bytes.length < _satelliteBlankBytes) {
            AppLog.instance.warn(
              'Satellite frame is a blank placeholder and was dropped: $time',
            );
            continue;
          }
          frames.add(frame);
        } on RateLimited {
          // FB Changed (20261212): a 429 from a frame must reach the outer
          // catch so the pause is recorded. It used to be logged and lost.
          rethrow;
        } catch (error) {
          AppLog.instance.warn('Satellite frame failed: $error');
          break;
        }
      }
      if (frames.isEmpty) {
        throw SourceHttpException('${source.name} sent no frame');
      }
      if (run != _satelliteRun) {
        return;
      }
      satelliteFrames = frames;
      satelliteBounds = bounds;
      satelliteMessage = null;
      // FB Changed (20261214): record the fetch and whether the newest image
      // changed. A repeated satellite image says the source has nothing new.
      final freshness = _freshnessAfterFetch(
        satelliteFreshness,
        _satelliteImageHash,
        frames.last,
        source.refreshSeconds,
      );
      satelliteFreshness = freshness.$1;
      _satelliteImageHash = freshness.$2;
      health.markOk('satellite', message: source.name);
      notifyListeners();
    } on RateLimited catch (error) {
      if (run == _satelliteRun) {
        _pauseFor('satellite', error);
      }
    } catch (error) {
      if (run == _satelliteRun) {
        // FB Changed (20261214): keep the last image but mark the failure.
        satelliteFreshness = satelliteFreshness.copyWith(fetchFailed: true);
        satelliteMessage = '$error';
        health.markError('satellite', satelliteMessage!);
        notifyListeners();
      }
    } finally {
      _busySatellite = false;
      if (_satellitePending) {
        _satellitePending = false;
        unawaited(pollSatellite());
      }
    }
  }

  /// FB Changed (20261213): two history reads. One gives the temperature near
  /// this time yesterday, the other gives today's temperatures so far. The
  /// daily high and low times then come from real station data, not from a
  /// guess. A failure is silent and the forecast values remain in use.
  Future<void> _loadTemperatureHistory() async {
    final wf = _wf;
    final stationId = int.tryParse(profile.stationId);
    if (wf == null || stationId == null) {
      return;
    }
    final now = DateTime.now();
    // FB Changed (20261215): a new load replaces any pending five minute
    // retry.
    _historyRetry?.cancel();
    _historyRetry = null;
    // FB Changed (20261215): set when a one minute read was missing and a
    // less granular row or nothing took its place. The end of the load
    // schedules a retry in five minutes.
    var needOneMinuteRetry = false;
    try {
      // FB Changed (20261215): read the same time yesterday at one minute
      // first, so the 24 hour difference uses the one minute rows. When the
      // one minute rows are not available, the old five minute request is the
      // fallback. The old call is kept, commented, for history.
      // final yesterday = await wf.temperaturesBetween(
      //   stationId,
      //   now.toUtc().subtract(const Duration(hours: 24, minutes: 15)),
      //   now.toUtc().subtract(const Duration(hours: 23, minutes: 45)),
      // );
      // FB Changed (20261216): read a full hour around the same time
      // yesterday, from 24h30m ago to 23h30m ago. The extra room keeps the
      // matching minute inside the fetched rows while the clock moves between
      // half hour refreshes. The old 30 minute window is kept, commented, for
      // history.
      // final yesterdayStart = now.toUtc().subtract(
      //   const Duration(hours: 24, minutes: 15),
      // );
      // final yesterdayEnd = now.toUtc().subtract(
      //   const Duration(hours: 23, minutes: 45),
      // );
      final yesterdayStart = now.toUtc().subtract(
        const Duration(hours: 24, minutes: 30),
      );
      final yesterdayEnd = now.toUtc().subtract(
        const Duration(hours: 23, minutes: 30),
      );
      var yesterday = const <TemperatureSample>[];
      try {
        yesterday = await wf.temperaturesBetween(
          stationId,
          yesterdayStart,
          yesterdayEnd,
          bucket: 1,
          wantedFields: const <String>['timestamp', 'air_temp'],
        );
      } catch (error) {
        // No request URL or token in the log line, only the error type.
        AppLog.instance.warn(
          'One minute 24 hour temperature lookup failed '
          '(${error.runtimeType})',
        );
        // FB Changed (20261215): the five minute fallback is about to run, so
        // ask for the one minute rows again in a few minutes.
        needOneMinuteRetry = true;
      }
      // FB Changed (20261214): a station change during the request must not
      // write the old station's history over the new one.
      if (profile.stationId != '$stationId') {
        return;
      }
      if (yesterday.isEmpty) {
        // FB Changed (20261215): the one minute rows were empty or failed.
        // The five minute fallback runs below and a retry is scheduled.
        needOneMinuteRetry = true;
        try {
          yesterday = await wf.temperaturesBetween(
            stationId,
            yesterdayStart,
            yesterdayEnd,
          );
        } catch (error) {
          // No request URL or token in the log line, only the error type.
          AppLog.instance.warn(
            'Five minute 24 hour temperature lookup failed '
            '(${error.runtimeType})',
          );
        }
        if (profile.stationId != '$stationId') {
          return;
        }
      }
      if (yesterday.isNotEmpty) {
        final target = now.toUtc().subtract(const Duration(hours: 24));
        var closest = yesterday.first;
        for (final sample in yesterday) {
          if ((sample.time.difference(target)).abs() <
              (closest.time.difference(target)).abs()) {
            closest = sample;
          }
        }
        temperature24hAgo = closest.value;
        // FB Changed (20261216): keep every usable row from the window, so the
        // 24 hour change can pick the exact minute for the current reading
        // time on each rebuild. A bad value is skipped.
        temperature24hSamples
          ..clear()
          ..addAll(
            yesterday
                .where((sample) => sample.value.isFinite)
                .map((sample) => PressurePoint(sample.time, sample.value)),
          );
      }
      final startOfDay = DateTime(now.year, now.month, now.day);
      // FB Changed (20261215): one UTC midnight value is shared by the trend
      // reads below.
      final midnightUtc = startOfDay.toUtc();
      // FB Changed (20261214): read the three hours before midnight too, so the
      // one hour trend has a sample just after midnight. The daily high and low
      // still use only today's rows below. The old call is kept for history.
      // final today = await wf.temperaturesBetween(
      //   stationId,
      //   startOfDay.toUtc(),
      //   now.toUtc().add(const Duration(minutes: 5)),
      // );
      // FB Changed (20261214): ask for station_pressure. The station leaves
      // that field out when the request has no field list, so the pressure
      // trend never seeded. The old call is kept for history.
      // final window = await wf.temperaturesBetween(
      //   stationId,
      //   startOfDay.toUtc().subtract(const Duration(hours: 3)),
      //   now.toUtc().add(const Duration(minutes: 5)),
      // );
      // FB Changed (20261215): a failed five minute read must not stop the
      // one minute reads below. It leaves an empty fallback list and logs
      // only the error type. The old direct call is kept, commented, for
      // history.
      // final window = await wf.temperaturesBetween(
      //   stationId,
      //   startOfDay.toUtc().subtract(const Duration(hours: 3)),
      //   now.toUtc().add(const Duration(minutes: 5)),
      //   // FB Changed (20261215): sea level pressure is the shown pressure, so
      //   // ask for it first and keep station pressure as the fallback. The old
      //   // list is kept, commented, for history.
      //   // wantedFields: const <String>[
      //   //   'timestamp',
      //   //   'air_temp',
      //   //   'station_pressure',
      //   // ],
      //   wantedFields: const <String>[
      //     'timestamp',
      //     'air_temp',
      //     'sea_level_pressure',
      //     'station_pressure',
      //   ],
      // );
      var window = const <TemperatureSample>[];
      try {
        window = await wf.temperaturesBetween(
          stationId,
          startOfDay.toUtc().subtract(const Duration(hours: 3)),
          now.toUtc().add(const Duration(minutes: 5)),
          wantedFields: const <String>[
            'timestamp',
            'air_temp',
            'sea_level_pressure',
            'station_pressure',
          ],
        );
      } catch (error) {
        // No request URL or token in the log line, only the error type.
        AppLog.instance.warn(
          'Five minute station history lookup failed '
          '(${error.runtimeType})',
        );
      }
      // FB Changed (20261214): the same station guard as above.
      if (profile.stationId != '$stationId') {
        return;
      }
      final today = <TemperatureSample>[
        for (final sample in window)
          if (!sample.time.toUtc().isBefore(startOfDay.toUtc())) sample,
      ];
      // FB Changed (20261214): a five minute bucket is stamped at the end of
      // the bucket, so a low at 08:26 arrived as 08:30. The official endpoint
      // returns one minute rows when bucket is 1 and allows one day per
      // request. Read today again at one minute, so the tile shows the exact
      // minute of the low and the high. A failure keeps the five minute rows.
      var measuredToday = today;
      // FB Changed (20261215): today's one minute rows are kept in their own
      // list, so the trend history uses them before the five minute rows.
      var exactToday = const <TemperatureSample>[];
      try {
        final dayEnd = startOfDay.add(const Duration(days: 1));
        final wantedEnd = now.toUtc().add(const Duration(minutes: 5));
        final exact = await wf.temperaturesBetween(
          stationId,
          startOfDay.toUtc(),
          wantedEnd.isBefore(dayEnd) ? wantedEnd : dayEnd,
          bucket: 1,
          // FB Changed (20261215): ask for sea level pressure too, with
          // station pressure as the fallback. The old list is kept,
          // commented, for history.
          // wantedFields: const <String>[
          //   'timestamp',
          //   'air_temp',
          //   'station_pressure',
          // ],
          wantedFields: const <String>[
            'timestamp',
            'air_temp',
            'sea_level_pressure',
            'station_pressure',
          ],
        );
        if (profile.stationId != '$stationId') {
          return;
        }
        // FB Changed (20261214): keep only rows whose local date is today.
        // On a clock change day the 24 hour request window can reach into the
        // next day, and those rows must not set today's high or low.
        final rows = <TemperatureSample>[
          for (final sample in exact)
            if (_isToday(sample.time)) sample,
        ];
        if (rows.isNotEmpty) {
          // FB Changed (20261215): keep the one minute rows for the trend
          // history too.
          exactToday = rows;
          // FB Changed (20261214): merge the two lists, so a long clock change
          // day keeps the rows the one day request could not reach. Both lists
          // hold today only. Sorting by time keeps the earliest row first.
          measuredToday = <TemperatureSample>[...rows, ...today]
            ..sort((a, b) => a.time.compareTo(b.time));
        }
        // FB Changed (20261215): empty one minute rows use the five minute
        // fallback and ask for a retry.
        if (rows.isEmpty) {
          needOneMinuteRetry = true;
        }
      } catch (error) {
        // No request URL or token in the log line, only the error type.
        AppLog.instance.warn(
          'One minute temperature lookup failed (${error.runtimeType})',
        );
        // FB Changed (20261215): the five minute rows stay for now and the
        // one minute rows are tried again in five minutes.
        needOneMinuteRetry = true;
      }
      // FB Changed (20261215): just after local midnight the last hour still
      // sits on yesterday. Read the 75 minutes before midnight at one minute
      // too, so the 1h and 10m trends keep the same granular data across the
      // date change. The range is far below the one day limit for bucket 1.
      // FB Changed (20261215): the three hour pressure trend also needs rows
      // before midnight, so the read runs for the first three hours of the
      // day and covers three hours and a quarter. It also asks for sea level
      // pressure first and station pressure as the fallback. The old
      // condition, range and field list are kept, commented, for history.
      var beforeMidnight = const <TemperatureSample>[];
      // if (now.hour == 0) {
      if (now.hour < 3) {
        try {
          final before = await wf.temperaturesBetween(
            stationId,
            // startOfDay.toUtc().subtract(const Duration(minutes: 75)),
            // FB Changed (20261215): three and a half hours covers the whole
            // three hour pressure window at 03:00. The old 3h15m line is
            // kept, commented, for history.
            // startOfDay.toUtc().subtract(
            //   const Duration(hours: 3, minutes: 15),
            // ),
            startOfDay.toUtc().subtract(
              const Duration(hours: 3, minutes: 30),
            ),
            startOfDay.toUtc(),
            bucket: 1,
            // wantedFields: const <String>['timestamp', 'air_temp'],
            wantedFields: const <String>[
              'timestamp',
              'air_temp',
              'sea_level_pressure',
              'station_pressure',
            ],
          );
          if (profile.stationId != '$stationId') {
            return;
          }
          // FB Changed (20261215): midnightUtc comes from above now.
          // final midnightUtc = startOfDay.toUtc();
          beforeMidnight = <TemperatureSample>[
            for (final sample in before)
              if (sample.time.toUtc().isBefore(midnightUtc)) sample,
          ];
        } catch (error) {
          // No request URL or token in the log line, only the error type.
          AppLog.instance.warn(
            'One minute midnight temperature lookup failed '
            '(${error.runtimeType})',
          );
          // FB Changed (20261215): the five minute rows stay for now and the
          // one minute rows are tried again in five minutes.
          needOneMinuteRetry = true;
        }
        // FB Changed (20261215): empty pre midnight one minute rows also ask
        // for a retry.
        if (beforeMidnight.isEmpty) {
          needOneMinuteRetry = true;
        }
      }
      // FB Changed (20261213): seed the pressure history from the same station
      // history. The trend is then visible at startup instead of after the
      // first 15 minutes of live reports. A live report may already be in the
      // list, so replace the buffer with the denser history rows.
      // FB Changed (20261214): use the wider window, so the pressure trend also
      // works just after midnight.
      // FB Changed (20261215): the seed below now uses the one minute rows
      // first, with the five minute rows as the fallback. The old block is
      // kept, commented, for history.
      /*
      if (window.length >= 2) {
        final cutoff = now.toUtc().subtract(
          const Duration(hours: 3, minutes: 30),
        );
        final seeded = <PressurePoint>[
          for (final sample in window)
            if (sample.pressure != null &&
                sample.pressure! > 0 &&
                sample.time.toUtc().isAfter(cutoff))
              PressurePoint(sample.time, sample.pressure!),
        ];
        if (seeded.length >= 2) {
          pressureHistory
            ..clear()
            ..addAll(seeded);
          while (pressureHistory.length > 120) {
            pressureHistory.removeAt(0);
          }
        }
      }
      */
      // FB Changed (20261214): keep every pressure row from today. The three
      // hour buffer above is too short for the day's high and low. The one
      // minute rows win when both lists hold the same minute.
      // FB Changed (20261215): the one minute seed below replaces this block.
      // The old block is kept, commented, for history.
      /*
      final dayPressure = <PressurePoint>[
        for (final sample in measuredToday)
          if (sample.pressure != null &&
              sample.pressure! > 0 &&
              _isToday(sample.time))
            PressurePoint(sample.time, sample.pressure!),
      ];
      final byMinute = <int, PressurePoint>{};
      for (final point in dayPressure) {
        byMinute[point.time.toUtc().millisecondsSinceEpoch ~/ 60000] = point;
      }
      dayPressure
        ..clear()
        ..addAll(byMinute.values)
        ..sort((a, b) => a.time.compareTo(b.time));
      if (dayPressure.isNotEmpty) {
        pressureDayHistory
          ..clear()
          ..addAll(dayPressure);
      }
      */
      // FB Changed (20261215): seed the trend history from the one minute
      // station rows, not the five minute window rows. The old block is kept,
      // commented, for history. Today's one minute rows come first, so they
      // win over the five minute rows at the same minute. The rows before
      // midnight come from the one minute request above, with the five minute
      // window rows as the fallback. A live report that is not in the history
      // yet is kept and the list is sorted. The values are the raw station
      // numbers, with no rounding.
      /*
      // FB Changed (20261214): seed the measured temperature history from the
      // station rows. The window starts before midnight, so the 1h trend works
      // just after midnight. The 1h and 10m trend is then ready at startup, not
      // only after the app has watched the station for an hour. A live report
      // that is not in the history yet is kept and the list is sorted.
      if (window.length >= 2) {
        final live = temperatureHistory
            .where(
              (point) =>
                  (now.toUtc().difference(point.time.toUtc())).abs() <
                  const Duration(minutes: 15),
            )
            .toList(growable: false);
        temperatureHistory
          ..clear()
          ..addAll(
            window.map(
              (sample) => PressurePoint(sample.time, sample.value),
            ),
          )
          ..addAll(live)
          ..sort((a, b) => a.time.compareTo(b.time));
        while (temperatureHistory.length > 2000) {
          temperatureHistory.removeAt(0);
        }
      }
      */
      // FB Changed (20261215): midnightUtc comes from above now.
      // final midnightUtc = startOfDay.toUtc();
      final windowBeforeMidnight = <TemperatureSample>[
        for (final sample in window)
          if (sample.time.toUtc().isBefore(midnightUtc)) sample,
      ];
      final granular = <TemperatureSample>[
        ...exactToday,
        ...today,
        ...beforeMidnight,
        ...windowBeforeMidnight,
      ];
      // FB Changed (20261215): seed the pressure trend and today's pressure
      // high and low from the one minute rows first. A five minute row is
      // used only when no one minute row holds that minute. The old five
      // minute pressure blocks above are kept, commented, for history.
      // FB Changed (20261215): when a history row carries only raw station
      // pressure, reduce it to sea level with the station height before it
      // enters the pressure history. This keeps the history and the live tile
      // on the same pressure basis instead of showing a huge false trend. The
      // old raw pressure lines are kept, commented, for history.
      /*
      final uniqueRows = minuteSamples(granular);
      if (uniqueRows.length >= 2) {
        final cutoff = now.toUtc().subtract(
          const Duration(hours: 3, minutes: 30),
        );
        final seeded = <PressurePoint>[
          for (final sample in uniqueRows)
            if (sample.pressure != null &&
                sample.pressure! > 0 &&
                sample.time.toUtc().isAfter(cutoff))
              PressurePoint(sample.time, sample.pressure!),
        ];
        if (seeded.length >= 2) {
          pressureHistory
            ..clear()
            ..addAll(seeded);
        }
      }
      final dayPressure = <PressurePoint>[
        for (final sample in uniqueRows)
          if (sample.pressure != null &&
              sample.pressure! > 0 &&
              _isToday(sample.time))
            PressurePoint(sample.time, sample.pressure!),
      ];
      if (dayPressure.isNotEmpty) {
        pressureDayHistory
          ..clear()
          ..addAll(dayPressure);
      }
      */
      final uniqueRows = minuteSamples(granular);
      double? historyPressureFor(TemperatureSample sample) =>
          seaLevelPressureForHistorySample(
            sample,
            elevation: station?.elevation,
            height: station?.deviceAgl,
          );
      if (uniqueRows.length >= 2) {
        final cutoff = now.toUtc().subtract(
          const Duration(hours: 3, minutes: 30),
        );
        final seeded = <PressurePoint>[];
        for (final sample in uniqueRows) {
          final pressure = historyPressureFor(sample);
          if (pressure != null && sample.time.toUtc().isAfter(cutoff)) {
            seeded.add(PressurePoint(sample.time, pressure));
          }
        }
        if (seeded.length >= 2) {
          // FB Changed (20261215): keep recent live pressure points that the
          // station history has not reached yet, so a refresh does not drop
          // them from the trend or the graph. A later reading in the same UTC
          // minute replaces the earlier row.
          final live = pressureHistory
              .where(
                (point) =>
                    point.value.isFinite &&
                    point.value > 0 &&
                    point.time.toUtc().isAfter(cutoff),
              )
              .toList(growable: false);
          final merged = <PressurePoint>[...seeded];
          for (final point in live) {
            final minute =
                point.time.toUtc().millisecondsSinceEpoch ~/ 60000;
            final index = merged.indexWhere(
              (row) =>
                  row.time.toUtc().millisecondsSinceEpoch ~/ 60000 == minute,
            );
            if (index >= 0) {
              if (!point.time.isBefore(merged[index].time)) {
                merged[index] = point;
              }
            } else {
              merged.add(point);
            }
          }
          merged.sort((a, b) => a.time.compareTo(b.time));
          pressureHistory
            ..clear()
            ..addAll(merged);
          // FB Changed (20261215): when the station list has no height, keep
          // the newest sea level row from history, so a socket report can use
          // it instead of falling back to raw station pressure.
          // FB Changed (20261215): use the null aware assignment the analyzer
          // asks for. The old if block is kept, commented, for history.
          // if (_lastSeaLevelPressure == null) {
          //   _lastSeaLevelPressure = seeded.last.value;
          // }
          _lastSeaLevelPressure ??= seeded.last.value;
        }
      }
      // FB Changed (20261215): today's high and low also use the sea level
      // pressure from history. The old raw pressure lines are kept above,
      // commented, for history.
      final dayPressure = <PressurePoint>[];
      for (final sample in uniqueRows) {
        final pressure = historyPressureFor(sample);
        if (pressure != null && _isToday(sample.time)) {
          dayPressure.add(PressurePoint(sample.time, pressure));
        }
      }
      // FB Changed (20261215): keep recent live pressure points for today
      // that the station history has not reached yet, so a refresh does not
      // drop a new daily high or low from the day rows. A later reading in the
      // same UTC minute replaces the earlier row. The old block, which cleared
      // the day rows, is kept above (in the old five minute comment) and
      // below, commented, for history.
      /*
      if (dayPressure.isNotEmpty) {
        pressureDayHistory
          ..clear()
          ..addAll(dayPressure);
      }
      */
      if (dayPressure.isNotEmpty) {
        final liveDay = pressureDayHistory
            .where(
              (point) =>
                  point.value.isFinite &&
                  point.value > 0 &&
                  _isToday(point.time),
            )
            .toList(growable: false);
        final mergedDay = <PressurePoint>[...dayPressure];
        for (final point in liveDay) {
          final minute = point.time.toUtc().millisecondsSinceEpoch ~/ 60000;
          final index = mergedDay.indexWhere(
            (row) =>
                row.time.toUtc().millisecondsSinceEpoch ~/ 60000 == minute,
          );
          if (index >= 0) {
            if (!point.time.isBefore(mergedDay[index].time)) {
              mergedDay[index] = point;
            }
          } else {
            mergedDay.add(point);
          }
        }
        mergedDay.sort((a, b) => a.time.compareTo(b.time));
        pressureDayHistory
          ..clear()
          ..addAll(mergedDay);
      }
      // FB Changed (20261215): the minute choice and the sort moved into
      // trendHistoryFrom, so a test checks the same rule the tile uses. The
      // old inline lines are kept, commented, for history.
      /*
      final trendByMinute = <int, TemperatureSample>{};
      for (final sample in granular) {
        final minute = sample.time.toUtc().millisecondsSinceEpoch ~/ 60000;
        trendByMinute.putIfAbsent(minute, () => sample);
      }
      if (trendByMinute.length >= 2) {
        final live = temperatureHistory
            .where(
              (point) =>
                  (now.toUtc().difference(point.time.toUtc())).abs() <
                  const Duration(minutes: 15),
            )
            .toList(growable: false);
        final ordered = trendByMinute.values.toList(growable: false)
          ..sort((a, b) => a.time.compareTo(b.time));
        temperatureHistory
          ..clear()
          ..addAll(
            ordered.map(
              (sample) => PressurePoint(sample.time, sample.value),
            ),
          )
          ..addAll(live)
          ..sort((a, b) => a.time.compareTo(b.time));
        while (temperatureHistory.length > 2000) {
          temperatureHistory.removeAt(0);
        }
      }
      */
      final trendRows = trendHistoryFrom(granular);
      if (trendRows.length >= 2) {
        final live = temperatureHistory
            .where(
              (point) =>
                  (now.toUtc().difference(point.time.toUtc())).abs() <
                  const Duration(minutes: 15),
            )
            .toList(growable: false);
        temperatureHistory
          ..clear()
          ..addAll(trendRows)
          ..addAll(live)
          ..sort((a, b) => a.time.compareTo(b.time));
        while (temperatureHistory.length > 2000) {
          temperatureHistory.removeAt(0);
        }
      }
      // FB Changed (20261214): the measured high and low come from the station
      // rows only. A forecast hour is a prediction, not a measured extreme, and
      // mixing it in made the tile show a higher number and a future time than
      // the station saw. The old mix stays here for history.
      // final points = <TemperatureSample>[...today];
      // for (final hour in _todayHours()) {
      //   points.add(TemperatureSample(hour.time.toUtc(), hour.temperature));
      // }
      // FB Changed (20261214): use the one minute rows when they arrived. The
      // old line used the five minute rows and rounded the time.
      // final points = <TemperatureSample>[...today];
      final points = <TemperatureSample>[...measuredToday];
      // FB Changed (20261214): the choice is a pure function now, so a test
      // can pin the first minute of a flat low. The old loop is kept for
      // history.
      // if (points.isNotEmpty) {
      //   var high = points.first;
      //   var low = points.first;
      //   for (final point in points) {
      //     if (point.value > high.value) {
      //       high = point;
      //     }
      //     if (point.value < low.value) {
      //       low = point;
      //     }
      //   }
      //   todayHighMeasured = DayExtreme(high.value, high.time);
      //   todayLowMeasured = DayExtreme(low.value, low.time);
      // }
      final high = dayExtremeFrom(points, high: true);
      final low = dayExtremeFrom(points, high: false);
      if (high != null) {
        todayHighMeasured = high;
      }
      if (low != null) {
        todayLowMeasured = low;
      }
      // FB Changed (20261215): when a one minute read was missing and the
      // five minute rows took its place, try the one minute rows again in
      // five minutes, up to three times before the half hour refresh. A good
      // load resets the count.
      if (needOneMinuteRetry) {
        if (_historyRetryCount < 3) {
          _historyRetryCount++;
          _historyRetry?.cancel();
          _historyRetry = Timer(const Duration(minutes: 5), () {
            _historyRetry = null;
            if (_wf != null) {
              unawaited(_loadTemperatureHistory());
            }
          });
        }
      } else {
        _historyRetryCount = 0;
      }
      notifyListeners();
    } catch (error) {
      // Do not log an exception text that may contain the request URL and its
      // token query parameter. The type is enough to diagnose the failure.
      AppLog.instance.warn(
        'Temperature history lookup failed (${error.runtimeType})',
      );
    }
  }

  /// FB Changed (20261214): reads the official station statistics. The stats
  /// response has one daily row, one row for each month and one row for each
  /// year. The tile reads today's count, this month's count and this year's
  /// count from the newest rows. A failure keeps the last good totals and says
  /// so in the health strip.
  Future<void> _loadLightningStats() async {
    final wf = _wf;
    final stationId = int.tryParse(profile.stationId);
    // FB Changed (20261214): the rain tile needs the same statistics, so the
    // worker no longer waits for a lightning tile. The old guard is kept for
    // history.
    // if (wf == null ||
    //     stationId == null ||
    //     !lightningWanted ||
    //     _busyLightning ||
    //     _isPaused('lightning')) {
    //   return;
    // }
    if (wf == null ||
        stationId == null ||
        !statsWanted ||
        _busyLightning ||
        _isPaused('lightning')) {
      return;
    }
    _busyLightning = true;
    try {
      // FB Changed (20261223): pass the station UTC offset, so the stats row's
      // local date is checked against the station's day. The old line is kept,
      // commented, for history.
      // final stats = await wf.stationStats(stationId);
      final stats = await wf.stationStats(
        stationId,
        timezoneOffsetMinutes: station?.timezoneOffsetMinutes,
      );
      // FB Changed (20261214): a station change during the request must not
      // write the old station's totals over the new one.
      if (profile.stationId != '$stationId') {
        return;
      }
      if (stats != null) {
        // FB Changed (20261223): a good load clears the short retry, so the
        // next try is the normal 30 minute timer.
        _statsRetry?.cancel();
        _statsRetry = null;
        _statsRetryCount = 0;
        lightningStats = stats;
        // FB Changed (20261223): record the load time with the controller clock,
        // so the day, month and year checks use the same clock. The old line is
        // kept, commented, for history.
        // lightningStatsTime = DateTime.now();
        lightningStatsTime = _now();
        lightningStatsMessage = null;
        // FB Changed (20261214): the statistics refresh every 30 minutes, so
        // the 15 minute stale sweep called a healthy feed stale. The old line
        // is kept for history.
        // health.markOk('lightning', message: 'Daily, month and year counts');
        health.markOk(
          'lightning',
          message: 'Rain totals and strike counts',
          staleAfter: const Duration(minutes: 40),
        );
      } else {
        lightningStatsMessage = 'Lightning statistics are not readable';
        health.markError('lightning', lightningStatsMessage!);
        // FB Changed (20261223): a response with no usable rows retries soon
        // too, instead of leaving the tile blank for half an hour.
        _scheduleStatsRetry();
      }
      notifyListeners();
    } on RateLimited catch (error) {
      _pauseFor('lightning', error);
      // FB Changed (20261223): after a 429 wait for Retry-After and try again
      // without waiting for the 30 minute timer.
      final wait = error.retryAt.difference(DateTime.now());
      _scheduleStatsRetry(
        after: wait > Duration.zero ? wait + const Duration(seconds: 5) : null,
      );
    } catch (error) {
      // The error text may hold the request URL with the token, so log the
      // type only.
      AppLog.instance.warn(
        'Lightning statistics failed (${error.runtimeType})',
      );
      lightningStatsMessage = 'Lightning statistics are not available';
      health.markError('lightning', lightningStatsMessage!);
      notifyListeners();
      // FB Changed (20261223): retry a failed read after a short delay unless
      // the token was rejected. A startup network error no longer leaves the
      // lightning tile blank for half an hour.
      final fatal = error is WeatherFlowException && error.fatal;
      if (!fatal) {
        _scheduleStatsRetry();
      }
    } finally {
      _busyLightning = false;
    }
  }

  // FB Changed (20261223): plan a short retry for the station statistics. The
  // first failures retry after 1 and 2 minutes, then every 5 minutes. The
  // retry stops when the app closes, the token is removed, the station changes
  // or the layout no longer needs the stats.
  void _scheduleStatsRetry({Duration? after}) {
    _statsRetry?.cancel();
    _statsRetry = null;
    if (_disposed || !statsWanted || _wf == null) {
      return;
    }
    _statsRetryCount++;
    final backoff = _statsRetryCount <= 1
        ? const Duration(minutes: 1)
        : _statsRetryCount == 2
        ? const Duration(minutes: 2)
        : const Duration(minutes: 5);
    final delay = after != null && after > backoff ? after : backoff;
    try {
      _statsRetry = Timer(delay, () {
        _statsRetry = null;
        unawaited(_loadLightningStats());
      });
    } catch (error) {
      AppLog.instance.warn('Lightning stats retry could not start: $error');
    }
  }

  void _startTimers({bool initial = false}) {
    // FB Changed (20261212): the old fixed timers are kept below for history.
    // Each source now polls at the refreshSeconds in its registry entry, and
    // a source that answered 429 is skipped until its Retry-After time.
    // _timers.add(Timer.periodic(const Duration(minutes: 5), (_) {
    //   unawaited(pollAlerts());
    //   unawaited(pollRadar());
    // }));
    // _timers.add(Timer.periodic(const Duration(minutes: 10), (_) {
    //   unawaited(pollSatellite());
    // }));
    // _timers.add(Timer.periodic(const Duration(minutes: 20), (_) {
    //   unawaited(pollStorms());
    // }));
    // _timers.add(Timer.periodic(const Duration(minutes: 30), (_) {
    //   unawaited(pollAir());
    // }));
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    _timers.add(
      Timer.periodic(const Duration(seconds: 60), (_) {
        unawaited(pollWeather());
        health.sweep(const Duration(minutes: 15));
      }),
    );
    _timers.add(
      Timer.periodic(const Duration(minutes: 30), (_) {
        unawaited(_loadTemperatureHistory());
      }),
    );
    // FB Changed (20261214): the statistics change slowly, so one read every
    // half hour is enough. A failure keeps the last good totals.
    _timers.add(
      Timer.periodic(const Duration(minutes: 30), (_) {
        unawaited(_loadLightningStats());
      }),
    );
    _timers.add(
      Timer.periodic(const Duration(minutes: 15), (_) {
        unawaited(pollForecast());
      }),
    );
    _timers.add(
      Timer.periodic(
        Duration(seconds: _refreshFor('alerts', 300)),
        (_) => unawaited(pollAlerts()),
      ),
    );
    _timers.add(
      Timer.periodic(
        Duration(seconds: _refreshFor('radar', 300)),
        (_) => unawaited(pollRadar()),
      ),
    );
    // FB Changed (20261213): old block kept for history. The local loop shared
    // the national five minute cycle, but the super-resolution layer publishes
    // every four minutes, so the newest scan was late.
    // _timers.add(Timer.periodic(
    //   const Duration(seconds: 300),
    //   (_) => unawaited(pollLocalRadar()),
    // ));
    _timers.add(
      Timer.periodic(
        const Duration(seconds: 240),
        (_) => unawaited(pollLocalRadar()),
      ),
    );
    _timers.add(
      Timer.periodic(
        Duration(seconds: _refreshFor('satellite', 600)),
        (_) => unawaited(pollSatellite()),
      ),
    );
    _timers.add(
      Timer.periodic(
        Duration(seconds: _refreshFor('cyclone', 1200)),
        (_) => unawaited(pollStorms()),
      ),
    );
    _timers.add(
      Timer.periodic(
        Duration(seconds: _refreshFor('air', 1800)),
        (_) => unawaited(pollAir()),
      ),
    );
    // FB Changed (20261220): the ISS orbit record refreshes every six hours,
    // as CelesTrak asks. Between fetches the pass list uses the saved record.
    _timers.add(
      Timer.periodic(issTleRefresh, (_) => unawaited(pollIss())),
    );
    // FB Changed (20261225): the Santa tracker route refreshes every six hours.
    // Santa's position is calculated on the device from the route.
    _timers.add(
      Timer.periodic(santaRouteRefresh, (_) => unawaited(pollSanta())),
    );
    _timers.add(
      Timer.periodic(const Duration(seconds: 5), (_) {
        _checkConfig();
      }),
    );
    if (initial) {
      unawaited(pollAlerts());
      unawaited(pollRadar());
      unawaited(pollLocalRadar());
      // FB Changed (20261220): calculate the ISS pass list at start when the
      // layout has an ISS tile.
      unawaited(pollIss());
      // FB Changed (20261225): load the Santa route at start when the layout
      // has a Santa tile.
      unawaited(pollSanta());
      unawaited(pollSatellite());
      unawaited(pollStorms());
      unawaited(pollAir());
    }
  }

  /// The profile choice wins. If it is empty, the tile may name a source id in
  /// its options. Null means the first source that covers the station.
  String? _layoutSourceOf(String kind) {
    final chosen = kind == 'radar'
        ? profile.radarSource
        : profile.satelliteSource;
    if (chosen.isNotEmpty) {
      return chosen;
    }
    final current = layout;
    if (current == null) {
      return null;
    }
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type == kind) {
          final id = tile.optionString('source', '');
          if (id.isNotEmpty) {
            return id;
          }
        }
      }
    }
    return null;
  }

  /// Find the source to use. An explicit, enabled id wins. Otherwise the first
  /// enabled source whose bounds cover the station is used. No cover means no
  /// source, so the tile can say the region has none.
  SourceSpec? _sourceFor(String kind, {String? wanted}) {
    final registry = registries[kind];
    if (registry == null) {
      return null;
    }
    if (wanted != null && wanted.isNotEmpty) {
      final explicit = registry.byId(wanted);
      if (explicit != null && explicit.enabled) {
        return explicit;
      }
    }
    final point = stationPoint;
    for (final item in registry.enabled) {
      if (point == null ||
          item.bounds == null ||
          item.bounds!.contains(point)) {
        return item;
      }
    }
    return null;
  }

  int _refreshFor(String kind, int fallback) {
    final selected = _sourceFor(kind, wanted: _layoutSourceOf(kind));
    // FB Changed (20261212): an image source is one choice, so its own rate
    // wins. Alerts and storms read several feeds, so use the fastest enabled
    // feed and let each feed decide on its next reply.
    if ((kind == 'radar' || kind == 'satellite') && selected != null) {
      return selected.refreshSeconds.clamp(30, 86400).toInt();
    }
    final registry = registries[kind];
    var best = fallback;
    if (registry != null) {
      for (final source in registry.enabled) {
        if (source.refreshSeconds < best) {
          best = source.refreshSeconds;
        }
      }
    }
    return best.clamp(30, 86400).toInt();
  }

  bool _isPaused(String key) {
    final until = _pauseUntil[key];
    if (until == null) {
      return false;
    }
    if (DateTime.now().toUtc().isBefore(until)) {
      return true;
    }
    _pauseUntil.remove(key);
    return false;
  }

  void _pauseFor(String key, RateLimited error) {
    _pauseUntil[key] = error.retryAt;
    final message =
        '${error.message}. Next try at ${clock(error.retryAt.toLocal())}';
    switch (key) {
      case 'radar':
        radarMessage = message;
        // FB Changed (20261214): a paused fetch is not a live update.
        radarFreshness = radarFreshness.copyWith(fetchFailed: true);
        health.markError('radar', message);
        break;
      // FB Changed (20261213): the local radar worker has its own pause.
      case 'localRadar':
        localRadarMessage = message;
        // FB Changed (20261214): a paused fetch is not a live update.
        localRadarFreshness = localRadarFreshness.copyWith(fetchFailed: true);
        health.markError('localRadar', message);
        break;
      case 'satellite':
        satelliteMessage = message;
        // FB Changed (20261214): a paused fetch is not a live update.
        satelliteFreshness = satelliteFreshness.copyWith(fetchFailed: true);
        health.markError('satellite', message);
        break;
      case 'alerts':
        alertsMessage = message;
        health.markError('alerts', message);
        break;
      case 'cyclone':
        stormMessage = message;
        health.markError('cyclone', message);
        break;
      case 'air':
        airMessage = message;
        health.markError('air', message);
        break;
      case 'weatherflow':
        health.markError('weatherflow', message);
        break;
      // FB Changed (20261214): the statistics feed has its own pause message.
      case 'lightning':
        lightningStatsMessage = message;
        health.markError('lightning', message);
        break;
      default:
        AppLog.instance.warn(message);
    }
    notifyListeners();
  }

  void _checkConfig() {
    // FB Changed (20261224): while a config error is showing, check the config
    // files again even when no file is newer, and even when no JSON file
    // remains. This clears the footer error when the bad file is fixed or
    // removed. The old lines are kept, commented, for history.
    // final stamp = _newestStamp();
    // if (stamp == null) {
    //   return;
    // }
    // FB Changed (20261224): while a config error is showing, check the config
    // files again even when no file is newer. This clears the footer error when
    // the bad file is fixed or removed. The old condition is kept, commented,
    // for history.
    // if (_configStamp == null || stamp.isAfter(_configStamp!)) {
    final stamp = _newestStamp();
    final hasConfigError = health.configError != null;
    if (stamp == null && !hasConfigError) {
      return;
    }
    if (hasConfigError ||
        (stamp != null &&
            (_configStamp == null || stamp.isAfter(_configStamp!)))) {
      _configStamp = stamp;
      unawaited(_loadConfig());
    }
  }

  Future<void> setToken(String value) async {
    final trimmed = value.trim();
    token = trimmed.isEmpty ? null : trimmed;
    // FB Changed (20261223): stop a pending stats retry, so an old request
    // cannot fire after the token is cleared or replaced. The old code did not
    // clear it here.
    _statsRetry?.cancel();
    _statsRetry = null;
    _statsRetryCount = 0;
    if (token == null) {
      await _secrets.clear(paths.tokenFile);
    } else {
      await _secrets.write(paths.tokenFile, token!);
    }
    _socket?.stop();
    if (token == null) {
      // FB Changed (20261223): drop the old station's rapid wind when the token
      // is cleared, so the wind tile cannot show an old live value. The old
      // code did not clear it here.
      rapidWind = null;
      health.markDisabled('weatherflow', 'No token');
      notifyListeners();
      return;
    }
    // FB Changed (20261223): a replacement token can point at another station,
    // so drop the old station's rapid wind before the station lookup. The old
    // code only cleared it when the token was removed.
    rapidWind = null;
    await _startWeather();
  }

  Future<void> setOpenAqKey(String value) async {
    final trimmed = value.trim();
    openAqKey = trimmed.isEmpty ? null : trimmed;
    if (openAqKey == null) {
      await _secrets.clear(paths.openAqKeyFile);
    } else {
      await _secrets.write(paths.openAqKeyFile, openAqKey!);
    }
    unawaited(pollAir());
  }

  /// FB Changed (20261212): added this method. It removes the saved token from
  /// this device, stops the socket, clears live data and returns to setup. The
  /// token itself belongs to the owner; WeatherFlow must revoke it on their
  /// account if they want it dead everywhere.
  Future<void> forgetToken() async {
    await _secrets.clear(paths.tokenFile);
    token = null;
    _pauseUntil.remove('weatherflow');
    _socket?.stop();
    _socket = null;
    _wf?.close();
    _wf = null;
    station = null;
    observation = null;
    forecast = null;
    // FB Changed (20261223): the measured rain baseline is gone, so there is
    // nothing to clear here now. The old lines are kept, commented, for
    // history.
    // _forecastMeasuredRainBaseMm = null;
    // _forecastMeasuredRainBaseAt = null;
    rapidWind = null;
    lastStrike = null;
    // FB Changed (20261214): drop the saved station lightning values too.
    _lastStrikes1h = null;
    _lastStrikes3h = null;
    _lastStrikeAt = null;
    _lastStrikeKm = null;
    // FB Changed (20261223): stop a pending stats retry and clear the count
    // time with the rest of the station data.
    // FB Changed (20261223): each live count time is cleared now. The old single
    // time line is kept, commented, for history.
    // _lastStrikesAt = null;
    _lastStrikes1hAt = null;
    _lastStrikes3hAt = null;
    _statsRetry?.cancel();
    _statsRetry = null;
    _statsRetryCount = 0;
    // FB Changed (20261215): the kept sea level pressure goes with the token.
    _lastSeaLevelPressure = null;
    // FB Changed (20261215): a pending one minute retry goes too.
    _historyRetry?.cancel();
    _historyRetry = null;
    _historyRetryCount = 0;
    // FB Changed (20261214): drop the strike totals with the other live data.
    lightningStats = null;
    lightningStatsTime = null;
    lightningStatsMessage = null;
    pressureHistory.clear();
    // FB Changed (20261214): the day's pressure rows go with the station.
    pressureDayHistory.clear();
    radarFrames = <ImageFrame>[];
    satelliteFrames = <ImageFrame>[];
    radarBounds = null;
    satelliteBounds = null;
    // FB Changed (20261214): clear the fetch state and the image hashes.
    radarFreshness = const ImageFreshness();
    satelliteFreshness = const ImageFreshness();
    _radarImageHash = null;
    _satelliteImageHash = null;
    // FB Changed (20261213): clear the local radar with the other live data.
    localRadarFrames = <ImageFrame>[];
    localRadarBorder = null;
    localRadarRoads = null;
    // FB Changed (20261221): the county lines go with the other overlays.
    localRadarCounties = null;
    localRadarBounds = null;
    localRadarLabel = null;
    localRadarMessage = null;
    // FB Changed (20261214): the local radar fetch state goes too.
    localRadarFreshness = const ImageFreshness();
    _localRadarImageHash = null;
    temperature24hAgo = null;
    todayHighMeasured = null;
    todayLowMeasured = null;
    temperatureHistory.clear();
    // FB Changed (20261216): the yesterday rows go with the rest of the
    // station history.
    temperature24hSamples.clear();
    // FB Changed (20261212): socket state must not stay 'live' after a reset.
    socketState = SocketState.stopped;
    socketMessage = null;
    // FB Changed (20261222): keep the station banner off when a latitude and
    // longitude is saved. Without a point the banner comes back. The old line
    // is kept, commented, for history.
    // setupMessage = 'Add your station number and WeatherFlow token in Settings.';
    setupMessage = stationPoint == null ? _stationSetupMessage : null;
    health.markDisabled('weatherflow', 'No token');
    // FB Changed (20261214): the statistics feed needs the same token.
    health.markDisabled('lightning', 'No token');
    notifyListeners();
  }

  /// FB Changed (20261212): added this method so the optional OpenAQ key can be
  /// removed as well. The air tile hides when no key is stored.
  Future<void> forgetOpenAqKey() async {
    await _secrets.clear(paths.openAqKeyFile);
    openAqKey = null;
    air = null;
    airMessage = 'Add a free OpenAQ key in Settings';
    _pauseUntil.remove('air');
    health.markDisabled('air', airMessage!);
    notifyListeners();
  }

  /// FB Changed (20261222): drops the data that belongs to the old point and
  /// starts a fresh poll for the tiles that use the location. The station
  /// data stays, because it belongs to the station, not to the point.
  void _reloadLocationTiles() {
    _alertsRun++;
    _busyAlerts = false;
    alerts = <WeatherAlert>[];
    alertsMessage = null;
    radarFrames = <ImageFrame>[];
    radarMessage = null;
    // FB Changed (20261222): the old map box belongs to the old point too. The
    // new point sets its own bounds on the next fetch.
    radarBounds = null;
    radarFreshness = const ImageFreshness();
    _radarImageHash = null;
    localRadarFrames = <ImageFrame>[];
    localRadarBorder = null;
    localRadarRoads = null;
    localRadarCounties = null;
    localRadarBounds = null;
    localRadarLabel = null;
    localRadarMessage = null;
    // FB Changed (20261222): a failed road or county fetch waits 30 minutes
    // for the old point. A new point retries at once.
    _roadsFailedAt = null;
    _countiesFailedAt = null;
    _localRadarImageHash = null;
    localRadarFreshness = const ImageFreshness();
    // FB Changed (20261222): the decoded NEXRAD loop belongs to the old point.
    _nexradLoop.clear();
    _nexradLastKey = null;
    _nexradStation = null;
    _nexradBoundsKey = null;
    satelliteFrames = <ImageFrame>[];
    satelliteMessage = null;
    // FB Changed (20261222): the old satellite map box goes too.
    satelliteBounds = null;
    satelliteFreshness = const ImageFreshness();
    _satelliteImageHash = null;
    issPasses = <IssPass>[];
    issPassesAt = null;
    issMessage = null;
    _issRecompute?.cancel();
    _issRecompute = null;
    // FB Changed (20261222): drop an air answer still on the way for the old
    // point, so it cannot write over the new point's air quality.
    _airRun++;
    _busyAir = false;
    air = null;
    // FB Changed (20261222): with no OpenAQ key the tile keeps its key hint,
    // because pollAir returns before it sets the message.
    airMessage = openAqKey == null
        ? 'Add a free OpenAQ key in Settings'
        : null;
    notifyListeners();
    unawaited(pollAlerts());
    unawaited(pollRadar());
    unawaited(pollLocalRadar());
    unawaited(pollSatellite());
    unawaited(pollIss());
    unawaited(pollStorms());
    unawaited(pollAir());
  }

  /// FB Changed (20261222): saves the owner's latitude and longitude for the
  /// tiles that do not need a Tempest station. Call it with both values null
  /// to clear the point. A bad value is rejected with a FormatException that
  /// the Settings dialog shows.
  Future<void> updateLocation({double? latitude, double? longitude}) async {
    final clear = latitude == null && longitude == null;
    if (!clear) {
      if (latitude == null ||
          longitude == null ||
          !latitude.isFinite ||
          !longitude.isFinite ||
          latitude < -90 ||
          latitude > 90 ||
          longitude < -180 ||
          longitude > 180) {
        throw const FormatException(
          'Enter a latitude from -90 to 90 and a longitude from -180 to 180.',
        );
      }
    }
    final changed =
        profile.latitude != latitude || profile.longitude != longitude;
    if (!changed) {
      return;
    }
    profile.latitude = latitude;
    profile.longitude = longitude;
    await _saveProfile();
    // FB Changed (20261222): with no station and no token, the setup banner
    // follows the location. A saved point hides it and clearing the point
    // brings it back.
    if (token == null || profile.stationId.isEmpty) {
      if (stationPoint == null) {
        setupMessage = _stationSetupMessage;
        health.markDisabled('weatherflow', 'No token or station yet');
        health.markDisabled('lightning', 'No station yet');
      } else if (setupMessage == _stationSetupMessage) {
        setupMessage = null;
      }
    }
    _reloadLocationTiles();
  }

  Future<void> updateProfile({
    String? stationId,
    Units? units,
    String? layoutId,
    String? themeId,
    bool? hour12,
    String? dateStyle,
    // FB Changed (20261221): the title clock and date size choice is saved
    // with the profile too.
    String? titleClockSize,
    int? loopMs,
    String? radarSource,
    String? satelliteSource,
    // FB Changed (20261214): the rain source is saved with the other choices.
    bool? showNearcastRain,
    // FB Changed (20261220): the full screen start choice is saved with the
    // profile too.
    bool? fullScreen,
    // FB Changed (20261220): save the scroll bar choice with the profile.
    bool? alwaysShowScrollbar,
    // FB Changed (20261222): save the alert ticker choice with the profile.
    bool? showAlertTicker,
    // FB Changed (20261224): save the ISS tile default view with the profile.
    bool? issListView,
  }) async {
    final stationChanged =
        stationId != null && stationId.trim() != profile.stationId;
    final radarChanged =
        radarSource != null && radarSource != profile.radarSource;
    final satelliteChanged =
        satelliteSource != null && satelliteSource != profile.satelliteSource;
    // FB Changed (20261223): remember a layout change, so the station stats
    // reload now when the new layout needs them. The old code did not reload
    // them here.
    final layoutChanged = layoutId != null && layoutId != profile.layoutId;
    if (stationId != null) {
      profile.stationId = stationId.trim();
    }
    if (units != null) {
      profile.units = units;
    }
    if (layoutId != null) {
      profile.layoutId = layoutId;
      layout = _pickLayout(layouts, layoutId);
    }
    if (themeId != null) {
      profile.themeId = themeId;
      theme = _pickTheme(themes, themeId);
    }
    if (hour12 != null) {
      profile.hour12 = hour12;
    }
    if (dateStyle != null) {
      profile.dateStyle = dateStyle;
    }
    // FB Changed (20261221): save the title clock size choice. An unknown key
    // is ignored, so the saved profile stays valid.
    if (titleClockSize != null &&
        titleClockSizeLabels.containsKey(titleClockSize)) {
      profile.titleClockSize = titleClockSize;
    }
    if (loopMs != null) {
      profile.loopMs = loopMs.clamp(200, 5000);
    }
    if (radarSource != null) {
      profile.radarSource = radarSource;
    }
    if (satelliteSource != null) {
      profile.satelliteSource = satelliteSource;
    }
    // FB Changed (20261214): save the rain source choice.
    if (showNearcastRain != null) {
      profile.showNearcastRain = showNearcastRain;
    }
    // FB Changed (20261220): save the full screen start choice.
    if (fullScreen != null) {
      profile.fullScreen = fullScreen;
    }
    // FB Changed (20261220): save the scroll bar choice.
    if (alwaysShowScrollbar != null) {
      profile.alwaysShowScrollbar = alwaysShowScrollbar;
    }
    // FB Changed (20261222): save the alert ticker choice.
    if (showAlertTicker != null) {
      profile.showAlertTicker = showAlertTicker;
    }
    // FB Changed (20261224): save the ISS tile default view choice.
    if (issListView != null) {
      profile.issListView = issListView;
    }
    await _saveProfile();
    notifyListeners();
    // FB Changed (20261223): a layout change can add or remove a lightning,
    // rain or wind tile. Refresh the station statistics now when the new
    // layout needs them, instead of waiting for the 30 minute timer. The old
    // code only loaded them on the next timer or a config file change.
    if (layoutChanged) {
      _statsRetry?.cancel();
      _statsRetry = null;
      _statsRetryCount = 0;
      if (statsWanted) {
        unawaited(_loadLightningStats());
      } else {
        health.ensure('lightning', 'Station statistics');
        health.markDisabled('lightning', 'No lightning or rain tile');
      }
    }
    if (stationChanged && token != null) {
      observation = null;
      // FB Changed (20261223): the rapid wind belongs to the old station too.
      // The old code did not clear it here.
      rapidWind = null;
      forecast = null;
      // FB Changed (20261223): the measured rain baseline is gone now. The old
      // lines are kept, commented, for history.
      // // FB Changed (20261223): drop the measured rain baseline with the old
      // // station's forecast too.
      // _forecastMeasuredRainBaseMm = null;
      // _forecastMeasuredRainBaseAt = null;
      temperature24hAgo = null;
      todayHighMeasured = null;
      todayLowMeasured = null;
      temperatureHistory.clear();
      // FB Changed (20261216): the yesterday rows belong to the old station
      // too.
      temperature24hSamples.clear();
      // FB Changed (20261214): the saved lightning values belong to the old
      // station too.
      _lastStrikes1h = null;
      _lastStrikes3h = null;
      _lastStrikeAt = null;
      _lastStrikeKm = null;
      // FB Changed (20261223): clear the count time and stop a pending stats
      // retry, because both belong to the old station.
      // FB Changed (20261223): each live count time is cleared now. The old
      // single time line is kept, commented, for history.
      // _lastStrikesAt = null;
      _lastStrikes1hAt = null;
      _lastStrikes3hAt = null;
      _statsRetry?.cancel();
      _statsRetry = null;
      _statsRetryCount = 0;
      // FB Changed (20261215): the kept sea level pressure belongs to the old
      // station too.
      _lastSeaLevelPressure = null;
      // FB Changed (20261215): a pending one minute retry belongs to the old
      // station too.
      _historyRetry?.cancel();
      _historyRetry = null;
      _historyRetryCount = 0;
      // FB Changed (20261214): the strike totals belong to the old station.
      lightningStats = null;
      lightningStatsTime = null;
      lightningStatsMessage = null;
      // FB Changed (20261222): the location data clears now live in
      // _reloadLocationTiles(), shared with a location change. The old lines
      // are kept, commented, for history.
      /*
      radarFrames = <ImageFrame>[];
      satelliteFrames = <ImageFrame>[];
      // FB Changed (20261214): the image fetch state belongs to the old
      // station and its old map box.
      radarFreshness = const ImageFreshness();
      satelliteFreshness = const ImageFreshness();
      _radarImageHash = null;
      _satelliteImageHash = null;
      // FB Changed (20261213): the nearest radar station changes with the
      // station, so drop the old local frame and label.
      localRadarFrames = <ImageFrame>[];
      localRadarBorder = null;
      localRadarRoads = null;
      _roadsFailedAt = null;
      // FB Changed (20261221): the county lines and their retry wait belong
      // to the old station too.
      localRadarCounties = null;
      _countiesFailedAt = null;
      localRadarBounds = null;
      localRadarLabel = null;
      localRadarMessage = null;
      // FB Changed (20261214): the local fetch state goes too.
      localRadarFreshness = const ImageFreshness();
      _localRadarImageHash = null;
      // FB Changed (20261222): alerts belong to the old station too. Clear
      // them now, ignore an answer still on the way for the old point, and
      // let the new point poll right after the timers restart. The old code
      // did not clear alerts or start a new alert poll.
      _alertsRun++;
      _busyAlerts = false;
      alerts = <WeatherAlert>[];
      alertsMessage = null;
      */
      await _startWeather();
      // FB Changed (20261212): a new station changes the radar and satellite
      // source, so rebuild the timers from the new refreshSeconds.
      _startTimers();
      // FB Changed (20261222): the location tiles reload through the same
      // helper as a location change. The old poll lines are kept, commented,
      // for history.
      /*
      unawaited(pollRadar());
      unawaited(pollLocalRadar());
      // FB Changed (20261222): fetch alerts for the new station now, so the
      // ticker does not wait for the next five minute timer.
      unawaited(pollAlerts());
      // FB Changed (20261220): the ISS pass list and the Level 2 radar loop
      // belong to the old station too.
      issPasses = <IssPass>[];
      issPassesAt = null;
      issMessage = null;
      _issRecompute?.cancel();
      _issRecompute = null;
      _nexradLoop.clear();
      _nexradLastKey = null;
      _nexradStation = null;
      _nexradBoundsKey = null;
      unawaited(pollIss());
      unawaited(pollSatellite());
      */
      _reloadLocationTiles();
    }
    // FB Changed (20261213): a source change must take effect now, not after
    // the old timer fires. The old frames belong to the old source.
    if (radarChanged) {
      radarFrames = <ImageFrame>[];
      radarMessage = null;
      // FB Changed (20261214): a new source has no fetch history yet.
      radarFreshness = const ImageFreshness();
      _radarImageHash = null;
      unawaited(pollRadar());
    }
    if (satelliteChanged) {
      satelliteFrames = <ImageFrame>[];
      satelliteMessage = null;
      // FB Changed (20261214): a new source has no fetch history yet.
      satelliteFreshness = const ImageFreshness();
      _satelliteImageHash = null;
      unawaited(pollSatellite());
    }
    if (radarChanged || satelliteChanged) {
      _startTimers();
    }
  }

  /// Save the layout editor's result as the owner's own layout. The file is
  /// normal layout JSON, so it can be copied or edited by hand later.
  Future<void> saveLayout(LayoutSpec value) async {
    final safeId = _safeLayoutId(value.id);
    if (safeId.isEmpty) {
      throw const FormatException('Layout id is not usable as a file name');
    }
    final file = File('${paths.layoutsDir.path}/$safeId.json');
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(value.toJson()),
      flush: true,
    );
    profile.layoutId = safeId;
    await _saveProfile();
    await _loadConfig();
    layout = _pickLayout(layouts, safeId);
    notifyListeners();
  }

  static String _safeLayoutId(String id) {
    final lower = id.toLowerCase();
    return lower
        .replaceAll(RegExp('[^a-z0-9_-]'), '-')
        .replaceAll(RegExp('-+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  Future<void> saveTheme(ThemeSpec value) async {
    // FB Changed (20261212): sanitise the id before it is used as a file name.
    // A share code must never write outside the themes folder.
    final safeId = _safeThemeId(value.id);
    if (safeId.isEmpty) {
      throw const FormatException('Theme id is not usable as a file name');
    }
    final file = File('${paths.themesDir.path}/$safeId.json');
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(value.toJson()),
      flush: true,
    );
    await _loadConfig();
  }

  Future<void> _saveProfile() async {
    await profile.save(File('${paths.supportDir.path}/profile.json'));
  }

  // FB Changed (20261225): records that the owner closed the What's new dialog
  // for the current version, so it opens only once per version. A save or
  // notify error is logged and does not stop the app.
  Future<void> markWhatsNewSeen() async {
    if (profile.whatsNewSeenVersion == appVersion) {
      return;
    }
    profile.whatsNewSeenVersion = appVersion;
    try {
      await _saveProfile();
    } catch (error) {
      AppLog.instance.warn("What's new seen save failed: $error");
    }
    try {
      notifyListeners();
    } catch (_) {
      // A listener error must not stop the app after the dialog closes.
    }
  }

  static String _safeThemeId(String id) {
    final lower = id.toLowerCase();
    return lower
        .replaceAll(RegExp('[^a-z0-9_-]'), '-')
        .replaceAll(RegExp('-+'), '-');
  }

  String? get attribution {
    final radar = radarFrames.isNotEmpty ? radarFrames.first : null;
    final satellite = satelliteFrames.isNotEmpty ? satelliteFrames.first : null;
    // FB Changed (20261213): include the local radar credit too.
    final local = localRadarFrames.isNotEmpty ? localRadarFrames.first : null;
    return satellite?.attribution ?? radar?.attribution ?? local?.attribution;
  }

  double _distance(LatLng point, Storm storm) {
    final dLat = (storm.latitude - point.latitude).abs();
    final dLon = (storm.longitude - point.longitude).abs();
    return dLat + dLon;
  }

  /// FB Changed (20261214): a small 32 bit FNV-1a hash of an image. It lets the
  /// controller tell a new radar or satellite scan from a repeated image
  /// without keeping a second copy of the bytes.
  static int _imageHash(List<int> bytes) {
    var hash = 0x811C9DC5 ^ bytes.length;
    for (final byte in bytes) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  /// FB Changed (20261214): one fetch update for the national radar, the local
  /// radar and the satellite. The newest image changes only when its bytes
  /// change, so a source that repeats an old picture is marked stale.
  (ImageFreshness, int) _freshnessAfterFetch(
    ImageFreshness old,
    int? oldHash,
    ImageFrame newest,
    int refreshSeconds,
  ) {
    final now = DateTime.now();
    final hash = _imageHash(newest.bytes);
    final changed = oldHash == null || oldHash != hash;
    final seconds = refreshSeconds * 3;
    var next = old.copyWith(
      lastFetch: now,
      newestFrame: newest.time,
      staleAfter: Duration(seconds: seconds < 600 ? 600 : seconds),
      fetchFailed: false,
    );
    if (changed) {
      next = next.copyWith(lastNew: now);
    }
    return (next, hash);
  }

  // FB Changed (20261217): the one update entry point used at app start. It
  // reads the saved answer, tells the UI so the orange dot shows at once, and
  // then lets the quiet once-a-day check run. Both steps handle their own
  // errors, so this never throws.
  Future<void> startUpdateCheck() async {
    // FB Changed (20261218): clean up a finished update before the saved
    // update answer is read. The old line is kept, commented, for history.
    // await restoreSavedUpdate();
    await finishPendingUpdate();
    await restoreSavedUpdate();
    _notifyUpdate();
    await autoCheckForUpdates();
    // FB Changed (20261220): autoCheckForUpdates now sets the 12 hour timer
    // when it ends, so the separate call here is not needed. The old line is
    // kept, commented, for history.
    // scheduleUpdateCheck();
  }

  // FB Changed (20261218): removes the waiting and backup folders after a
  // finished update, or shows the helper's error note when the version did
  // not change. It never throws.
  Future<void> finishPendingUpdate() async {
    try {
      final message = await _updateInstaller.finishPendingUpdate(
        supportDir: paths.supportDir,
        cacheDir: paths.cacheDir,
      );
      if (message != null && message.isNotEmpty) {
        updateInstallError = message;
        _notifyUpdate();
      }
    } catch (error) {
      AppLog.instance.warn('Pending update cleanup failed: $error');
    }
  }

  // FB Changed (20261218): downloads, checks, unpacks and starts the update
  // found earlier. Progress goes to the dialog through the state fields. A
  // failure stays in updateInstallError; a cancel clears the state. It never
  // throws.
  Future<void> installUpdate() async {
    if (updateInstalling || _disposed) {
      return;
    }
    final update = availableUpdate;
    if (update == null) {
      return;
    }
    updateInstalling = true;
    updateInstallStage = 'Starting…';
    updateInstallProgress = null;
    updateInstallError = null;
    updateInstallRestarting = false;
    updateInstallMessage = null;
    final cancel = UpdateInstallCancelToken();
    _installCancel = cancel;
    _notifyUpdate();
    UpdateInstallOutcome outcome;
    try {
      outcome = await _updateInstaller.install(
        update,
        paths: paths,
        cancel: cancel,
        onProgress: (progress) {
          if (_disposed) {
            return;
          }
          updateInstallStage = _updateStageLabel(progress);
          updateInstallProgress = progress.fraction;
          _notifyUpdate();
        },
      );
    } catch (error) {
      AppLog.instance.warn('Update install failed: $error');
      outcome = const UpdateInstallOutcome.failed(
        'The update could not be installed.',
      );
    }
    if (_disposed) {
      return;
    }
    _installCancel = null;
    updateInstalling = false;
    updateInstallStage = null;
    updateInstallProgress = null;
    if (outcome.ok) {
      updateInstallError = null;
      updateInstallMessage = outcome.message;
      updateInstallRestarting = outcome.restarting;
      if (outcome.restarting) {
        AppLog.instance.info(
          'Update ${update.versionLabel} is ready. Restarting.',
        );
      } else {
        AppLog.instance.info(
          'Update ${update.versionLabel}: ${outcome.message ?? 'started'}',
        );
      }
    } else if (outcome.cancelled) {
      updateInstallError = null;
      updateInstallMessage = null;
      AppLog.instance.info('Update install cancelled.');
    } else {
      updateInstallError =
          outcome.error ?? 'The update could not be installed.';
      updateInstallMessage = null;
      AppLog.instance.warn('Update install failed: $updateInstallError');
    }
    _notifyUpdate();
  }

  // FB Changed (20261218): stops a running download. The installer sees the
  // flag and returns a cancelled outcome.
  void cancelUpdateInstall() {
    _installCancel?.cancel();
  }

  // FB Changed (20261218): the short stage text for the update dialog.
  String _updateStageLabel(UpdateInstallProgress progress) {
    switch (progress.stage) {
      case UpdateInstallStage.downloading:
        final fraction = progress.fraction;
        if (fraction == null) {
          return 'Downloading…';
        }
        return 'Downloading… ${(fraction * 100).round()}%';
      case UpdateInstallStage.checking:
        return 'Checking the file…';
      case UpdateInstallStage.unpacking:
        return 'Unpacking…';
      // FB Changed (20261225): the desktop update closes the dashboard and
      // hands the download and install steps to the separate installer window.
      // The old stage labels are kept, commented, for history.
      // case UpdateInstallStage.starting:
      //   return 'Restarting…';
      // case UpdateInstallStage.installing:
      //   return 'Opening the installer…';
      case UpdateInstallStage.starting:
        return 'Starting the installer…';
      case UpdateInstallStage.installing:
        return 'Preparing the installer…';
    }
  }

  // FB Changed (20261217): reads the saved update answer from the cache
  // file, so the orange dot and the Settings status show at once on start.
  // A missing or broken file counts as no answer yet.
  Future<void> restoreSavedUpdate() async {
    try {
      final snapshot = await _updateCache.read();
      if (snapshot == null) {
        return;
      }
      availableUpdate = snapshot.available;
      updateLastCheckedUtc = snapshot.lastCheckUtc;
      updateError = snapshot.error;
    } catch (error) {
      AppLog.instance.warn('Update cache read failed: $error');
    }
  }

  // FB Changed (20261217): the quiet check at start. It asks GitHub only when
  // the last try is 24 hours old or older. A clock that moved back counts as
  // old, so the app checks again. A failure stays in the Settings status and
  // keeps any update found earlier.
  // FB Changed (20261220): the automatic check now always asks GitHub when it
  // runs. It runs at launch and then every 12 hours from the timer that this
  // method sets when it ends. The old interval guard is kept, commented, for
  // history.
  Future<void> autoCheckForUpdates() async {
    try {
      // FB Changed (20261220): the old guarded check is kept, commented, for
      // history.
      // final now = _now().toUtc();
      // final last = updateLastCheckedUtc;
      // if (last != null &&
      //     !now.isBefore(last) &&
      //     now.difference(last) < updateCheckInterval) {
      //   return;
      // }
      await _runUpdateCheck();
    } catch (error) {
      AppLog.instance.warn('Update check skipped: $error');
    } finally {
      // FB Changed (20261220): set the next check 12 hours from now, also
      // when the check failed or another check was already running.
      _scheduleUpdateCheck();
    }
  }

  // FB Changed (20261220): starts one timer for the next automatic update
  // check after updateCheckInterval (12 hours). The timer calls
  // autoCheckForUpdates, which runs the check and sets the next timer, so the
  // gap is always 12 hours from the end of the last check. A closed app
  // cancels the timer. It never throws.
  void _scheduleUpdateCheck() {
    try {
      _updateTimer?.cancel();
      if (_disposed) {
        return;
      }
      _updateTimer = Timer(updateCheckInterval, () {
        // FB Changed (20261220): the timer runs the same automatic check as
        // the launch, which sets the next timer when it ends.
        _updateTimer = null;
        unawaited(autoCheckForUpdates());
      });
    } catch (error) {
      AppLog.instance.warn('Update timer could not start: $error');
    }
  }

  // FB Changed (20261220): the old repeat helper is kept, commented, for
  // history. The timer now calls autoCheckForUpdates, which runs the check,
  // handles its errors and sets the next timer.
  /*
  Future<void> _periodicUpdateCheck() async {
    _updateTimer = null;
    if (_disposed) {
      return;
    }
    try {
      await _runUpdateCheck();
    } catch (error) {
      AppLog.instance.warn('Update check failed: $error');
    } finally {
      if (!_disposed) {
        _scheduleUpdateCheck();
      }
    }
  }
  */

  // FB Changed (20261217): the Check for updates button in Settings. It
  // always asks GitHub, even when the last check is less than a day old.
  Future<void> checkForUpdatesNow() async {
    try {
      await _runUpdateCheck();
    } catch (error) {
      updateError = 'The update check failed.';
      AppLog.instance.warn('Update check failed: $error');
      _notifyUpdate();
    }
  }

  // FB Changed (20261217): one update check. It stores the outcome in the
  // state fields and in the cache file, and never throws: every problem ends
  // as a short error message for the Settings status line.
  Future<void> _runUpdateCheck() async {
    if (updateChecking || _disposed) {
      return;
    }
    updateChecking = true;
    _notifyUpdate();
    UpdateCheckResult result;
    try {
      result = await _updateClient.check();
    } catch (error) {
      result = const UpdateCheckResult.failure('The update check failed.');
    }
    if (_disposed) {
      return;
    }
    updateLastCheckedUtc = _now().toUtc();
    if (result.ok) {
      updateError = null;
      availableUpdate = result.update;
      if (result.update != null) {
        AppLog.instance.info('Update available: ${result.update!.versionLabel}');
      }
    } else {
      updateError = result.error ?? 'The update check failed.';
      // A newer version found earlier stays on offer. Only a version that is
      // no longer newer than this app is dropped.
      final known = availableUpdate;
      if (known != null && !isNewerVersion(known.version)) {
        availableUpdate = null;
      }
      AppLog.instance.warn('Update check failed: $updateError');
    }
    updateChecking = false;
    _notifyUpdate();
    await _saveUpdateSnapshot();
  }

  // FB Changed (20261217): writes the last answer to the cache file. A cache
  // that cannot be written does not stop the app.
  Future<void> _saveUpdateSnapshot() async {
    try {
      await _updateCache.write(
        UpdateSnapshot(
          lastCheckUtc: updateLastCheckedUtc,
          available: availableUpdate,
          error: updateError,
        ),
      );
    } catch (error) {
      AppLog.instance.warn('Update cache write failed: $error');
    }
  }

  // FB Changed (20261217): a check that ends after the app closes must not
  // notify listeners.
  void _notifyUpdate() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    // FB Changed (20261215): the one minute history retry stops with the app.
    _historyRetry?.cancel();
    _historyRetry = null;
    // FB Changed (20261223): the short station stats retry stops with the app.
    _statsRetry?.cancel();
    _statsRetry = null;
    // FB Changed (20261217): a check that ends after the app closes must not
    // notify listeners, and the update HTTP client is closed.
    // FB Changed (20261218): a running update download is cancelled too.
    _installCancel?.cancel();
    _installCancel = null;
    // FB Changed (20261220): the 12 hour update check stops with the app.
    _updateTimer?.cancel();
    _updateTimer = null;
    _disposed = true;
    _updateClient.close();
    _socket?.stop();
    _wf?.close();
    _alertsClient?.close();
    _cycloneClient?.close();
    _airClient?.close();
    _images?.close();
    _nwsRadar?.close();
    // FB Changed (20261220): close the NEXRAD Level 2 and ISS orbit clients.
    _nexradClient?.close();
    _issClient?.close();
    // FB Changed (20261225): close the Santa Tracker route client with the app.
    _santaClient?.close();
    // FB Changed (20261220): the ISS pass list timer stops with the app.
    _issRecompute?.cancel();
    _issRecompute = null;
    super.dispose();
  }
}

/// FB Changed (20261215): sea level pressure reduced from station pressure
/// with the station elevation and the device height above ground, the same
/// barometric formula PiConsole uses. Returns null when the pressure,
/// elevation or height is not usable, so the caller can fall back. Public so
/// a test checks the same maths as the tile.
double? seaLevelPressureFrom(
  double stationPressure,
  double? elevation,
  double? height,
) {
  if (!stationPressure.isFinite || stationPressure <= 0) {
    return null;
  }
  if (elevation == null || !elevation.isFinite) {
    return null;
  }
  final meters =
      elevation + (height != null && height.isFinite && height > 0 ? height : 0.0);
  if (meters <= 0) {
    return stationPressure;
  }
  const seaLevel = 1013.25;
  const gasConstant = 287.05;
  const lapseRate = 0.0065;
  const gravity = 9.80665;
  const standardTemp = 288.15;
  final exponent = (gasConstant * lapseRate) / gravity;
  final factor = math.pow(seaLevel / stationPressure, exponent).toDouble();
  final base = 1 + factor * ((lapseRate * meters) / standardTemp);
  if (!base.isFinite || base <= 0) {
    return null;
  }
  final result = stationPressure *
      math.pow(base, gravity / (gasConstant * lapseRate)).toDouble();
  return result.isFinite && result > 0 ? result : null;
}

/// FB Changed (20261215): the sea level pressure for one station history row.
/// A row that already carries sea_level_pressure is used as is. A row that
/// carries raw station_pressure is reduced with the station elevation and the
/// device height, the same way as a live socket report, so the history and the
/// live tile never mix the two pressure bases. A bad row gives null, never a
/// crash. Public so a test checks the same rule as the tile.
double? seaLevelPressureForHistorySample(
  TemperatureSample sample, {
  double? elevation,
  double? height,
}) {
  final value = sample.pressure;
  if (value == null || !value.isFinite || value <= 0) {
    return null;
  }
  if (!sample.pressureIsStation) {
    return value;
  }
  // FB Changed (20261215): when the station has no elevation, keep the raw
  // station pressure as the history value, the same fallback the live tile
  // uses, instead of dropping every history row. The old return line is kept,
  // commented, for history.
  // return seaLevelPressureFrom(value, elevation, height);
  return seaLevelPressureFrom(value, elevation, height) ?? value;
}

/// FB Changed (20261215): keep one station row per UTC minute. The first
/// row for a minute wins, so one minute rows win over the five minute
/// fallback rows. The result is sorted by time. Public so a test checks the
/// same rule as the tile.
List<TemperatureSample> minuteSamples(Iterable<TemperatureSample> samples) {
  final byMinute = <int, TemperatureSample>{};
  for (final sample in samples) {
    final minute = sample.time.toUtc().millisecondsSinceEpoch ~/ 60000;
    byMinute.putIfAbsent(minute, () => sample);
  }
  return byMinute.values.toList(growable: false)
    ..sort((a, b) => a.time.compareTo(b.time));
}

/// FB Changed (20261215): choose the station rows for the temperature trend
/// history. Each UTC minute is kept once, and the first row for that minute
/// wins, so the one minute rows win over the five minute fallback rows. The
/// result is sorted by time. Public so a test checks the same rule as the
/// tile.
List<PressurePoint> trendHistoryFrom(Iterable<TemperatureSample> samples) {
  // FB Changed (20261215): the minute rule moved into minuteSamples. The old
  // body is kept, commented, for history.
  /*
  final byMinute = <int, TemperatureSample>{};
  for (final sample in samples) {
    final minute = sample.time.toUtc().millisecondsSinceEpoch ~/ 60000;
    byMinute.putIfAbsent(minute, () => sample);
  }
  final ordered = byMinute.values.toList(growable: false)
    ..sort((a, b) => a.time.compareTo(b.time));
  return <PressurePoint>[
    for (final sample in ordered) PressurePoint(sample.time, sample.value),
  ];
  */
  return <PressurePoint>[
    for (final sample in minuteSamples(samples))
      PressurePoint(sample.time, sample.value),
  ];
}

/// FB Changed (20261215): add one pressure point to a history list. One UTC
/// minute is kept once: a later reading in the same minute replaces the
/// earlier one. Points older than [keep] before [time] are dropped. The
/// default window covers the three hour trend with a margin. Public so a
/// test checks the same rule as the tile.
void addPressurePoint(
  List<PressurePoint> history,
  DateTime time,
  double value, {
  Duration keep = const Duration(hours: 3, minutes: 30),
}) {
  if (!value.isFinite || value <= 0) {
    return;
  }
  final minute = time.toUtc().millisecondsSinceEpoch ~/ 60000;
  for (var i = history.length - 1; i >= 0; i--) {
    final pointMinute =
        history[i].time.toUtc().millisecondsSinceEpoch ~/ 60000;
    if (pointMinute == minute) {
      history[i] = PressurePoint(time, value);
      return;
    }
  }
  history.add(PressurePoint(time, value));
  history.sort((a, b) => a.time.compareTo(b.time));
  final cutoff = time.toUtc().subtract(keep);
  history.removeWhere((point) => point.time.toUtc().isBefore(cutoff));
}

/// FB Changed (20261214): the measured temperature change over a span. The
/// sample nearest to the target time wins, but only when it is inside the
/// tolerance. An app that was asleep, or a history with a gap, gives null
/// instead of a misleading trend. Public so the test can check the maths.
double? temperatureChangeFromHistory(
  List<PressurePoint> history,
  DateTime now,
  double currentTemperature,
  Duration span,
  Duration tolerance,
) {
  // FB Changed (20261215): a bad current value gives no trend, and a bad
  // history value is skipped, so a NaN never reaches the tile.
  if (!currentTemperature.isFinite) {
    return null;
  }
  final target = now.subtract(span);
  PressurePoint? closest;
  var best = tolerance;
  for (final point in history) {
    // FB Changed (20261215): skip a history row with a bad value.
    if (!point.value.isFinite) {
      continue;
    }
    final gap = point.time.difference(target).abs();
    if (gap <= best) {
      best = gap;
      closest = point;
    }
  }
  if (closest == null ||
      closest.time.isAfter(now.add(const Duration(minutes: 1)))) {
    return null;
  }
  return currentTemperature - closest.value;
}

// FB Changed (20261216): the PiConsole 3h rate. It finds the station row
// nearest to three hours ago, then divides the temperature change by the
// actual hours between that row and the current reading. The result is in °C
// per hour. PiConsole uses a five minute window for the three hour row, so
// the same window is used here. A gap gives null instead of a false rate.
double? temperatureRateFromHistory(
  List<PressurePoint> history,
  DateTime now,
  double currentTemperature,
  Duration span,
  Duration tolerance,
) {
  if (!currentTemperature.isFinite) {
    return null;
  }
  final target = now.subtract(span);
  PressurePoint? closest;
  var best = tolerance;
  for (final point in history) {
    if (!point.value.isFinite) {
      continue;
    }
    final gap = point.time.difference(target).abs();
    // FB Changed (20261216): PiConsole accepts a row only when it is less
    // than five minutes from the target. The old <= line is kept, commented,
    // for history.
    // if (gap <= best) {
    if (gap < best) {
      best = gap;
      closest = point;
    }
  }
  if (closest == null ||
      closest.time.isAfter(now.add(const Duration(minutes: 1)))) {
    return null;
  }
  final hours = now.difference(closest.time).inMilliseconds / 3600000.0;
  if (!hours.isFinite || hours <= 0) {
    return null;
  }
  final rate = (currentTemperature - closest.value) / hours;
  return rate.isFinite ? rate : null;
}

// FB Changed (20261214): the first row with the highest or the lowest
// temperature. A flat run keeps the minute it started, so a low at 08:26 does
// not move to the 08:30 five minute row. Public so a test uses the same rule
// as the tile.
DayExtreme? dayExtremeFrom(
  List<TemperatureSample> samples, {
  required bool high,
}) {
  if (samples.isEmpty) {
    return null;
  }
  // FB Changed (20261215): skip a row with a bad temperature, so a NaN cannot
  // become the day high or low. The old loop is kept, commented, for history.
  /*
  var best = samples.first;
  for (final sample in samples) {
    final better = high
        ? sample.value > best.value
        : sample.value < best.value;
    if (better) {
      best = sample;
    }
  }
  return DayExtreme(best.value, best.time);
  */
  TemperatureSample? best;
  for (final sample in samples) {
    if (!sample.value.isFinite) {
      continue;
    }
    if (best == null) {
      best = sample;
      continue;
    }
    final better = high
        ? sample.value > best.value
        : sample.value < best.value;
    if (better) {
      best = sample;
    }
  }
  if (best == null) {
    return null;
  }
  return DayExtreme(best.value, best.time);
}

class PressurePoint {
  PressurePoint(this.time, this.value);

  final DateTime time;
  final double value;
}

/// One high or low value and the hour it happens.
class DayExtreme {
  DayExtreme(this.value, this.time);

  final double value;
  final DateTime time;
}

String reportTime(DateTime? time) =>
    time == null ? 'unknown' : isoSeconds(time);

// FB Changed (20261212): added the pressure history and the frame bounds. The
// pressure tile draws a sparkline from the history; the map tiles use the
// bounds that were requested, so the land layer lines up with the image.
