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
// FB Changed (20261226): weather station accounts, saved model constants,
// saved named locations, the station catalog and the tile source helpers.
import '../core/weather_station_source.dart';
import '../core/saved_location.dart';
import 'station_catalog.dart';
// FB Changed (20261226): the pure one-time profile and layout migration.
import 'source_migration.dart';
// FB Changed (20261226): one runtime per station, so each Tempest station keeps its own live state.
import 'station_state.dart';
// FB Changed (20261226): one runtime per location point for the location
// tiles and the legacy default location fields.
import 'location_state.dart';
// FB Changed (20261226): the tile option keys and tile type sets for station
// and location sources.
import 'tile_resolution.dart';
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
// FB Changed (20261228): the Open-Meteo daily forecast client.
import '../data/sources/open_meteo.dart';
import '../data/sources/alerts.dart';
// FB Changed (20261231): the Europe alert source matches station points to the
// bundled MeteoAlarm area polygons. This import line is new.
import '../data/sources/meteoalarm_areas.dart';
import '../data/sources/cyclone.dart';
import '../data/sources/image_source.dart';
// FB Changed (20261213): the local radar tile finds the nearest NWS station.
import '../data/sources/nws_radar.dart';
// FB Changed (20261228): the local radar shows the official NWS warning and
// hazard map layers when the overlay setting is on.
import '../data/sources/nws_alerts_overlay.dart';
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
// FB Changed (20261226): the setup banner points to weather station accounts
// and tile locations now. The old text lines are kept, commented, for history.
// const String _stationSetupMessage =
//     'Add your station number and WeatherFlow token, or your latitude and '
//     'longitude, in Settings.';
const String _stationSetupMessage =
    'Add a weather station in Settings, or set a location on each tile.';

// FB Changed (20261228): the NWS alert overlays refresh every two minutes
// while a local radar map view is visible. This is separate from the
// four-minute radar frame timer.
const Duration localRadarAlertsRefreshInterval = Duration(minutes: 2);

// FB Changed (20261228): alert areas older than this get an "old" status
// note on the local radar tile and large view. Five two-minute refreshes make
// ten minutes, so one or two missed ticks do not raise the note.
const Duration localRadarAlertStaleAfter = Duration(minutes: 10);

// FB Changed (20261228): a failed alert area note ends with this text. The
// tile checks the same text, so a failed load shows in red like a failed
// radar fetch.
const String localRadarAlertFailedSuffix = 'failed to load';

// FB Changed (20261230): the local radar alert kind order from the most serious
// to the least serious. The tap lookup and the paint order share this list, so
// the two cannot drift. This constant is new.
const List<WeatherAlertKind> _localRadarAlertKindOrder = <WeatherAlertKind>[
  WeatherAlertKind.warning,
  WeatherAlertKind.watch,
  WeatherAlertKind.advisory,
  WeatherAlertKind.statement,
  WeatherAlertKind.other,
];

// FB Changed (20261228): the outcome of one alert overlay layer load, so the
// refresh can tell a good frame from a failed load or a rate limit pause and
// the tile can show the matching status note.
// FB Changed (20261228): each alert layer load now also carries the alert area
// polygons for the whole radar box, so the tap lookup can find an area away
// from the tile point. The frame and its areas are one result, so a failed,
// paused or cancelled layer never keeps stale tappable areas.
// FB Changed (20261228): one saved full alert record and the time it was read,
// so a later tap on the same radar area reuses the record. This class is new.
class _LocalRadarAlertDetailEntry {
  const _LocalRadarAlertDetailEntry({required this.alert, required this.at});

  final WeatherAlert alert;
  final DateTime at;
}

// FB Changed (20261230): one shared result of the local radar alert lookup.
// It holds the alerts sorted newest first, every polygon record by alert key,
// the box keys of the shown layers, and the two layer switches. The shows
// method keeps the layer rule in one place, so the tap lookup and the painted
// alert areas cannot drift. This class is new.
// FB Changed (20261230): the lookup now also holds the active point alerts, so
// the badge, list, map and tap can show one list and point versus radar view
// counts. The old class lines are kept, commented, for history.
/*
class _LocalRadarAlertLookup {
  const _LocalRadarAlertLookup({
    required this.sorted,
    required this.hitById,
    required this.shownBoxIds,
    required this.showWarnings,
    required this.showHazards,
  });

  final List<WeatherAlert> sorted;
  final Map<String, List<WeatherAlert>> hitById;
  final Set<String> shownBoxIds;
  final bool showWarnings;
  final bool showHazards;

  // FB Changed (20261230): true when the alert belongs to a shown layer. An
  // alert in a shown box list uses that layer; every other alert follows the
  // short-fuse rule. This method is new.
  bool shows(WeatherAlert alert, String key) {
    if (shownBoxIds.contains(key)) {
      return true;
    }
    return alertIsShortFuseWarning(alert) ? showWarnings : showHazards;
  }
}
*/
class _LocalRadarAlertLookup {
  const _LocalRadarAlertLookup({
    required this.sorted,
    required this.pointAlerts,
    required this.hitById,
    required this.shownBoxIds,
    required this.showWarnings,
    required this.showHazards,
  });

  final List<WeatherAlert> sorted;
  // FB Changed (20261230): the active location alerts that are also in sorted.
  // This field is new.
  final List<WeatherAlert> pointAlerts;
  final Map<String, List<WeatherAlert>> hitById;
  final Set<String> shownBoxIds;
  final bool showWarnings;
  final bool showHazards;

  // FB Changed (20261230): true when the alert belongs to a shown layer. An
  // alert in a shown box list uses that layer; every other alert follows the
  // short-fuse rule. This method is new.
  bool shows(WeatherAlert alert, String key) {
    if (shownBoxIds.contains(key)) {
      return true;
    }
    return alertIsShortFuseWarning(alert) ? showWarnings : showHazards;
  }
}

// FB Changed (20261230): a layer load result now carries the cause and retry
// time of a failed or paused layer, so Data status can show them. The old
// class lines are kept, commented, for history.
/*
class _AlertOverlayLoad {
  const _AlertOverlayLoad({
    this.frame,
    this.failed = false,
    this.paused = false,
    this.areas = const <WeatherAlert>[],
  });

  final ImageFrame? frame;
  final bool failed;
  final bool paused;
  // FB Changed (20261228): the alerts with their polygons across the radar box
  // for this layer. The list is empty when the load failed, paused or no area
  // client is set.
  final List<WeatherAlert> areas;
}
*/
class _AlertOverlayLoad {
  const _AlertOverlayLoad({
    this.frame,
    this.failed = false,
    this.paused = false,
    this.areas = const <WeatherAlert>[],
    // FB Changed (20261230): cause and retryAt are new parameters.
    this.cause,
    this.retryAt,
  });

  final ImageFrame? frame;
  final bool failed;
  final bool paused;
  // FB Changed (20261228): the alerts with their polygons across the radar box
  // for this layer. The list is empty when the load failed, paused or no area
  // client is set.
  final List<WeatherAlert> areas;
  // FB Changed (20261230): the masked failure cause and the pause retry time,
  // when known. These fields are new.
  final String? cause;
  final DateTime? retryAt;
}

// FB Changed (20261226): a test can build the account socket with this factory
// type, so a test can check that the socket starts without a real WebSocket
// connection. The app uses the WeatherFlowSocket constructor directly.
typedef WeatherStationSocketBuilder = WeatherFlowSocket Function({
  required String token,
  required List<int> deviceIds,
  required void Function(int deviceId, Observation) onObservation,
  required void Function(int deviceId, RapidWind) onRapidWind,
  required void Function(int deviceId, Strike) onStrike,
  required void Function(SocketState state, String? message) onState,
  // FB Changed (20261228): the builder also passes the socket problem callback,
  // so a fake socket can report the same failure cause as the real one. This
  // parameter is new.
  required void Function(String message) onProblem,
});

// FB Changed (20261228): maps a live socket state to the phase the Data status
// row shows. This function is new.
LiveSocketPhase _liveSocketPhaseForHealth(SocketState state) {
  switch (state) {
    case SocketState.stopped:
      return LiveSocketPhase.stopped;
    case SocketState.connecting:
      return LiveSocketPhase.connecting;
    case SocketState.live:
      return LiveSocketPhase.live;
    case SocketState.waiting:
      return LiveSocketPhase.reconnecting;
    case SocketState.rejected:
      return LiveSocketPhase.rejected;
  }
}

// FB Changed (20261230): one retry request for one Data status source row. It
// holds the row details and the polls and socket state that the source owner
// fills, so the dispatcher can close retry progress in one place. This class is
// new.
// FB Changed (20261230): the class now holds the source id, the pending polls
// and the socket start state. The clean and kind fields were cut because no
// owner read them.
class _SourceRetry {
  _SourceRetry({
    // FB Changed (20261230): the clean and kind fields were unused. The old
    // lines are kept, commented, for history. Only the source id is needed.
    // required this.clean,
    // required this.kind,
    required this.sourceId,
  });

  // FB Changed (20261230): the clean and kind fields were unused. The old
  // lines are kept, commented, for history.
  // final String clean;
  // final String kind;
  final String sourceId;
  final List<Future<void>> pending = <Future<void>>[];
  bool socketStarted = false;
}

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
    // FB Changed (20261226): a test can pass a model-aware WeatherFlow client
    // factory, so station account tests need no network. The old single-token
    // factory stays for the legacy path and existing tests.
    this.weatherStationClientFor,
    // FB Changed (20261226): a test can pass a secret store that skips the
    // Windows process calls, which do not finish inside a widget test clock.
    SecretStore? secretStore,
    // FB Changed (20261226): a test can pass an account socket builder, so a
    // socket start check needs no network connection. The app leaves it null.
    this.weatherStationSocketFor,
  }) : _secrets = secretStore ?? SecretStore(),
       _weatherFlowClientFor =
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
       // FB Changed (20261226): the model-aware client factory joins the
       // initializer list. The old last initializer line and its comment stay
       // for history.
       // _mapCache = mapCache ?? MapDataCache.instance;
       _mapCache = mapCache ?? MapDataCache.instance;

  // FB Changed (20261215): builds the WeatherFlow client for a token.
  final WeatherFlowClient Function(String token) _weatherFlowClientFor;

  // FB Changed (20261226): optional model-aware WeatherFlow client factory for
  // weather station accounts. Null in the app, where the client is built with
  // WeatherFlowClient(stationModel: ...).
  final WeatherFlowClient Function(String token, String stationModel)?
      weatherStationClientFor;

  // FB Changed (20261226): optional account socket builder for tests. Null in
  // the app, where each account socket is a real WeatherFlowSocket.
  final WeatherStationSocketBuilder? weatherStationSocketFor;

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
  // FB Changed (20261226): the secret store is set in the constructor, so a
  // test can pass its own. The old field line is kept, commented, for history.
  // final SecretStore _secrets = SecretStore();
  final SecretStore _secrets;
  final RainTracker _rain = RainTracker();
  // FB Changed (20261226): the in-memory station catalog, filled from each
  // account's model API response. profile.stationSources owns the accounts.
  final StationCatalog stationCatalog = StationCatalog();

  // FB Changed (20261226): the runtime map. The legacy runtime is the old
  // single-station state, so direct controller field writes keep working.
  final Map<String, StationRuntime> _stationRuntimes = <String, StationRuntime>{};

  // FB Changed (20261226): the legacy runtime is made once and kept, so a
  // station id change in the profile cannot switch direct field writes to a
  // second empty runtime. The field is new.
  StationRuntime? _legacyRuntime;

  StationRuntime get legacyStationRuntime =>
      _legacyRuntime ??= runtimeFor(
        StationKey(
          sourceId: '',
          stationId: int.tryParse(profile.stationId) ?? 0,
        ),
      );

  StationRuntime runtimeFor(StationKey key) {
    return _stationRuntimes.putIfAbsent(
      key.id,
      () => StationRuntime(
        key: key,
        health: health,
        now: _now,
        showNearcastRain: () => profile.showNearcastRain,
      ),
    );
  }

  Station? get station => legacyStationRuntime.station;
  set station(Station? value) => legacyStationRuntime.setStation(value);
  Observation? get observation => legacyStationRuntime.observation;
  set observation(Observation? value) =>
      legacyStationRuntime.observation = value;
  Forecast? get forecast => legacyStationRuntime.forecast;
  set forecast(Forecast? value) => legacyStationRuntime.forecast = value;
  DateTime? get forecastTime => legacyStationRuntime.forecastTime;
  set forecastTime(DateTime? value) =>
      legacyStationRuntime.forecastTime = value;
  RapidWind? get rapidWind => legacyStationRuntime.rapidWind;
  set rapidWind(RapidWind? value) => legacyStationRuntime.rapidWind = value;
  Strike? get lastStrike => legacyStationRuntime.lastStrike;
  set lastStrike(Strike? value) => legacyStationRuntime.lastStrike = value;
  LightningStats? get lightningStats => legacyStationRuntime.lightningStats;
  set lightningStats(LightningStats? value) =>
      legacyStationRuntime.lightningStats = value;
  DateTime? get lightningStatsTime => legacyStationRuntime.lightningStatsTime;
  set lightningStatsTime(DateTime? value) =>
      legacyStationRuntime.lightningStatsTime = value;
  String? get lightningStatsMessage =>
      legacyStationRuntime.lightningStatsMessage;
  set lightningStatsMessage(String? value) =>
      legacyStationRuntime.lightningStatsMessage = value;
  double? get rainRate => legacyStationRuntime.rainRate;
  set rainRate(double? value) => legacyStationRuntime.rainRate = value;
  bool get _sawRainToday => legacyStationRuntime.sawRainTodayFlag;
  set _sawRainToday(bool value) =>
      legacyStationRuntime.sawRainTodayFlag = value;
  DateTime? get _sawRainDay => legacyStationRuntime.sawRainDay;
  set _sawRainDay(DateTime? value) =>
      legacyStationRuntime.sawRainDay = value;
  int? get _lastStrikes1h => legacyStationRuntime.lastStrikes1h;
  set _lastStrikes1h(int? value) =>
      legacyStationRuntime.lastStrikes1h = value;
  int? get _lastStrikes3h => legacyStationRuntime.lastStrikes3h;
  set _lastStrikes3h(int? value) =>
      legacyStationRuntime.lastStrikes3h = value;
  DateTime? get _lastStrikes1hAt => legacyStationRuntime.lastStrikes1hAt;
  set _lastStrikes1hAt(DateTime? value) =>
      legacyStationRuntime.lastStrikes1hAt = value;
  DateTime? get _lastStrikes3hAt => legacyStationRuntime.lastStrikes3hAt;
  set _lastStrikes3hAt(DateTime? value) =>
      legacyStationRuntime.lastStrikes3hAt = value;
  DateTime? get _lastStrikeAt => legacyStationRuntime.lastStrikeAt;
  set _lastStrikeAt(DateTime? value) =>
      legacyStationRuntime.lastStrikeAt = value;
  double? get _lastStrikeKm => legacyStationRuntime.lastStrikeKm;
  set _lastStrikeKm(double? value) =>
      legacyStationRuntime.lastStrikeKm = value;
  double? get _lastSeaLevelPressure =>
      legacyStationRuntime.lastSeaLevelPressure;
  set _lastSeaLevelPressure(double? value) =>
      legacyStationRuntime.lastSeaLevelPressure = value;
  List<PressurePoint> get pressureHistory =>
      legacyStationRuntime.pressureHistory;
  List<PressurePoint> get pressureDayHistory =>
      legacyStationRuntime.pressureDayHistory;
  List<PressurePoint> get temperatureHistory =>
      legacyStationRuntime.temperatureHistory;
  double? get temperature24hAgo => legacyStationRuntime.temperature24hAgo;
  set temperature24hAgo(double? value) =>
      legacyStationRuntime.temperature24hAgo = value;
  List<PressurePoint> get temperature24hSamples =>
      legacyStationRuntime.temperature24hSamples;
  DayExtreme? get todayHighMeasured =>
      legacyStationRuntime.todayHighMeasured;
  set todayHighMeasured(DayExtreme? value) =>
      legacyStationRuntime.todayHighMeasured = value;
  DayExtreme? get todayLowMeasured => legacyStationRuntime.todayLowMeasured;
  set todayLowMeasured(DayExtreme? value) =>
      legacyStationRuntime.todayLowMeasured = value;
  SocketState get socketState => legacyStationRuntime.socketState;
  set socketState(SocketState value) =>
      legacyStationRuntime.socketState = value;
  String? get socketMessage => legacyStationRuntime.socketMessage;
  set socketMessage(String? value) =>
      legacyStationRuntime.socketMessage = value;
  String? get setupMessage => legacyStationRuntime.setupMessage;
  set setupMessage(String? value) =>
      legacyStationRuntime.setupMessage = value;
  bool get _busyWeather => legacyStationRuntime.busyWeather;
  set _busyWeather(bool value) => legacyStationRuntime.busyWeather = value;
  bool get _busyForecast => legacyStationRuntime.busyForecast;
  set _busyForecast(bool value) => legacyStationRuntime.busyForecast = value;
  bool get _busyLightning => legacyStationRuntime.busyLightning;
  set _busyLightning(bool value) =>
      legacyStationRuntime.busyLightning = value;
  int get _historyRetryCount => legacyStationRuntime.historyRetryCount;
  set _historyRetryCount(int value) =>
      legacyStationRuntime.historyRetryCount = value;
  int get _statsRetryCount => legacyStationRuntime.statsRetryCount;
  set _statsRetryCount(int value) =>
      legacyStationRuntime.statsRetryCount = value;

  Profile profile = Profile();
  String? token;
  String? openAqKey;

  LayoutSpec? layout;
  // FB Changed (20261228): the dashboard page on screen. The two-minute alert
  // overlay refresh only covers local radar tiles on this page.
  int _visibleLayoutPage = 0;
  int get visibleLayoutPage => _visibleLayoutPage;
  // FB Changed (20261228): the refresh clamps this page to the current layout
  // page count, so the setter only stores it. The old clamp lines are kept,
  // commented, for history.
  // void setVisibleLayoutPage(int index) {
  //   final current = layout;
  //   final count = current?.pages.length ?? 0;
  //   _visibleLayoutPage = count <= 0
  //       ? 0
  //       : index.clamp(0, count - 1).toInt();
  // }
  void setVisibleLayoutPage(int index) {
    _visibleLayoutPage = index;
  }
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

  // FB Changed (20261226): old state line, kept commented, for history.
  // Observation? observation;
  // FB Changed (20261226): old state line, kept commented, for history.
  // Forecast? forecast;
  // FB Changed (20261226): old state line, kept commented, for history.
  // RapidWind? rapidWind;
  // FB Changed (20261226): old state line, kept commented, for history.
  // Strike? lastStrike;
  // FB Changed (20261214): the official daily, monthly and yearly strike
  // totals, plus when they were read. The live counts come from the station.
  // FB Changed (20261226): old state line, kept commented, for history.
  // LightningStats? lightningStats;
  // FB Changed (20261226): old state line, kept commented, for history.
  // DateTime? lightningStatsTime;
  // FB Changed (20261226): old state line, kept commented, for history.
  // String? lightningStatsMessage;
  // FB Changed (20261214): when the last good forecast arrived. The forecast
  // tile shows it in the frame as its update time.
  // FB Changed (20261226): old state line, kept commented, for history.
  // DateTime? forecastTime;
  // FB Changed (20261226): old state line, kept commented, for history.
  // double? rainRate;
  // FB Changed (20261213): a day that saw rain or snow keeps that fact, so a
  // wet day below the measurable amount can still say Trace when it is dry
  // again. The flag drops when the local date changes.
  // FB Changed (20261226): old state line, kept commented, for history.
  // bool _sawRainToday = false;
  // FB Changed (20261226): old state line, kept commented, for history.
  // DateTime? _sawRainDay;
  // FB Changed (20261214): the live socket sends obs_st, which has no lightning
  // fields. Keep the last values from the REST station report here, so a socket
  // report cannot erase the last strike time, its distance or the 1h/3h counts.
  // FB Changed (20261226): old state line, kept commented, for history.
  // int? _lastStrikes1h;
  // FB Changed (20261226): old state line, kept commented, for history.
  // int? _lastStrikes3h;
  // FB Changed (20261223): the time of the REST report that gave the 1h and
  // 3h strike counts. The daily total check uses it to see if those windows
  // are inside today, so a missed midnight rollover cannot make today too low.
  // FB Changed (20261223): each live count now keeps its own report time, so a
  // report with only one count cannot pair the other with an older count or a
  // forecast fallback. The old single time is kept, commented, for history.
  // DateTime? _lastStrikesAt;
  // FB Changed (20261226): old state line, kept commented, for history.
  // DateTime? _lastStrikes1hAt;
  // FB Changed (20261226): old state line, kept commented, for history.
  // DateTime? _lastStrikes3hAt;
  // FB Changed (20261226): old state line, kept commented, for history.
  // DateTime? _lastStrikeAt;
  // FB Changed (20261226): old state line, kept commented, for history.
  // double? _lastStrikeKm;
  // FB Changed (20261215): the last sea level pressure from the station
  // endpoint. A socket obs_st has only station pressure, so this value stays
  // in use until the next station report gives a new one.
  // FB Changed (20261226): old state line, kept commented, for history.
  // double? _lastSeaLevelPressure;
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

  // FB Changed (20261226): old state lines are kept, commented, for history.
  // They now forward to the default location runtime.
  // List<WeatherAlert> alerts = <WeatherAlert>[];
  List<WeatherAlert> get alerts => defaultLocationRuntime.alerts;
  set alerts(List<WeatherAlert> value) =>
      defaultLocationRuntime.alerts = value;
  List<Storm> storms = <Storm>[];
  final Map<String, StormTrack> stormTracks = <String, StormTrack>{};
  // FB Changed (20261226): old state line, kept commented, for history.
  // AirQuality? air;
  AirQuality? get air => defaultLocationRuntime.air;
  set air(AirQuality? value) => defaultLocationRuntime.air = value;
  // FB Changed (20261228): default runtime getters for the Open-Meteo tile.
  // These lines are new and follow the air getters.
  OpenMeteoForecast? get openMeteo => defaultLocationRuntime.openMeteo;
  set openMeteo(OpenMeteoForecast? value) =>
      defaultLocationRuntime.openMeteo = value;
  String? get openMeteoMessage => defaultLocationRuntime.openMeteoMessage;
  set openMeteoMessage(String? value) =>
      defaultLocationRuntime.openMeteoMessage = value;

  // FB Changed (20261226): the key of the default location. When the profile
  // has a valid latitude and longitude it is that point; otherwise none.
  LocationKey get defaultLocationKey {
    final lat = profile.latitude;
    final lon = profile.longitude;
    if (lat != null &&
        lon != null &&
        isValidLatitude(lat) &&
        isValidLongitude(lon)) {
      return LocationKey.fromPoint(LatLng(lat, lon));
    }
    return LocationKey.none;
  }

  /// FB Changed (20261226): the runtime of the default location, for the old
  /// single-location controller fields and wrappers.
  LocationRuntime get defaultLocationRuntime =>
      _locationRuntimeFor(defaultLocationKey);

  LocationRuntime _locationRuntimeFor(LocationKey key) {
    return _locationRuntimes.putIfAbsent(
      key.id,
      () => LocationRuntime(key: key, now: _now),
    );
  }

  /// FB Changed (20261226): the point a location tile uses. A valid tile option
  /// pair wins; otherwise the profile default; otherwise null.
  LatLng? locationPointForTile(TileSpec tile) =>
      tileLocation(tile, profile);

  /// FB Changed (20261226): never null. A tile with a point gets that point's
  /// runtime; a tile with no point gets the default runtime, so legacy tests
  /// that write controller.alerts keep working.
  LocationRuntime locationRuntimeForTile(TileSpec tile) {
    final point = locationPointForTile(tile);
    if (point == null) {
      return defaultLocationRuntime;
    }
    return _locationRuntimeFor(LocationKey.fromPoint(point));
  }

  // FB Changed (20261226): the image feed state of one location, kind and
  // tile source option. The entry is created on first use, so the tile and
  // its poller share the same object.
  ImageFeedState _feedStateFor(
    LocationRuntime location,
    String kind,
    String sourceOption,
  ) {
    final key = imageFeedKey(kind, location.key, sourceOption);
    if (kind == 'radar') {
      return location.radarFeeds.putIfAbsent(key, ImageFeedState.new);
    }
    return location.satelliteFeeds.putIfAbsent(key, ImageFeedState.new);
  }

  // FB Changed (20261226): the legacy image fields forward to the default
  // location runtime feed with an empty source option.
  ImageFeedState get _legacyRadarFeed =>
      _feedStateFor(defaultLocationRuntime, 'radar', '');
  ImageFeedState get _legacySatelliteFeed =>
      _feedStateFor(defaultLocationRuntime, 'satellite', '');
  ImageFeedState get _legacyLocalRadarFeed =>
      defaultLocationRuntime.localRadarFeed;

  /// FB Changed (20261226): the radar feed of one tile. The tile location and
  /// the source option select the feed; an empty option means the first
  /// enabled source that covers the point.
  ImageFeedState radarFeedForTile(TileSpec tile) {
    final location = locationRuntimeForTile(tile);
    return _feedStateFor(location, 'radar', tile.optionString('source', ''));
  }

  /// FB Changed (20261226): the satellite feed of one tile.
  ImageFeedState satelliteFeedForTile(TileSpec tile) {
    final location = locationRuntimeForTile(tile);
    return _feedStateFor(
      location,
      'satellite',
      tile.optionString('source', ''),
    );
  }

  /// FB Changed (20261226): the local radar feed of one tile. Local radar has
  /// one feed and one overlay set per location runtime.
  ImageFeedState localRadarFeedForTile(TileSpec tile) =>
      locationRuntimeForTile(tile).localRadarFeed;

  /// FB Changed (20261226): the alerts of every Alerts tile in the layout, in
  /// tile order, each with the label of its location. Alerts with no tile
  /// point are skipped. The same alert on several tiles shows once with the
  /// labels joined, so the ticker follows the Alerts tiles and names the
  /// locations when there are two or more. No Alerts tile gives an empty
  /// list, so no ticker shows.
  List<LocatedAlert> get tickerAlerts {
    final current = layout;
    if (current == null) {
      return const <LocatedAlert>[];
    }
    final order = <String>[];
    final alertByKey = <String, WeatherAlert>{};
    final labelsByKey = <String, List<String>>{};
    // FB Changed (20261230): read only alerts that are active at the current
    // time, so the footer ticker and the footer list drop an ended alert on
    // their 15 second clock without waiting for a new poll. This line is new.
    final now = DateTime.now().toUtc();
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type != 'alerts') {
          continue;
        }
        final point = tileLocation(tile, profile);
        if (point == null) {
          continue;
        }
        final runtime = locationRuntimeForTile(tile);
        final label = tileLocationLabel(tile, profile).trim();
        // FB Changed (20261230): skip alerts at or past their end time. The
        // old loop line is kept, commented, for history.
        // for (final alert in runtime.alerts) {
        // FB Changed (20261230): use the shared active-only filter helper, so
        // the rule has one owner. The old inline filter is kept, commented,
        // for history.
        // for (final alert in runtime.alerts.where(
        //   (alert) => alertIsActiveAt(alert, now),
        // )) {
        for (final alert in activeAlertsAt(runtime.alerts, now)) {
          final identity = alert.id.trim().isNotEmpty
              ? alert.id.trim()
              : '${alert.source}|${alert.title}|${alert.sent}|${alert.area}';
          if (!alertByKey.containsKey(identity)) {
            alertByKey[identity] = alert;
            labelsByKey[identity] = <String>[];
            order.add(identity);
          }
          final labels = labelsByKey[identity]!;
          if (label.isNotEmpty && !labels.contains(label)) {
            labels.add(label);
          }
        }
      }
    }
    return <LocatedAlert>[
      for (final identity in order)
        LocatedAlert(
          alert: alertByKey[identity]!,
          locationLabel: labelsByKey[identity]!.join(', '),
        ),
    ];
  }

  /// FB Changed (20261226): the ISS passes for one tile, filtered by the tile
  /// days option and the profile ISS days default.
  List<IssPass> issPassesForTile(TileSpec tile) {
    final runtime = locationRuntimeForTile(tile);
    final days = tile
        .optionInt(tileIssDaysKey, profile.issDays)
        .clamp(1, 14)
        .toInt();
    final now = DateTime.now().toUtc();
    final limit = now.add(Duration(days: days));
    return runtime.issPasses
        .where(
          (pass) =>
              pass.setUtc.isAfter(now) && pass.riseUtc.isBefore(limit),
        )
        .toList(growable: false);
  }

  /// FB Changed (20261226): the location runtimes the timers serve: the
  /// default runtime and every runtime of a location tile in the layout.
  List<LocationRuntime> _activeLocationRuntimes() {
    final result = <LocationRuntime>[defaultLocationRuntime];
    final current = layout;
    if (current != null) {
      for (final page in current.pages) {
        for (final tile in page.tiles) {
          if (!locationTileTypes.contains(tile.type)) {
            continue;
          }
          final runtime = locationRuntimeForTile(tile);
          if (!result.contains(runtime)) {
            result.add(runtime);
          }
        }
      }
    }
    return result;
  }

  /// FB Changed (20261226): keeps the location runtimes in step with the
  /// current layout and starts the first keyed polls of each new location.
  void _syncLocationRuntimes() {
    final keys = <String, LocationKey>{
      defaultLocationRuntime.key.id: defaultLocationRuntime.key,
    };
    final current = layout;
    if (current != null) {
      for (final page in current.pages) {
        for (final tile in page.tiles) {
          if (!locationTileTypes.contains(tile.type)) {
            continue;
          }
          final runtime = locationRuntimeForTile(tile);
          keys[runtime.key.id] = runtime.key;
        }
      }
    }
    for (final key in keys.values) {
      _locationRuntimeFor(key);
    }
    for (final id in _locationRuntimes.keys.toList()) {
      if (keys.containsKey(id)) {
        continue;
      }
      final removed = _locationRuntimes.remove(id);
      if (removed != null) {
        // FB Changed (20261226): the old clearing lines are kept, commented,
        // for history. The runtime clear also drops the image feeds and bumps
        // their run counters, so a late reply for the removed point is lost.
        // removed.issRecompute?.cancel();
        // removed.alertsRun++;
        // removed.busyAlerts = false;
        // removed.airRun++;
        // removed.busyAir = false;
        // removed.issRun++;
        // removed.issBusy = false;
        removed.clearForLocationChange();
      }
      _startedLocationPolls.remove(id);
      // FB Changed (20261228): forget the Open-Meteo start mark of the removed
      // runtime too. This line is new.
      _startedOpenMeteoPolls.remove(id);
    }
    for (final id in keys.keys) {
      if (!_startedLocationPolls.add(id)) {
        continue;
      }
      final runtime = _locationRuntimes[id];
      if (runtime == null) {
        continue;
      }
      unawaited(pollAlertsFor(runtime));
      unawaited(pollAirFor(runtime));
      if (issWanted) {
        unawaited(pollIssFor(runtime));
      }
    }
    // FB Changed (20261228): start the Open-Meteo poll only for a runtime that
    // has an Open-Meteo tile. A layout change that adds the first such tile
    // starts it here too. These lines are new.
    for (final id in keys.keys) {
      final runtime = _locationRuntimes[id];
      if (runtime == null || !_openMeteoWantedFor(runtime)) {
        continue;
      }
      if (_startedOpenMeteoPolls.add(id)) {
        unawaited(pollOpenMeteoFor(runtime));
      }
    }
  }

  /// FB Changed (20261228): true when the current layout has an Open-Meteo
  /// forecast tile bound to this location runtime. It is new.
  bool _openMeteoWantedFor(LocationRuntime runtime) {
    final current = layout;
    if (current == null) {
      return false;
    }
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type != 'openMeteo') {
          continue;
        }
        if (locationRuntimeForTile(tile).key.id == runtime.key.id) {
          return true;
        }
      }
    }
    return false;
  }

  // FB Changed (20261226): old state lines are kept, commented, for history.
  // They now forward to the image feed of the default location runtime, so
  // every location tile keeps its own frames, bounds, overlays and messages.
  // List<ImageFrame> radarFrames = <ImageFrame>[];
  List<ImageFrame> get radarFrames => _legacyRadarFeed.frames;
  set radarFrames(List<ImageFrame> value) => _legacyRadarFeed.frames = value;
  // List<ImageFrame> satelliteFrames = <ImageFrame>[];
  List<ImageFrame> get satelliteFrames => _legacySatelliteFeed.frames;
  set satelliteFrames(List<ImageFrame> value) =>
      _legacySatelliteFeed.frames = value;
  // LatLngBounds? radarBounds;
  LatLngBounds? get radarBounds => _legacyRadarFeed.bounds;
  set radarBounds(LatLngBounds? value) => _legacyRadarFeed.bounds = value;
  // LatLngBounds? satelliteBounds;
  LatLngBounds? get satelliteBounds => _legacySatelliteFeed.bounds;
  set satelliteBounds(LatLngBounds? value) =>
      _legacySatelliteFeed.bounds = value;
  // FB Changed (20261213): the local radar tile keeps its own frame and label,
  // so it can show the nearest station while the national mosaic stays too.
  // FB Changed (20261226): old line, kept commented, for history.
  // List<ImageFrame> localRadarFrames = <ImageFrame>[];
  List<ImageFrame> get localRadarFrames => _legacyLocalRadarFeed.frames;
  set localRadarFrames(List<ImageFrame> value) =>
      _legacyLocalRadarFeed.frames = value;
  // FB Changed (20261213): the white state line overlay for the super-res
  // local radar. A GIF with its own map does not use it.
  // FB Changed (20261226): old line, kept commented, for history. The overlay
  // lives on the location runtime now.
  // ImageFrame? localRadarBorder;
  ImageFrame? get localRadarBorder => defaultLocationRuntime.localRadarBorder;
  set localRadarBorder(ImageFrame? value) =>
      defaultLocationRuntime.localRadarBorder = value;
  // FB Changed (20261213): the white major road overlay for the local radar.
  // The US Census service supplies it; it is kept until the station changes.
  // ImageFrame? localRadarRoads;
  ImageFrame? get localRadarRoads => defaultLocationRuntime.localRadarRoads;
  set localRadarRoads(ImageFrame? value) =>
      defaultLocationRuntime.localRadarRoads = value;
  // FB Changed (20261221): the county line overlay for the US local radar.
  // The Census service supplies it; it is kept until the station changes.
  // ImageFrame? localRadarCounties;
  ImageFrame? get localRadarCounties =>
      defaultLocationRuntime.localRadarCounties;
  set localRadarCounties(ImageFrame? value) =>
      defaultLocationRuntime.localRadarCounties = value;
  // FB Changed (20261228): the NWS warning and hazard overlays for the local
  // radar. The old default getters forward to the default location runtime.
  ImageFrame? get localRadarWarnings =>
      defaultLocationRuntime.localRadarWarnings;
  set localRadarWarnings(ImageFrame? value) =>
      defaultLocationRuntime.localRadarWarnings = value;
  ImageFrame? get localRadarHazards =>
      defaultLocationRuntime.localRadarHazards;
  set localRadarHazards(ImageFrame? value) =>
      defaultLocationRuntime.localRadarHazards = value;
  // LatLngBounds? localRadarBounds;
  LatLngBounds? get localRadarBounds => _legacyLocalRadarFeed.bounds;
  set localRadarBounds(LatLngBounds? value) =>
      _legacyLocalRadarFeed.bounds = value;
  // String? localRadarLabel;
  String? get localRadarLabel => defaultLocationRuntime.localRadarLabel;
  set localRadarLabel(String? value) =>
      defaultLocationRuntime.localRadarLabel = value;
  // FB Changed (20261226): old state line, kept commented, for history.
  // final List<PressurePoint> pressureHistory = <PressurePoint>[];
  // FB Changed (20261214): today's pressure rows, so the tile can show the
  // day's high and low with the time each happened.
  // FB Changed (20261226): old state line, kept commented, for history.
  // final List<PressurePoint> pressureDayHistory = <PressurePoint>[];
  // FB Changed (20261213): keep the temperature too, so the temperature tile
  // can show a measured 24-hour change even before the forecast loads.
  // FB Changed (20261226): old state line, kept commented, for history.
  // final List<PressurePoint> temperatureHistory = <PressurePoint>[];
  // FB Changed (20261226): old state line, kept commented, for history.
  // double? temperature24hAgo;
  // FB Changed (20261216): the station rows from the hour around the same
  // time yesterday. The 24 hour difference picks the row nearest the current
  // reading time minus 24 hours, so it keeps the right minute between the half
  // hour history refreshes. The old single value above stays as the fallback.
  // FB Changed (20261226): old state line, kept commented, for history.
  // final List<PressurePoint> temperature24hSamples = <PressurePoint>[];
  // FB Changed (20261226): old state line, kept commented, for history.
  // DayExtreme? todayHighMeasured;
  // FB Changed (20261226): old state line, kept commented, for history.
  // DayExtreme? todayLowMeasured;

  // FB Changed (20261214): each image tile shows the last successful fetch and
  // warns when the newest image has not changed. A small hash of the newest
  // frame tells a real new scan from a repeated copy.
  // FB Changed (20261226): old state lines are kept, commented, for history.
  // They now forward to the default location runtime image feeds.
  // ImageFreshness radarFreshness = const ImageFreshness();
  ImageFreshness get radarFreshness => _legacyRadarFeed.freshness;
  set radarFreshness(ImageFreshness value) =>
      _legacyRadarFeed.freshness = value;
  // ImageFreshness localRadarFreshness = const ImageFreshness();
  ImageFreshness get localRadarFreshness =>
      _legacyLocalRadarFeed.freshness;
  set localRadarFreshness(ImageFreshness value) =>
      _legacyLocalRadarFeed.freshness = value;
  // ImageFreshness satelliteFreshness = const ImageFreshness();
  ImageFreshness get satelliteFreshness => _legacySatelliteFeed.freshness;
  set satelliteFreshness(ImageFreshness value) =>
      _legacySatelliteFeed.freshness = value;
  // FB Changed (20261226): the image hashes moved into the feed states. The old
  // lines are kept, commented, for history.
  // int? _radarImageHash;
  // int? _localRadarImageHash;
  // int? _satelliteImageHash;
  // String? radarMessage;
  String? get radarMessage => _legacyRadarFeed.message;
  set radarMessage(String? value) => _legacyRadarFeed.message = value;
  // String? satelliteMessage;
  String? get satelliteMessage => _legacySatelliteFeed.message;
  set satelliteMessage(String? value) => _legacySatelliteFeed.message = value;
  // FB Changed (20261213): a message just for the local radar tile.
  // String? localRadarMessage;
  String? get localRadarMessage => _legacyLocalRadarFeed.message;
  set localRadarMessage(String? value) =>
      _legacyLocalRadarFeed.message = value;
  // FB Changed (20261220): the ISS spotting tile. The passes are calculated
  // on this device from the saved CelesTrak orbit record for the station
  // location or the custom point in the ISS dialog.
  // FB Changed (20261226): old ISS state lines are kept, commented, for
  // history. They now forward to the default location runtime, and each
  // location runtime keeps its own ISS passes and timers.
  // List<IssPass> issPasses = <IssPass>[];
  List<IssPass> get issPasses => defaultLocationRuntime.issPasses;
  set issPasses(List<IssPass> value) =>
      defaultLocationRuntime.issPasses = value;
  // DateTime? issPassesAt;
  DateTime? get issPassesAt => defaultLocationRuntime.issPassesAt;
  set issPassesAt(DateTime? value) =>
      defaultLocationRuntime.issPassesAt = value;
  DateTime? issTleEpochUtc;
  // String? issMessage;
  String? get issMessage => defaultLocationRuntime.issMessage;
  set issMessage(String? value) => defaultLocationRuntime.issMessage = value;
  // bool issBusy = false;
  bool get issBusy => defaultLocationRuntime.issBusy;
  set issBusy(bool value) => defaultLocationRuntime.issBusy = value;
  IssTle? _issTle;
  DateTime? _issTleFetchedAt;
  // FB Changed (20261226): the orbit fetch in progress. Concurrent ISS polls
  // for different locations share this future, so CelesTrak is asked once.
  Future<IssTle>? _issTleFetch;
  // FB Changed (20261226): old private ISS guard lines are kept, commented,
  // for history. Each location runtime carries its own busy flag and run.
  // bool _busyIss = false;
  // int _issRun = 0;
  // bool _issPending = false;
  // FB Changed (20261220): one-shot timer that calculates the pass list again
  // after the next pass sets. It uses the saved orbit record, so this needs
  // no network call.
  // FB Changed (20261226): old timer line, kept commented, for history. Each
  // location runtime now has its own issRecompute timer.
  // Timer? _issRecompute;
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
  // FB Changed (20261226): old state lines are kept, commented, for history.
  // They now forward to the default location runtime.
  // String? alertsMessage;
  String? get alertsMessage => defaultLocationRuntime.alertsMessage;
  set alertsMessage(String? value) =>
      defaultLocationRuntime.alertsMessage = value;
  String? stormMessage;
  // String? airMessage;
  String? get airMessage => defaultLocationRuntime.airMessage;
  set airMessage(String? value) => defaultLocationRuntime.airMessage = value;

  // FB Changed (20261226): old state line, kept commented, for history.
  // SocketState socketState = SocketState.stopped;
  // FB Changed (20261226): old state line, kept commented, for history.
  // String? socketMessage;
  // FB Changed (20261226): old state line, kept commented, for history.
  // String? setupMessage;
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

  // FB Changed (20261226): old state line, kept commented, for history.
  // Station? station;

  WeatherFlowClient? _wf;
  WeatherFlowSocket? _socket;
  // FB Changed (20261226): one live socket per weather station account, keyed
  // by account id. Each entry keeps the device ids it listens to and the token
  // it was built with, so a change stops the old socket and starts a new one.
  final Map<String, WeatherFlowSocket> _sourceSockets =
      <String, WeatherFlowSocket>{};
  final Map<String, List<int>> _sourceSocketDevices = <String, List<int>>{};
  final Map<String, String> _sourceSocketTokens = <String, String>{};
  // FB Changed (20261226): account tokens and WeatherFlow clients kept in
  // memory for the account sockets and the keyed pollers.
  final Map<String, String> _sourceTokens = <String, String>{};
  final Map<String, WeatherFlowClient> _sourceClients =
      <String, WeatherFlowClient>{};
  // FB Changed (20261226): station runtimes whose first keyed poll started,
  // and their short retry timers.
  final Set<String> _startedStationPolls = <String>{};
  final Map<String, Timer> _stationHistoryRetries = <String, Timer>{};
  final Map<String, Timer> _stationStatsRetries = <String, Timer>{};
  // FB Changed (20261226): test socket that handleMessageForTest sends raw
  // frames into.
  WeatherFlowSocket? _testSocket;
  // FB Changed (20261226): account ids whose socket was prepared by the test
  // hook. The socket sync keeps those sockets, so a lazy token load cannot
  // replace a prepared test socket.
  final Set<String> _preparedTestSources = <String>{};
  // FB Changed (20261226): one runtime per location point used by the location
  // tiles, plus the default location runtime for the legacy controller fields.
  final Map<String, LocationRuntime> _locationRuntimes =
      <String, LocationRuntime>{};
  // FB Changed (20261226): location runtime ids whose first keyed poll started.
  final Set<String> _startedLocationPolls = <String>{};
  // FB Changed (20261228): location runtime ids whose first Open-Meteo poll
  // started. This line is new.
  final Set<String> _startedOpenMeteoPolls = <String>{};
  // FB Changed (20261222): the alert client from a test or the real client.
  // The injected value is kept so bootstrap can choose it.
  AlertsClient? _alertsClient;
  // FB Changed (20261231): the bundled MeteoAlarm area index and its pending
  // load. The first Europe alert poll reads and parses the area file one time,
  // and later polls reuse the same index. These fields are new.
  MeteoAlarmAreaIndex? _meteoAlarmAreas;
  Future<MeteoAlarmAreaIndex>? _meteoAlarmAreasPending;
  // FB Changed (20261228): reads the alert area polygons of the local radar
  // box from the official NOAA watch, warning and advisory service.
  NwsAlertAreasClient? _alertAreasClient;
  // FB Changed (20261228): resolves the affected zones of zone based NWS
  // alerts to area shapes for the local radar tap.
  NwsZonesClient? _zonesClient;
  // FB Changed (20261228): full alert records loaded by alert id for the box
  // area details of the local radar map. The five minute lifetime follows the
  // cache time of the official NWS alert service. These fields are new.
  static const Duration _localRadarAlertDetailsTtl = Duration(minutes: 5);
  final Map<String, _LocalRadarAlertDetailEntry> _localRadarAlertDetails =
      <String, _LocalRadarAlertDetailEntry>{};
  final Map<String, Future<WeatherAlert?>> _localRadarAlertDetailsInFlight =
      <String, Future<WeatherAlert?>>{};
  // FB Changed (20261229): at most this many full alert requests run on the
  // network at the same time. Other ids wait in a first in, first out queue,
  // so a badge list with many box only alerts does not send a burst of
  // requests to NWS. This constant is new.
  static const int _localRadarAlertDetailsMaxParallel = 4;
  // FB Changed (20261229): waiting full alert ids in the order asked, each
  // with the completer that gives its answer to the caller. A Dart map keeps
  // insertion order, so the first key is the next request. This map is new.
  final Map<String, Completer<WeatherAlert?>> _localRadarAlertDetailsWaiting =
      <String, Completer<WeatherAlert?>>{};
  // FB Changed (20261229): ids whose full alert request is running now. It is
  // kept apart from _localRadarAlertDetailsInFlight, which also holds waiting
  // ids, so the cap counts only requests on the network. This set is new.
  final Set<String> _localRadarAlertDetailsRunning = <String>{};
  // FB Changed (20261228): ids whose last full alert request failed, so the
  // details dialog can say that full details are not available. This field is
  // new.
  final Set<String> _localRadarAlertDetailsFailed = <String>{};
  CycloneClient? _cycloneClient;
  AirClient? _airClient;
  // FB Changed (20261228): the Open-Meteo daily forecast client.
  OpenMeteoClient? _openMeteoClient;
  ImageSourceLoader? _images;
  // FB Changed (20261213): the official NWS radar station list client.
  NwsRadarClient? _nwsRadar;
  List<RadarSite> _radarSites = <RadarSite>[];
  DateTime? _radarSitesTime;
  // FB Changed (20261220): the official NEXRAD Level 2 client, the saved
  // tilt 1 loop and the last volume key and target. A new scan adds to the
  // loop; the same key reuses it without a download.
  NexradLevel2Client? _nexradClient;
  // FB Changed (20261226): the NEXRAD loop is per location now. The old lines
  // are kept, commented, for history.
  // final List<ImageFrame> _nexradLoop = <ImageFrame>[];
  // String? _nexradLastKey;
  // String? _nexradStation;
  // String? _nexradBoundsKey;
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
  // FB Changed (20261226): old state line, kept commented, for history.
  // int _historyRetryCount = 0;
  // FB Changed (20261223): a short retry for the station statistics. A failed
  // first load at startup used to wait for the 30 minute timer, so the
  // lightning tile stayed blank or at zero. This retry loads the stats again
  // after 1, 2 and then 5 minutes between tries.
  Timer? _statsRetry;
  // FB Changed (20261226): old state line, kept commented, for history.
  // int _statsRetryCount = 0;
  // FB Changed (20261212): a source that answers 429 is not called again
  // before the time it gave in Retry-After.
  final Map<String, DateTime> _pauseUntil = <String, DateTime>{};
  DateTime? _configStamp;
  // FB Changed (20261226): the file each loaded layout came from, so migration
  // writes a changed layout back to its own file. _configLoadOk says the last
  // config load read every file, so migration runs only after a good load.
  final Map<String, File> _layoutFileById = <String, File>{};
  bool _configLoadOk = false;
  // FB Changed (20261224): guard so the 5 second config check cannot start a
  // second config load while the first one is still reading files. This field
  // is new.
  bool _busyConfig = false;
  // FB Changed (20261226): guard so a config reload cannot start a second
  // migration while one is still writing its files.
  bool _busyMigrate = false;
  // FB Changed (20261226): old state line, kept commented, for history.
  // bool _busyWeather = false;
  // FB Changed (20261226): old state line, kept commented, for history.
  // bool _busyForecast = false;
  // FB Changed (20261226): old alert guard lines are kept, commented, for
  // history. Each location runtime carries its own busy flag and run.
  // bool _busyAlerts = false;
  // FB Changed (20261222): each station change starts a new alert run. An
  // answer from an old point checks this number and is thrown away.
  // int _alertsRun = 0;
  // FB Changed (20261226): old image guard lines are kept, commented, for
  // history. Each image feed state carries its own busy flag, run, pending
  // flag and hash, so one location or source cannot drop another's reply.
  // bool _busyRadar = false;
  // bool _busySatellite = false;
  // FB Changed (20261214): guard for the station statistics call.
  // FB Changed (20261226): old state line, kept commented, for history.
  // bool _busyLightning = false;
  bool _busyStorms = false;
  // FB Changed (20261226): old air guard lines are kept, commented, for
  // history. Each location runtime carries its own busy flag and run.
  // bool _busyAir = false;
  // FB Changed (20261222): each location change starts a new air run. An
  // answer from an old point checks this number and is thrown away.
  // int _airRun = 0;
  // FB Changed (20261213): a source change invalidates an in-flight image
  // request. One pending request runs after the old one finishes.
  // FB Changed (20261226): old image guard lines are kept, commented, for
  // history.
  // int _radarRun = 0;
  // int _satelliteRun = 0;
  // bool _radarPending = false;
  // bool _satellitePending = false;
  // FB Changed (20261213): guards for the local radar worker.
  // bool _busyLocalRadar = false;
  // int _localRadarRun = 0;
  // FB Changed (20261213): a failed road fetch waits 30 minutes, so a broken
  // Census service is not called again on every four-minute radar poll.
  // FB Changed (20261226): the old stamp lines are kept, commented, for
  // history. Each location runtime keeps its own stamps.
  // DateTime? _roadsFailedAt;
  // FB Changed (20261221): the same 30 minute wait for a failed county line
  // fetch.
  // DateTime? _countiesFailedAt;
  // bool _localRadarPending = false;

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

  // FB Changed (20261226): station account and catalog methods. The tile
  // station picker lists tempestStations; each listing keeps its source
  // label, brand and model so the user can tell accounts apart.
  List<StationListing> get tempestStations =>
      stationCatalog.listingsForBrand('weatherflow');

  StationListing? stationListing(StationKey key) =>
      stationCatalog.listingFor(key);

  String? stationSourceError(String sourceId) =>
      stationCatalog.errorFor(sourceId);

  /// FB Changed (20261226): reads one secret field of an account, for the
  /// edit dialog. A bad id returns null and never throws.
  Future<String?> readWeatherStationSecret(
    String sourceId,
    String fieldId,
  ) async {
    try {
      return await _secrets.read(paths.stationSecretFile(sourceId, fieldId));
    } on FormatException catch (error) {
      AppLog.instance.warn(
        'Weather station secret read skipped: ${error.message}',
      );
      return null;
    } catch (error) {
      AppLog.instance.warn('Weather station secret read failed: $error');
      return null;
    }
  }

  WeatherFlowClient _weatherFlowClientForSource(
    WeatherStationSource source,
    String sourceToken,
  ) {
    final injected = weatherStationClientFor;
    if (injected != null) {
      return injected(sourceToken, source.model);
    }
    return WeatherFlowClient(token: sourceToken, stationModel: source.model);
  }

  Future<List<Station>> _fetchSourceStations(
    WeatherStationSource source,
    String sourceToken,
  ) async {
    final client = _weatherFlowClientForSource(source, sourceToken);
    try {
      return await client.stations();
    } finally {
      if (weatherStationClientFor == null) {
        client.close();
      }
    }
  }

  String _validSourceLabel(String label) {
    final trimmed = label.trim();
    if (trimmed.isEmpty) {
      throw const WeatherStationSourceException(
        'Enter a name for the weather station.',
      );
    }
    if (trimmed.length > 60) {
      throw const WeatherStationSourceException(
        'The name must be 60 characters or less.',
      );
    }
    return trimmed;
  }

  Map<String, String> _requiredSourceCredentials(
    WeatherStationModelSpec spec,
    Map<String, String> credentials,
  ) {
    final values = <String, String>{};
    for (final field in spec.credentials) {
      final value = (credentials[field.id] ?? '').trim();
      if (value.isEmpty) {
        throw WeatherStationSourceException('Enter the ${field.label}.');
      }
      values[field.id] = value;
    }
    return values;
  }

  String _sourceCredentialToken(
    WeatherStationModelSpec spec,
    Map<String, String> values,
  ) {
    if (spec.credentials.isEmpty) {
      return '';
    }
    return values[spec.credentials.first.id] ?? '';
  }

  String _nextSourceId(String brand) {
    final raw = brand.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
    final prefix = brand == 'weatherflow'
        ? 'wf'
        : (raw.isEmpty ? 'ws' : raw.substring(0, raw.length > 4 ? 4 : raw.length));
    var number = 1;
    while (true) {
      final candidate = '$prefix-$number';
      if (!profile.stationSources.any((source) => source.id == candidate)) {
        return candidate;
      }
      number++;
    }
  }

  Future<void> _writeSourceSecrets(
    WeatherStationSource source,
    Map<String, String> values,
  ) async {
    final spec = weatherStationModelFor(source.brand, source.model);
    if (spec == null) {
      throw const WeatherStationSourceException(
        'Choose a supported weather station model.',
      );
    }
    final written = <File>[];
    try {
      for (final field in spec.credentials) {
        final value = values[field.id] ?? '';
        final file = paths.stationSecretFile(source.id, field.id);
        await _secrets.write(file, value);
        written.add(file);
      }
    } on FormatException catch (error) {
      await _clearSecretFiles(written);
      throw WeatherStationSourceException(error.message);
    } catch (error) {
      AppLog.instance.error('Weather station secret save failed', error);
      await _clearSecretFiles(written);
      throw const WeatherStationSourceException(
        'Could not save the weather station.',
      );
    }
  }

  Future<void> _clearSecretFiles(Iterable<File> files) async {
    for (final file in files) {
      await _secrets.clear(file);
    }
  }

  WeatherStationSourceException _sourceErrorFrom(Object error) {
    if (error is WeatherStationSourceException) {
      return error;
    }
    if (error is WeatherFlowException) {
      return WeatherStationSourceException(error.message);
    }
    if (error is RateLimited) {
      return WeatherStationSourceException(error.message);
    }
    if (error is FormatException) {
      return WeatherStationSourceException(error.message);
    }
    return const WeatherStationSourceException(
      'Could not read the station list.',
    );
  }

  /// FB Changed (20261226): adds a weather station account of a brand and
  /// model. The station list is fetched first, so a bad credential writes no
  /// secret and adds no account. On success the secret goes into its own file
  /// and the account record goes into the profile without any secret value.
  Future<WeatherStationSource> addWeatherStation({
    required String brand,
    required String model,
    required String label,
    required Map<String, String> credentials,
  }) async {
    try {
      final spec = weatherStationModelFor(brand, model);
      if (spec == null) {
        throw const WeatherStationSourceException(
          'Choose a supported weather station model.',
        );
      }
      final name = _validSourceLabel(label);
      final values = _requiredSourceCredentials(spec, credentials);
      final source = WeatherStationSource(
        id: _nextSourceId(brand),
        brand: brand,
        model: model,
        label: name,
      );
      // FB Changed (20261226): temporary debug lines, kept commented for history.
      // debugPrint('DBG add: fetching');
      // FB Changed (20261226): keep the account token in memory for the
      // account socket and the keyed pollers. The token is never logged. The
      // old call lines are kept, commented, for history.
      // final stations = await _fetchSourceStations(
      //   source,
      //   _sourceCredentialToken(spec, values),
      // );
      final sourceToken = _sourceCredentialToken(spec, values);
      final stations = await _fetchSourceStations(
        source,
        sourceToken,
      );
      // debugPrint('DBG add: fetched ${stations.length}');
      await _writeSourceSecrets(source, values);
      // debugPrint('DBG add: secrets written');
      _sourceTokens[source.id] = sourceToken;
      profile.stationSources.add(source);
      stationCatalog.replaceStations(source, stations);
      // FB Changed (20261226): when the default location is still empty, the
      // first valid station of the new account fills it, like the old station
      // lookup did. A location the owner typed stays. These lines are new.
      var filledDefaultLocation = false;
      if (profile.latitude == null && profile.longitude == null) {
        for (final item in stations) {
          if (!isValidLatitude(item.latitude) ||
              !isValidLongitude(item.longitude)) {
            continue;
          }
          profile
            ..latitude = item.latitude
            ..longitude = item.longitude;
          filledDefaultLocation = true;
          break;
        }
      }
      await _saveProfile();
      _syncActiveStationRuntimes();
      // FB Changed (20261226): a filled default point must reach the location
      // tiles and their polls now, not at the next app start. The guard and
      // its lines are new; the old notify line below stays.
      if (filledDefaultLocation) {
        final currentLayout = layout;
        final hasLocationTiles =
            currentLayout != null &&
            currentLayout.pages.any(
              (page) => page.tiles.any(
                (tile) => locationTileTypes.contains(tile.type),
              ),
            );
        if (hasLocationTiles) {
          _syncLocationRuntimes();
          _reloadLocationTiles();
        }
      }
      notifyListeners();
      return source;
    } on WeatherStationSourceException {
      rethrow;
    } catch (error) {
      AppLog.instance.warn('Weather station add failed: $error');
      throw _sourceErrorFrom(error);
    }
  }

  /// FB Changed (20261226): changes an account label or its credentials. New
  /// credentials are checked with the station API before any secret is written.
  Future<void> updateWeatherStation(
    String sourceId, {
    String? label,
    Map<String, String>? credentials,
  }) async {
    try {
      final index = profile.stationSources.indexWhere(
        (source) => source.id == sourceId,
      );
      if (index < 0) {
        throw const WeatherStationSourceException(
          'The weather station is not saved.',
        );
      }
      final existing = profile.stationSources[index];
      final spec = weatherStationModelFor(existing.brand, existing.model);
      if (spec == null) {
        throw const WeatherStationSourceException(
          'Choose a supported weather station model.',
        );
      }
      final name = label == null ? existing.label : _validSourceLabel(label);
      final updated = existing.copyWith(label: name);
      if (credentials != null) {
        final values = _requiredSourceCredentials(spec, credentials);
        // FB Changed (20261226): keep the new token for the account socket and
        // the keyed pollers, and drop the old client and socket. The old call
        // lines are kept, commented, for history.
        // final stations = await _fetchSourceStations(
        //   updated,
        //   _sourceCredentialToken(spec, values),
        // );
        final sourceToken = _sourceCredentialToken(spec, values);
        final stations = await _fetchSourceStations(
          updated,
          sourceToken,
        );
        await _writeSourceSecrets(updated, values);
        stationCatalog.replaceStations(updated, stations);
        _sourceTokens[sourceId] = sourceToken;
        _stopSourceSocket(sourceId);
        _closeSourceClient(sourceId);
      } else {
        stationCatalog.replaceStations(
          updated,
          stationCatalog.stationsForSource(sourceId),
        );
      }
      profile.stationSources[index] = updated;
      await _saveProfile();
      _syncActiveStationRuntimes();
      notifyListeners();
    } on WeatherStationSourceException {
      rethrow;
    } catch (error) {
      AppLog.instance.warn('Weather station update failed: $error');
      throw _sourceErrorFrom(error);
    }
  }

  /// FB Changed (20261226): removes an account, stops its catalog entry and
  /// clears its secret files. Tiles that used the account keep their saved
  /// station option keys and show the missing-station state in tile setup.
  Future<void> removeWeatherStation(String sourceId) async {
    try {
      final index = profile.stationSources.indexWhere(
        (source) => source.id == sourceId,
      );
      if (index < 0) {
        return;
      }
      final source = profile.stationSources[index];
      final spec = weatherStationModelFor(source.brand, source.model);
      stationCatalog.removeSource(sourceId);
      if (spec != null) {
        for (final field in spec.credentials) {
          try {
            await _secrets.clear(
              paths.stationSecretFile(sourceId, field.id),
            );
          } on FormatException catch (error) {
            AppLog.instance.warn(
              'Weather station secret clear skipped: ${error.message}',
            );
          } catch (error) {
            AppLog.instance.warn('Weather station secret clear failed: $error');
          }
        }
      }
      profile.stationSources.removeAt(index);
      // FB Changed (20261226): a removed account stops its socket, client and
      // saved token in memory.
      _stopSourceSocket(sourceId);
      _closeSourceClient(sourceId);
      _sourceTokens.remove(sourceId);
      await _saveProfile();
      _syncActiveStationRuntimes();
      notifyListeners();
    } catch (error) {
      AppLog.instance.warn('Weather station remove failed: $error');
      throw _sourceErrorFrom(error);
    }
  }

  /// FB Changed (20261226): reads the station list of every saved account (or
  /// one account). Errors stay per account, so one bad account does not hide
  /// the stations of another. This method never throws to its caller.
  Future<void> refreshWeatherStations({String? sourceId}) async {
    final sources = sourceId == null
        ? List<WeatherStationSource>.from(profile.stationSources)
        : profile.stationSources
              .where((source) => source.id == sourceId)
              .toList();
    for (final source in sources) {
      stationCatalog.registerSource(source);
      final spec = weatherStationModelFor(source.brand, source.model);
      if (spec == null) {
        stationCatalog.setError(source.id, 'Choose a supported weather station model');
        continue;
      }
      final fieldLabel = spec.credentials.isEmpty
          ? 'WeatherFlow token'
          : spec.credentials.first.label;
      String? sourceToken;
      try {
        sourceToken = await _secrets.read(
          paths.stationSecretFile(source.id, spec.credentials.first.id),
        );
      } on FormatException catch (error) {
        AppLog.instance.warn(
          'Weather station secret path skipped: ${error.message}',
        );
      } catch (error) {
        AppLog.instance.warn('Weather station secret read failed: $error');
      }
      if (sourceToken == null || sourceToken.trim().isEmpty) {
        stationCatalog.setError(source.id, 'Add the $fieldLabel again');
        continue;
      }
      // FB Changed (20261226): keep the account token in memory for the account
      // socket and the keyed pollers.
      _sourceTokens[source.id] = sourceToken;
      try {
        final stations = await _fetchSourceStations(source, sourceToken);
        stationCatalog.replaceStations(source, stations);
      } on WeatherFlowException catch (error) {
        // FB Changed (20261228): the account station list refresh now logs a
        // line with the tile names, so a report shows which tiles the account
        // feeds and why the refresh failed. These lines are new.
        // FB Changed (20261228): the warning uses the shared tile label now.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   '$_stationTilesLogLabel: account station list refresh failed for '
        //   '${source.id}: ${error.message}',
        // );
        AppLog.instance.warn(
          '$tempestStationTilesLogLabel: account station list refresh failed '
          'for ${source.id}: ${error.message}',
        );
        stationCatalog.setError(source.id, error.message);
      } on RateLimited catch (error) {
        stationCatalog.setError(source.id, error.message);
      } on FormatException catch (error) {
        // FB Changed (20261228): the account station list refresh now logs a
        // line with the tile names. This line is new.
        // FB Changed (20261228): the warning uses the shared tile label now.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   '$_stationTilesLogLabel: account station list refresh failed for '
        //   '${source.id}: ${error.message}',
        // );
        AppLog.instance.warn(
          '$tempestStationTilesLogLabel: account station list refresh failed '
          'for ${source.id}: ${error.message}',
        );
        stationCatalog.setError(source.id, error.message);
      } catch (error) {
        // FB Changed (20261228): the warning now names the tiles the account
        // feeds. The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   'Weather station refresh failed for ${source.id}: $error',
        // );
        // FB Changed (20261228): the warning uses the shared tile label now.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   '$_stationTilesLogLabel: account station list refresh failed for '
        //   '${source.id}: $error',
        // );
        AppLog.instance.warn(
          '$tempestStationTilesLogLabel: account station list refresh failed '
          'for ${source.id}: $error',
        );
        stationCatalog.setError(source.id, 'Could not read the station list');
      }
    }
    _syncActiveStationRuntimes();
    notifyListeners();
  }

  // FB Changed (20261226): the four-step station rule for a tile from the
  // approved plan. Explicit options must name a saved account and a positive
  // station id. With no option, a Tempest tile uses the only listed station,
  // or asks when there are two or more. With no accounts at all, the legacy
  // station stays available for old data and tests.
  StationKey? stationKeyForTile(TileSpec tile) {
    final rawSource = tile.options[tileStationSourceKey];
    final rawId = tile.options[tileStationIdKey];
    if (rawSource != null || rawId != null) {
      if (rawSource is! String || !isValidStationSourceId(rawSource)) {
        return null;
      }
      final stationId = rawId is int
          ? rawId
          : (rawId is String ? int.tryParse(rawId.trim()) : null);
      if (stationId == null || stationId <= 0) {
        return null;
      }
      final exists = profile.stationSources.any(
        (source) => source.id == rawSource,
      );
      if (!exists) {
        return null;
      }
      return StationKey(sourceId: rawSource, stationId: stationId);
    }
    if (tempestStationTileTypes.contains(tile.type)) {
      final listings = tempestStations;
      if (listings.length == 1) {
        return listings.first.key;
      }
      if (listings.length > 1) {
        return null;
      }
    }
    if (profile.stationSources.isEmpty) {
      final legacy = legacyStationRuntime;
      final legacyConfigured =
          token != null ||
          int.tryParse(profile.stationId) != null ||
          legacy.station != null ||
          legacy.observation != null ||
          legacy.forecast != null ||
          legacy.forecastTime != null ||
          legacy.rapidWind != null ||
          legacy.lightningStats != null;
      if (legacyConfigured) {
        return legacy.key;
      }
    }
    return null;
  }

  /// FB Changed (20261226): the runtime for a Tempest station tile, or null
  /// when the tile has no station to bind to.
  StationRuntime? stationRuntimeForTile(TileSpec tile) {
    final key = stationKeyForTile(tile);
    if (key == null) {
      return null;
    }
    return runtimeFor(key);
  }

  /// FB Changed (20261228): the title shown in the tile frame. A Tempest
  /// station tile adds the station name after its title, as in
  /// "Temperature - Blaineland", so a page shows which station the tile uses.
  /// A title that already names the station, a tile with no station and every
  /// other tile keep their plain title. This method is new.
  String tileDisplayTitle(TileSpec tile) {
    final base = tile.title;
    if (!tempestStationTileTypes.contains(tile.type)) {
      return base;
    }
    try {
      final key = stationKeyForTile(tile);
      if (key == null) {
        return base;
      }
      // FB Changed (20261228): the station name now comes from the shared
      // helper, so the tile title and the log lines use the same name. The old
      // lookup lines are kept, commented, for history.
      // var name = stationListing(key)?.stationName.trim() ?? '';
      // if (name.isEmpty) {
      //   name = runtimeFor(key).station?.name.trim() ?? '';
      // }
      // if (name.isEmpty && key.sourceId.isEmpty) {
      //   name = profile.stationName.trim();
      // }
      final name = _stationNameFor(key);
      if (name.isEmpty) {
        return base;
      }
      final trimmed = base.trim();
      if (trimmed.isEmpty) {
        return name;
      }
      // The name counts as present only as a whole word, so a station named
      // Temp is not found inside the word Temperature.
      final hasName = RegExp(
        '(^|[^A-Za-z0-9])${RegExp.escape(name)}(\$|[^A-Za-z0-9])',
        caseSensitive: false,
      ).hasMatch(trimmed);
      if (hasName) {
        return base;
      }
      return '$base - $name';
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('Tile title station name failed: $error');
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel: tile title failed: $error',
      );
      return base;
    }
  }

  // FB Changed (20261228): the tile list at the start of station log lines, so
  // a report shows which tiles share the station data that failed. This
  // constant is new.
  // FB Changed (20261228): the label now comes from the shared log constant, so
  // the socket and the controller use one text. The old literal lines are kept,
  // commented, for history.
  // static const String _stationTilesLogLabel =
  //     'Tempest station tiles (Temperature, Wind, Rain, Lightning, Pressure)';
  // FB Changed (20261228): the local label alias is cut now. Every active log
  // line uses the shared log constant directly. The old line is kept,
  // commented, for history.
  // static const String _stationTilesLogLabel = tempestStationTilesLogLabel;

  /// FB Changed (20261228): the station name for a station key. Both the tile
  /// title and the log lines use this one helper. It returns an empty string
  /// when no name is known. This method is new.
  String _stationNameFor(StationKey key) {
    try {
      var name = stationListing(key)?.stationName.trim() ?? '';
      if (name.isEmpty) {
        name = runtimeFor(key).station?.name.trim() ?? '';
      }
      if (name.isEmpty && key.sourceId.isEmpty) {
        name = profile.stationName.trim();
      }
      return name;
    } catch (error) {
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel: station name lookup failed: $error',
      );
      return '';
    }
  }

  /// FB Changed (20261228): the log label for one station tile. It adds the
  /// station name from _stationNameFor, so a log line and a tile title use one
  /// station name. This method is new.
  String _stationTileLogLabel(String tileLabel, StationKey key) {
    final name = _stationNameFor(key);
    return name.isEmpty ? tileLabel : '$tileLabel - $name';
  }

  // FB Changed (20261228): the station name helper moved to _stationNameFor,
  // so the tile titles and the log lines use one helper. The old helper is
  // kept, commented, for history.
  // String _stationLogName(StationRuntime runtime) {
  //   try {
  //     var name = stationListing(runtime.key)?.stationName.trim() ?? '';
  //     if (name.isEmpty) {
  //       name = runtime.station?.name.trim() ?? '';
  //     }
  //     if (name.isEmpty && runtime.key.sourceId.isEmpty) {
  //       name = profile.stationName.trim();
  //     }
  //     return name;
  //   } catch (_) {
  //     return '';
  //   }
  // }

  /// FB Changed (20261228): masked error text for a health message. The footer
  /// Data status dialog shows it as the cause of an error. This method is new.
  String _causeText(Object error) {
    try {
      return AppLog.instance.mask('$error');
    } catch (_) {
      return error.runtimeType.toString();
    }
  }

  /// FB Changed (20261226): keeps the active station runtimes in step with the
  /// current layout and the station catalog. The legacy runtime is always
  /// kept, because old tests write its fields directly.
  void _syncActiveStationRuntimes() {
    final active = <String, StationKey>{};
    final current = layout;
    if (current != null) {
      for (final page in current.pages) {
        for (final tile in page.tiles) {
          if (!tempestStationTileTypes.contains(tile.type)) {
            continue;
          }
          final key = stationKeyForTile(tile);
          if (key != null) {
            active[key.id] = key;
          }
        }
      }
    }
    for (final entry in active.entries) {
      final runtime = runtimeFor(entry.value);
      final listing = stationCatalog.listingFor(entry.value);
      if (listing != null) {
        runtime.setStation(listing.station);
      } else if (entry.value.sourceId.isNotEmpty) {
        runtime.setStation(null);
      }
    }
    // FB Changed (20261226): a runtime that left the layout stops its retry
    // timers and its first poll mark. The old prune lines are kept,
    // commented, for history.
    // _stationRuntimes.removeWhere(
    //   (id, runtime) =>
    //       runtime != _legacyRuntime && !active.containsKey(id),
    // );
    _stationRuntimes.removeWhere(
      (id, runtime) =>
          runtime != _legacyRuntime && !active.containsKey(id),
    );
    for (final id in _startedStationPolls.toList()) {
      if (!active.containsKey(id)) {
        _startedStationPolls.remove(id);
        _stationHistoryRetries.remove(id)?.cancel();
        _stationStatsRetries.remove(id)?.cancel();
      }
    }
    // FB Changed (20261226): the account sockets follow the active stations,
    // and a station that just became active gets its first keyed poll.
    _syncSourceSockets();
    for (final entry in active.entries) {
      final key = entry.value;
      if (key.sourceId.isEmpty) {
        continue;
      }
      final runtime = runtimeFor(key);
      if (runtime.station == null) {
        continue;
      }
      if (!_startedStationPolls.add(key.id)) {
        continue;
      }
      unawaited(pollWeatherFor(runtime));
      unawaited(pollForecastFor(runtime));
      unawaited(loadTemperatureHistoryFor(runtime));
      if (_statsWantedForRuntime(runtime)) {
        unawaited(loadLightningStatsFor(runtime));
      }
    }
  }

  /// FB Changed (20261226): the data time a tile shows in its frame. Station
  /// tiles use their own runtime; other tiles keep the old rule.
  DateTime? updatedForSource(TileSpec tile) {
    if (tempestStationTileTypes.contains(tile.type)) {
      final runtime = stationRuntimeForTile(tile);
      if (runtime == null) {
        return null;
      }
      // FB Changed (20261228): the frame time now follows the data the tile
      // shows: the live rapid wind, the last strike, the forecast fetch time
      // or the minute observation of its own station. The old line used the
      // forecast fetch time first for every station tile, so live tiles kept
      // the 15 minute forecast poll time in the tile frame while their values
      // changed. The old line is kept, commented, for history.
      // return runtime.forecastTime ?? runtime.observation?.time;
      return _stationTileUpdatedAt(tile.type, runtime);
    }
    return updatedForTile(tile.type);
  }

  // FB Changed (20261226): the one-time migration of the old profile and
  // layouts to weather station accounts and per-tile sources. Layout files are
  // written first, then the old token is copied to its account secret file,
  // then the schema becomes 2. Any failure restores the in-memory sources and
  // keeps schema 1, so the next start or a later good config load retries.
  // This wrapper keeps one migration at a time and never throws to its caller.
  // The old signature line is kept, commented, for history.
  // Future<void> _migrateToSourceModel() async {
  Future<void> _migrateToSourceModel() async {
    if (_busyMigrate) {
      return;
    }
    _busyMigrate = true;
    try {
      await _migrateToSourceModelCore();
    } catch (error) {
      AppLog.instance.warn('Profile migration failed: $error');
    } finally {
      _busyMigrate = false;
    }
  }

  Future<void> _migrateToSourceModelCore() async {
    if (profile.schema == migratedProfileSchema) {
      return;
    }
    if (!_configLoadOk) {
      AppLog.instance.warn(
        'Profile migration skipped: the config load failed',
      );
      return;
    }
    final oldSources = List<WeatherStationSource>.from(profile.stationSources);
    // FB Changed (20261226): an empty token counts as no legacy token, and the
    // string type keeps the null check off the copy path.
    final legacyToken = token ?? '';
    final hasLegacyToken = legacyToken.isNotEmpty;
    final outcome = migrateProfileAndLayouts(
      profile: profile,
      layouts: List<LayoutSpec>.from(layouts),
      hasLegacyToken: hasLegacyToken,
    );
    void restoreSources() {
      profile.stationSources
        ..clear()
        ..addAll(oldSources);
    }
    for (final item in outcome.layouts) {
      if (!outcome.changedLayoutIds.contains(item.id)) {
        continue;
      }
      final file = _layoutFileById[item.id];
      if (file == null) {
        AppLog.instance.warn(
          'Profile migration skipped: no file for layout ${item.id}',
        );
        restoreSources();
        return;
      }
      try {
        await file.writeAsString(
          const JsonEncoder.withIndent('  ').convert(item.toJson()),
          flush: true,
        );
      } on FileSystemException catch (error) {
        AppLog.instance.warn('Migrated layout write failed: ${error.message}');
        restoreSources();
        return;
      } on FormatException catch (error) {
        AppLog.instance.warn('Migrated layout encode failed: ${error.message}');
        restoreSources();
        return;
      } catch (error) {
        AppLog.instance.warn('Migrated layout write failed: $error');
        restoreSources();
        return;
      }
    }
    if (outcome.addedLegacySource) {
      if (!hasLegacyToken) {
        restoreSources();
        return;
      }
      try {
        await _secrets.write(
          paths.stationSecretFile(
            legacyWeatherStationSourceId,
            'token',
          ),
          legacyToken,
        );
      } on FormatException catch (error) {
        AppLog.instance.warn(
          'Migrated token path skipped: ${error.message}',
        );
        restoreSources();
        return;
      } catch (error) {
        AppLog.instance.warn('Migrated token copy failed: $error');
        restoreSources();
        return;
      }
    }
    // FB Changed (20261226): schema 2 is set only after every file write
    // succeeded. The old token file stays where it is.
    profile.schema = migratedProfileSchema;
    try {
      await _saveProfile();
    } catch (error) {
      AppLog.instance.warn('Migration profile save failed: $error');
      profile.schema = 'tempest.profile/1';
      restoreSources();
      return;
    }
    if (outcome.layouts.isNotEmpty) {
      layouts = outcome.layouts;
      layout = _pickLayout(layouts, profile.layoutId);
    }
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
    // FB Changed (20261226): run the one-time profile and layout migration on
    // a good config load, before station refresh or tile polls start.
    await _migrateToSourceModel();
    _images = ImageSourceLoader();
    // FB Changed (20261222): use the injected alert client in tests when one
    // is given. The old line is kept, commented, for history.
    // _alertsClient = AlertsClient();
    _alertsClient = _injectedAlertsClient ?? AlertsClient();
    // FB Changed (20261228): the alert area service for the local radar box.
    _alertAreasClient = NwsAlertAreasClient();
    // FB Changed (20261228): the zone shape resolver for zone based alerts.
    _zonesClient = NwsZonesClient();
    _cycloneClient = CycloneClient();
    _airClient = AirClient();
    // FB Changed (20261228): create the Open-Meteo client at start. This line
    // is new.
    _openMeteoClient = OpenMeteoClient();
    _nwsRadar = NwsRadarClient();
    // FB Changed (20261220): the clients for the NEXRAD Level 2 radar and the
    // ISS orbit record.
    _nexradClient = NexradLevel2Client();
    _issClient = IssTleClient();
    // FB Changed (20261225): the Santa Tracker route client.
    _santaClient = SantaRouteClient();
    // FB Changed (20261226): load the station lists of the saved accounts and
    // sync the station and location runtimes, sockets and polls. The refresh
    // does not throw; the try/catch keeps a start failure from stopping the
    // app.
    try {
      await refreshWeatherStations();
    } catch (error) {
      AppLog.instance.warn('Weather station start failed: $error');
    }
    _syncActiveStationRuntimes();
    _syncLocationRuntimes();
    _syncSourceSockets();
    ready = true;
    notifyListeners();
    // FB Changed (20261226): saved accounts own the station data now, so the
    // legacy single-station start is skipped. The old condition line is kept,
    // commented, for history.
    // if (token == null || profile.stationId.isEmpty) {
    if (profile.stationSources.isNotEmpty) {
      // FB Changed (20261226): a saved account clears the old setup banner and
      // keeps the legacy path off.
      if (setupMessage == _stationSetupMessage) {
        setupMessage = null;
      }
    } else if (token == null || profile.stationId.isEmpty) {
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
    // FB Changed (20261228): only add the Open-Meteo health entry when its
    // poll runs, so owners without the tile do not see a waiting row. The old
    // unconditional line is kept, commented, for history.
    // health.ensure('openMeteo', 'Open-Meteo forecast');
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
    // FB Changed (20261226): remember the file of every loaded layout for the
    // one-time migration.
    final loadedLayoutFiles = <String, File>{};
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
          // FB Changed (20261226): keep the file each layout came from, so
          // migration writes a changed layout back to its own file. The old
          // line is kept, commented, for history.
          // newLayouts.add(LayoutSpec.fromJson(decoded));
          final layoutSpec = LayoutSpec.fromJson(decoded);
          newLayouts.add(layoutSpec);
          loadedLayoutFiles[layoutSpec.id] = file;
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
      // FB Changed (20261226): every config file was read, so the one-time
      // migration is allowed to run.
      _configLoadOk = true;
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
      // FB Changed (20261226): a failed config load keeps migration off, so an
      // old layout file is never rewritten from a partial read.
      _configLoadOk = false;
      // FB Changed (20261224): release the config load guard after a failed
      // load. This line is new.
      _busyConfig = false;
      return;
    }
    // FB Changed (20261226): keep the layout file map of this good load.
    _layoutFileById
      ..clear()
      ..addAll(loadedLayoutFiles);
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
    // FB Changed (20261226): a later good config load retries the one-time
    // migration in the same session when the first load failed. The old code
    // waited for the next app start. After a successful migration the station
    // list, runtimes and sockets follow the new account.
    if (ready && _configLoadOk && profile.schema != migratedProfileSchema) {
      await _migrateToSourceModel();
      if (profile.schema == migratedProfileSchema) {
        try {
          await refreshWeatherStations();
        } catch (error) {
          AppLog.instance.warn(
            'Weather station refresh after migration failed: $error',
          );
        }
        // FB Changed (20261226): the tail of this method syncs the station and
        // location runtimes, so only the sockets need a sync here. The old
        // lines are kept, commented, for history.
        // _syncActiveStationRuntimes();
        // _syncLocationRuntimes();
        _syncSourceSockets();
      }
    }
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
    // FB Changed (20261226): a new layout can bind or drop stations.
    _syncActiveStationRuntimes();
    // FB Changed (20261226): a new layout can add, move or drop location
    // tiles, so the location runtimes follow the new layout.
    _syncLocationRuntimes();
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
    // FB Changed (20261228): saved accounts own the station data, so the old
    // single station start is skipped while accounts exist. This block is new.
    if (profile.stationSources.isNotEmpty) {
      return;
    }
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
      // FB Changed (20261228): the log line now names the tiles the station
      // lookup belongs to. The old line is kept, commented, for history.
      // AppLog.instance.warn('Station lookup failed: $error');
      // FB Changed (20261228): the warning uses the shared tile label now.
      // The old lines are kept, commented, for history.
      // AppLog.instance.warn(
      //   '$_stationTilesLogLabel: station lookup failed: $error',
      // );
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel: station lookup failed: $error',
      );
      // FB Changed (20261228): saved accounts took over while the lookup ran,
      // so a late failure must not mark the hidden legacy entry or show the
      // old setup banner. These lines are new.
      if (profile.stationSources.isNotEmpty) {
        return;
      }
      health.markError('weatherflow', error.message);
      setupMessage = error.message;
      notifyListeners();
    } catch (error) {
      // FB Changed (20261228): the log line now names the tiles the station
      // lookup belongs to. The old line is kept, commented, for history.
      // AppLog.instance.error('Station lookup failed', error);
      // FB Changed (20261228): the error uses the shared tile label now. The
      // old lines are kept, commented, for history.
      // AppLog.instance.error(
      //   '$_stationTilesLogLabel: station lookup failed',
      //   error,
      // );
      AppLog.instance.error(
        '$tempestStationTilesLogLabel: station lookup failed',
        error,
      );
      // FB Changed (20261228): saved accounts took over while the lookup ran,
      // so a late failure must not mark the hidden legacy entry. These lines
      // are new.
      if (profile.stationSources.isNotEmpty) {
        return;
      }
      // FB Changed (20261228): the health message now keeps the masked cause,
      // so the footer Data status dialog shows why the lookup failed. The old
      // line is kept, commented, for history.
      // health.markError('weatherflow', 'Could not read the station list');
      health.markError(
        'weatherflow',
        'Could not read the station list: ${_causeText(error)}',
      );
    }
  }

  void _startSocket(Station found) {
    // FB Changed (20261226): the station can hold several devices. The old
    // single device lines are kept, commented, for history.
    // final deviceId = found.deviceId;
    // if (deviceId == null || token == null) {
    //   socketState = SocketState.stopped;
    //   return;
    // }
    // FB Changed (20261228): saved accounts own the station data, so the old
    // single station path does not open a second socket. This block is new.
    if (profile.stationSources.isNotEmpty) {
      socketState = SocketState.stopped;
      return;
    }
    final deviceIds = found.deviceIds;
    if (deviceIds.isEmpty || token == null) {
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
    // FB Changed (20261226): the legacy socket listens to all device ids of
    // the station. The old single device call is kept, commented, for history.
    // _socket = _makeSocket(deviceId);
    _socket = _makeSocket(deviceIds);
    _socket!.start();
  }

  // FB Changed (20261223): build a socket wired to the same controller
  // callbacks that production uses. The test hook below calls this without
  // opening a network connection.
  // FB Changed (20261226): the socket takes every device id and passes the
  // device id back to each callback. The old single device version is kept,
  // commented, for history.
  // WeatherFlowSocket _makeSocket(int deviceId) {
  //   return WeatherFlowSocket(
  //     token: token!,
  //     deviceId: deviceId,
  //     onObservation: (observation) {
  //       _applyObservation(observation);
  //     },
  //     onRapidWind: (wind) {
  //       rapidWind = wind;
  //       notifyListeners();
  //     },
  //     onStrike: (strike) {
  //       lastStrike = strike;
  //       notifyListeners();
  //     },
  //     onState: (state, message) {
  //       socketState = state;
  //       socketMessage = message;
  //       notifyListeners();
  //     },
  //   );
  // }
  // FB Changed (20261228): copies the live socket phase, attempt count, next
  // retry time and last live time into one health entry for the Data status
  // row. A callback failure is logged and never stops the socket. This method is
  // new.
  void _updateSocketHealth(
    HealthRegistry registry,
    String healthId,
    SocketState state,
    WeatherFlowSocket socket,
  ) {
    try {
      registry.updateLiveSocket(
        healthId,
        phase: _liveSocketPhaseForHealth(state),
        attempt: socket.attemptCount,
        nextRetry: socket.nextRetryAt,
        lastLive: socket.lastLiveAt,
      );
    } catch (error) {
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel: socket health update failed: $error',
      );
    }
  }

  WeatherFlowSocket _makeSocket(List<int> deviceIds) {
    // FB Changed (20261228): the state callback reads this socket's retry and
    // live data for the Data status row. This line is new.
    late final WeatherFlowSocket socket;
    // FB Changed (20261228): the old direct return is kept, commented, for
    // history.
    // return WeatherFlowSocket(
    socket = WeatherFlowSocket(
      token: token!,
      deviceIds: deviceIds,
      onObservation: (deviceId, observation) {
        _applyObservation(observation);
        // FB Changed (20261228): keep the last live time current while the
        // socket is live for the Data status row. These lines are new.
        final lastLive = socket.lastLiveAt;
        if (lastLive != null) {
          health.noteLiveSocketTime('weatherflow', lastLive);
        }
      },
      onRapidWind: (deviceId, wind) {
        rapidWind = wind;
        // FB Changed (20261230): a rapid wind frame is live data too, so the
        // last live time updates. These lines are new.
        final lastLive = socket.lastLiveAt;
        if (lastLive != null) {
          health.noteLiveSocketTime('weatherflow', lastLive);
        }
        notifyListeners();
      },
      onStrike: (deviceId, strike) {
        lastStrike = strike;
        // FB Changed (20261230): a strike frame is live data too, so the last
        // live time updates. These lines are new.
        final lastLive = socket.lastLiveAt;
        if (lastLive != null) {
          health.noteLiveSocketTime('weatherflow', lastLive);
        }
        notifyListeners();
      },
      onState: (state, message) {
        socketState = state;
        socketMessage = message;
        // FB Changed (20261228): the Data status row gets the live WebSocket
        // phase, attempt count, next retry time and last live time. This line
        // is new.
        _updateSocketHealth(health, 'weatherflow', state, socket);
        // FB Changed (20261228): a live socket clears its old error, so the
        // row no longer stays red after a reconnect. This block is new.
        if (state == SocketState.live) {
          // FB Changed (20261228): only the socket clears its own error now.
          // The old markOk line is kept, commented, for history.
          // health.markOk('weatherflow', message: 'Live');
          health.markLiveSocketLive('weatherflow', message: 'Live');
        }
        // FB Changed (20261228): a socket that WeatherFlow rejected marks the
        // station health as an error, so the footer shows it and the Data
        // status dialog names the cause. This block is new.
        if (state == SocketState.rejected) {
          // FB Changed (20261228): a rejected socket owns its error, so a REST
          // success cannot clear it early. The old call is kept, commented, for
          // history.
          // health.markError(
          //   'weatherflow',
          //   message ?? 'WeatherFlow closed the live socket',
          // );
          health.markLiveSocketError(
            'weatherflow',
            message ?? 'WeatherFlow closed the live socket',
          );
        }
        notifyListeners();
      },
      // FB Changed (20261228): a socket failure marks the station health as an
      // error with its cause, so the footer dialog can show it. These lines are
      // new.
      onProblem: (message) {
        // FB Changed (20261228): a socket problem owns its error until the
        // socket is live again. The old call is kept, commented, for history.
        // health.markError('weatherflow', message);
        health.markLiveSocketError('weatherflow', message);
        if (!_disposed) {
          notifyListeners();
        }
      },
    );
    // FB Changed (20261228): return the captured socket so the state callback
    // reads the right socket details. This line is new.
    return socket;
  }

  // FB Changed (20261223): test hook. When a station and token are ready, build
  // the real socket object and keep it on the controller, but do not connect.
  // The test sends raw frames through the socket's real message handler.
  // FB Changed (20261228): the test hook can take an injected legacy socket
  // double, so a test can see that adding an account stops the old single
  // station socket. Without the socket argument the hook still builds the real
  // socket object for the station and token. The old signature line is kept,
  // commented, for history.
  // WeatherFlowSocket? prepareSocketForTest(Station found) {
  @visibleForTesting
  WeatherFlowSocket? prepareSocketForTest(
    Station found, {
    WeatherFlowSocket? socket,
  }) {
    // FB Changed (20261226): the test socket listens to every device id of the
    // station. The old single device lines are kept, commented, for history.
    // final deviceId = found.deviceId;
    // if (deviceId == null || token == null) {
    //   return null;
    // }
    // _socket?.stop();
    // _socket = _makeSocket(deviceId);
    // return _socket;
    final deviceIds = found.deviceIds;
    if (deviceIds.isEmpty || token == null) {
      return null;
    }
    _socket?.stop();
    // FB Changed (20261228): use the injected socket when a test gives one.
    // The old assignment line is kept, commented, for history.
    // _socket = _makeSocket(deviceIds);
    _socket = socket ?? _makeSocket(deviceIds);
    _testSocket = _socket;
    return _socket;
  }

  // FB Changed (20261226): the active station runtimes of saved accounts, in
  // account and station id order, used by the account sockets and the keyed
  // timers.
  List<StationRuntime> _activeSourceRuntimes() {
    final sources = profile.stationSources.map((source) => source.id).toSet();
    final result = _stationRuntimes.values
        .where(
          (runtime) =>
              !runtime.isLegacy &&
              runtime.station != null &&
              sources.contains(runtime.key.sourceId),
        )
        .toList();
    result.sort((a, b) {
      final source = a.key.sourceId.compareTo(b.key.sourceId);
      return source != 0
          ? source
          : a.key.stationId.compareTo(b.key.stationId);
    });
    return result;
  }

  // FB Changed (20261226): the distinct device ids of the active stations on
  // one account. A station with several devices adds all of them.
  List<int> _deviceIdsForSource(String sourceId) {
    final ids = <int>[];
    for (final runtime in _activeSourceRuntimes()) {
      if (runtime.key.sourceId != sourceId) {
        continue;
      }
      for (final id in runtime.station?.deviceIds ?? const <int>[]) {
        if (id > 0 && !ids.contains(id)) {
          ids.add(id);
        }
      }
    }
    return ids;
  }

  bool _sameDeviceIds(List<int> a, List<int> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) {
        return false;
      }
    }
    return true;
  }

  void _stopSourceSocket(String sourceId) {
    final socket = _sourceSockets.remove(sourceId);
    _sourceSocketDevices.remove(sourceId);
    _sourceSocketTokens.remove(sourceId);
    // FB Changed (20261226): a stopped account no longer keeps a prepared test
    // socket mark.
    _preparedTestSources.remove(sourceId);
    if (socket == null) {
      return;
    }
    try {
      socket.stop();
    } catch (error) {
      // FB Changed (20261228): the warning now names the tiles the socket
      // feeds. The old line is kept, commented, for history.
      // AppLog.instance.warn('WeatherFlow socket stop failed: $error');
      // FB Changed (20261228): the warning uses the shared tile label now. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('$_stationTilesLogLabel: socket stop failed: $error');
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel: socket stop failed: $error',
      );
    }
  }

  // FB Changed (20261226): the runtime that owns a device id on one account.
  // When bad data gives one device to two stations, the first station id in
  // order gets the frame and a warning is logged.
  StationRuntime? _runtimeForDevice(String sourceId, int deviceId) {
    final matches = _stationRuntimes.values
        .where(
          (runtime) =>
              runtime.key.sourceId == sourceId &&
              runtime.station != null &&
              runtime.station!.deviceIds.contains(deviceId),
        )
        .toList();
    if (matches.isEmpty) {
      return null;
    }
    matches.sort((a, b) => a.key.stationId.compareTo(b.key.stationId));
    if (matches.length > 1) {
      // FB Changed (20261228): the warning now names the tiles that receive
      // the frame. The old lines are kept, commented, for history.
      // AppLog.instance.warn(
      //   'WeatherFlow device $deviceId on $sourceId is on more than one '
      //   'station; using station ${matches.first.key.stationId}',
      // );
      // FB Changed (20261228): the warning uses the shared tile label now.
      // The old lines are kept, commented, for history.
      // AppLog.instance.warn(
      //   '$_stationTilesLogLabel: device $deviceId on $sourceId is on more '
      //   'than one station; using station ${matches.first.key.stationId}',
      // );
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel: device $deviceId on $sourceId is on '
        'more than one station; using station ${matches.first.key.stationId}',
      );
    }
    return matches.first;
  }

  // FB Changed (20261226): build the account socket. Each callback finds the
  // station runtime of the frame's device id, so a station with several
  // devices and several stations on one account all get their own data.
  // FB Changed (20261226): the old inline callback block and direct
  // constructor are kept, commented, for history. The new body uses named
  // callbacks so the optional test socket builder gets the same routing.
  /*
  WeatherFlowSocket _makeSourceSocket(String sourceId, List<int> deviceIds) {
    return WeatherFlowSocket(
      token: _sourceTokens[sourceId] ?? '',
      deviceIds: deviceIds,
      onObservation: (deviceId, observation) {
        try {
          final runtime = _runtimeForDevice(sourceId, deviceId);
          if (runtime == null) {
            return;
          }
          runtime.applyObservation(observation);
          if (!_disposed) {
            notifyListeners();
          }
        } catch (error) {
          AppLog.instance.warn('WeatherFlow socket observation failed: $error');
        }
      },
      onRapidWind: (deviceId, wind) {
        try {
          final runtime = _runtimeForDevice(sourceId, deviceId);
          if (runtime == null) {
            return;
          }
          runtime.rapidWind = wind;
          if (!_disposed) {
            notifyListeners();
          }
        } catch (error) {
          AppLog.instance.warn('WeatherFlow socket wind failed: $error');
        }
      },
      onStrike: (deviceId, strike) {
        try {
          final runtime = _runtimeForDevice(sourceId, deviceId);
          if (runtime == null) {
            return;
          }
          runtime.lastStrike = strike;
          if (!_disposed) {
            notifyListeners();
          }
        } catch (error) {
          AppLog.instance.warn('WeatherFlow socket strike failed: $error');
        }
      },
      onState: (state, message) {
        for (final runtime in _stationRuntimes.values) {
          if (runtime.key.sourceId != sourceId) {
            continue;
          }
          runtime.socketState = state;
          runtime.socketMessage = message;
        }
        if (!_disposed) {
          notifyListeners();
        }
      },
    );
  }
  */
  WeatherFlowSocket _makeSourceSocket(String sourceId, List<int> deviceIds) {
    // FB Changed (20261228): the state callback reads this socket's retry and
    // live data for the Data status row. This line is new.
    late final WeatherFlowSocket socket;
    // FB Changed (20261226): the callbacks are named locals now, so the test
    // socket builder and the real WeatherFlowSocket share the same routing.
    void onObservation(int deviceId, Observation observation) {
      try {
        final runtime = _runtimeForDevice(sourceId, deviceId);
        if (runtime == null) {
          return;
        }
        runtime.applyObservation(observation);
        // FB Changed (20261228): keep the last live time current while the
        // socket is live for the Data status row. These lines are new.
        final lastLive = socket.lastLiveAt;
        if (lastLive != null) {
          runtime.health.noteLiveSocketTime(runtime.dataHealthId, lastLive);
        }
        if (!_disposed) {
          notifyListeners();
        }
      } catch (error) {
        // FB Changed (20261228): the warning now names the tiles that receive
        // the frame. The old line is kept, commented, for history.
        // AppLog.instance.warn('WeatherFlow socket observation failed: $error');
        // FB Changed (20261228): the warning uses the shared tile label now.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   '$_stationTilesLogLabel: socket observation failed: $error',
        // );
        AppLog.instance.warn(
          '$tempestStationTilesLogLabel: socket observation failed: $error',
        );
      }
    }

    void onRapidWind(int deviceId, RapidWind wind) {
      try {
        final runtime = _runtimeForDevice(sourceId, deviceId);
        if (runtime == null) {
          return;
        }
        runtime.rapidWind = wind;
        // FB Changed (20261230): a rapid wind frame is live data too, so the
        // last live time updates. These lines are new.
        final lastLive = socket.lastLiveAt;
        if (lastLive != null) {
          runtime.health.noteLiveSocketTime(runtime.dataHealthId, lastLive);
        }
        if (!_disposed) {
          notifyListeners();
        }
      } catch (error) {
        // FB Changed (20261228): the warning now names the tiles that receive
        // the frame. The old line is kept, commented, for history.
        // AppLog.instance.warn('WeatherFlow socket wind failed: $error');
        // FB Changed (20261228): the warning uses the shared tile label now.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   '$_stationTilesLogLabel: socket wind failed: $error',
        // );
        AppLog.instance.warn(
          '$tempestStationTilesLogLabel: socket wind failed: $error',
        );
      }
    }

    void onStrike(int deviceId, Strike strike) {
      try {
        final runtime = _runtimeForDevice(sourceId, deviceId);
        if (runtime == null) {
          return;
        }
        runtime.lastStrike = strike;
        // FB Changed (20261230): a strike frame is live data too, so the last
        // live time updates. These lines are new.
        final lastLive = socket.lastLiveAt;
        if (lastLive != null) {
          runtime.health.noteLiveSocketTime(runtime.dataHealthId, lastLive);
        }
        if (!_disposed) {
          notifyListeners();
        }
      } catch (error) {
        // FB Changed (20261228): the warning now names the tiles that receive
        // the frame. The old line is kept, commented, for history.
        // AppLog.instance.warn('WeatherFlow socket strike failed: $error');
        // FB Changed (20261228): the warning uses the shared tile label now.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   '$_stationTilesLogLabel: socket strike failed: $error',
        // );
        AppLog.instance.warn(
          '$tempestStationTilesLogLabel: socket strike failed: $error',
        );
      }
    }

    void onState(SocketState state, String? message) {
      for (final runtime in _stationRuntimes.values) {
        if (runtime.key.sourceId != sourceId) {
          continue;
        }
        runtime.socketState = state;
        runtime.socketMessage = message;
        // FB Changed (20261228): each station row gets the live WebSocket
        // phase, attempt count, next retry time and last live time. This line
        // is new.
        _updateSocketHealth(
          runtime.health,
          runtime.dataHealthId,
          state,
          socket,
        );
        // FB Changed (20261228): a live socket clears the station error, so the
        // row no longer stays red after a reconnect. This block is new.
        if (state == SocketState.live) {
          // FB Changed (20261228): only the socket clears its own error now.
          // The old markOk line is kept, commented, for history.
          // runtime.health.markOk(runtime.dataHealthId, message: 'Live');
          runtime.health.markLiveSocketLive(
            runtime.dataHealthId,
            message: 'Live',
          );
        }
        // FB Changed (20261228): a socket that WeatherFlow rejected marks the
        // station health as an error, so the footer shows it and the Data
        // status dialog names the cause. This block is new.
        if (state == SocketState.rejected) {
          // FB Changed (20261228): a rejected socket owns its error, so a REST
          // success cannot clear it early. The old call is kept, commented, for
          // history.
          // runtime.health.markError(
          //   runtime.dataHealthId,
          //   message ?? 'WeatherFlow closed the live socket',
          // );
          runtime.health.markLiveSocketError(
            runtime.dataHealthId,
            message ?? 'WeatherFlow closed the live socket',
          );
        }
      }
      if (!_disposed) {
        notifyListeners();
      }
    }

    // FB Changed (20261228): a socket failure marks the station health of the
    // account as an error with its cause, so the footer dialog can show it.
    // This callback is new.
    void onProblem(String message) {
      for (final runtime in _stationRuntimes.values) {
        if (runtime.key.sourceId != sourceId) {
          continue;
        }
        // FB Changed (20261228): a socket problem owns its error until the
        // socket is live again. The old call is kept, commented, for history.
        // runtime.health.markError(runtime.dataHealthId, message);
        runtime.health.markLiveSocketError(runtime.dataHealthId, message);
      }
      if (!_disposed) {
        notifyListeners();
      }
    }

    final token = _sourceTokens[sourceId] ?? '';
    // FB Changed (20261226): a test builder gets the same arguments as the
    // real socket, so the test can record the socket start with no network.
    final injected = weatherStationSocketFor;
    if (injected != null) {
      // FB Changed (20261228): the old direct return is kept, commented, for
      // history.
      // return injected(
      socket = injected(
        token: token,
        deviceIds: deviceIds,
        onObservation: onObservation,
        onRapidWind: onRapidWind,
        onStrike: onStrike,
        onState: onState,
        // FB Changed (20261228): pass the problem callback to the fake socket.
        onProblem: onProblem,
      );
      // FB Changed (20261228): return the captured socket so the state
      // callback reads the right socket details. This line is new.
      return socket;
    }
    // FB Changed (20261228): the old direct return is kept, commented, for
    // history.
    // return WeatherFlowSocket(
    socket = WeatherFlowSocket(
      token: token,
      deviceIds: deviceIds,
      onObservation: onObservation,
      onRapidWind: onRapidWind,
      onStrike: onStrike,
      onState: onState,
      // FB Changed (20261228): pass the problem callback to the real socket.
      onProblem: onProblem,
    );
    // FB Changed (20261228): return the captured socket so the state callback
    // reads the right socket details. This line is new.
    return socket;
  }

  // FB Changed (20261228): stops the old single station live socket and its
  // client when saved accounts take over the station data. The WeatherFlow
  // WebSocket guide asks for one connection per client, so the old socket must
  // not stay open beside an account socket. This method is new.
  void _stopLegacyLive() {
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      try {
        socket.stop();
      } catch (error) {
        // FB Changed (20261228): the warning uses the shared tile label now.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   '$_stationTilesLogLabel: legacy socket stop failed: '
        //   '${_causeText(error)}',
        // );
        AppLog.instance.warn(
          '$tempestStationTilesLogLabel: legacy socket stop failed: '
          '${_causeText(error)}',
        );
      }
    }
    final client = _wf;
    _wf = null;
    if (client != null) {
      try {
        client.close();
      } catch (error) {
        // FB Changed (20261228): the warning uses the shared tile label now.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   '$_stationTilesLogLabel: legacy client close failed: '
        //   '${_causeText(error)}',
        // );
        AppLog.instance.warn(
          '$tempestStationTilesLogLabel: legacy client close failed: '
          '${_causeText(error)}',
        );
      }
    }
    legacyStationRuntime.socketState = SocketState.stopped;
    legacyStationRuntime.socketMessage = null;
  }

  // FB Changed (20261226): keep one socket for each account. A socket is reused
  // while its device id list and token stay the same, and stopped and rebuilt
  // when either changes. No account opens more than one socket.
  void _syncSourceSockets() {
    // FB Changed (20261228): saved accounts own the station data. Stop the old
    // single station socket and client first, so the app never holds two live
    // WeatherFlow connections for the same token. The old first line is kept,
    // commented, for history.
    // final wanted = <String, List<int>>{};
    if (profile.stationSources.isNotEmpty) {
      _stopLegacyLive();
    }
    // FB Changed (20261228): the old single station health entries are hidden
    // while saved accounts own the station data, and shown again when no
    // account remains. This stops waiting or off rows that name no account in
    // the footer and the Data status dialog. These lines are new.
    health.setHidden('weatherflow', profile.stationSources.isNotEmpty);
    health.setHidden('lightning', profile.stationSources.isNotEmpty);
    final wanted = <String, List<int>>{};
    for (final runtime in _activeSourceRuntimes()) {
      final sourceId = runtime.key.sourceId;
      final ids = wanted.putIfAbsent(sourceId, () => <int>[]);
      for (final id in runtime.station?.deviceIds ?? const <int>[]) {
        if (id > 0 && !ids.contains(id)) {
          ids.add(id);
        }
      }
    }
    for (final sourceId in _sourceSockets.keys.toList()) {
      // FB Changed (20261226): a socket prepared by the test hook stays as it
      // is, so a sync cannot replace it or detach it from the frame hook.
      if (_preparedTestSources.contains(sourceId)) {
        continue;
      }
      final ids = wanted[sourceId];
      final token = _sourceTokens[sourceId] ?? '';
      final same =
          ids != null &&
          ids.isNotEmpty &&
          token.isNotEmpty &&
          _sameDeviceIds(
            _sourceSocketDevices[sourceId] ?? const <int>[],
            ids,
          ) &&
          _sourceSocketTokens[sourceId] == token;
      if (!same) {
        _stopSourceSocket(sourceId);
      }
    }
    for (final entry in wanted.entries) {
      final sourceId = entry.key;
      // FB Changed (20261226): a prepared test socket already exists for this
      // account, so the sync keeps it and builds no other socket.
      if (_preparedTestSources.contains(sourceId)) {
        continue;
      }
      if (entry.value.isEmpty || _sourceSockets.containsKey(sourceId)) {
        continue;
      }
      final token = _sourceTokens[sourceId] ?? '';
      if (token.isEmpty) {
        continue;
      }
      try {
        final socket = _makeSourceSocket(sourceId, entry.value);
        _sourceSockets[sourceId] = socket;
        _sourceSocketDevices[sourceId] = List<int>.unmodifiable(entry.value);
        _sourceSocketTokens[sourceId] = token;
        socket.start();
      } catch (error) {
        // FB Changed (20261228): the warning now names the tiles the socket
        // feeds. The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   'WeatherFlow socket start failed for $sourceId: $error',
        // );
        // FB Changed (20261228): the warning uses the shared tile label now.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   '$_stationTilesLogLabel: socket start failed for $sourceId: $error',
        // );
        AppLog.instance.warn(
          '$tempestStationTilesLogLabel: socket start failed for $sourceId: '
          '$error',
        );
        // FB Changed (20261226): a failed start drops the socket entry, so a
        // later sync tries the account socket again. Before this fix the
        // stored entry stayed and blocked every retry.
        _stopSourceSocket(sourceId);
        const message = 'Could not start the live feed';
        stationCatalog.setError(sourceId, message);
        for (final runtime in _stationRuntimes.values) {
          if (runtime.key.sourceId == sourceId) {
            runtime.health.markError(runtime.dataHealthId, message);
          }
        }
        if (!_disposed) {
          notifyListeners();
        }
      }
    }
  }

  // FB Changed (20261226): test hook. Builds the account socket without a
  // connection and makes the account's catalog stations into runtimes, so raw
  // frames route by device id to them.
  @visibleForTesting
  void prepareSourceSocketForTest(String sourceId, List<int> deviceIds) {
    _ensureSourceRuntimes(sourceId);
    _stopSourceSocket(sourceId);
    final clean = <int>[];
    for (final id in deviceIds) {
      if (id > 0 && !clean.contains(id)) {
        clean.add(id);
      }
    }
    final socket = _makeSourceSocket(sourceId, clean);
    _sourceSockets[sourceId] = socket;
    _sourceSocketDevices[sourceId] = List<int>.unmodifiable(clean);
    _sourceSocketTokens[sourceId] = _sourceTokens[sourceId] ?? '';
    // FB Changed (20261226): mark the account socket as prepared by the test
    // hook, so the socket sync keeps it after a later token load.
    _preparedTestSources.add(sourceId);
    _testSocket = socket;
  }

  void _ensureSourceRuntimes(String sourceId) {
    for (final station in stationCatalog.stationsForSource(sourceId)) {
      final runtime = runtimeFor(
        StationKey(sourceId: sourceId, stationId: station.id),
      );
      runtime.setStation(station);
    }
  }

  // FB Changed (20261226): the device ids the account socket must listen to,
  // for the focused multi-device test.
  @visibleForTesting
  List<int> sourceDeviceIdsForTest(String sourceId) {
    _ensureSourceRuntimes(sourceId);
    return _deviceIdsForSource(sourceId);
  }

  // FB Changed (20261226): sends a raw frame through the test socket. When
  // `sourceId` is given, the frame goes to that account's socket.
  @visibleForTesting
  void handleMessageForTest(dynamic raw, {String? sourceId}) {
    // FB Changed (20261226): this test hook forwards a raw frame into the
    // socket test hook. The calls are marked here because they sit in lib code.
    if (sourceId != null) {
      // FB Changed (20261226): a missing account socket now fails the test with
      // a clear message instead of doing nothing. The old line is kept,
      // commented, for history.
      // _sourceSockets[sourceId]?.handleMessageForTest(raw);
      final socket = _sourceSockets[sourceId];
      if (socket == null) {
        throw StateError('No account socket prepared for $sourceId');
      }
      // ignore: invalid_use_of_visible_for_testing_member
      socket.handleMessageForTest(raw);
      return;
    }
    // FB Changed (20261226): a missing test socket now fails the test with a
    // clear message instead of doing nothing. The old line is kept, commented,
    // for history.
    // _testSocket?.handleMessageForTest(raw);
    final socket = _testSocket;
    if (socket == null) {
      throw StateError('No test socket prepared');
    }
    // ignore: invalid_use_of_visible_for_testing_member
    socket.handleMessageForTest(raw);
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
      // FB Changed (20261228): a service error now logs one line with the tile
      // names, so a report shows which tiles failed and why. These lines are
      // new.
      // FB Changed (20261228): the warning uses the shared tile label now.
      // The old lines are kept, commented, for history.
      // AppLog.instance.warn(
      //   '$_stationTilesLogLabel: observation fetch failed: ${error.message}',
      // );
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel: observation fetch failed: '
        '${error.message}',
      );
      // FB Changed (20261228): saved accounts took over while the request ran,
      // so a late failure must not mark the hidden legacy entry. These lines
      // are new.
      if (profile.stationSources.isNotEmpty) {
        return;
      }
      health.markError('weatherflow', error.message);
      if (error.fatal) {
        setupMessage = error.message;
      }
    } catch (error) {
      // FB Changed (20261228): the log line now names the tiles the station
      // readings feed. The old line is kept, commented, for history.
      // AppLog.instance.error('Observation poll failed', error);
      // FB Changed (20261228): the error uses the shared tile label now. The
      // old lines are kept, commented, for history.
      // AppLog.instance.error(
      //   '$_stationTilesLogLabel: observation fetch failed',
      //   error,
      // );
      AppLog.instance.error(
        '$tempestStationTilesLogLabel: observation fetch failed',
        error,
      );
      // FB Changed (20261228): saved accounts took over while the request ran,
      // so a late failure must not mark the hidden legacy entry. These lines
      // are new.
      if (profile.stationSources.isNotEmpty) {
        return;
      }
      // FB Changed (20261228): the health message now keeps the masked cause,
      // so the footer Data status dialog shows why the fetch failed. The old
      // line is kept, commented, for history.
      // health.markError('weatherflow', 'Observation request failed');
      health.markError(
        'weatherflow',
        'Observation request failed: ${_causeText(error)}',
      );
    } finally {
      _busyWeather = false;
    }
  }

  // FB Changed (20261226): the WeatherFlow client for one station account,
  // built from the account's saved token and model. The client is cached, so
  // every poller of the account shares it. A bad account gives null and keeps
  // its error in the station catalog.
  Future<WeatherFlowClient?> _clientForSource(String sourceId) async {
    final cached = _sourceClients[sourceId];
    if (cached != null) {
      return cached;
    }
    final index = profile.stationSources.indexWhere(
      (source) => source.id == sourceId,
    );
    if (index < 0) {
      return null;
    }
    final source = profile.stationSources[index];
    final spec = weatherStationModelFor(source.brand, source.model);
    if (spec == null) {
      stationCatalog.setError(
        sourceId,
        'Choose a supported weather station model',
      );
      return null;
    }
    final fieldLabel = spec.credentials.isEmpty
        ? 'WeatherFlow token'
        : spec.credentials.first.label;
    final fieldId = spec.credentials.isEmpty
        ? 'token'
        : spec.credentials.first.id;
    var tokenValue = _sourceTokens[sourceId];
    if (tokenValue == null || tokenValue.trim().isEmpty) {
      try {
        tokenValue = await _secrets.read(
          paths.stationSecretFile(sourceId, fieldId),
        );
      } on FormatException catch (error) {
        AppLog.instance.warn(
          'Weather station secret path skipped: ${error.message}',
        );
        tokenValue = null;
      } catch (error) {
        AppLog.instance.warn('Weather station secret read failed: $error');
        tokenValue = null;
      }
      if (tokenValue == null || tokenValue.trim().isEmpty) {
        stationCatalog.setError(sourceId, 'Add the $fieldLabel again');
        return null;
      }
      // FB Changed (20261226): the app can close while the secret file is read.
      // No new client or socket is kept after that.
      if (_disposed) {
        return null;
      }
      _sourceTokens[sourceId] = tokenValue;
      // FB Changed (20261226): a token that was missing from memory is now
      // loaded, so the account socket can start. Before this fix the keyed
      // poller read the token but the socket stayed stopped until a layout or
      // station refresh ran.
      try {
        if (!_disposed) {
          _syncSourceSockets();
        }
      } catch (error) {
        // FB Changed (20261228): the warning now names the tiles the socket
        // feeds. The old line is kept, commented, for history.
        // AppLog.instance.warn('WeatherFlow socket sync failed: $error');
        // FB Changed (20261228): the warning uses the shared tile label now.
        // The old line is kept, commented, for history.
        // AppLog.instance.warn(
        //   '$_stationTilesLogLabel: socket sync failed: $error',
        // );
        AppLog.instance.warn(
          '$tempestStationTilesLogLabel: socket sync failed: $error',
        );
      }
    }
    final client = _weatherFlowClientForSource(source, tokenValue);
    _sourceClients[sourceId] = client;
    return client;
  }

  // FB Changed (20261226): close and forget the cached client of an account.
  // An injected test client shares its mock, so only the app's own client is
  // closed.
  void _closeSourceClient(String sourceId) {
    final client = _sourceClients.remove(sourceId);
    if (client == null) {
      return;
    }
    if (weatherStationClientFor == null) {
      try {
        client.close();
      } catch (error) {
        // FB Changed (20261228): the warning now names the tiles the client
        // serves. The old line is kept, commented, for history.
        // AppLog.instance.warn('WeatherFlow client close failed: $error');
        // FB Changed (20261228): the warning uses the shared tile label now.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   '$_stationTilesLogLabel: WeatherFlow client close failed: $error',
        // );
        AppLog.instance.warn(
          '$tempestStationTilesLogLabel: WeatherFlow client close failed: '
          '$error',
        );
      }
    }
  }

  // FB Changed (20261226): a 401 or 403 on one account marks that account and
  // its station runtimes only. Other accounts keep working.
  void _markSourceAuthError(String sourceId, String message) {
    stationCatalog.setError(sourceId, message);
    for (final runtime in _stationRuntimes.values) {
      if (runtime.key.sourceId != sourceId) {
        continue;
      }
      runtime.health.markError(runtime.dataHealthId, message);
      runtime.health.markError(runtime.statsHealthId, message);
    }
  }

  // FB Changed (20261226): true while this exact runtime still sits in the
  // runtime map, so a late reply for a removed runtime is dropped.
  bool _runtimeIsCurrent(StationRuntime runtime) {
    return identical(_stationRuntimes[runtime.key.id], runtime);
  }

  // FB Changed (20261226): polls the latest observation of one bound station.
  // The busy flag and the health entry belong to that runtime only, and a 429
  // pauses only that station's account. The legacy pollWeather above stays for
  // the old single station path.
  Future<void> pollWeatherFor(StationRuntime runtime) async {
    if (runtime.isLegacy) {
      await pollWeather();
      return;
    }
    final sourceId = runtime.key.sourceId;
    final pauseKey = 'weatherflow:$sourceId';
    if (runtime.busyWeather || _isPaused(pauseKey)) {
      return;
    }
    runtime.busyWeather = true;
    try {
      final client = await _clientForSource(sourceId);
      if (client == null) {
        return;
      }
      final latest = await client.latestObservation(runtime.key.stationId);
      if (latest != null) {
        runtime.applyObservation(latest);
        if (!_disposed) {
          notifyListeners();
        }
      }
    } on RateLimited catch (error) {
      _pauseFor(pauseKey, error);
    } on WeatherFlowException catch (error) {
      // FB Changed (20261228): a service error now logs one line with the tile
      // and station names, so a report shows which tiles failed and why. These
      // lines are new.
      // FB Changed (20261228): the tile label and station name now come from
      // the shared helpers, so the log line and the tile title use one station
      // name. The old lines are kept, commented, for history.
      // final stationName = _stationLogName(runtime);
      // AppLog.instance.warn(
      //   '$_stationTilesLogLabel'
      //   '${stationName.isEmpty ? '' : ' - $stationName'}: '
      //   'observation fetch failed: ${error.message}',
      // );
      AppLog.instance.warn(
        '${_stationTileLogLabel(tempestStationTilesLogLabel, runtime.key)}: '
        'observation fetch failed: ${error.message}',
      );
      runtime.health.markError(runtime.dataHealthId, error.message);
      if (error.fatal) {
        _markSourceAuthError(sourceId, error.message);
      }
      if (!_disposed) {
        notifyListeners();
      }
    } catch (error) {
      // FB Changed (20261228): the log line now names the tiles and the
      // station, so a report shows where the failed fetch belongs. The old
      // line is kept, commented, for history.
      // AppLog.instance.error('Observation poll failed', error);
      // FB Changed (20261228): the tile label and station name now come from
      // the shared helpers. The old lines are kept, commented, for history.
      // final stationName = _stationLogName(runtime);
      // AppLog.instance.error(
      //   '$_stationTilesLogLabel'
      //   '${stationName.isEmpty ? '' : ' - $stationName'}: '
      //   'observation fetch failed',
      //   error,
      // );
      AppLog.instance.error(
        '${_stationTileLogLabel(tempestStationTilesLogLabel, runtime.key)}: '
        'observation fetch failed',
        error,
      );
      // FB Changed (20261228): the health message now keeps the masked cause,
      // so the footer Data status dialog shows why the fetch failed. The old
      // lines are kept, commented, for history.
      // runtime.health.markError(
      //   runtime.dataHealthId,
      //   'Observation request failed',
      // );
      runtime.health.markError(
        runtime.dataHealthId,
        'Observation request failed: ${_causeText(error)}',
      );
      if (!_disposed) {
        notifyListeners();
      }
    } finally {
      runtime.busyWeather = false;
    }
  }

  // FB Changed (20261226): polls the forecast of one bound station with its
  // account client. The legacy pollForecast above stays for the old single
  // station path.
  Future<void> pollForecastFor(StationRuntime runtime) async {
    if (runtime.isLegacy) {
      await pollForecast();
      return;
    }
    final sourceId = runtime.key.sourceId;
    final pauseKey = 'weatherflow:$sourceId';
    if (runtime.busyForecast || _isPaused(pauseKey)) {
      return;
    }
    runtime.busyForecast = true;
    try {
      final client = await _clientForSource(sourceId);
      if (client == null) {
        return;
      }
      final loaded = await client.forecast(runtime.key.stationId);
      runtime.applyForecast(loaded, _now());
      if (!_disposed) {
        notifyListeners();
      }
    } on RateLimited catch (error) {
      _pauseFor(pauseKey, error);
    } on WeatherFlowException catch (error) {
      // FB Changed (20261228): a service error now logs one line with the tile
      // and station names, so a report shows which tiles failed and why. These
      // lines are new.
      // FB Changed (20261228): the tile label and station name now come from
      // the shared helpers. The old lines are kept, commented, for history.
      // final stationName = _stationLogName(runtime);
      // AppLog.instance.warn(
      //   'Forecast tile${stationName.isEmpty ? '' : ' - $stationName'}: '
      //   'forecast fetch failed: ${error.message}',
      // );
      AppLog.instance.warn(
        '${_stationTileLogLabel('Forecast tile', runtime.key)}: '
        'forecast fetch failed: ${error.message}',
      );
      runtime.health.markError(runtime.dataHealthId, error.message);
      if (error.fatal) {
        _markSourceAuthError(sourceId, error.message);
      }
      if (!_disposed) {
        notifyListeners();
      }
    } catch (error) {
      // FB Changed (20261228): the log line now names the Forecast tile and the
      // station. The old line is kept, commented, for history.
      // AppLog.instance.warn('Forecast poll failed: $error');
      // FB Changed (20261228): the tile label and station name now come from
      // the shared helpers. The old lines are kept, commented, for history.
      // final stationName = _stationLogName(runtime);
      // AppLog.instance.warn(
      //   'Forecast tile${stationName.isEmpty ? '' : ' - $stationName'}: '
      //   'forecast fetch failed: $error',
      // );
      AppLog.instance.warn(
        '${_stationTileLogLabel('Forecast tile', runtime.key)}: '
        'forecast fetch failed: $error',
      );
    } finally {
      runtime.busyForecast = false;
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
      // FB Changed (20261228): the log line now names the Forecast tile. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('Forecast poll failed: $error');
      AppLog.instance.warn('Forecast tile: forecast fetch failed: $error');
    } finally {
      _busyForecast = false;
    }
  }

  // FB Changed (20261226): the old single-location body is kept, commented,
  // for history. The keyed poller below serves every location runtime; the
  // wrapper after it keeps the legacy default location behavior.
  /*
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
  */

  // FB Changed (20261231): returns the MeteoAlarm area index, loading the
  // bundled file on the first call and sharing one pending load between
  // location runtimes. A failed load gives the empty index inside the loader,
  // so alerts for other regions keep working. This method is new.
  Future<MeteoAlarmAreaIndex> _meteoAlarmAreaIndex() {
    final loaded = _meteoAlarmAreas;
    if (loaded != null) {
      return Future<MeteoAlarmAreaIndex>.value(loaded);
    }
    final pending = _meteoAlarmAreasPending;
    if (pending != null) {
      return pending;
    }
    final future = MeteoAlarmAreaIndex.load(bundle).then(
      (MeteoAlarmAreaIndex value) {
        _meteoAlarmAreas = value;
        return value;
      },
    ).whenComplete(() {
      _meteoAlarmAreasPending = null;
    });
    _meteoAlarmAreasPending = future;
    return future;
  }

  // FB Changed (20261226): polls the alerts of one location runtime. The body
  // is the old single-location body with the runtime busy flag, run counter
  // and lists. A late answer for an old point is dropped.
  Future<void> pollAlertsFor(LocationRuntime location) async {
    if (location.busyAlerts || _alertsClient == null || _isPaused('alerts')) {
      return;
    }
    final point = location.point;
    if (point == null) {
      return;
    }
    final run = location.alertsRun;
    location.busyAlerts = true;
    try {
      final registry = registries['alerts'];
      final collected = <WeatherAlert>[];
      var used = 0;
      var paused = false;
      // FB Changed (20261228): remember the first failed source reason, so a
      // total failure shows as an error with its cause in the footer dialog.
      // This line is new.
      String? firstFailure;
      if (registry != null) {
        for (final source in registry.enabled) {
          if (source.bounds != null && !source.bounds!.contains(point)) {
            continue;
          }
          try {
            if (source.adapter == 'nws') {
              final fetched = await _alertsClient!.fetchNws(point);
              if (run != location.alertsRun) {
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
              final fetched = await _alertsClient!.fetchEccc(box);
              if (run != location.alertsRun) {
                return;
              }
              collected.addAll(fetched);
              used++;
            } else if (source.adapter == 'meteoalarm') {
              // FB Changed (20261231): the Europe Alerts tile now reads the
              // official MeteoAlarm country Atom feeds and keeps only the
              // warnings that cover this point. A point with no country feed
              // leaves the source unused, so the health entry can say no feed
              // covers this station. These lines are new.
              final areas = await _meteoAlarmAreaIndex();
              if (run != location.alertsRun) {
                return;
              }
              final fetched = await _alertsClient!.fetchMeteoAlarm(
                point,
                source: source,
                areas: areas,
              );
              if (run != location.alertsRun) {
                return;
              }
              if (fetched == null) {
                continue;
              }
              collected.addAll(fetched);
              used++;
            }
          } on RateLimited catch (error) {
            if (run != location.alertsRun) {
              return;
            }
            // FB Changed (20261228): the warning now names the Alerts tile.
            // The old line is kept, commented, for history.
            // AppLog.instance.warn('Alert source ${source.id} paused: $error');
            AppLog.instance.warn(
              'Alerts tile: source ${source.id} paused: $error',
            );
            _pauseFor('alerts', error);
            paused = true;
            break;
          } catch (error) {
            if (run != location.alertsRun) {
              return;
            }
            // FB Changed (20261228): the warning now names the Alerts tile.
            // The old line is kept, commented, for history.
            // AppLog.instance.warn('Alert source ${source.id} failed: $error');
            // FB Changed (20261228): the log line and the remembered failure
            // use masked error text, so a key in a source URL stays out of the
            // log and the footer dialog. The old line is kept, commented, for
            // history.
            // AppLog.instance.warn(
            //   'Alerts tile: source ${source.id} failed: $error',
            // );
            AppLog.instance.warn(
              'Alerts tile: source ${source.id} failed: '
              '${_causeText(error)}',
            );
            firstFailure ??= _causeText(error);
          }
        }
      }
      if (run != location.alertsRun || _locationRuntimes[location.key.id] != location) {
        return;
      }
      // FB Changed (20261228): remember the alert ids before the list is
      // replaced, so a gained or dropped alert can refresh the local radar
      // alert overlays at once.
      final previousAlertIds = location.alerts
          .map((alert) => alert.id)
          .toSet();
      location.alerts = collected;
      if (!paused) {
        // FB Changed (20261228): when every alert source failed, the health
        // entry now shows an error with the masked cause instead of saying no
        // feed covers the station. The old lines are kept, commented, for
        // history.
        // location.alertsMessage = used == 0
        //     ? 'No alert feed covers this station'
        //     : null;
        // if (used > 0) {
        //   health.markOk('alerts', message: '${collected.length} active');
        // } else {
        //   health.markDisabled('alerts', 'No feed for this region');
        // }
        if (used > 0) {
          location.alertsMessage = null;
          health.markOk('alerts', message: '${collected.length} active');
        } else if (firstFailure != null) {
          location.alertsMessage = 'Alerts are not available';
          health.markError('alerts', 'Alerts fetch failed: $firstFailure');
        } else {
          location.alertsMessage = 'No alert feed covers this station';
          health.markDisabled('alerts', 'No feed for this region');
        }
      }
      if (!_disposed) {
        notifyListeners();
      }
      // FB Changed (20261228): a new or gone alert in this location's list
      // refreshes its local radar alert overlays now, not at the next
      // two-minute tick. Same-id alerts with new wording do not trigger it.
      _refreshLocalRadarAlertsIfListChanged(location, previousAlertIds);
    } finally {
      if (run == location.alertsRun) {
        location.busyAlerts = false;
      }
    }
  }

  // FB Changed (20261226): legacy wrapper for the default location.
  Future<void> pollAlerts() async {
    await pollAlertsFor(defaultLocationRuntime);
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
        // FB Changed (20261228): the warning now names the Cyclone tile. The
        // old line is kept, commented, for history.
        // AppLog.instance.warn('GDACS storm poll failed: $error');
        AppLog.instance.warn('Cyclone tile: GDACS storm fetch failed: $error');
      }
      try {
        nhc = await _cycloneClient!.fetchNhc();
      } on RateLimited catch (error) {
        firstError ??= error.message;
        _pauseFor('cyclone', error);
        paused = true;
      } catch (error) {
        firstError ??= '$error';
        // FB Changed (20261228): the warning now names the Cyclone tile. The
        // old line is kept, commented, for history.
        // AppLog.instance.warn('NHC storm poll failed: $error');
        AppLog.instance.warn('Cyclone tile: NHC storm fetch failed: $error');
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
      // FB Changed (20261228): the log line now names the Cyclone tile. The old
      // line is kept, commented, for history.
      // AppLog.instance.error('Storm poll failed', error);
      // FB Changed (20261228): the log and the health message now use masked
      // error text, so the footer Data status dialog shows why storms failed.
      // The old lines are kept, commented, for history.
      // AppLog.instance.error('Cyclone tile: storm fetch failed', error);
      // health.markError('cyclone', 'Storm request failed');
      AppLog.instance.error(
        'Cyclone tile: storm fetch failed: ${_causeText(error)}',
      );
      health.markError(
        'cyclone',
        'Storm request failed: ${_causeText(error)}',
      );
    } finally {
      _busyStorms = false;
    }
  }

  // FB Changed (20261226): the old single-location body is kept, commented,
  // for history. The keyed poller below serves every location runtime; the
  // wrapper after it keeps the legacy default location behavior.
  /*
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
      // FB Changed (20261228): the log and the health message now use masked
      // error text, so a key in the request URL stays out of them. The old
      // lines are kept, commented, for history.
      // AppLog.instance.error('Air poll failed', error);
      // health.markError('air', 'Air request failed');
      AppLog.instance.error(
        'Air poll failed: ${_causeText(error)}',
      );
      health.markError('air', 'Air request failed: ${_causeText(error)}');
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
  */

  // FB Changed (20261226): polls the air quality of one location runtime. The
  // body is the old single-location body with the runtime busy flag, run
  // counter and values. A late answer for an old point is dropped.
  Future<void> pollAirFor(LocationRuntime location) async {
    if (location.busyAir || _airClient == null || _isPaused('air')) {
      return;
    }
    final point = location.point;
    final key = openAqKey;
    if (key == null) {
      location.airMessage = 'Add a free OpenAQ key in Settings';
      health.markDisabled('air', location.airMessage!);
      return;
    }
    if (point == null) {
      return;
    }
    final run = ++location.airRun;
    location.busyAir = true;
    try {
      final fetched = await _airClient!.fetch(point, key);
      if (run != location.airRun ||
          _locationRuntimes[location.key.id] != location) {
        return;
      }
      location.air = fetched;
      location.airMessage = fetched == null
          ? 'No OpenAQ station within 25 km'
          : null;
      if (fetched != null) {
        health.markOk('air', message: fetched.stationName);
      } else {
        health.markDisabled('air', location.airMessage!);
      }
      if (!_disposed) {
        notifyListeners();
      }
    } on RateLimited catch (error) {
      if (run != location.airRun) {
        return;
      }
      _pauseFor('air', error);
    } on AirException catch (error) {
      if (run != location.airRun) {
        return;
      }
      health.markError('air', error.message);
      location.airMessage = error.message;
      if (!_disposed) {
        notifyListeners();
      }
    } catch (error) {
      if (run != location.airRun) {
        return;
      }
      // FB Changed (20261228): the log line now names the Air tile. The old
      // line is kept, commented, for history.
      // AppLog.instance.error('Air poll failed', error);
      // FB Changed (20261228): the log and the health message now use masked
      // error text, so a key in the request URL stays out of them. The old
      // lines are kept, commented, for history.
      // AppLog.instance.error('Air tile: air quality fetch failed', error);
      // health.markError('air', 'Air request failed');
      AppLog.instance.error(
        'Air tile: air quality fetch failed: ${_causeText(error)}',
      );
      health.markError('air', 'Air request failed: ${_causeText(error)}');
    } finally {
      if (run == location.airRun) {
        location.busyAir = false;
      }
    }
  }

  // FB Changed (20261226): legacy wrapper for the default location.
  Future<void> pollAir() async {
    await pollAirFor(defaultLocationRuntime);
  }

  // FB Changed (20261228): polls the Open-Meteo daily forecast of one location
  // runtime. A late answer for an old point is dropped. It is new.
  Future<void> pollOpenMeteoFor(LocationRuntime location) async {
    if (location.busyOpenMeteo ||
        _openMeteoClient == null ||
        _isPaused('openMeteo')) {
      return;
    }
    final point = location.point;
    if (point == null) {
      return;
    }
    // FB Changed (20261228): the health row appears when a tile makes the
    // request. This line is new.
    health.ensure('openMeteo', 'Open-Meteo forecast');
    final run = ++location.openMeteoRun;
    location.busyOpenMeteo = true;
    try {
      final fetched = await _openMeteoClient!.fetch(point);
      if (run != location.openMeteoRun ||
          _locationRuntimes[location.key.id] != location) {
        return;
      }
      location.openMeteo = fetched;
      location.openMeteoMessage = null;
      health.markOk('openMeteo', message: '${fetched.days.length} days');
      if (!_disposed) {
        notifyListeners();
      }
    } on RateLimited catch (error) {
      if (run != location.openMeteoRun) {
        return;
      }
      // FB Changed (20261228): a keyed location also shows the pause reason,
      // not only the default runtime. This line is new.
      location.openMeteoMessage = error.message;
      _pauseFor('openMeteo', error);
    } on OpenMeteoException catch (error) {
      if (run != location.openMeteoRun) {
        return;
      }
      health.ensure('openMeteo', 'Open-Meteo forecast');
      health.markError('openMeteo', error.message);
      location.openMeteoMessage = error.message;
      if (!_disposed) {
        notifyListeners();
      }
    } catch (error) {
      if (run != location.openMeteoRun) {
        return;
      }
      AppLog.instance.error(
        'Open-Meteo tile: forecast fetch failed: ${_causeText(error)}',
      );
      health.ensure('openMeteo', 'Open-Meteo forecast');
      health.markError(
        'openMeteo',
        'Forecast request failed: ${_causeText(error)}',
      );
      location.openMeteoMessage = 'Forecast request failed';
      if (!_disposed) {
        notifyListeners();
      }
    } finally {
      if (run == location.openMeteoRun) {
        location.busyOpenMeteo = false;
      }
    }
  }

  // FB Changed (20261226): the old single-location radar body is kept,
  // commented, for history. The keyed pollers below serve every location and
  // source feed. The legacy pollRadar wrapper stays at the end of the block.
  /*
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
  */

  // FB Changed (20261226): the radar poller of one location feed. The kind is
  // passed for the shared feed poller; radar callers pass 'radar'.
  Future<void> pollRadarFor(
    LocationRuntime location,
    String sourceOption,
    String kind,
  ) async {
    await _pollImageFeed(location, kind, sourceOption);
  }

  // FB Changed (20261226): the satellite poller of one location feed.
  Future<void> pollSatelliteFor(
    LocationRuntime location,
    String sourceOption,
  ) async {
    await _pollImageFeed(location, 'satellite', sourceOption);
  }

  // FB Changed (20261226): shared radar and satellite feed poller. Each feed
  // state carries its own busy flag, run, pending flag, hash, freshness and
  // message, so two tiles at different points or sources never overwrite each
  // other. A 429 pauses only the source that answered.
  Future<void> _pollImageFeed(
    LocationRuntime location,
    String kind,
    String sourceOption,
  ) async {
    final loader = _images;
    if (loader == null) {
      return;
    }
    final feed = _feedStateFor(location, kind, sourceOption);
    if (feed.busy) {
      feed.run++;
      feed.pending = true;
      return;
    }
    final point = location.point;
    if (point == null) {
      return;
    }
    // FB Changed (20261226): an empty tile source option keeps the profile
    // default source choice when one is set, then the first source that
    // covers the point. The old line passed no wanted source at all.
    // wanted: sourceOption.isEmpty ? null : sourceOption,
    final profileSource = kind == 'radar'
        ? profile.radarSource
        : profile.satelliteSource;
    final source = _sourceFor(
      kind,
      point: point,
      wanted: sourceOption.isEmpty ? profileSource : sourceOption,
    );
    if (source == null) {
      feed.frames = <ImageFrame>[];
      feed.freshness = const ImageFreshness();
      feed.imageHash = null;
      feed.message = kind == 'radar'
          ? 'Not available in this region'
          : 'No satellite view covers this station';
      health.markDisabled(kind, feed.message!);
      if (!_disposed) {
        notifyListeners();
      }
      return;
    }
    if (kind == 'radar' && source.adapter == 'edr-geotiff') {
      feed.frames = <ImageFrame>[];
      feed.freshness = const ImageFreshness();
      feed.imageHash = null;
      feed.message = 'OPERA composite needs a free MeteoGate key';
      health.markDisabled(kind, feed.message!);
      if (!_disposed) {
        notifyListeners();
      }
      return;
    }
    final pauseKey = '$kind:${source.id}';
    if (_isPaused(pauseKey) || (sourceOption.isEmpty && _isPaused(kind))) {
      return;
    }
    final run = ++feed.run;
    feed.busy = true;
    // FB Changed (20261228): the tile name is made once for every log line of
    // this fetch. The old local line in the frame catch is kept, commented,
    // for history.
    final tileLabel = kind == 'radar' ? 'Radar tile' : 'Satellite tile';
    try {
      final LatLngBounds bounds;
      final int width;
      final int height;
      final Duration latency;
      if (kind == 'radar') {
        bounds = LatLngBounds(
          south: (point.latitude - 2.4).clamp(-85, 85),
          west: point.longitude - 3.2,
          north: (point.latitude + 2.4).clamp(-85, 85),
          east: point.longitude + 3.2,
        );
        width = 900;
        height = 620;
        latency = Duration.zero;
      } else {
        bounds = LatLngBounds(
          south: (point.latitude - 9).clamp(-75, 75),
          west: point.longitude - 13,
          north: (point.latitude + 9).clamp(-75, 75),
          east: point.longitude + 13,
        );
        width = 960;
        height = 640;
        latency = source.options['latencyMinutes'] is num
            ? Duration(
                minutes: (source.options['latencyMinutes'] as num).toInt(),
              )
            : const Duration(minutes: 45);
      }
      final count = source.frames <= 1 ? 1 : source.frames;
      final times = WmsUrl.frames(
        count: count,
        stepMinutes: source.frameStepMinutes,
        latency: latency,
      );
      final frames = <ImageFrame>[];
      for (final time in times) {
        try {
          final frame = await loader.load(
            source: source,
            bounds: bounds,
            width: width,
            height: height,
            time: kind == 'radar'
                ? (source.urlTemplate.contains('{time}') ? time : null)
                : time,
          );
          if (kind == 'satellite' &&
              frame.bytes.length < _satelliteBlankBytes) {
            // FB Changed (20261228): the warning now names the Satellite tile.
            // The old lines are kept, commented, for history.
            // AppLog.instance.warn(
            //   'Satellite frame is a blank placeholder and was dropped: $time',
            // );
            AppLog.instance.warn(
              'Satellite tile: blank frame dropped: $time',
            );
            continue;
          }
          frames.add(frame);
        } on RateLimited {
          rethrow;
        } catch (error) {
          // FB Changed (20261228): the warning now names the Radar or Satellite
          // tile. The old line is kept, commented, for history.
          // AppLog.instance.warn('$kind frame failed: $error');
          // FB Changed (20261228): the tile name is now made once before the
          // try block. The old local line is kept, commented, for history.
          // final tileLabel = kind == 'radar' ? 'Radar tile' : 'Satellite tile';
          AppLog.instance.warn('$tileLabel: frame fetch failed: $error');
          break;
        }
      }
      if (frames.isEmpty) {
        throw SourceHttpException('${source.name} sent no frame');
      }
      if (run != feed.run) {
        return;
      }
      feed.frames = frames;
      feed.bounds = kind == 'radar'
          ? (source.adapter == 'image' ? null : bounds)
          : bounds;
      feed.message = null;
      final freshness = _freshnessAfterFetch(
        feed.freshness,
        feed.imageHash,
        frames.last,
        source.refreshSeconds,
      );
      feed.freshness = freshness.$1;
      feed.imageHash = freshness.$2;
      health.markOk(kind, message: source.name);
      if (!_disposed) {
        notifyListeners();
      }
    } on RateLimited catch (error) {
      if (run == feed.run) {
        _pauseFor(pauseKey, error);
        if (sourceOption.isEmpty) {
          _pauseFor(kind, error);
        }
      }
    } catch (error) {
      if (run == feed.run) {
        // FB Changed (20261228): a failed fetch now logs one line with the
        // tile name and the error text, so a report shows which tile failed
        // and why. These lines are new.
        // FB Changed (20261228): the tile name is now made once before the try
        // block. The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   '${kind == 'radar' ? 'Radar tile' : 'Satellite tile'}: '
        //   'fetch failed: $error',
        // );
        // FB Changed (20261228): the log and the health message now use masked
        // error text, so a key in a source URL does not show in the footer or
        // the Data status dialog. The old lines are kept, commented, for
        // history.
        // AppLog.instance.warn('$tileLabel: fetch failed: $error');
        AppLog.instance.warn('$tileLabel: fetch failed: ${_causeText(error)}');
        feed.freshness = feed.freshness.copyWith(fetchFailed: true);
        // feed.message = '$error';
        feed.message = _causeText(error);
        health.markError(kind, feed.message!);
        if (!_disposed) {
          notifyListeners();
        }
      }
    } finally {
      feed.busy = false;
      if (feed.pending) {
        feed.pending = false;
        unawaited(_pollImageFeed(location, kind, sourceOption));
      }
    }
  }

  // FB Changed (20261226): legacy radar poller over the default location feed.
  Future<void> pollRadar() async {
    await pollRadarFor(defaultLocationRuntime, '', 'radar');
  }

  // FB Changed (20261226): legacy satellite poller over the default feed.
  Future<void> pollSatellite() async {
    await pollSatelliteFor(defaultLocationRuntime, '');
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

  // FB Changed (20261228): the data time a station tile shows for one station
  // runtime. It is the same rule the legacy single station tile frame used:
  // the wind tile follows the newest minute observation or 3 second rapid
  // wind, the lightning tile follows the newest observation or strike, the
  // forecast tile follows the forecast fetch time and the other station tiles
  // follow the minute observation. The old rule in updatedForSource read the
  // forecast time first for all station tiles, so the tile frame stayed on the
  // 15 minute forecast poll time. This helper is new.
  DateTime? _stationTileUpdatedAt(String type, StationRuntime runtime) {
    switch (type) {
      case 'wind':
        return _newestTime(<DateTime?>[
              runtime.observation?.time,
              runtime.liveWind?.time,
            ]) ??
            runtime.lightningStatsTime;
      case 'lightning':
        return _newestTime(<DateTime?>[
              runtime.observation?.time,
              runtime.lastStrike?.time,
            ]) ??
            runtime.lightningStatsTime;
      case 'forecast':
        return runtime.forecastTime ?? runtime.observation?.time;
      default:
        return runtime.observation?.time;
    }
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
      // FB Changed (20261228): the forecast time rule now comes from
      // _stationTileUpdatedAt, so the legacy single station fields and a bound
      // station runtime use one rule. The old lines are kept, commented, for
      // history.
      // case 'forecast':
      //   return forecastTime ?? observation?.time;
      case 'forecast':
        return _stationTileUpdatedAt('forecast', legacyStationRuntime);
      case 'alerts':
        return health.lastSuccessOf('alerts') ?? observation?.time;
      case 'cyclone':
        return health.lastSuccessOf('cyclone') ?? observation?.time;
      case 'air':
        return health.lastSuccessOf('air') ?? observation?.time;
      // FB Changed (20261228): the Open-Meteo tile shows when its forecast was
      // fetched. This case is new.
      case 'openMeteo':
        return health.lastSuccessOf('openMeteo') ?? observation?.time;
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
      // FB Changed (20261228): the wind and lightning time rules now come from
      // _stationTileUpdatedAt, so the legacy single station fields and a
      // bound station runtime use one rule. The old lines are kept, commented,
      // for history.
      // case 'wind':
      //   return _newestTime(<DateTime?>[
      //         observation?.time,
      //         liveWind?.time,
      //       ]) ??
      //       lightningStatsTime;
      // case 'lightning':
      //   return _newestTime(<DateTime?>[
      //         observation?.time,
      //         lastStrike?.time,
      //       ]) ??
      //       lightningStatsTime;
      case 'wind':
        return _stationTileUpdatedAt('wind', legacyStationRuntime);
      case 'lightning':
        return _stationTileUpdatedAt('lightning', legacyStationRuntime);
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
  // FB Changed (20261226): the old single-location local radar body is kept,
  // commented, for history. The keyed poller below serves every location.
  /*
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
  */

  // FB Changed (20261226): the local radar poller of one location runtime. The
  // feed, overlays, retry stamps and nearest station all belong to the
  // location, so two local radar tiles never show each other's data.
  Future<void> pollLocalRadarFor(LocationRuntime location) async {
    final loader = _images;
    if (loader == null || _isPaused('localRadar')) {
      return;
    }
    final feed = location.localRadarFeed;
    if (feed.busy) {
      feed.run++;
      feed.pending = true;
      return;
    }
    final point = location.point;
    if (point == null) {
      return;
    }
    final run = ++feed.run;
    feed.busy = true;
    String? lastSourceId;
    try {
      SourceSpec? source;
      String? label;
      RadarSite? site;
      if (_inNwsCoverage(point)) {
        try {
          final sites = await _radarSitesNow();
          site = nearestRadarSite(sites, point);
          if (site != null &&
              radarDistanceKm(
                    point.latitude,
                    point.longitude,
                    site.latitude,
                    site.longitude,
                  ) <=
                  460) {
            source = nexradLevel2SourceFor(site, point);
            label = '${site.id} · ${site.name} · NEXRAD Level 2 tilt 1';
          }
        } catch (error) {
          // FB Changed (20261228): the warning now includes the error text, so
          // a bug report shows why the station list failed. The old line is
          // kept, commented, for history.
          // AppLog.instance.warn(
          //   'NWS radar station list failed (${error.runtimeType})',
          // );
          // FB Changed (20261228): the warning now starts with the tile name, so
          // a report shows the error belongs to the Local radar tile. The old
          // line is kept, commented, for history.
          // AppLog.instance.warn('NWS radar station list failed: $error');
          AppLog.instance.warn(
            'Local radar tile: NWS station list failed: $error',
          );
        }
      }
      source ??= smallestLocalRadarSource(
        registries['radar']?.enabled ?? const <SourceSpec>[],
        point,
      );
      if (source == null) {
        feed.frames = <ImageFrame>[];
        location.localRadarBorder = null;
        location.localRadarRoads = null;
        location.localRadarCounties = null;
        // FB Changed (20261228): clear the alert overlays with the radar.
        // FB Changed (20261228): the clear now lives in one helper, so no
        // stale failed note stays when the radar has no source. The old lines
        // are kept, commented, for history.
        // location.localRadarWarnings = null;
        // location.localRadarHazards = null;
        // FB Changed (20261228): also drop the alert failure times, so no
        // stale failed note stays when the radar has no source.
        // location.localRadarWarningsFailedAt = null;
        // location.localRadarHazardsFailedAt = null;
        _clearLocalRadarAlertOverlays(location);
        // FB Changed (20261228): clear the source id, so the two-minute alert
        // timer does not refresh overlays for a stopped radar.
        location.localRadarSourceId = null;
        feed.bounds = null;
        location.localRadarLabel = null;
        feed.freshness = const ImageFreshness();
        feed.imageHash = null;
        feed.message = 'No local radar covers this station';
        health.ensure('localRadar', 'Local radar');
        health.markDisabled('localRadar', feed.message!);
        if (!_disposed) {
          notifyListeners();
        }
        return;
      }
      var bounds = _localRadarBoundsFor(source, point);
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
        if (_isPaused('localRadar:${candidate.id}')) {
          continue;
        }
        lastSourceId = candidate.id;
        final candidateBounds = _localRadarBoundsFor(candidate, point);
        try {
          // FB Changed (20261226): the active call passes the location
          // runtime. The old call is kept, commented, for history.
          // frames = candidate.adapter == 'nexrad-l2' && site != null
          //     ? await _loadNexradLocalRadarFrames(
          //         candidate,
          //         candidateBounds,
          //         site.id,
          //       )
          //     : await _loadLocalRadarFrames(candidate, candidateBounds);
          frames = candidate.adapter == 'nexrad-l2' && site != null
              ? await _loadNexradLocalRadarFrames(
                  candidate,
                  candidateBounds,
                  site.id,
                  location,
                )
              : await _loadLocalRadarFrames(candidate, candidateBounds);
          chosen = candidate;
          bounds = candidateBounds;
          break;
        } on RateLimited {
          rethrow;
        } catch (error) {
          lastError = error;
          // FB Changed (20261228): the warning now includes the error text, so
          // a bug report shows why the radar source failed (lookup, HTTP code
          // or decode). The old lines are kept, commented, for history.
          // AppLog.instance.warn(
          //   'Local radar ${candidate.id} failed (${error.runtimeType})',
          // );
          // FB Changed (20261228): the warning now starts with the tile name.
          // The old line is kept, commented, for history.
          // AppLog.instance.warn('Local radar ${candidate.id} failed: $error');
          AppLog.instance.warn(
            'Local radar tile: source ${candidate.id} failed: $error',
          );
        }
      }
      if (frames == null || frames.isEmpty || chosen == null) {
        throw lastError ??
            SourceHttpException('No local radar source answered');
      }
      ImageFrame? border;
      if (_isNexradOverlaySource(chosen.id) && _inNwsCoverage(point)) {
        border = location.localRadarBorder;
        if (border == null) {
          try {
            border = await loader.load(
              source: nwsStateBoundarySource(),
              bounds: bounds,
              width: 900,
              height: _radarFrameHeight(bounds),
            );
          } catch (error) {
            // FB Changed (20261228): the warning now starts with the tile name.
            // The old line is kept, commented, for history.
            // AppLog.instance.warn('Local radar state lines failed ($error)');
            AppLog.instance.warn(
              'Local radar tile: state lines failed ($error)',
            );
          }
        }
      }
      if (run != feed.run) {
        return;
      }
      feed.frames = frames;
      location.localRadarBorder = border;
      feed.bounds = chosen.adapter == 'image' ? null : bounds;
      // FB Changed (20261228): remember the chosen source, so the two-minute
      // alert refresh only runs for a NEXRAD map view.
      location.localRadarSourceId = chosen.id;
      // FB Changed (20261228): a fallback RIDGE image has no map box, so drop
      // the NWS alert overlays from an earlier NEXRAD result.
      if (!_isNexradOverlaySource(chosen.id) || !_inNwsCoverage(point)) {
        // FB Changed (20261228): a fallback image has no alert overlays, so
        // the helper drops the frames and the failure times together. The old
        // lines are kept, commented, for history.
        // location.localRadarWarnings = null;
        // location.localRadarHazards = null;
        // FB Changed (20261228): a fallback image has no alert overlays, so
        // drop the alert failure times too.
        // location.localRadarWarningsFailedAt = null;
        // location.localRadarHazardsFailedAt = null;
        _clearLocalRadarAlertOverlays(location);
      }
      feed.message = null;
      location.localRadarLabel = labels[chosen.id] ?? chosen.name;
      final freshness = _freshnessAfterFetch(
        feed.freshness,
        feed.imageHash,
        frames.last,
        chosen.refreshSeconds,
      );
      feed.freshness = freshness.$1;
      feed.imageHash = freshness.$2;
      health.ensure('localRadar', 'Local radar');
      health.markOk('localRadar', message: location.localRadarLabel);
      if (!_disposed) {
        notifyListeners();
      }
      if (_isNexradOverlaySource(chosen.id) && _inNwsCoverage(point)) {
        // FB Changed (20261228): the inline alert block moved to
        // refreshLocalRadarAlertOverlaysFor, so the two-minute timer and the
        // radar poll share the same code. The old blocked lines are kept,
        // commented, for history.
        /*
        // FB Changed (20261228): load the NWS warning and hazard map layers for
        // the local radar box when the overlay setting is on. A failed layer
        // clears that overlay, so an old warning does not stay on the radar.
        if (run == feed.run) {
          ImageFrame? warnings;
          ImageFrame? hazards;
          if (profile.showLocalRadarAlerts) {
            warnings = await _loadLocalRadarAlertOverlay(
              source: nwsAlertWarningsSourceFor(bounds),
              bounds: bounds,
              label: 'alert warnings',
            );
            if (run == feed.run && profile.showLocalRadarAlerts) {
              hazards = await _loadLocalRadarAlertOverlay(
                source: nwsAlertHazardsSourceFor(bounds),
                bounds: bounds,
                label: 'alert hazards',
              );
            }
          }
          if (run == feed.run) {
            location.localRadarWarnings =
                profile.showLocalRadarAlerts ? warnings : null;
            location.localRadarHazards =
                profile.showLocalRadarAlerts ? hazards : null;
            if (!_disposed) {
              notifyListeners();
            }
          }
        }
        */
        await refreshLocalRadarAlertOverlaysFor(location);
        var roads = location.localRadarRoads;
        if (roads == null && !_roadsPausedFor(location)) {
          try {
            roads = await loader.load(
              source: censusRoadsSourceFor(bounds),
              bounds: bounds,
              width: 900,
              height: _radarFrameHeight(bounds),
            );
            location.roadsFailedAt = null;
          } catch (error) {
            location.roadsFailedAt = DateTime.now();
            // FB Changed (20261228): the warning now starts with the tile name.
            // The old line is kept, commented, for history.
            // AppLog.instance.warn('Local radar roads failed ($error)');
            AppLog.instance.warn('Local radar tile: roads failed ($error)');
          }
        }
        if (run == feed.run && roads != null) {
          location.localRadarRoads = roads;
          notifyListeners();
        }
        var counties = location.localRadarCounties;
        if (run == feed.run &&
            counties == null &&
            !_countiesPausedFor(location)) {
          try {
            counties = await loader.load(
              source: censusCountiesSourceFor(bounds),
              bounds: bounds,
              width: 900,
              height: _radarFrameHeight(bounds),
            );
            if (run == feed.run) {
              location.countiesFailedAt = null;
            }
          } catch (error) {
            if (run == feed.run) {
              location.countiesFailedAt = DateTime.now();
            }
            // FB Changed (20261228): the warning now starts with the tile name.
            // The old line is kept, commented, for history.
            // AppLog.instance.warn('Local radar counties failed ($error)');
            AppLog.instance.warn(
              'Local radar tile: counties failed ($error)',
            );
          }
        }
        if (run == feed.run &&
            counties != null &&
            !identical(counties, location.localRadarCounties)) {
          location.localRadarCounties = counties;
          notifyListeners();
        }
      }
    } on RateLimited catch (error) {
      if (run == feed.run) {
        health.ensure('localRadar', 'Local radar');
        final key = lastSourceId == null
            ? 'localRadar'
            : 'localRadar:$lastSourceId';
        _pauseFor(key, error);
      }
    } catch (error) {
      if (run == feed.run) {
        // FB Changed (20261228): the warning now includes the error text, so a
        // bug report shows why the local radar fetch failed. The old line is
        // kept, commented, for history.
        // AppLog.instance.warn('Local radar failed (${error.runtimeType})');
        // FB Changed (20261228): the warning now starts with the tile name.
        // The old line is kept, commented, for history.
        // AppLog.instance.warn('Local radar failed: $error');
        // FB Changed (20261228): the log line and the health message now use
        // masked error text, so a key in a request URL stays out of them. The
        // old line is kept, commented, for history.
        // AppLog.instance.warn('Local radar tile: fetch failed: $error');
        AppLog.instance.warn(
          'Local radar tile: fetch failed: ${_causeText(error)}',
        );
        feed.frames = <ImageFrame>[];
        location.localRadarBorder = null;
        location.localRadarRoads = null;
        location.localRadarCounties = null;
        // FB Changed (20261228): clear the alert overlays with the radar.
        // FB Changed (20261228): the helper drops the frames and the failure
        // times with the failed radar. The old lines are kept, commented, for
        // history.
        // location.localRadarWarnings = null;
        // location.localRadarHazards = null;
        // FB Changed (20261228): also drop the alert failure times with the
        // failed radar.
        // location.localRadarWarningsFailedAt = null;
        // location.localRadarHazardsFailedAt = null;
        _clearLocalRadarAlertOverlays(location);
        // FB Changed (20261228): clear the source id with the failed radar.
        location.localRadarSourceId = null;
        feed.bounds = null;
        location.localRadarLabel = null;
        feed.freshness = feed.freshness.copyWith(fetchFailed: true);
        feed.imageHash = null;
        feed.message = 'Local radar is not available';
        health.ensure('localRadar', 'Local radar');
        // FB Changed (20261228): the health message keeps the masked cause, so
        // the footer Data status dialog shows why the radar failed while the
        // tile keeps its short text. The old line is kept, commented, for
        // history.
        // health.markError('localRadar', feed.message!);
        health.markError(
          'localRadar',
          '${feed.message!}: ${_causeText(error)}',
        );
        if (!_disposed) {
          notifyListeners();
        }
      }
    } finally {
      feed.busy = false;
      // FB Changed (20261228): a layer switch that turned on during this poll
      // asked for an alert reload, but the busy guard skipped it. Load the
      // enabled alert layers now. A queued radar poll loads them itself, so
      // the pending flag stays for that poll to clear.
      if (!feed.pending && location.localRadarAlertsPending) {
        location.localRadarAlertsPending = false;
        unawaited(refreshLocalRadarAlertOverlaysFor(location));
      }
      if (feed.pending) {
        feed.pending = false;
        unawaited(pollLocalRadarFor(location));
      }
    }
  }

  // FB Changed (20261228): drops both alert overlays and both alert failure
  // times of one location in one place, so a radar clear never keeps one
  // without the other. The old repeated clear lines at each call site are
  // kept, commented, for history.
  void _clearLocalRadarAlertOverlays(LocationRuntime location) {
    location.localRadarWarnings = null;
    location.localRadarHazards = null;
    // FB Changed (20261228): drop the box alert area polygons with the layers,
    // so a cleared overlay never keeps tappable areas.
    location.localRadarWarningAreas = <WeatherAlert>[];
    location.localRadarHazardAreas = <WeatherAlert>[];
    location.localRadarWarningsFailedAt = null;
    location.localRadarHazardsFailedAt = null;
  }

  // FB Changed (20261228): refreshes the local radar alert overlays of one
  // location when its alert list gained or dropped an alert id. A new title
  // or text for the same id does not reload. A busy radar poll or alert
  // refresh sets the pending flag, so its end runs one reload. The pause
  // guard stays inside refreshLocalRadarAlertOverlaysFor.
  void _refreshLocalRadarAlertsIfListChanged(
    LocationRuntime location,
    Set<String> previousIds,
  ) {
    if (_disposed) {
      return;
    }
    final currentIds = location.alerts.map((alert) => alert.id).toSet();
    if (previousIds.length == currentIds.length &&
        previousIds.containsAll(currentIds)) {
      return;
    }
    if (location.localRadarFeed.busy || location.localRadarAlertsBusy) {
      location.localRadarAlertsPending = true;
      return;
    }
    unawaited(refreshLocalRadarAlertOverlaysFor(location));
  }

  // FB Changed (20261228): loads one NWS alert overlay image for a local radar
  // box. It now returns the frame with a failed or paused flag, so the tile
  // can show a status note. The old function header and old null returns are
  // kept, commented, for history.
  // Future<ImageFrame?> _loadLocalRadarAlertOverlay({
  // FB Changed (20261228): a failure is logged and returns a failed result, so
  // the radar still shows and the note can say the layer failed.
  // FB Changed (20261228): the load now takes the layer flag, so it also asks
  // the alert area service for the polygons of that layer across the radar
  // box. The old signature is kept, commented, for history.
  // Future<_AlertOverlayLoad> _loadLocalRadarAlertOverlay({
  //   required SourceSpec source,
  //   required LatLngBounds bounds,
  //   required String label,
  // }) async {
  // FB Changed (20261228): the load also takes the location alert snapshot, so
  // the zone based alerts of this layer can resolve their affected zones to
  // area shapes. The old signature is kept, commented, for history.
  // Future<_AlertOverlayLoad> _loadLocalRadarAlertOverlay({
  //   required SourceSpec source,
  //   required LatLngBounds bounds,
  //   required String label,
  //   required bool shortFuse,
  // }) async {
  Future<_AlertOverlayLoad> _loadLocalRadarAlertOverlay({
    required SourceSpec source,
    required LatLngBounds bounds,
    required String label,
    required bool shortFuse,
    required List<WeatherAlert> zoneAlerts,
  }) async {
    final loader = _images;
    if (loader == null) {
      // FB Changed (20261228): old line kept, commented, for history.
      // return null;
      return const _AlertOverlayLoad();
    }
    // FB Changed (20261228): a layer that asked us to slow down waits for its
    // own pause, while the radar and the other layer keep working.
    if (_isPaused('localRadar:${source.id}')) {
      // FB Changed (20261228): old line kept, commented, for history.
      // return null;
      // FB Changed (20261230): a paused layer now carries its cause and retry
      // time for Data status. The old return line is kept, commented, for
      // history.
      // return const _AlertOverlayLoad(paused: true);
      return _AlertOverlayLoad(
        paused: true,
        cause: 'Rate limited',
        retryAt: _pauseUntil['localRadar:${source.id}'],
      );
    }
    try {
      // FB Changed (20261228): old return lines kept, commented, for history.
      // return await loader.load(
      //   source: source,
      //   bounds: bounds,
      //   width: 900,
      //   height: _radarFrameHeight(bounds),
      // );
      // FB Changed (20261228): the frame and the box alert areas load as one
      // layer result. An area failure or rate limit below drops the frame too,
      // so a failed, paused or loading layer keeps no stale tappable areas.
      // The old return lines are kept, commented, for history.
      // return _AlertOverlayLoad(
      //   frame: await loader.load(
      //     source: source,
      //     bounds: bounds,
      //     width: 900,
      //     height: _radarFrameHeight(bounds),
      //   ),
      // );
      final frame = await loader.load(
        source: source,
        bounds: bounds,
        width: 900,
        height: _radarFrameHeight(bounds),
      );
      // FB Changed (20261228): without an area client (before startup or in an
      // old test) the layer keeps its image and has no box areas, so the tap
      // falls back to the location alert list.
      // FB Changed (20261228): the box areas now start a growable list, so the
      // zone resolved alerts can join the same layer result. The old const
      // list line is kept, commented, for history.
      // var areas = const <WeatherAlert>[];
      final areas = <WeatherAlert>[];
      final areasClient = _alertAreasClient;
      if (areasClient != null) {
        areas.addAll(
          await areasClient.fetchAreas(bounds, shortFuse: shortFuse),
        );
      }
      // FB Changed (20261228): a zone based location alert has no polygon of
      // its own. Resolve its affected zones to area shapes for this layer, so
      // the alert is tappable where its zones are drawn. The shapes ride in
      // the same layer result, so a failed, paused, off or cancelled layer
      // never keeps stale zone areas. The old code had no zone resolution.
      final zonesClient = _zonesClient;
      if (zonesClient != null && zoneAlerts.isNotEmpty) {
        final areaIds = areas.map((alert) => alert.id).toSet();
        // FB Changed (20261228): one layer rule decides which zone alerts this
        // layer can draw, so the collect pass and the shape pass cannot drift.
        // An alert with its own polygon or with a shown box polygon is skipped.
        // The warnings layer draws the short fuse warnings and Snow Squall
        // warnings, while the hazards layer draws every watch, warning and
        // advisory. The layer guard stays: an alert is resolved for a layer
        // only when that layer can draw it.
        bool canResolve(WeatherAlert alert) {
          if (alert.areas.isNotEmpty || alert.zones.isEmpty) {
            return false;
          }
          if (areaIds.contains(alert.id)) {
            return false;
          }
          // FB Changed (20261228): the old guard line is kept, commented, for
          // history.
          // return !shortFuse || alertIsShortFuseWarning(alert);
          return !shortFuse || alertIsNwsWarningsLayerEvent(alert);
        }

        final zoneKeys = <String>{};
        for (final alert in zoneAlerts) {
          if (canResolve(alert)) {
            zoneKeys.addAll(alert.zones);
          }
        }
        if (zoneKeys.isNotEmpty) {
          // FB Changed (20261228): the zone client logs and skips a bad zone
          // and throws only a rate limit, so the call needs no extra catch. A
          // rate limit reaches the layer RateLimited catch below and pauses
          // this layer through the same layer pause key as the overlay and the
          // box areas. Any unexpected error reaches the layer catch below and
          // marks the layer failed. The old inner try and catch lines were new
          // in this change and are replaced.
          final resolved = await zonesClient.resolveZones(zoneKeys);
          for (final alert in zoneAlerts) {
            if (!canResolve(alert)) {
              continue;
            }
            final shapes = <WeatherAlertArea>[
              for (final zone in alert.zones) ...?resolved[zone],
            ];
            if (shapes.isEmpty) {
              continue;
            }
            // FB Changed (20261228): the copy with the resolved zone shapes
            // now comes from WeatherAlert.withAreas, so the alert copy lives
            // in one place. The old helper call line was new in this change
            // and is replaced.
            areas.add(alert.withAreas(shapes));
          }
        }
      }
      return _AlertOverlayLoad(frame: frame, areas: areas);
    } on RateLimited catch (error) {
      // FB Changed (20261228): honor the retry time when an alert layer
      // answers 429, instead of trying again on every radar poll.
      _pauseFor('localRadar:${source.id}', error);
      // FB Changed (20261228): old line kept, commented, for history.
      // return null;
      // FB Changed (20261230): a paused layer now carries its cause and retry
      // time for Data status. The old return line is kept, commented, for
      // history.
      // return const _AlertOverlayLoad(paused: true);
      return _AlertOverlayLoad(
        paused: true,
        cause: error.message,
        retryAt: error.retryAt,
      );
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('Local radar $label failed ($error)');
      AppLog.instance.warn('Local radar tile: $label fetch failed ($error)');
      // FB Changed (20261228): old line kept, commented, for history.
      // return null;
      // FB Changed (20261230): a failed layer now carries its masked cause for
      // Data status. The old return line is kept, commented, for history.
      // return const _AlertOverlayLoad(failed: true);
      return _AlertOverlayLoad(failed: true, cause: _causeText(error));
    }
  }

  // FB Changed (20261228): refreshes the NWS alert overlays for every visible
  // local radar tile that shows a NEXRAD map view. It never reloads the radar
  // frames. The two-minute timer calls this while the setting is on.
  Future<void> pollLocalRadarAlertOverlays() async {
    final current = layout;
    // FB Changed (20261228): the image loader check moved into
    // refreshLocalRadarAlertOverlaysFor, so it is not checked twice. The old
    // guard lines are kept, commented, for history.
    // if (current == null ||
    //     _disposed ||
    //     _images == null ||
    //     !profile.showLocalRadarAlerts) {
    //   return;
    // }
    // if (current.pages.isEmpty) {
    //   return;
    // }
    if (current == null ||
        current.pages.isEmpty ||
        _disposed ||
        !profile.showLocalRadarAlerts) {
      return;
    }
    // FB Changed (20261228): with both alert layer switches off there is no
    // layer to load, so the timer and the layer switch skip the refresh.
    if (!profile.showLocalRadarAlertWarnings &&
        !profile.showLocalRadarAlertHazards) {
      return;
    }
    final seen = <String>{};
    final tasks = <Future<void>>[];
    // FB Changed (20261228): only the dashboard page on screen counts as
    // visible. The old loop over every page is kept, commented, for history.
    // for (final page in current.pages) {
    final pageIndex = visibleLayoutPage.clamp(
      0,
      current.pages.length - 1,
    ).toInt();
    final page = current.pages[pageIndex];
    // FB Changed (20261228): the for loop already handles an empty tile list,
    // so the wrapper is not needed. The old wrapper lines are kept,
    // commented, for history.
    // if (page.tiles.isNotEmpty) {
    for (final tile in page.tiles) {
      if (tile.type != 'localRadar') {
        continue;
      }
      final location = locationRuntimeForTile(tile);
      if (!seen.add(location.key.id)) {
        continue;
      }
      final feed = location.localRadarFeed;
      if (feed.busy || location.localRadarAlertsBusy) {
        continue;
      }
      // FB Changed (20261228): the frame, bounds, source, coverage and pause
      // checks live only in refreshLocalRadarAlertOverlaysFor now, so the
      // timer and the radar poll share one copy. The old lines are kept,
      // commented, for history.
      // if (feed.frames.isEmpty || feed.bounds == null) {
      //   continue;
      // }
      // final sourceId = location.localRadarSourceId;
      // final point = location.point;
      // if (sourceId == null ||
      //     !_isNexradOverlaySource(sourceId) ||
      //     point == null ||
      //     !_inNwsCoverage(point) ||
      //     _isPaused('localRadar')) {
      //   continue;
      // }
      tasks.add(refreshLocalRadarAlertOverlaysFor(location));
    }
    // FB Changed (20261228): the old closing brace of the removed wrapper is
    // kept, commented, for history.
    // }
    // FB Changed (20261228): awaiting an empty task list is harmless, so the
    // early return is not needed. The old lines are kept, commented, for
    // history.
    // if (tasks.isEmpty) {
    //   return;
    // }
    try {
      await Future.wait(tasks);
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('Local radar alert refresh failed ($error)');
      AppLog.instance.warn(
        'Local radar tile: alert refresh failed ($error)',
      );
    }
  }

  // FB Changed (20261228): adds the two-minute alert overlay timer. The timer
  // list cancels it on dispose and on a timer restart.
  void _addLocalRadarAlertOverlayTimer() {
    _timers.add(
      Timer.periodic(localRadarAlertsRefreshInterval, (_) {
        unawaited(pollLocalRadarAlertOverlays());
      }),
    );
  }

  // FB Changed (20261228): lets a widget test start only the alert overlay
  // timer with the fake test clock.
  @visibleForTesting
  void startLocalRadarAlertTimerForTest() {
    _addLocalRadarAlertOverlayTimer();
  }

  // FB Changed (20261228): loads both NWS alert overlays for one local radar
  // location and stores them. The radar poll and the two-minute timer both call
  // this. Run counters drop a late reply when the radar changes or a newer
  // refresh starts. A failed layer clears only its own overlay.
  Future<void> refreshLocalRadarAlertOverlaysFor(
    LocationRuntime location,
  ) async {
    if (_disposed) {
      return;
    }
    // FB Changed (20261228): updateProfile clears the stored overlays when the
    // setting turns off, so this only returns. The old clearing block is kept,
    // commented, for history.
    // if (!profile.showLocalRadarAlerts) {
    //   // FB Changed (20261228): turning the setting off drops stored overlays.
    //   if (location.localRadarWarnings != null ||
    //       location.localRadarHazards != null) {
    //     location.localRadarWarnings = null;
    //     location.localRadarHazards = null;
    //     notifyListeners();
    //   }
    //   return;
    // }
    if (!profile.showLocalRadarAlerts) {
      // FB Changed (20261230): the Data status row now says the alert layers
      // are off with the local radar alert setting. These lines are new.
      health.ensure('localRadarAlerts', 'Local radar alerts');
      health.markDisabled('localRadarAlerts', 'Local radar alerts are off');
      return;
    }
    // FB Changed (20261228): load only the alert layers whose switch is on.
    // With both layer switches off there is nothing to load.
    final wantWarnings = profile.showLocalRadarAlertWarnings;
    final wantHazards = profile.showLocalRadarAlertHazards;
    if (!wantWarnings && !wantHazards) {
      // FB Changed (20261230): both alert layer switches off shows as off in
      // Data status. These lines are new.
      health.ensure('localRadarAlerts', 'Local radar alerts');
      health.markDisabled(
        'localRadarAlerts',
        'Both alert layer switches are off',
      );
      return;
    }
    if (_images == null) {
      return;
    }
    final feed = location.localRadarFeed;
    final point = location.point;
    final bounds = feed.bounds;
    final sourceId = location.localRadarSourceId;
    // FB Changed (20261228): the guard now also honors the real radar source
    // pause key `localRadar:<sourceId>`, which the radar poller sets on a 429.
    // The legacy `localRadar` key stays. The old guard is kept, commented, for
    // history.
    // if (feed.frames.isEmpty ||
    //     bounds == null ||
    //     point == null ||
    //     sourceId == null ||
    //     !_isNexradOverlaySource(sourceId) ||
    //     !_inNwsCoverage(point) ||
    //     _isPaused('localRadar')) {
    //   return;
    // }
    if (feed.frames.isEmpty ||
        bounds == null ||
        point == null ||
        sourceId == null ||
        !_isNexradOverlaySource(sourceId) ||
        !_inNwsCoverage(point) ||
        _isPaused('localRadar') ||
        _isPaused('localRadar:$sourceId')) {
      return;
    }
    // FB Changed (20261228): a refresh that starts clears a pending reload, so
    // the end of a busy radar poll does not load the same layers again.
    location.localRadarAlertsPending = false;
    final radarRun = feed.run;
    final alertsRun = ++location.localRadarAlertsRun;
    location.localRadarAlertsBusy = true;
    // FB Changed (20261228): one stale check for both layers, so the same four
    // conditions are not repeated. The old check lines are kept, commented,
    // for history.
    // if (_disposed ||
    //     location.localRadarAlertsRun != alertsRun ||
    //     feed.run != radarRun ||
    //     !profile.showLocalRadarAlerts) {
    //   return;
    // }
    bool isStale() =>
        _disposed ||
        location.localRadarAlertsRun != alertsRun ||
        feed.run != radarRun ||
        !profile.showLocalRadarAlerts;
    // FB Changed (20261228): a snapshot of the location alert list for the zone
    // resolution, so a list change during the await cannot change what this
    // refresh resolves. The old code had no zone resolution.
    final zoneAlerts = List<WeatherAlert>.of(location.alerts);
    try {
      // FB Changed (20261228): the old block loaded both alert layers on every
      // refresh and stored both results. It now loads only the layers whose
      // switch is on, so an off layer stays null and any old stored layer is
      // cleared. The old block is kept, commented, for history.
      /*
      final warnings = await _loadLocalRadarAlertOverlay(
        source: nwsAlertWarningsSourceFor(bounds),
        bounds: bounds,
        label: 'alert warnings',
      );
      if (isStale()) {
        return;
      }
      final hazards = await _loadLocalRadarAlertOverlay(
        source: nwsAlertHazardsSourceFor(bounds),
        bounds: bounds,
        label: 'alert hazards',
      );
      // FB Changed (20261228): the second check uses isStale too. The old
      // check lines are kept, commented, for history.
      // if (_disposed ||
      //     location.localRadarAlertsRun != alertsRun ||
      //     feed.run != radarRun ||
      //     !profile.showLocalRadarAlerts) {
      //   return;
      // }
      if (isStale()) {
        return;
      }
      location.localRadarWarnings = warnings;
      location.localRadarHazards = hazards;
      notifyListeners();
      */
      // FB Changed (20261228): each layer load now also says whether it failed
      // or is paused, so the tile can show a status note. The old lines are
      // kept, commented, for history.
      /*
      ImageFrame? warnings;
      ImageFrame? hazards;
      if (wantWarnings) {
        warnings = await _loadLocalRadarAlertOverlay(
          source: nwsAlertWarningsSourceFor(bounds),
          bounds: bounds,
          label: 'alert warnings',
        );
        if (isStale()) {
          return;
        }
      }
      if (wantHazards) {
        hazards = await _loadLocalRadarAlertOverlay(
          source: nwsAlertHazardsSourceFor(bounds),
          bounds: bounds,
          label: 'alert hazards',
        );
        if (isStale()) {
          return;
        }
      }
      location.localRadarWarnings = warnings;
      location.localRadarHazards = hazards;
      notifyListeners();
      */
      ImageFrame? warnings;
      ImageFrame? hazards;
      // FB Changed (20261228): the box alert areas are held in locals too, so
      // the frames, the areas and the failure times are written together after
      // the last stale check. The old lines kept no area lists.
      List<WeatherAlert> warningAreas = const <WeatherAlert>[];
      List<WeatherAlert> hazardAreas = const <WeatherAlert>[];
      // FB Changed (20261228): the failure times are held in locals too, so the
      // frames and their failure times are written together after the last
      // stale check. The old lines wrote each failure time to the runtime
      // during its own load and are kept, commented, for history.
      // if (warningLoad.failed || warningLoad.paused) {
      //   location.localRadarWarningsFailedAt = DateTime.now().toUtc();
      // } else if (warningLoad.frame != null) {
      //   location.localRadarWarningsFailedAt = null;
      // }
      DateTime? warningsFailedAt;
      DateTime? hazardsFailedAt;
      // FB Changed (20261230): keep the pause flag, cause and retry time of
      // each layer for the Local radar alerts Data status row. These lines are
      // new.
      var warningsPaused = false;
      String? warningsCause;
      DateTime? warningsRetryAt;
      var hazardsPaused = false;
      String? hazardsCause;
      DateTime? hazardsRetryAt;
      if (wantWarnings) {
        // FB Changed (20261228): the warning layer load also fetches the box
        // warning areas. The old call lines are kept, commented, for history.
        // final warningLoad = await _loadLocalRadarAlertOverlay(
        //   source: nwsAlertWarningsSourceFor(bounds),
        //   bounds: bounds,
        //   label: 'alert warnings',
        // );
        // FB Changed (20261228): the warning layer load also resolves the
        // affected zones of the zone based warning alerts. The old call lines
        // are kept, commented, for history.
        // final warningLoad = await _loadLocalRadarAlertOverlay(
        //   source: nwsAlertWarningsSourceFor(bounds),
        //   bounds: bounds,
        //   label: 'alert warnings',
        //   shortFuse: true,
        // );
        final warningLoad = await _loadLocalRadarAlertOverlay(
          source: nwsAlertWarningsSourceFor(bounds),
          bounds: bounds,
          label: 'alert warnings',
          shortFuse: true,
          zoneAlerts: zoneAlerts,
        );
        if (isStale()) {
          return;
        }
        warnings = warningLoad.frame;
        // FB Changed (20261228): the box warning areas load and clear with the
        // warning frame.
        warningAreas = warningLoad.areas;
        // FB Changed (20261228): a failed or paused load marks the layer, and a
        // good frame leaves the mark null until the write below.
        if (warningLoad.failed || warningLoad.paused) {
          warningsFailedAt = DateTime.now().toUtc();
        }
        // FB Changed (20261230): keep the warning layer pause and cause. These
        // lines are new.
        warningsPaused = warningLoad.paused;
        warningsCause = warningLoad.cause;
        warningsRetryAt = warningLoad.retryAt;
      }
      if (wantHazards) {
        // FB Changed (20261228): the hazards layer load also fetches the box
        // hazard areas. The old call lines are kept, commented, for history.
        // final hazardLoad = await _loadLocalRadarAlertOverlay(
        //   source: nwsAlertHazardsSourceFor(bounds),
        //   bounds: bounds,
        //   label: 'alert hazards',
        // );
        // FB Changed (20261228): the hazards layer load also resolves the
        // affected zones of the zone based hazard alerts. The old call lines
        // are kept, commented, for history.
        // final hazardLoad = await _loadLocalRadarAlertOverlay(
        //   source: nwsAlertHazardsSourceFor(bounds),
        //   bounds: bounds,
        //   label: 'alert hazards',
        //   shortFuse: false,
        // );
        final hazardLoad = await _loadLocalRadarAlertOverlay(
          source: nwsAlertHazardsSourceFor(bounds),
          bounds: bounds,
          label: 'alert hazards',
          shortFuse: false,
          zoneAlerts: zoneAlerts,
        );
        if (isStale()) {
          return;
        }
        hazards = hazardLoad.frame;
        // FB Changed (20261228): the box hazard areas load and clear with the
        // hazard frame.
        hazardAreas = hazardLoad.areas;
        // FB Changed (20261228): same failure mark for the hazards layer.
        if (hazardLoad.failed || hazardLoad.paused) {
          hazardsFailedAt = DateTime.now().toUtc();
        }
        // FB Changed (20261230): keep the hazard layer pause and cause. These
        // lines are new.
        hazardsPaused = hazardLoad.paused;
        hazardsCause = hazardLoad.cause;
        hazardsRetryAt = hazardLoad.retryAt;
      }
      // FB Changed (20261228): a stale return above skips every write, so a
      // cancelled refresh never leaves a failure time beside an old frame.
      // The old assignment lines are kept, commented, for history.
      // location.localRadarWarnings = warnings;
      // location.localRadarHazards = hazards;
      location.localRadarWarnings = warnings;
      location.localRadarHazards = hazards;
      // FB Changed (20261228): the box area polygons are written with the
      // frames and failure times, so a failed, paused, off or cancelled layer
      // never keeps stale tappable areas. The old lines kept no area lists.
      location.localRadarWarningAreas = warningAreas;
      location.localRadarHazardAreas = hazardAreas;
      location.localRadarWarningsFailedAt = warningsFailedAt;
      location.localRadarHazardsFailedAt = hazardsFailedAt;
      notifyListeners();
      // FB Changed (20261230): report the alert layer state to Data status. This
      // line is new.
      _reportLocalRadarAlertHealth(
        wantWarnings: wantWarnings,
        wantHazards: wantHazards,
        warningsFailed: warningsFailedAt != null,
        warningsPaused: warningsPaused,
        warningsCause: warningsCause,
        warningsRetryAt: warningsRetryAt,
        hazardsFailed: hazardsFailedAt != null,
        hazardsPaused: hazardsPaused,
        hazardsCause: hazardsCause,
        hazardsRetryAt: hazardsRetryAt,
      );
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('Local radar alert refresh failed ($error)');
      AppLog.instance.warn(
        'Local radar tile: alert refresh failed ($error)',
      );
    } finally {
      if (location.localRadarAlertsRun == alertsRun) {
        location.localRadarAlertsBusy = false;
        // FB Changed (20261228): an alert list change during this refresh set
        // the pending flag. Load the enabled layers once more now, unless a
        // radar poll is busy; that poll clears the flag and loads them at its
        // end.
        if (!location.localRadarFeed.busy &&
            location.localRadarAlertsPending) {
          location.localRadarAlertsPending = false;
          unawaited(refreshLocalRadarAlertOverlaysFor(location));
        }
      }
    }
  }

  // FB Changed (20261230): writes the Local radar alerts row from the alert
  // layer results: paused with its pause end, failed with its cause, or OK.
  // This method is new.
  void _reportLocalRadarAlertHealth({
    required bool wantWarnings,
    required bool wantHazards,
    required bool warningsFailed,
    required bool warningsPaused,
    required String? warningsCause,
    required DateTime? warningsRetryAt,
    required bool hazardsFailed,
    required bool hazardsPaused,
    required String? hazardsCause,
    required DateTime? hazardsRetryAt,
  }) {
    try {
      health.ensure('localRadarAlerts', 'Local radar alerts');
      final paused = <String>[
        if (warningsPaused) 'Warning areas',
        if (hazardsPaused) 'Watch and advisory areas',
      ];
      if (paused.isNotEmpty) {
        final scope = paused.length == 2 ? 'Alert areas' : paused.first;
        final cause = warningsPaused ? warningsCause : hazardsCause;
        final clean = cause?.trim() ?? '';
        final message = clean.isEmpty
            ? '$scope paused'
            : '$scope paused: $clean';
        DateTime? retryAt = warningsPaused ? warningsRetryAt : null;
        if (hazardsPaused && hazardsRetryAt != null) {
          if (retryAt == null || hazardsRetryAt.isBefore(retryAt)) {
            retryAt = hazardsRetryAt;
          }
        }
        health.markError('localRadarAlerts', message);
        if (retryAt != null) {
          health.notePause('localRadarAlerts', retryAt);
        }
        return;
      }
      final failed = <String>[
        if (warningsFailed) 'Warning areas',
        if (hazardsFailed) 'Watch and advisory areas',
      ];
      if (failed.isNotEmpty) {
        final scope = failed.length == 2 ? 'Alert areas' : failed.first;
        final causes = <String>[
          if (warningsFailed && (warningsCause?.trim().isNotEmpty ?? false))
            'warnings: ${warningsCause!.trim()}',
          if (hazardsFailed && (hazardsCause?.trim().isNotEmpty ?? false))
            'watches and advisories: ${hazardsCause!.trim()}',
        ];
        final message = causes.isEmpty
            ? '$scope failed to load'
            : '$scope failed to load (${causes.join('; ')})';
        health.markError('localRadarAlerts', message);
        return;
      }
      final layers = <String>[
        if (wantWarnings) 'warnings',
        if (wantHazards) 'watches and advisories',
      ];
      health.markOk(
        'localRadarAlerts',
        message: '${layers.join(' and ')} current',
      );
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: alert health update failed ($error)',
      );
    }
  }

  // FB Changed (20261228): the retry time of a paused alert overlay layer, or
  // null when that layer is not paused or its pause has ended. The pause key
  // is shared by all locations, like the layer itself. This reads the pause
  // map without removing an ended entry, so the tile can call it during a
  // build. The old lines called _isPaused, which removed ended entries during
  // a build, and are kept, commented, for history.
  // DateTime? _alertLayerRetryAt(String sourceId) {
  //   final key = 'localRadar:$sourceId';
  //   if (!_isPaused(key)) {
  //     return null;
  //   }
  //   return _pauseUntil[key];
  // }
  DateTime? _alertLayerRetryAt(String sourceId) {
    final until = _pauseUntil['localRadar:$sourceId'];
    if (until == null || !DateTime.now().toUtc().isBefore(until)) {
      return null;
    }
    return until;
  }

  // FB Changed (20261228): the start of an alert status note. When both
  // layers have the problem, the note speaks about all alert areas. When only
  // one layer has the problem, the note names that layer, so a current layer
  // is not reported as failed, old or paused.
  String _alertNoteScope(bool warningsHit, bool hazardsHit) {
    if (warningsHit && hazardsHit) {
      return 'Alert areas';
    }
    if (warningsHit) {
      return 'Warning areas';
    }
    if (hazardsHit) {
      return 'Watch and advisory areas';
    }
    return 'Alert areas';
  }

  // FB Changed (20261228): the status note for the alert areas on a local
  // radar tile and its large view. It returns null when alert overlays are
  // off, no alert layer is on, the tile is not a NWS map view, or every
  // enabled layer is current. A paused layer wins over a failed load, and a
  // failed load wins over an old image. A layer that has not loaded yet shows
  // no note. The tile and the large view show the returned text. The old
  // note text always said "Alert areas"; the old lines are kept, commented,
  // for history.
  String? localRadarAlertStatusNote(LocationRuntime? location) {
    try {
      final currentProfile = profile;
      if (location == null || !currentProfile.showLocalRadarAlerts) {
        return null;
      }
      final point = location.point;
      final sourceId = location.localRadarSourceId;
      if (point == null ||
          sourceId == null ||
          !_isNexradOverlaySource(sourceId) ||
          !_inNwsCoverage(point)) {
        return null;
      }
      final wantWarnings = currentProfile.showLocalRadarAlertWarnings;
      final wantHazards = currentProfile.showLocalRadarAlertHazards;
      if (!wantWarnings && !wantHazards) {
        return null;
      }
      // FB Changed (20261228): an enabled paused layer shows the pause note
      // with the first retry time of the paused layers.
      final warningRetry = wantWarnings
          ? _alertLayerRetryAt('nws_alert_warnings')
          : null;
      final hazardRetry = wantHazards
          ? _alertLayerRetryAt('nws_alert_hazards')
          : null;
      if (warningRetry != null || hazardRetry != null) {
        // FB Changed (20261228): the retry list holds only the paused layers
        // and sorts them, so the earliest retry is first without a null
        // assertion. The old lines are kept, commented, for history.
        // var retry = warningRetry ?? hazardRetry!;
        // if (warningRetry != null &&
        //     hazardRetry != null &&
        //     hazardRetry.isBefore(warningRetry)) {
        //   retry = hazardRetry;
        // }
        final retries = <DateTime>[
          if (warningRetry != null) warningRetry,
          if (hazardRetry != null) hazardRetry,
        ];
        retries.sort();
        final retry = retries.first;
        // FB Changed (20261228): old return lines are kept, commented, for
        // history.
        // return 'Alert areas paused · retry '
        //     '${clock(retry.toLocal(), hour12: currentProfile.hour12)}';
        final scope = _alertNoteScope(
          warningRetry != null,
          hazardRetry != null,
        );
        return '$scope paused · retry '
            '${clock(retry.toLocal(), hour12: currentProfile.hour12)}';
      }
      // FB Changed (20261228): an enabled layer whose last load failed shows
      // the failed note. The old check and return lines are kept, commented,
      // for history.
      // if ((wantWarnings && location.localRadarWarningsFailedAt != null) ||
      //     (wantHazards && location.localRadarHazardsFailedAt != null)) {
      //   return 'Alert areas failed to load';
      // }
      final warningsFailed =
          wantWarnings && location.localRadarWarningsFailedAt != null;
      final hazardsFailed =
          wantHazards && location.localRadarHazardsFailedAt != null;
      if (warningsFailed || hazardsFailed) {
        return '${_alertNoteScope(warningsFailed, hazardsFailed)} '
            '$localRadarAlertFailedSuffix';
      }
      // FB Changed (20261228): an enabled layer whose frame is older than
      // localRadarAlertStaleAfter shows the old note with the age of the
      // oldest layer.
      final now = DateTime.now().toUtc();
      final oldTimes = <DateTime>[];
      final warningsFrame = location.localRadarWarnings;
      final warningsOld =
          wantWarnings &&
          warningsFrame != null &&
          now.difference(warningsFrame.time.toUtc()) >
              localRadarAlertStaleAfter;
      if (warningsOld) {
        // FB Changed (20261228): the analyzer proved warningsFrame is not null
        // here, so the old line with '!' is kept, commented, for history.
        // oldTimes.add(warningsFrame!.time.toUtc());
        oldTimes.add(warningsFrame.time.toUtc());
      }
      final hazardsFrame = location.localRadarHazards;
      final hazardsOld =
          wantHazards &&
          hazardsFrame != null &&
          now.difference(hazardsFrame.time.toUtc()) >
              localRadarAlertStaleAfter;
      if (hazardsOld) {
        // FB Changed (20261228): the analyzer proved hazardsFrame is not null
        // here, so the old line with '!' is kept, commented, for history.
        // oldTimes.add(hazardsFrame!.time.toUtc());
        oldTimes.add(hazardsFrame.time.toUtc());
      }
      if (oldTimes.isEmpty) {
        return null;
      }
      oldTimes.sort();
      // FB Changed (20261228): old return line kept, commented, for history.
      // return 'Alert areas old · ${age(oldTimes.first)}';
      return '${_alertNoteScope(warningsOld, hazardsOld)} old · '
          '${age(oldTimes.first)}';
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('Local radar alert status note failed ($error)');
      AppLog.instance.warn(
        'Local radar tile: alert status note failed ($error)',
      );
      return null;
    }
  }

  // FB Changed (20261228): the alert whose area covers a tap on the local
  // radar map, or null when no shown alert area is there. A layer can be
  // tapped only when the alert overlay setting is on, the tile is a NWS map
  // view, that layer's switch is on and its overlay image is loaded. A layer
  // that failed, is paused or is still loading has no image, so its guard
  // stays. When areas overlap, the most serious kind wins, then the newest
  // alert. The lookup reads loaded state only and starts no load, so the
  // pause, busy and layer guards of the refresh stay as they are.
  // FB Changed (20261228): one key for duplicate radar box alerts. An official
  // NWS alert URL and its urn id name the same alert, so both use the urn id
  // as the key. Every other id keeps its own text. This helper is new.
  String _localRadarAlertKey(WeatherAlert alert) {
    final id = alert.id.trim();
    if (id.isEmpty) {
      return alert.id;
    }
    try {
      return nwsAlertId(id) ?? id;
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: alert id key failed ($error)',
      );
      return id;
    }
  }

  // FB Changed (20261228): every alert shown by the local radar alert badge
  // and its list: the location alerts plus the box area alerts of the shown
  // and loaded overlay layers, with one alert per id. A location alert wins
  // over a box copy of the same id, because it carries the full warning text;
  // a saved full alert record wins over a box copy too. The list is sorted
  // newest first. This helper is new.
  // FB Changed (20261230): the badge and list now use the shared alert lookup
  // too, so badge, list, map and tap work on one active alert list with the
  // same layer and dedupe rules. Ended alerts are dropped here at once. The
  // old method body is kept, commented, for history.
  /*
  // FB Changed (20261228): every alert shown by the local radar alert badge
  // and its list: the location alerts plus the box area alerts of the shown
  // and loaded overlay layers, with one alert per id. A location alert wins
  // over a box copy of the same id, because it carries the full warning text;
  // a saved full alert record wins over a box copy too. The list is sorted
  // newest first. This helper is new.
  List<WeatherAlert> localRadarAlertsInBox(LocationRuntime? location) {
    try {
      if (location == null || !profile.showLocalRadarAlerts) {
        return const <WeatherAlert>[];
      }
      final currentProfile = profile;
      final candidatesById = <String, WeatherAlert>{};
      for (final alert in location.alerts) {
        // FB Changed (20261228): the duplicate key now treats an official URL
        // and a urn id as the same alert. The old line is kept, commented, for
        // history.
        // candidatesById[alert.id] = alert;
        candidatesById[_localRadarAlertKey(alert)] = alert;
      }
      final showWarnings =
          currentProfile.showLocalRadarAlertWarnings &&
          location.localRadarWarnings != null;
      final showHazards =
          currentProfile.showLocalRadarAlertHazards &&
          location.localRadarHazards != null;
      final boxAlerts = <WeatherAlert>[
        if (showHazards) ...location.localRadarHazardAreas,
        if (showWarnings) ...location.localRadarWarningAreas,
      ];
      for (final alert in boxAlerts) {
        // FB Changed (20261228): the duplicate key now treats an official URL
        // and a urn id as the same alert. The old lines are kept, commented,
        // for history.
        // candidatesById.putIfAbsent(
        //   alert.id,
        //   () => _localRadarAlertWithDetails(alert),
        // );
        candidatesById.putIfAbsent(
          _localRadarAlertKey(alert),
          () => _localRadarAlertWithDetails(alert),
        );
      }
      return sortedAlertsNewestFirst(candidatesById.values);
    } catch (error) {
      AppLog.instance.warn('Local radar tile: alert box list failed ($error)');
      return sortedAlertsNewestFirst(
        location?.alerts ?? const <WeatherAlert>[],
      );
    }
  }
  */
  List<WeatherAlert> localRadarAlertsInBox(LocationRuntime? location) {
    try {
      final lookup = _localRadarAlertLookup(location);
      if (lookup != null) {
        return lookup.sorted;
      }
      return const <WeatherAlert>[];
    } catch (error) {
      AppLog.instance.warn('Local radar tile: alert box list failed ($error)');
      return const <WeatherAlert>[];
    }
  }

  // FB Changed (20261230): the point count and the radar view count for the
  // badge and list, from the shared lookup. This method is new.
  ({int atPoint, int inView}) localRadarAlertScopeCounts(
    LocationRuntime? location,
  ) {
    try {
      final lookup = _localRadarAlertLookup(location);
      if (lookup == null) {
        return (atPoint: 0, inView: 0);
      }
      return (
        atPoint: lookup.pointAlerts.length,
        inView: lookup.sorted.length,
      );
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: alert scope counts failed ($error)',
      );
      return (atPoint: 0, inView: 0);
    }
  }

  // FB Changed (20261230): the active point alerts in the shared list, so the
  // list can label each row as at the point or in the radar view. This method
  // is new.
  List<WeatherAlert> localRadarAlertsAtPoint(LocationRuntime? location) {
    try {
      return _localRadarAlertLookup(location)?.pointAlerts ??
          const <WeatherAlert>[];
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: point alert list failed ($error)',
      );
      return const <WeatherAlert>[];
    }
  }

  // FB Changed (20261230): one active alert from the shared lookup by id, so
  // an open tap dialog follows the same list as the badge, list and map. This
  // method is new.
  WeatherAlert? localRadarAlertById(LocationRuntime? location, String id) {
    try {
      final lookup = _localRadarAlertLookup(location);
      if (lookup == null || id.trim().isEmpty) {
        return null;
      }
      final key = _localRadarAlertKeyForId(id);
      for (final alert in lookup.sorted) {
        if (_localRadarAlertKey(alert) == key) {
          return alert;
        }
      }
      return null;
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: alert by id lookup failed ($error)',
      );
      return null;
    }
  }

  // FB Changed (20261230): the nearest distance in miles from the set point to
  // an alert area, or null when the alert has no area. The alert list shows it
  // so the owner can judge distance from the point. This method is new.
  int? localRadarAlertNearestMiles(
    LocationRuntime? location,
    WeatherAlert alert,
  ) {
    try {
      final point = location?.point;
      if (point == null) {
        return null;
      }
      double? best;
      for (final area in alert.areas) {
        for (final ring in area.rings) {
          // FB Changed (20261230): measure to each ring edge, not only the
          // vertices, so a close polygon edge shows its shorter distance. The
          // old vertex-only loop is kept, commented, for history.
          // for (final other in ring) {
          //   final latRad =
          //       (point.latitude + other.latitude) * 0.5 * math.pi / 180;
          //   final dx =
          //       (other.longitude - point.longitude) * math.cos(latRad) * 69.0;
          //   final dy = (other.latitude - point.latitude) * 69.0;
          //   final miles = math.sqrt(dx * dx + dy * dy);
          //   if (best == null || miles < best) {
          //     best = miles;
          //   }
          // }
          final cosLat = math.cos(point.latitude * math.pi / 180);
          for (var i = 0; i < ring.length; i++) {
            final a = ring[i];
            final b = ring[(i + 1) % ring.length];
            final ax = (a.longitude - point.longitude) * cosLat * 69.0;
            final ay = (a.latitude - point.latitude) * 69.0;
            final bx = (b.longitude - point.longitude) * cosLat * 69.0;
            final by = (b.latitude - point.latitude) * 69.0;
            final dx = bx - ax;
            final dy = by - ay;
            final length2 = dx * dx + dy * dy;
            var t = 0.0;
            if (length2 > 0) {
              t = (-(ax * dx + ay * dy) / length2).clamp(0.0, 1.0);
            }
            final qx = ax + dx * t;
            final qy = ay + dy * t;
            final miles = math.sqrt(qx * qx + qy * qy);
            if (best == null || miles < best) {
              best = miles;
            }
          }
        }
      }
      return best?.round();
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: alert distance failed ($error)',
      );
      return null;
    }
  }

  // FB Changed (20261230): the duplicate key of an alert id without building
  // an alert. This helper is new.
  String _localRadarAlertKeyForId(String id) {
    final trimmed = id.trim();
    if (trimmed.isEmpty) {
      return id;
    }
    try {
      return nwsAlertId(trimmed) ?? trimmed;
    } catch (error) {
      // FB Changed (20261230): log the key failure so it is not hidden. The
      // old silent return line is kept, commented, for history.
      // return trimmed;
      AppLog.instance.warn(
        'Local radar tile: alert id key failed ($error)',
      );
      return trimmed;
    }
  }

  // FB Changed (20261230): the single-alert tap lookup now uses the shared
  // multi-alert lookup, so the layer, hit-test and severity rules live in one
  // method. The old method is kept, commented, for history.
  WeatherAlert? localRadarAlertAtTap(LocationRuntime? location, LatLng point) {
    final hits = localRadarAlertsAtTap(location, point);
    return hits.isEmpty ? null : hits.first;
  }

  /*
  WeatherAlert? localRadarAlertAtTap(LocationRuntime? location, LatLng point) {
    try {
      final currentProfile = profile;
      if (location == null || !currentProfile.showLocalRadarAlerts) {
        return null;
      }
      final locationPoint = location.point;
      final sourceId = location.localRadarSourceId;
      if (locationPoint == null ||
          sourceId == null ||
          !_isNexradOverlaySource(sourceId) ||
          !_inNwsCoverage(locationPoint)) {
        return null;
      }
      final showWarnings =
          currentProfile.showLocalRadarAlertWarnings &&
          location.localRadarWarnings != null;
      final showHazards =
          currentProfile.showLocalRadarAlertHazards &&
          location.localRadarHazards != null;
      if (!showWarnings && !showHazards) {
        return null;
      }
      // FB Changed (20261228): the lookup now includes the alert areas loaded
      // for the whole radar box on each shown layer, so an area away from the
      // tile point is tappable too. The location alert list still wins for the
      // same id, because it carries the full warning text. The old sorted line
      // and the old single-area map are kept, commented, for history.
      // final sorted = sortedAlertsNewestFirst(location.alerts);
      // final boxAreaById = <String, WeatherAlert>{};
      final candidatesById = <String, WeatherAlert>{};
      final hitById = <String, List<WeatherAlert>>{};
      for (final alert in location.alerts) {
        candidatesById[alert.id] = alert;
        hitById.putIfAbsent(alert.id, () => <WeatherAlert>[]).add(alert);
      }
      // FB Changed (20261228): the map draws the hazards layer with every
      // watch, warning and advisory, the short-fuse warnings included, and the
      // warnings layer with its short-fuse warnings. Each fetched box list
      // therefore names the alerts of a shown layer, so layer membership comes
      // from the list and not from the alert name.
      final shownBoxIds = <String>{};
      final boxAlerts = <WeatherAlert>[
        if (showHazards) ...location.localRadarHazardAreas,
        if (showWarnings) ...location.localRadarWarningAreas,
      ];
      for (final alert in boxAlerts) {
        shownBoxIds.add(alert.id);
        hitById.putIfAbsent(alert.id, () => <WeatherAlert>[]).add(alert);
        // FB Changed (20261228): a box area with a loaded full alert record
        // now returns that record, so a later tap already has the full text.
        // The old candidate line is kept, commented, for history.
        // candidatesById.putIfAbsent(alert.id, () => alert);
        candidatesById.putIfAbsent(
          alert.id,
          () => _localRadarAlertWithDetails(alert),
        );
      }
      final sorted = sortedAlertsNewestFirst(candidatesById.values);
      if (sorted.isEmpty) {
        return null;
      }
      // FB Changed (20261228): the kind order is the badge and ticker order,
      // so the most serious alert under an overlap wins the tap.
      for (final kind in const <WeatherAlertKind>[
        WeatherAlertKind.warning,
        WeatherAlertKind.watch,
        WeatherAlertKind.advisory,
        WeatherAlertKind.statement,
        WeatherAlertKind.other,
      ]) {
        for (final alert in sorted) {
          if (alert.kind != kind) {
            continue;
          }
          // FB Changed (20261228): an alert loaded in a shown layer box list
          // belongs to that drawn layer. A location alert with no box list
          // entry keeps the old short-fuse rule, so a feed without box areas
          // behaves as before. The old guard lines are kept, commented, for
          // history.
          // final shortFuse = alertIsShortFuseWarning(alert);
          // if (shortFuse && !showWarnings) {
          //   continue;
          // }
          // if (!shortFuse && !showHazards) {
          //   continue;
          // }
          if (!shownBoxIds.contains(alert.id)) {
            final shortFuse = alertIsShortFuseWarning(alert);
            if (shortFuse && !showWarnings) {
              continue;
            }
            if (!shortFuse && !showHazards) {
              continue;
            }
          }
          // FB Changed (20261228): every polygon known for the alert id is
          // tested: the location alert's own polygon and each shown layer's
          // box polygons. The old hit lines are kept, commented, for history.
          // if (alertContainsPoint(alert, point)) {
          //   return alert;
          // }
          // final boxAlert = boxAreaById[alert.id];
          // if (alertContainsPoint(alert, point) ||
          //     (boxAlert != null && alertContainsPoint(boxAlert, point))) {
          //   return alert;
          // }
          final hitAlerts = hitById[alert.id] ?? const <WeatherAlert>[];
          var contains = false;
          for (final item in hitAlerts) {
            if (alertContainsPoint(item, point)) {
              contains = true;
              break;
            }
          }
          if (contains) {
            return alert;
          }
        }
      }
      return null;
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('Local radar alert tap lookup failed ($error)');
      AppLog.instance.warn(
        'Local radar tile: alert tap lookup failed ($error)',
      );
      return null;
    }
  }
  */

  // FB Changed (20261230): true when an enabled local radar alert layer is
  // neither failed nor paused. The map, the tap and the area by id lookup share
  // this gate, so they cannot disagree about a layer. This helper is new.
  // FB Changed (20261230): the alert legend check now uses this gate too, so
  // the legend and the map agree about a failed or paused layer. This comment
  // is new.
  bool _localRadarAlertLayerReady(
    bool enabled,
    DateTime? failedAt,
    String sourceId,
  ) {
    return enabled &&
        failedAt == null &&
        _alertLayerRetryAt('localRadar:$sourceId') == null;
  }

  // FB Changed (20261230): true when the local radar alert overlay applies to
  // this location and at least one enabled alert layer has loaded its current
  // frame, so the tile shows the alert legend beside the frame and update
  // times even when no alert is active now. A failed, paused, off or not yet
  // loaded layer does not show the legend. This method is new.
  bool localRadarAlertLegendShown(LocationRuntime? location) {
    try {
      final currentProfile = profile;
      if (location == null || !currentProfile.showLocalRadarAlerts) {
        return false;
      }
      final point = location.point;
      final sourceId = location.localRadarSourceId;
      if (point == null ||
          sourceId == null ||
          !_isNexradOverlaySource(sourceId) ||
          !_inNwsCoverage(point)) {
        return false;
      }
      final warningsLoaded =
          _localRadarAlertLayerReady(
            currentProfile.showLocalRadarAlertWarnings,
            location.localRadarWarningsFailedAt,
            'nws_alert_warnings',
          ) &&
          location.localRadarWarnings != null;
      final hazardsLoaded =
          _localRadarAlertLayerReady(
            currentProfile.showLocalRadarAlertHazards,
            location.localRadarHazardsFailedAt,
            'nws_alert_hazards',
          ) &&
          location.localRadarHazards != null;
      return warningsLoaded || hazardsLoaded;
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: alert legend check failed ($error)',
      );
      return false;
    }
  }

  // FB Changed (20261230): one shared lookup for the local radar alert tap and
  // painted alert areas. It applies the settings, radar source, coverage and
  // layer guards, and it gathers the location alerts and the box areas of the
  // shown layers with the same dedupe key. A layer whose image failed or is
  // paused stays hidden, while an enabled layer with no image yet still keeps
  // its loaded alert areas. This helper is new.
  // FB Changed (20261230): the lookup now returns the helper object above, so
  // the layer rule lives in one method. The old record type lines are kept,
  // commented, for history.
  // ({
  //   List<WeatherAlert> sorted,
  //   Map<String, List<WeatherAlert>> hitById,
  //   Set<String> shownBoxIds,
  //   bool showWarnings,
  //   bool showHazards,
  // })? _localRadarAlertLookup(LocationRuntime? location) {
  _LocalRadarAlertLookup? _localRadarAlertLookup(LocationRuntime? location) {
    final currentProfile = profile;
    if (location == null || !currentProfile.showLocalRadarAlerts) {
      return null;
    }
    final locationPoint = location.point;
    final sourceId = location.localRadarSourceId;
    // FB Changed (20261230): point alerts now work before a radar source is
    // known, so the badge and list share the lookup while the radar loads. The
    // box areas still need a NEXRAD source when one is known. The old guard
    // lines are kept, commented, for history.
    // if (locationPoint == null ||
    //     sourceId == null ||
    //     !_isNexradOverlaySource(sourceId) ||
    //     !_inNwsCoverage(locationPoint)) {
    //   return null;
    // }
    if (locationPoint == null || !_inNwsCoverage(locationPoint)) {
      return null;
    }
    final boxSourceAllowed =
        sourceId == null || _isNexradOverlaySource(sourceId);
    // FB Changed (20261230): the layer guard now hides only a failed or paused
    // layer, so loaded alert areas still show and stay tappable before the
    // raster image arrives. The old frame guard lines are kept, commented, for
    // history.
    // final showWarnings =
    //     currentProfile.showLocalRadarAlertWarnings &&
    //     location.localRadarWarnings != null;
    // final showHazards =
    //     currentProfile.showLocalRadarAlertHazards &&
    //     location.localRadarHazards != null;
    // FB Changed (20261230): both layer switches now use the shared layer gate
    // helper, so the lookup and the area by id lookup take the same decision.
    // The old lines are kept, commented, for history.
    // final showWarnings =
    //     currentProfile.showLocalRadarAlertWarnings &&
    //     location.localRadarWarningsFailedAt == null &&
    //     _alertLayerRetryAt('nws_alert_warnings') == null;
    // final showHazards =
    //     currentProfile.showLocalRadarAlertHazards &&
    //     location.localRadarHazardsFailedAt == null &&
    //     _alertLayerRetryAt('nws_alert_hazards') == null;
    final showWarnings = _localRadarAlertLayerReady(
      currentProfile.showLocalRadarAlertWarnings,
      location.localRadarWarningsFailedAt,
      'nws_alert_warnings',
    );
    final showHazards = _localRadarAlertLayerReady(
      currentProfile.showLocalRadarAlertHazards,
      location.localRadarHazardsFailedAt,
      'nws_alert_hazards',
    );
    if (!showWarnings && !showHazards) {
      return null;
    }
    // FB Changed (20261230): the shared lookup drops ended alerts now and
    // keeps the active point alert keys for the point count and row labels.
    // These lines are new.
    final now = _now().toUtc();
    final pointKeys = <String>{};
    // FB Changed (20261230): an active box alert key also lets its point copy
    // show on that layer, the same rule as shows(). These lines are new.
    final boxKeys = <String>{
      if (boxSourceAllowed && showHazards)
        for (final alert in location.localRadarHazardAreas)
          if (alertIsActiveAt(alert, now)) _localRadarAlertKey(alert),
      if (boxSourceAllowed && showWarnings)
        for (final alert in location.localRadarWarningAreas)
          if (alertIsActiveAt(alert, now)) _localRadarAlertKey(alert),
    };
    final candidatesById = <String, WeatherAlert>{};
    final hitById = <String, List<WeatherAlert>>{};
    for (final alert in location.alerts) {
      final key = _localRadarAlertKey(alert);
      // FB Changed (20261230): ended alerts and alerts on an off layer are
      // dropped from the one shared list. These lines are new.
      if (!alertIsActiveAt(alert, now)) {
        continue;
      }
      final shortFuse = alertIsShortFuseWarning(alert);
      // FB Changed (20261230): a shown box alert of the same key keeps its point
      // copy in the list. The old filter lines are kept, commented, for history.
      // if (shortFuse ? !showWarnings : !showHazards) {
      //   continue;
      // }
      if (shortFuse
          ? !(showWarnings || boxKeys.contains(key))
          : !(showHazards || boxKeys.contains(key))) {
        continue;
      }
      pointKeys.add(key);
      candidatesById[key] = alert;
      hitById.putIfAbsent(key, () => <WeatherAlert>[]).add(alert);
    }
    final shownBoxIds = <String>{};
    final boxAlerts = <WeatherAlert>[
      if (boxSourceAllowed && showHazards) ...location.localRadarHazardAreas,
      if (boxSourceAllowed && showWarnings) ...location.localRadarWarningAreas,
    ];
    for (final alert in boxAlerts) {
      final key = _localRadarAlertKey(alert);
      shownBoxIds.add(key);
      if (!alertIsActiveAt(alert, now)) {
        continue;
      }
      hitById.putIfAbsent(key, () => <WeatherAlert>[]).add(alert);
      candidatesById.putIfAbsent(
        key,
        () => _localRadarAlertWithDetails(alert),
      );
    }
    // FB Changed (20261230): the lookup result holds the sorted list, the
    // active point alert list and the layer rule.
    final sorted = sortedAlertsNewestFirst(candidatesById.values);
    final pointAlerts = sorted
        .where((alert) => pointKeys.contains(_localRadarAlertKey(alert)))
        .toList(growable: false);
    return _LocalRadarAlertLookup(
      sorted: sorted,
      pointAlerts: pointAlerts,
      hitById: hitById,
      shownBoxIds: shownBoxIds,
      showWarnings: showWarnings,
      showHazards: showHazards,
    );
  }

  // FB Changed (20261230): every alert drawn on the local radar that touches a
  // tap point. The slop values widen a thin polygon or a near miss, and the
  // result keeps the most serious kind first and then newest first, so an
  // overlap can show a choice list. This method is new.
  // FB Changed (20261230): the lookup now uses the shared helper above, so the
  // tap and the painted alert areas use one set of rules. The old method body
  // is kept, commented, for history.
  /*
  List<WeatherAlert> localRadarAlertsAtTap(
    LocationRuntime? location,
    LatLng point, {
    double slopLat = 0,
    double slopLon = 0,
  }) {
    try {
      final currentProfile = profile;
      if (location == null || !currentProfile.showLocalRadarAlerts) {
        return const <WeatherAlert>[];
      }
      final locationPoint = location.point;
      final sourceId = location.localRadarSourceId;
      if (locationPoint == null ||
          sourceId == null ||
          !_isNexradOverlaySource(sourceId) ||
          !_inNwsCoverage(locationPoint)) {
        return const <WeatherAlert>[];
      }
      final showWarnings =
          currentProfile.showLocalRadarAlertWarnings &&
          location.localRadarWarnings != null;
      final showHazards =
          currentProfile.showLocalRadarAlertHazards &&
          location.localRadarHazards != null;
      if (!showWarnings && !showHazards) {
        return const <WeatherAlert>[];
      }
      final candidatesById = <String, WeatherAlert>{};
      final hitById = <String, List<WeatherAlert>>{};
      for (final alert in location.alerts) {
        final key = _localRadarAlertKey(alert);
        candidatesById[key] = alert;
        hitById.putIfAbsent(key, () => <WeatherAlert>[]).add(alert);
      }
      final shownBoxIds = <String>{};
      final boxAlerts = <WeatherAlert>[
        if (showHazards) ...location.localRadarHazardAreas,
        if (showWarnings) ...location.localRadarWarningAreas,
      ];
      for (final alert in boxAlerts) {
        final key = _localRadarAlertKey(alert);
        shownBoxIds.add(key);
        hitById.putIfAbsent(key, () => <WeatherAlert>[]).add(alert);
        candidatesById.putIfAbsent(
          key,
          () => _localRadarAlertWithDetails(alert),
        );
      }
      final sorted = sortedAlertsNewestFirst(candidatesById.values);
      if (sorted.isEmpty) {
        return const <WeatherAlert>[];
      }
      final hits = <WeatherAlert>[];
      for (final kind in const <WeatherAlertKind>[
        WeatherAlertKind.warning,
        WeatherAlertKind.watch,
        WeatherAlertKind.advisory,
        WeatherAlertKind.statement,
        WeatherAlertKind.other,
      ]) {
        for (final alert in sorted) {
          if (alert.kind != kind) {
            continue;
          }
          final key = _localRadarAlertKey(alert);
          if (!shownBoxIds.contains(key)) {
            final shortFuse = alertIsShortFuseWarning(alert);
            if (shortFuse && !showWarnings) {
              continue;
            }
            if (!shortFuse && !showHazards) {
              continue;
            }
          }
          final hitAlerts = hitById[key] ?? const <WeatherAlert>[];
          var touches = false;
          for (final item in hitAlerts) {
            if (alertTouchesPoint(
              item,
              point,
              slopLat: slopLat,
              slopLon: slopLon,
            )) {
              touches = true;
              break;
            }
          }
          if (touches) {
            hits.add(alert);
          }
        }
      }
      return hits;
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: alert tap lookup failed ($error)',
      );
      return const <WeatherAlert>[];
    }
  }
  */

  // FB Changed (20261230): every alert drawn on the local radar that touches a
  // tap point, using the shared lookup above. This method replaces the old
  // body.
  List<WeatherAlert> localRadarAlertsAtTap(
    LocationRuntime? location,
    LatLng point, {
    double slopLat = 0,
    double slopLon = 0,
  }) {
    try {
      final lookup = _localRadarAlertLookup(location);
      if (lookup == null) {
        return const <WeatherAlert>[];
      }
      // FB Changed (20261230): the marker keys now come from the shared helper
      // and lookup, so a tap does not run a second lookup for markers. The old
      // lines are kept, commented, for history.
      // final locationPoint = location?.point;
      // final markerKeys = <String>{
      //   for (final marker in localRadarPointAlertsWithoutArea(location))
      //     _localRadarAlertKey(marker),
      // };
      // FB Changed (20261230): the set point is still needed for the marker tap
      // check below. This line is new.
      final locationPoint = location?.point;
      final markerKeys = <String>{
        for (final marker in _localRadarPointAlertMarkers(lookup))
          _localRadarAlertKey(marker),
      };
      // FB Changed (20261230): the kind order now comes from the shared list
      // and the layer test comes from the lookup helper. The old lines are
      // kept, commented, for history.
      // final hits = <WeatherAlert>[];
      // for (final kind in const <WeatherAlertKind>[
      //   WeatherAlertKind.warning,
      //   WeatherAlertKind.watch,
      //   WeatherAlertKind.advisory,
      //   WeatherAlertKind.statement,
      //   WeatherAlertKind.other,
      // ]) {
      //   for (final alert in lookup.sorted) {
      //     if (alert.kind != kind) {
      //       continue;
      //     }
      //     final key = _localRadarAlertKey(alert);
      //     if (!lookup.shownBoxIds.contains(key)) {
      //       final shortFuse = alertIsShortFuseWarning(alert);
      //       if (shortFuse && !lookup.showWarnings) {
      //         continue;
      //       }
      //       if (!shortFuse && !lookup.showHazards) {
      //         continue;
      //       }
      //     }
      final hits = <WeatherAlert>[];
      for (final kind in _localRadarAlertKindOrder) {
        for (final alert in lookup.sorted) {
          if (alert.kind != kind) {
            continue;
          }
          final key = _localRadarAlertKey(alert);
          if (!lookup.shows(alert, key)) {
            continue;
          }
          final hitAlerts = lookup.hitById[key] ?? const <WeatherAlert>[];
          var touches = false;
          for (final item in hitAlerts) {
            if (alertTouchesPoint(
              item,
              point,
              slopLat: slopLat,
              slopLon: slopLon,
            )) {
              touches = true;
              break;
            }
          }
          // FB Changed (20261230): a marker alert without a drawn polygon
          // touches a tap within the slop of the set point. These lines are
          // new.
          if (!touches &&
              markerKeys.contains(key) &&
              locationPoint != null) {
            final latSlop = slopLat.abs();
            final lonSlop = slopLon.abs();
            final latHit = latSlop > 0
                ? (point.latitude - locationPoint.latitude).abs() <= latSlop
                : point.latitude == locationPoint.latitude;
            final lonHit = lonSlop > 0
                ? (point.longitude - locationPoint.longitude).abs() <= lonSlop
                : point.longitude == locationPoint.longitude;
            touches = latHit && lonHit;
          }
          if (touches) {
            hits.add(alert);
          }
        }
      }
      return hits;
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: alert tap lookup failed ($error)',
      );
      return const <WeatherAlert>[];
    }
  }

  // FB Changed (20261230): the previous drawn alert method is kept, commented,
  // for history. It is replaced below by the shared lookup version.
  /*
  // FB Changed (20261230): the alert areas painted on the local radar map and
  // its large view, one record per alert id. The list uses the location alerts
  // and the box areas of the shown layers, with the same layer, dedupe and
  // severity rules as the tap lookup, so the map, the tap and the badge agree.
  // A layer switch that is on still draws its loaded alert areas when the NWS
  // raster layer image is missing or empty. The least serious kind comes
  // first, so the most serious area paints on top. The lookup reads loaded
  // state only and starts no load. This method is new.
  List<WeatherAlert> localRadarDrawnAlerts(LocationRuntime? location) {
    try {
      final currentProfile = profile;
      if (location == null || !currentProfile.showLocalRadarAlerts) {
        return const <WeatherAlert>[];
      }
      final locationPoint = location.point;
      final sourceId = location.localRadarSourceId;
      if (locationPoint == null ||
          sourceId == null ||
          !_isNexradOverlaySource(sourceId) ||
          !_inNwsCoverage(locationPoint)) {
        return const <WeatherAlert>[];
      }
      final showWarnings = currentProfile.showLocalRadarAlertWarnings;
      final showHazards = currentProfile.showLocalRadarAlertHazards;
      if (!showWarnings && !showHazards) {
        return const <WeatherAlert>[];
      }
      final shownBoxIds = <String>{};
      final boxAlerts = <WeatherAlert>[
        if (showHazards) ...location.localRadarHazardAreas,
        if (showWarnings) ...location.localRadarWarningAreas,
      ];
      for (final alert in boxAlerts) {
        shownBoxIds.add(_localRadarAlertKey(alert));
      }
      final drawnByKey = <String, WeatherAlert>{};
      void addAlert(WeatherAlert alert, {required bool fromShownBox}) {
        if (alert.areas.isEmpty) {
          return;
        }
        final key = _localRadarAlertKey(alert);
        if (!fromShownBox && !shownBoxIds.contains(key)) {
          final shortFuse = alertIsShortFuseWarning(alert);
          if (shortFuse && !showWarnings) {
            return;
          }
          if (!shortFuse && !showHazards) {
            return;
          }
        }
        drawnByKey.putIfAbsent(
          key,
          () => fromShownBox ? _localRadarAlertWithDetails(alert) : alert,
        );
      }
      for (final alert in location.alerts) {
        addAlert(alert, fromShownBox: false);
      }
      for (final alert in boxAlerts) {
        addAlert(alert, fromShownBox: true);
      }
      if (drawnByKey.isEmpty) {
        return const <WeatherAlert>[];
      }
      int paintRank(WeatherAlertKind kind) {
        switch (kind) {
          case WeatherAlertKind.warning:
            return 4;
          case WeatherAlertKind.watch:
            return 3;
          case WeatherAlertKind.advisory:
            return 2;
          case WeatherAlertKind.statement:
            return 1;
          case WeatherAlertKind.other:
            return 0;
        }
      }
      final drawn = drawnByKey.values.toList();
      drawn.sort((a, b) => paintRank(a.kind).compareTo(paintRank(b.kind)));
      return drawn;
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: drawn alert lookup failed ($error)',
      );
      return const <WeatherAlert>[];
    }
  }
  */

  // FB Changed (20261230): the alert areas painted on the local radar map and
  // its large view, one record per alert id, from the shared lookup above. It
  // uses the same layer, dedupe and severity rules as the tap lookup, so the
  // map, the tap and the badge agree. A shown alert with no polygon of its own
  // takes the polygon record of a box area with the same key. The least
  // serious kind comes first, so the most serious area paints on top. The
  // lookup reads loaded state only and starts no load. This method is new.
  List<WeatherAlert> localRadarDrawnAlerts(LocationRuntime? location) {
    try {
      final lookup = _localRadarAlertLookup(location);
      if (lookup == null || lookup.sorted.isEmpty) {
        return const <WeatherAlert>[];
      }
      // FB Changed (20261230): the sorted lookup already holds one alert per
      // key, so the extra map is gone, and the layer test and kind order come
      // from the shared helper and list. The old lines are kept, commented,
      // for history.
      // final drawnByKey = <String, WeatherAlert>{};
      // for (final alert in lookup.sorted) {
      //   final key = _localRadarAlertKey(alert);
      //   if (!lookup.shownBoxIds.contains(key)) {
      //     final shortFuse = alertIsShortFuseWarning(alert);
      //     if (shortFuse && !lookup.showWarnings) {
      //       continue;
      //     }
      //     if (!shortFuse && !lookup.showHazards) {
      //       continue;
      //     }
      //   }
      //   var display = alert;
      //   if (display.areas.isEmpty) {
      //     final hitAlerts = lookup.hitById[key] ?? const <WeatherAlert>[];
      //     for (final item in hitAlerts) {
      //       if (item.areas.isNotEmpty) {
      //         display = _localRadarAlertWithDetails(item);
      //         break;
      //       }
      //     }
      //   }
      //   if (display.areas.isEmpty) {
      //     continue;
      //   }
      //   drawnByKey.putIfAbsent(key, () => display);
      // }
      // if (drawnByKey.isEmpty) {
      //   return const <WeatherAlert>[];
      // }
      // final paintOrder = <WeatherAlertKind>[
      //   WeatherAlertKind.other,
      //   WeatherAlertKind.statement,
      //   WeatherAlertKind.advisory,
      //   WeatherAlertKind.watch,
      //   WeatherAlertKind.warning,
      // ];
      // final drawn = drawnByKey.values.toList()
      //   ..sort(
      //     (a, b) =>
      //         paintOrder.indexOf(a.kind).compareTo(paintOrder.indexOf(b.kind)),
      //   );
      // return drawn;
      final drawOrder = _localRadarAlertKindOrder.reversed.toList(
        growable: false,
      );
      final drawn = <WeatherAlert>[];
      for (final alert in lookup.sorted) {
        final key = _localRadarAlertKey(alert);
        if (!lookup.shows(alert, key)) {
          continue;
        }
        var display = alert;
        if (display.areas.isEmpty) {
          final hitAlerts = lookup.hitById[key] ?? const <WeatherAlert>[];
          for (final item in hitAlerts) {
            if (item.areas.isNotEmpty) {
              display = _localRadarAlertWithDetails(item);
              break;
            }
          }
        }
        if (display.areas.isEmpty) {
          continue;
        }
        drawn.add(display);
      }
      drawn.sort(
        (a, b) =>
            drawOrder.indexOf(a.kind).compareTo(drawOrder.indexOf(b.kind)),
      );
      return drawn;
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: drawn alert lookup failed ($error)',
      );
      return const <WeatherAlert>[];
    }
  }

  // FB Changed (20261230): point alert markers from one shared lookup. A point
  // alert is marked when neither it nor any polygon record with its key has
  // areas, so a marker and a drawn area never overlap. The list is ordered
  // least serious first, so the painter draws the most serious kind on top.
  // This helper is new.
  List<WeatherAlert> _localRadarPointAlertMarkers(
    _LocalRadarAlertLookup lookup,
  ) {
    final markers = lookup.pointAlerts.where((alert) {
      final key = _localRadarAlertKey(alert);
      if (alert.areas.isNotEmpty) {
        return false;
      }
      final records = lookup.hitById[key] ?? const <WeatherAlert>[];
      return !records.any((item) => item.areas.isNotEmpty);
    }).toList();
    final drawOrder = _localRadarAlertKindOrder.reversed.toList(
      growable: false,
    );
    markers.sort(
      (a, b) =>
          drawOrder.indexOf(a.kind).compareTo(drawOrder.indexOf(b.kind)),
    );
    return markers;
  }

  // FB Changed (20261230): active point alerts that have no map area of their
  // own and no shown box area copy. The local radar map marks these alerts at
  // the set point while vector alert areas are drawn, so every alert the
  // badge counts stays visible on the map. The list is ordered least serious
  // first, so the painter draws the most serious kind on top. This method is
  // new.
  List<WeatherAlert> localRadarPointAlertsWithoutArea(
    LocationRuntime? location,
  ) {
    try {
      final lookup = _localRadarAlertLookup(location);
      if (lookup == null || location?.point == null) {
        return const <WeatherAlert>[];
      }
      // FB Changed (20261230): the marker list now comes from the shared
      // lookup, so a second full lookup is not needed. The old lines are kept,
      // commented, for history.
      // final drawnKeys = <String>{
      //   for (final alert in localRadarDrawnAlerts(location))
      //     _localRadarAlertKey(alert),
      // };
      // final markers = lookup.pointAlerts
      //     .where((alert) => !drawnKeys.contains(_localRadarAlertKey(alert)))
      //     .toList();
      // final drawOrder = _localRadarAlertKindOrder.reversed.toList(
      //   growable: false,
      // );
      // markers.sort(
      //   (a, b) =>
      //       drawOrder.indexOf(a.kind).compareTo(drawOrder.indexOf(b.kind)),
      // );
      // return markers;
      return _localRadarPointAlertMarkers(lookup);
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: point alert marker lookup failed ($error)',
      );
      return const <WeatherAlert>[];
    }
  }

  // FB Changed (20261228): the alert with the given id from the box areas of
  // the shown layers, so the open details dialog keeps showing an alert that
  // is drawn away from the tile point. A layer that is off, failed, paused or
  // loading has no frame or no areas, so its alerts are not found. The lookup
  // reads loaded state only and starts no load.
  WeatherAlert? localRadarAlertAreaById(LocationRuntime? location, String id) {
    try {
      // FB Changed (20261230): the area by id now reads the shared alert lookup,
      // so the map, tap, badge and list use one active, gated list. The old
      // lookup body below is only reached when the shared lookup is null. These
      // lines are new.
      final shared = _localRadarAlertLookup(location);
      // FB Changed (20261230): the fallback body below is now commented out
      // and is never reached; the shared lookup covers every state. This
      // comment is new.
      // FB Changed (20261230): the shared lookup handles every state, so the
      // fallback body below is no longer needed and is kept commented, for
      // history. These lines are new.
      if (shared == null || id.trim().isEmpty) {
        return null;
      }
      final key = _localRadarAlertKeyForId(id);
      final records = shared.hitById[key] ?? const <WeatherAlert>[];
      for (final item in records) {
        if (item.areas.isNotEmpty) {
          return _localRadarAlertWithDetails(item);
        }
      }
      return null;
      // FB Changed (20261230): the old shared block and fallback body are kept,
      // commented, for history.
      /*
      if (shared != null) {
        final key = _localRadarAlertKeyForId(id);
        final records = shared.hitById[key] ?? const <WeatherAlert>[];
        for (final item in records) {
          if (item.areas.isNotEmpty) {
            return _localRadarAlertWithDetails(item);
          }
        }
        return null;
      }
      final currentProfile = profile;
      if (location == null ||
          id.isEmpty ||
          !currentProfile.showLocalRadarAlerts) {
        return null;
      }
      // FB Changed (20261228): the same radar source guard as the tap lookup,
      // so a dialog left open while the radar falls back to RIDGE or fails
      // drops the box alert too. The old guard had no source check.
      final locationPoint = location.point;
      final sourceId = location.localRadarSourceId;
      if (locationPoint == null ||
          sourceId == null ||
          !_isNexradOverlaySource(sourceId) ||
          !_inNwsCoverage(locationPoint)) {
        return null;
      }
      // FB Changed (20261230): the area by id lookup now uses the shared failed
      // and paused layer gate, so the map, the tap and highlight lookups agree
      // before the raster image arrives. The old lines are kept, commented, for
      // history.
      // if (currentProfile.showLocalRadarAlertWarnings &&
      //     location.localRadarWarnings != null) {
      if (_localRadarAlertLayerReady(
        currentProfile.showLocalRadarAlertWarnings,
        location.localRadarWarningsFailedAt,
        'nws_alert_warnings',
      )) {
        for (final alert in location.localRadarWarningAreas) {
          if (alert.id == id) {
            // FB Changed (20261228): use the loaded full alert record when one
            // exists, with the area polygons of the drawn alert. The old line
            // is kept, commented, for history.
            // return alert;
            return _localRadarAlertWithDetails(alert);
          }
        }
      }
      // FB Changed (20261230): the hazards layer now uses the same shared
      // layer gate as the warnings layer. The old lines are kept, commented,
      // for history.
      // if (currentProfile.showLocalRadarAlertHazards &&
      //     location.localRadarHazards != null) {
      if (_localRadarAlertLayerReady(
        currentProfile.showLocalRadarAlertHazards,
        location.localRadarHazardsFailedAt,
        'nws_alert_hazards',
      )) {
        for (final alert in location.localRadarHazardAreas) {
          if (alert.id == id) {
            // FB Changed (20261228): use the loaded full alert record when one
            // exists, with the area polygons of the drawn alert. The old line
            // is kept, commented, for history.
            // return alert;
            return _localRadarAlertWithDetails(alert);
          }
        }
      }
      return null;
      */
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('Local radar alert area lookup failed ($error)');
      AppLog.instance.warn(
        'Local radar tile: alert area lookup failed ($error)',
      );
      return null;
    }
  }

  // FB Changed (20261228): true when an alert already shows its covered area,
  // severity, full warning text and safety steps. A box area alert carries
  // only its name, office and polygons, so it is false until the full alert
  // record arrives. This helper is new.
  bool localRadarAlertHasFullDetails(WeatherAlert alert) {
    // FB Changed (20261228): a full record only needs its covered area and
    // warning text. The safety steps are optional in the NWS alert record, so
    // a missing instruction no longer sends the same request again. The old
    // lines are kept, commented, for history.
    // final severity = alert.severity.trim();
    // return severity.isNotEmpty &&
    //     severity.toLowerCase() != 'unknown' &&
    //     (alert.area?.trim().isNotEmpty ?? false) &&
    //     (alert.description?.trim().isNotEmpty ?? false) &&
    //     (alert.instruction?.trim().isNotEmpty ?? false);
    return (alert.area?.trim().isNotEmpty ?? false) &&
        (alert.description?.trim().isNotEmpty ?? false);
  }

  // FB Changed (20261228): true while a full alert request for this id is in
  // flight, so the details dialog can show a loading line. This helper is new.
  bool localRadarAlertDetailsLoading(String id) {
    return _localRadarAlertDetailsInFlight.containsKey(id.trim());
  }

  // FB Changed (20261228): true after a full alert request for this id failed,
  // so the details dialog can say the full details are not available. This
  // helper is new.
  bool localRadarAlertDetailsFailed(String id) {
    return _localRadarAlertDetailsFailed.contains(id.trim());
  }

  // FB Changed (20261228): loads the full alert record for one alert id from
  // the official NWS alert service, so the details of an alert tapped on the
  // local radar map away from the tile point show its warning text, safety
  // steps, severity and area. A fresh saved record returns at once, a second
  // request for the same id shares the running request, and a failed request
  // logs a warning and returns the old record when one exists. This method is
  // new.
  Future<WeatherAlert?> loadLocalRadarAlertDetails(String id) async {
    try {
      final key = id.trim();
      if (key.isEmpty || _disposed) {
        return null;
      }
      final cached = _localRadarAlertDetails[key];
      if (cached != null &&
          _now().difference(cached.at) < _localRadarAlertDetailsTtl) {
        return cached.alert;
      }
      final running = _localRadarAlertDetailsInFlight[key];
      if (running != null) {
        // FB Changed (20261228): await the shared request inside the try block,
        // so a late failure stays caught here. The old return line is kept,
        // commented, for history.
        // return running;
        return await running;
      }
      if (_alertsClient == null) {
        return cached?.alert;
      }
      // FB Changed (20261229): when the request cap is full, the id waits in
      // the queue. Its answer comes when a slot frees up, and the loading note
      // shows meanwhile because the waiting future is in the in flight map.
      // The old direct start lines are kept, commented, for history.
      // final future = _fetchLocalRadarAlertDetails(key, cached?.alert);
      // _localRadarAlertDetailsInFlight[key] = future;
      // FB Changed (20261228): clear an old failure and tell the open dialog
      // that the request has started. These lines are new.
      // _localRadarAlertDetailsFailed.remove(key);
      // notifyListeners();
      // FB Changed (20261228): await the new request inside the try block, so a
      // late failure stays caught here. The old return line is kept,
      // commented, for history.
      // return future;
      // return await future;
      if (_localRadarAlertDetailsRunning.length >=
          _localRadarAlertDetailsMaxParallel) {
        final completer = Completer<WeatherAlert?>();
        _localRadarAlertDetailsWaiting[key] = completer;
        _localRadarAlertDetailsInFlight[key] = completer.future;
        _localRadarAlertDetailsFailed.remove(key);
        notifyListeners();
        return await completer.future;
      }
      final future = _startLocalRadarAlertDetails(key, cached?.alert);
      _localRadarAlertDetailsFailed.remove(key);
      notifyListeners();
      return await future;
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: alert details for $id failed ($error)',
      );
      return null;
    }
  }

  // FB Changed (20261229): starts one full alert request and takes a running
  // slot. The running id is added before the fetch begins, so the queue never
  // starts more requests than the cap. This helper is new.
  Future<WeatherAlert?> _startLocalRadarAlertDetails(
    String key,
    WeatherAlert? fallback,
  ) {
    _localRadarAlertDetailsRunning.add(key);
    final future = _fetchLocalRadarAlertDetails(key, fallback);
    _localRadarAlertDetailsInFlight[key] = future;
    return future;
  }

  // FB Changed (20261229): ends every waiting full alert request with no
  // answer, so a caller never waits forever when the app closes or the alert
  // client goes away. This helper is new.
  void _cancelLocalRadarAlertDetailsWaiting() {
    for (final key in _localRadarAlertDetailsWaiting.keys.toList()) {
      final completer = _localRadarAlertDetailsWaiting.remove(key);
      _localRadarAlertDetailsInFlight.remove(key);
      if (completer != null && !completer.isCompleted) {
        completer.complete(null);
      }
    }
  }

  // FB Changed (20261229): starts the next waiting full alert requests while
  // a request slot is free, in the order the badge list asked for them. This
  // helper is new.
  void _drainLocalRadarAlertDetailsWaiting() {
    try {
      if (_disposed || _alertsClient == null) {
        _cancelLocalRadarAlertDetailsWaiting();
        if (!_disposed) {
          notifyListeners();
        }
        return;
      }
      while (_localRadarAlertDetailsRunning.length <
              _localRadarAlertDetailsMaxParallel &&
          _localRadarAlertDetailsWaiting.isNotEmpty) {
        final key = _localRadarAlertDetailsWaiting.keys.first;
        final completer = _localRadarAlertDetailsWaiting.remove(key);
        if (completer == null || completer.isCompleted) {
          continue;
        }
        final cached = _localRadarAlertDetails[key];
        // FB Changed (20261229): a waiting id cannot gain a fresh saved record
        // before it starts, because only its own request writes the record and
        // the waiting future blocks a second request. The fresh cache branch
        // is cut. The old lines are kept, commented, for history.
        // if (cached != null &&
        //     _now().difference(cached.at) < _localRadarAlertDetailsTtl) {
        //   _localRadarAlertDetailsInFlight.remove(key);
        //   completer.complete(cached.alert);
        //   notifyListeners();
        //   continue;
        // }
        final future = _startLocalRadarAlertDetails(key, cached?.alert);
        completer.complete(future);
      }
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: alert details queue failed ($error)',
      );
    }
  }

  // FB Changed (20261228): one full alert request for the local radar details.
  // A good answer is saved and notifies the open dialog, so it switches from
  // the box area alert to the full alert. A failure keeps the old answer and
  // never throws. The running future is dropped when the request ends. This
  // helper is new.
  Future<WeatherAlert?> _fetchLocalRadarAlertDetails(
    String key,
    WeatherAlert? fallback,
  ) async {
    // FB Changed (20261228): the finished flag records a failed request, and
    // the finally block tells the open dialog after the request leaves the in
    // flight map. The old body lines are kept, commented, for history.
    /*
    try {
      final alert = await _alertsClient!.fetchNwsAlertById(key);
      if (!_disposed) {
        _localRadarAlertDetails[key] = _LocalRadarAlertDetailEntry(
          alert: alert,
          at: _now(),
        );
        notifyListeners();
      }
      return alert;
    } catch (error) {
      AppLog.instance.warn(
        'Local radar tile: alert details for $key failed ($error)',
      );
      return fallback;
    } finally {
      _localRadarAlertDetailsInFlight.remove(key);
    }
    */
    var failed = false;
    try {
      final alert = await _alertsClient!.fetchNwsAlertById(key);
      if (!_disposed) {
        _localRadarAlertDetailsFailed.remove(key);
        _localRadarAlertDetails[key] = _LocalRadarAlertDetailEntry(
          alert: alert,
          at: _now(),
        );
      }
      return alert;
    } catch (error) {
      failed = true;
      AppLog.instance.warn(
        'Local radar tile: alert details for $key failed ($error)',
      );
      return fallback;
    } finally {
      _localRadarAlertDetailsInFlight.remove(key);
      // FB Changed (20261229): free the running slot before the next waiting
      // alert starts, so the cap counts only requests on the network. The old
      // finish lines are kept, commented, for history.
      // if (!_disposed) {
      //   if (failed) {
      //     _localRadarAlertDetailsFailed.add(key);
      //   }
      //   notifyListeners();
      // }
      _localRadarAlertDetailsRunning.remove(key);
      if (!_disposed) {
        if (failed) {
          _localRadarAlertDetailsFailed.add(key);
        }
        notifyListeners();
      }
      // FB Changed (20261229): a freed slot starts the next waiting alert.
      _drainLocalRadarAlertDetailsWaiting();
    }
  }

  // FB Changed (20261228): puts a loaded full alert record on top of the area
  // alert shape, so the dialog shows the full details and the map tap still
  // uses the drawn polygons. This helper is new.
  WeatherAlert _localRadarAlertWithDetails(WeatherAlert alert) {
    final cached = _localRadarAlertDetails[alert.id];
    if (cached == null) {
      return alert;
    }
    return cached.alert.withAreas(alert.areas);
  }

  // FB Changed (20261226): legacy local radar poller over the default location.
  Future<void> pollLocalRadar() async {
    if (!localRadarWanted) {
      return;
    }
    await pollLocalRadarFor(defaultLocationRuntime);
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
        // FB Changed (20261228): the warning now starts with the tile name.
        // The old line is kept, commented, for history.
        // AppLog.instance.warn('Local radar frame failed: $error');
        AppLog.instance.warn('Local radar tile: frame fetch failed: $error');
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
  // FB Changed (20261226): the call takes the location runtime, so the decoded
  // loop belongs to one point. The old signature is kept, commented, for
  // history.
  // Future<List<ImageFrame>> _loadNexradLocalRadarFrames(
  //   SourceSpec source,
  //   LatLngBounds bounds,
  //   String stationCode,
  // ) async {
  Future<List<ImageFrame>> _loadNexradLocalRadarFrames(
    SourceSpec source,
    LatLngBounds bounds,
    String stationCode,
    LocationRuntime location,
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
    // FB Changed (20261226): the loop fields are read from the location
    // runtime. The old lines are kept, commented, for history.
    // final sameTarget = _nexradStation == code && _nexradBoundsKey == boundsKey;
    // if (sameTarget && _nexradLastKey == ref.key && _nexradLoop.isNotEmpty) {
    //   return List<ImageFrame>.from(_nexradLoop);
    // }
    final sameTarget =
        location.nexradStation == code && location.nexradBoundsKey == boundsKey;
    if (sameTarget &&
        location.nexradLastKey == ref.key &&
        location.nexradLoop.isNotEmpty) {
      return List<ImageFrame>.from(location.nexradLoop);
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
    // FB Changed (20261226): the loop fields are written on the location
    // runtime. The old lines are kept, commented, for history.
    // if (!sameTarget) {
    //   _nexradLoop.clear();
    //   _nexradStation = code;
    //   _nexradBoundsKey = boundsKey;
    // }
    // _nexradLastKey = ref.key;
    // _nexradLoop.add(frame);
    // while (_nexradLoop.length > 4) {
    //   _nexradLoop.removeAt(0);
    // }
    // return List<ImageFrame>.from(_nexradLoop);
    if (!sameTarget) {
      location.nexradLoop.clear();
      location.nexradStation = code;
      location.nexradBoundsKey = boundsKey;
    }
    location.nexradLastKey = ref.key;
    location.nexradLoop.add(frame);
    while (location.nexradLoop.length > 4) {
      location.nexradLoop.removeAt(0);
    }
    return List<ImageFrame>.from(location.nexradLoop);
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

  /// FB Changed (20261226): a test can set the alert, air and ISS clients, so
  /// the keyed location pollers run with no network call. A null value keeps
  /// the current client.
  @visibleForTesting
  void setLocationClientsForTest({
    AlertsClient? alerts,
    AirClient? air,
    IssTleClient? iss,
    // FB Changed (20261226): image loader and radar station client for the
    // keyed image feed tests.
    ImageSourceLoader? images,
    NwsRadarClient? nwsRadar,
    // FB Changed (20261228): NEXRAD client for a saved local radar loop, so
    // the alert overlay tests run with no network download or decode.
    NexradLevel2Client? nexrad,
    // FB Changed (20261228): alert area client for the local radar box, so the
    // whole box tap tests run with no network call.
    NwsAlertAreasClient? alertAreas,
    // FB Changed (20261228): zone resolver for zone based alert tests, so they
    // run with no network call.
    NwsZonesClient? zones,
    // FB Changed (20261228): Open-Meteo client for the forecast tile tests, so
    // they run with no network call.
    OpenMeteoClient? openMeteo,
  }) {
    if (alerts != null) {
      _alertsClient = alerts;
    }
    if (air != null) {
      _airClient = air;
    }
    if (iss != null) {
      _issClient = iss;
    }
    if (images != null) {
      _images = images;
    }
    if (nwsRadar != null) {
      _nwsRadar = nwsRadar;
    }
    if (nexrad != null) {
      _nexradClient = nexrad;
    }
    // FB Changed (20261228): the box alert area client for the tap tests.
    if (alertAreas != null) {
      _alertAreasClient = alertAreas;
    }
    // FB Changed (20261228): the zone resolver for the zone tap tests.
    if (zones != null) {
      _zonesClient = zones;
    }
    // FB Changed (20261228): the Open-Meteo client for the forecast tile tests.
    if (openMeteo != null) {
      _openMeteoClient = openMeteo;
    }
  }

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
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('ISS orbit cache read failed (${error.runtimeType})');
      AppLog.instance.warn(
        'ISS tile: orbit cache read failed (${error.runtimeType})',
      );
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
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('ISS orbit cache save failed (${error.runtimeType})');
      AppLog.instance.warn(
        'ISS tile: orbit cache save failed (${error.runtimeType})',
      );
    }
  }

  /// FB Changed (20261220): calculates the visible ISS passes on the device
  /// for the station location, or for the custom point in the ISS dialog.
  /// The CelesTrak orbit record is saved for six hours, so the app asks for
  /// it at most once per six hours as CelesTrak asks.
  // FB Changed (20261226): the old single-location body is kept, commented,
  // for history. The keyed poller below serves every location runtime; the
  // wrapper after it keeps the legacy default location behavior.
  /*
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
        // FB Changed (20261228): the health message now keeps the masked cause,
        // so the footer Data status dialog shows why the ISS passes failed.
        // The old line is kept, commented, for history.
        // health.markError('iss', issMessage!);
        health.markError('iss', '${issMessage!}: ${_causeText(error)}');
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
  */

  // FB Changed (20261226): returns the orbit fetch in progress, or starts one
  // when none is running. Concurrent ISS polls for different locations await
  // the same future, so CelesTrak is asked once and every caller gets the same
  // result or error. The future is cleared when it finishes, so a later poll
  // can fetch again.
  Future<IssTle> _fetchIssTleShared() {
    final running = _issTleFetch;
    if (running != null) {
      return running;
    }
    final client = _issClient;
    if (client == null) {
      return Future<IssTle>.error(
        IssTleException('The ISS orbit data is not available'),
      );
    }
    try {
      final future = client.fetch();
      late final Future<IssTle> tracked;
      // FB Changed (20261226): the shared future saves the orbit cache once,
      // so concurrent polls cannot write the same cache file together. A
      // cache write failure is logged and does not fail the orbit result.
      tracked = future.then((fresh) async {
        final fetchedAt = DateTime.now().toUtc();
        await _saveIssTleCache(fetchedAt, fresh);
        return fresh;
      }).whenComplete(() {
        if (identical(_issTleFetch, tracked)) {
          _issTleFetch = null;
        }
      });
      _issTleFetch = tracked;
      return tracked;
    } catch (error) {
      return Future<IssTle>.error(error);
    }
  }

  // FB Changed (20261226): polls the ISS passes of one location runtime. The
  // passes are calculated for up to 14 days, so each tile can apply its own
  // days limit. A late answer for an old point is dropped.
  Future<void> pollIssFor(LocationRuntime location) async {
    if (_issClient == null || _isPaused('iss') || !issWanted) {
      return;
    }
    if (location.issBusy) {
      return;
    }
    final point = location.point;
    if (point == null) {
      location.issPasses = <IssPass>[];
      location.issMessage =
          'Add your latitude and longitude in Settings to calculate ISS passes';
      health.ensure('iss', 'ISS passes');
      health.markDisabled('iss', location.issMessage!);
      if (!_disposed) {
        notifyListeners();
      }
      return;
    }
    final run = ++location.issRun;
    location.issBusy = true;
    if (!_disposed) {
      notifyListeners();
    }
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
          // FB Changed (20261226): concurrent polls share one orbit fetch. The
          // old line is kept, commented, for history.
          // final fresh = await _issClient!.fetch();
          final fresh = await _fetchIssTleShared();
          if (run != location.issRun) {
            return;
          }
          tle = fresh;
          fetchedAt = now;
          _issTle = fresh;
          _issTleFetchedAt = now;
          // FB Changed (20261226): the shared orbit fetch saves the cache once.
          // The old line is kept, commented, for history.
          // await _saveIssTleCache(now, fresh);
        } on RateLimited catch (error) {
          // FB Changed (20261228): the warnings now start with the tile name.
          // The old lines are kept, commented, for history.
          // AppLog.instance.warn('ISS orbit refresh paused: ${error.message}');
          AppLog.instance.warn(
            'ISS tile: orbit refresh paused: ${error.message}',
          );
          if (tle == null) {
            rethrow;
          }
          note = 'Orbit data could not refresh; using the saved record.';
        } on IssTleException catch (error) {
          // AppLog.instance.warn('ISS orbit refresh failed: ${error.message}');
          AppLog.instance.warn(
            'ISS tile: orbit refresh failed: ${error.message}',
          );
          if (tle == null) {
            rethrow;
          }
          note = 'Orbit data could not refresh; using the saved record.';
        } catch (error) {
          // AppLog.instance.warn(
          //   'ISS orbit refresh failed (${error.runtimeType})',
          // );
          AppLog.instance.warn(
            'ISS tile: orbit refresh failed (${error.runtimeType})',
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
      const days = 14;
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
      if (run != location.issRun ||
          _locationRuntimes[location.key.id] != location) {
        return;
      }
      final finishedAt = DateTime.now().toUtc();
      location.issPasses = passes;
      location.issPassesAt = finishedAt;
      issTleEpochUtc = tle.epochUtc;
      location.issMessage = note.isEmpty ? null : note;
      health.ensure('iss', 'ISS passes');
      health.markOk(
        'iss',
        message: passes.isEmpty
            ? 'No visible passes in $days days'
            : '${passes.length} visible '
                  '${passes.length == 1 ? 'pass' : 'passes'} in $days days',
      );
      _scheduleIssRecompute(location, passes, finishedAt);
    } on RateLimited catch (error) {
      if (run == location.issRun) {
        // FB Changed (20261228): the warning now starts with the tile name. The
        // old line is kept, commented, for history.
        // AppLog.instance.warn('ISS passes paused: ${error.message}');
        AppLog.instance.warn('ISS tile: passes paused: ${error.message}');
        _pauseFor('iss', error);
        if (location.issPasses.isEmpty) {
          location.issMessage =
              'CelesTrak asked us to slow down. ISS passes will retry later.';
          health.ensure('iss', 'ISS passes');
          health.markError('iss', location.issMessage!);
        }
      }
    } catch (error) {
      if (run == location.issRun) {
        // FB Changed (20261228): the warning now starts with the tile name. The
        // old line is kept, commented, for history.
        // AppLog.instance.warn('ISS passes failed (${error.runtimeType})');
        AppLog.instance.warn(
          'ISS tile: passes failed (${error.runtimeType})',
        );
        location.issPasses = <IssPass>[];
        location.issMessage = 'ISS passes are not available';
        health.ensure('iss', 'ISS passes');
        // FB Changed (20261228): the health message now keeps the masked cause,
        // so the footer Data status dialog shows why the ISS passes failed.
        // The old line is kept, commented, for history.
        // health.markError('iss', location.issMessage!);
        health.markError(
          'iss',
          '${location.issMessage!}: ${_causeText(error)}',
        );
      }
    } finally {
      if (run == location.issRun) {
        location.issBusy = false;
      }
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  // FB Changed (20261226): legacy wrapper for the default location.
  Future<void> pollIss() async {
    await pollIssFor(defaultLocationRuntime);
  }

  // FB Changed (20261226): polls the ISS passes of the location runtime of one
  // tile.
  Future<void> pollIssForTile(TileSpec tile) async {
    await pollIssFor(locationRuntimeForTile(tile));
  }

  /// FB Changed (20261220): sets one timer for the end of the current or next
  /// pass, so the list moves on to the next pass without waiting for the six
  /// hour orbit record refresh. With no pass in sight it waits for the orbit
  /// refresh, which also runs the search again.
  // FB Changed (20261226): the timer belongs to the location runtime now. The
  // old signature line is kept, commented, for history.
  // void _scheduleIssRecompute(List<IssPass> passes, DateTime now) {
  void _scheduleIssRecompute(
    LocationRuntime location,
    List<IssPass> passes,
    DateTime now,
  ) {
    // FB Changed (20261226): old global timer lines kept, commented, for
    // history. The timer now belongs to the location runtime.
    // _issRecompute?.cancel();
    // _issRecompute = null;
    location.issRecompute?.cancel();
    location.issRecompute = null;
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
    // FB Changed (20261226): the runtime timer lines replace the old global
    // timer lines, which are kept, commented, for history.
    // _issRecompute = Timer(wait, () {
    //   _issRecompute = null;
    //   unawaited(pollIss());
    // });
    location.issRecompute?.cancel();
    location.issRecompute = Timer(wait, () {
      location.issRecompute = null;
      if (_locationRuntimes[location.key.id] == location) {
        unawaited(pollIssFor(location));
      }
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
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old lines are kept, commented, for history.
      // AppLog.instance.warn(
      //   'Santa route cache read failed (${error.runtimeType})',
      // );
      AppLog.instance.warn(
        'Santa tracker tile: route cache read failed (${error.runtimeType})',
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
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old lines are kept, commented, for history.
      // AppLog.instance.warn(
      //   'Santa route cache save failed (${error.runtimeType})',
      // );
      AppLog.instance.warn(
        'Santa tracker tile: route cache save failed (${error.runtimeType})',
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
        // FB Changed (20261228): the warning now starts with the tile name.
        // The old line is kept, commented, for history.
        // AppLog.instance.warn('Santa tracker refresh paused: ${error.message}');
        AppLog.instance.warn(
          'Santa tracker tile: route refresh paused: ${error.message}',
        );
        _pauseFor('santa', error);
        if (run == _santaRun) {
          _santaAfterFailure(raw);
        }
      } on SantaFeedException catch (error) {
        // FB Changed (20261228): the warning now starts with the tile name.
        // The old line is kept, commented, for history.
        // AppLog.instance.warn('Santa tracker refresh failed: ${error.message}');
        AppLog.instance.warn(
          'Santa tracker tile: route refresh failed: ${error.message}',
        );
        if (run == _santaRun) {
          _santaAfterFailure(raw);
        }
      } catch (error) {
        // FB Changed (20261228): the warning now starts with the tile name.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   'Santa tracker refresh failed (${error.runtimeType})',
        // );
        AppLog.instance.warn(
          'Santa tracker tile: route refresh failed (${error.runtimeType})',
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
  // FB Changed (20261226): the stamp now lives on the location runtime. The old
  // getter is kept, commented, for history.
  // bool get _roadsPaused {
  //   final at = _roadsFailedAt;
  //   return at != null &&
  //       DateTime.now().difference(at) < const Duration(minutes: 30);
  // }
  bool _roadsPausedFor(LocationRuntime location) {
    final at = location.roadsFailedAt;
    return at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 30);
  }

  // FB Changed (20261221): skip the county line call for 30 minutes after a
  // failure, the same rule as the road overlay.
  // FB Changed (20261226): the old getter is kept, commented, for history.
  // bool get _countiesPaused {
  //   final at = _countiesFailedAt;
  //   return at != null &&
  //       DateTime.now().difference(at) < const Duration(minutes: 30);
  // }
  bool _countiesPausedFor(LocationRuntime location) {
    final at = location.countiesFailedAt;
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

  // FB Changed (20261226): the old single-location satellite body is kept,
  // commented, for history. The keyed poller above serves every location.
  /*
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
  */

  /// FB Changed (20261213): two history reads. One gives the temperature near
  /// this time yesterday, the other gives today's temperatures so far. The
  /// daily high and low times then come from real station data, not from a
  /// guess. A failure is silent and the forecast values remain in use.
  // FB Changed (20261226): the history loader now serves the legacy station
  // and every bound station runtime, so the duplicated bound copy is gone.
  // It takes the target runtime, the client, the station id and a guard that
  // says whether the reply still belongs to the target. The old signature line
  // is kept, commented, for history.
  // Future<void> _loadTemperatureHistory() async {
  Future<void> _loadTemperatureHistory({
    StationRuntime? targetRuntime,
    WeatherFlowClient? client,
    int? stationIdOverride,
    bool Function()? stillCurrent,
  }) async {
    // FB Changed (20261226): the old local lines are kept, commented, for
    // history. They now fall back to the legacy station when no target is
    // given.
    // final wf = _wf;
    final wf = client ?? _wf;
    // final stationId = int.tryParse(profile.stationId);
    final stationId = stationIdOverride ?? int.tryParse(profile.stationId);
    if (wf == null || stationId == null) {
      return;
    }
    // FB Changed (20261226): the runtime that receives the history rows.
    final runtime = targetRuntime ?? legacyStationRuntime;
    // FB Changed (20261226): the legacy station keeps its profile station id
    // guard. A bound runtime passes its own current-runtime guard.
    final isStillCurrent =
        stillCurrent ?? (() => profile.stationId == '$stationId');
    final now = DateTime.now();
    // FB Changed (20261215): a new load replaces any pending five minute
    // retry.
    // FB Changed (20261226): a bound runtime also cancels its own retry timer.
    // The old unconditional legacy lines are kept, commented, for history.
    // _historyRetry?.cancel();
    // _historyRetry = null;
    if (runtime.isLegacy) {
      _historyRetry?.cancel();
      _historyRetry = null;
    }
    _stationHistoryRetries.remove(runtime.key.id)?.cancel();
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
        // FB Changed (20261228): the warning now starts with the tile name.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   'One minute 24 hour temperature lookup failed '
        //   '(${error.runtimeType})',
        // );
        AppLog.instance.warn(
          'Temperature tile: one minute 24 hour temperature lookup failed '
          '(${error.runtimeType})',
        );
        // FB Changed (20261215): the five minute fallback is about to run, so
        // ask for the one minute rows again in a few minutes.
        needOneMinuteRetry = true;
      }
      // FB Changed (20261214): a station change during the request must not
      // write the old station's history over the new one.
      // FB Changed (20261226): the old guard line is kept, commented, for
      // history. The shared loader asks the caller's current check instead.
      // if (profile.stationId != '$stationId') {
      if (!isStillCurrent()) {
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
          // FB Changed (20261228): the warning now starts with the tile name.
          // The old lines are kept, commented, for history.
          // AppLog.instance.warn(
          //   'Five minute 24 hour temperature lookup failed '
          //   '(${error.runtimeType})',
          // );
          AppLog.instance.warn(
            'Temperature tile: five minute 24 hour temperature lookup failed '
            '(${error.runtimeType})',
          );
        }
        // FB Changed (20261226): the old guard line is kept, commented, for
        // history. The shared loader asks the caller's current check instead.
        // if (profile.stationId != '$stationId') {
        if (!isStillCurrent()) {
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
        // FB Changed (20261226): the old legacy line is kept, commented, for
        // history. The shared loader writes the target runtime instead.
        // temperature24hAgo = closest.value;
        runtime.temperature24hAgo = closest.value;
        // FB Changed (20261216): keep every usable row from the window, so the
        // 24 hour change can pick the exact minute for the current reading
        // time on each rebuild. A bad value is skipped.
        // FB Changed (20261226): the old legacy target line is kept,
        // commented, for history. The shared loader writes the target runtime.
        // temperature24hSamples
        runtime.temperature24hSamples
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
        // FB Changed (20261228): the warning now starts with the tile name.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   'Five minute station history lookup failed '
        //   '(${error.runtimeType})',
        // );
        AppLog.instance.warn(
          'Temperature tile: five minute station history lookup failed '
          '(${error.runtimeType})',
        );
      }
      // FB Changed (20261214): the same station guard as above.
      // FB Changed (20261226): the old guard line is kept, commented, for
      // history. The shared loader asks the caller's current check instead.
      // if (profile.stationId != '$stationId') {
      if (!isStillCurrent()) {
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
        // FB Changed (20261226): the old guard line is kept, commented, for
        // history. The shared loader asks the caller's current check instead.
        // if (profile.stationId != '$stationId') {
        if (!isStillCurrent()) {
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
        // FB Changed (20261228): the warning now starts with the tile name.
        // The old lines are kept, commented, for history.
        // AppLog.instance.warn(
        //   'One minute temperature lookup failed (${error.runtimeType})',
        // );
        AppLog.instance.warn(
          'Temperature tile: one minute temperature lookup failed '
          '(${error.runtimeType})',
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
          // FB Changed (20261226): the old guard line is kept, commented, for
          // history. The shared loader asks the caller's current check instead.
          // if (profile.stationId != '$stationId') {
          if (!isStillCurrent()) {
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
          // FB Changed (20261228): the warning now starts with the tile name.
          // The old lines are kept, commented, for history.
          // AppLog.instance.warn(
          //   'One minute midnight temperature lookup failed '
          //   '(${error.runtimeType})',
          // );
          AppLog.instance.warn(
            'Temperature tile: one minute midnight temperature lookup failed '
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
            // FB Changed (20261226): the old legacy station lines are kept,
            // commented, for history. The shared loader reads the target.
            // elevation: station?.elevation,
            // height: station?.deviceAgl,
            elevation: runtime.station?.elevation,
            height: runtime.station?.deviceAgl,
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
          // FB Changed (20261226): the old legacy target line is kept,
          // commented, for history. The shared loader writes the target
          // runtime.
          // final live = pressureHistory
          final live = runtime.pressureHistory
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
          // FB Changed (20261226): the old legacy target line is kept,
          // commented, for history. The shared loader writes the target
          // runtime.
          // pressureHistory
          runtime.pressureHistory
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
          // FB Changed (20261226): the old legacy line is kept, commented, for
          // history. The shared loader writes the target runtime.
          // _lastSeaLevelPressure ??= seeded.last.value;
          runtime.lastSeaLevelPressure ??= seeded.last.value;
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
        // FB Changed (20261226): the old legacy target line is kept,
        // commented, for history. The shared loader writes the target runtime.
        // final liveDay = pressureDayHistory
        final liveDay = runtime.pressureDayHistory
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
        // FB Changed (20261226): the old legacy target line is kept,
        // commented, for history. The shared loader writes the target runtime.
        // pressureDayHistory
        runtime.pressureDayHistory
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
        // FB Changed (20261226): the old legacy target lines are kept,
        // commented, for history. The shared loader writes the target runtime.
        // final live = temperatureHistory
        final live = runtime.temperatureHistory
            .where(
              (point) =>
                  (now.toUtc().difference(point.time.toUtc())).abs() <
                  const Duration(minutes: 15),
            )
            .toList(growable: false);
        // temperatureHistory
        //   ..clear()
        //   ..addAll(trendRows)
        //   ..addAll(live)
        //   ..sort((a, b) => a.time.compareTo(b.time));
        runtime.temperatureHistory
          ..clear()
          ..addAll(trendRows)
          ..addAll(live)
          ..sort((a, b) => a.time.compareTo(b.time));
        // while (temperatureHistory.length > 2000) {
        while (runtime.temperatureHistory.length > 2000) {
          // temperatureHistory.removeAt(0);
          runtime.temperatureHistory.removeAt(0);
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
      // FB Changed (20261226): the old legacy lines are kept, commented, for
      // history. The shared loader writes the target runtime.
      if (high != null) {
        // todayHighMeasured = high;
        runtime.todayHighMeasured = high;
      }
      if (low != null) {
        // todayLowMeasured = low;
        runtime.todayLowMeasured = low;
      }
      // FB Changed (20261215): when a one minute read was missing and the
      // five minute rows took its place, try the one minute rows again in
      // five minutes, up to three times before the half hour refresh. A good
      // load resets the count.
      // FB Changed (20261226): the legacy station keeps its old timer lines in
      // the branch below. A bound runtime uses its own retry timer and count.
      // The old unconditional lines are kept, commented, for history.
      /*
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
      */
      if (needOneMinuteRetry) {
        if (runtime.isLegacy) {
          // FB Changed (20261226): the legacy branch uses the legacy counter
          // getter and setter, which forward to the legacy runtime.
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
          _scheduleStationHistoryRetry(runtime);
        }
      } else {
        runtime.historyRetryCount = 0;
      }
      // FB Changed (20261226): the notify also checks dispose for the legacy
      // path now.
      if (!_disposed) {
        notifyListeners();
      }
    } catch (error) {
      // Do not log an exception text that may contain the request URL and its
      // token query parameter. The type is enough to diagnose the failure.
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old lines are kept, commented, for history.
      // AppLog.instance.warn(
      //   'Temperature history lookup failed (${error.runtimeType})',
      // );
      AppLog.instance.warn(
        'Temperature tile: history lookup failed (${error.runtimeType})',
      );
    }
  }

  // FB Changed (20261226): the temperature history of one bound station. It
  // reads with the account client and the station id of the runtime, and it
  // writes only the runtime's history and today extremes. A reply that comes
  // after the runtime left the layout is dropped. The legacy loader above
  // stays for the old single station path.
  // FB Changed (20261226): the duplicated body is kept, commented, for
  // history. The bound path now calls the shared loader above with its own
  // client, station id and current-runtime guard.
  /*
  Future<void> loadTemperatureHistoryFor(StationRuntime runtime) async {
    if (runtime.isLegacy) {
      await _loadTemperatureHistory();
      return;
    }
    final sourceId = runtime.key.sourceId;
    final stationId = runtime.key.stationId;
    _stationHistoryRetries.remove(runtime.key.id)?.cancel();
    var needOneMinuteRetry = false;
    try {
      final client = await _clientForSource(sourceId);
      if (client == null) {
        return;
      }
      final now = DateTime.now();
      final yesterdayStart = now.toUtc().subtract(
        const Duration(hours: 24, minutes: 30),
      );
      final yesterdayEnd = now.toUtc().subtract(
        const Duration(hours: 23, minutes: 30),
      );
      var yesterday = const <TemperatureSample>[];
      try {
        yesterday = await client.temperaturesBetween(
          stationId,
          yesterdayStart,
          yesterdayEnd,
          bucket: 1,
          wantedFields: const <String>['timestamp', 'air_temp'],
        );
      } catch (error) {
        AppLog.instance.warn(
          'One minute 24 hour temperature lookup failed '
          '(${error.runtimeType})',
        );
        needOneMinuteRetry = true;
      }
      if (!_runtimeIsCurrent(runtime)) {
        return;
      }
      if (yesterday.isEmpty) {
        needOneMinuteRetry = true;
        try {
          yesterday = await client.temperaturesBetween(
            stationId,
            yesterdayStart,
            yesterdayEnd,
          );
        } catch (error) {
          AppLog.instance.warn(
            'Five minute 24 hour temperature lookup failed '
            '(${error.runtimeType})',
          );
        }
        if (!_runtimeIsCurrent(runtime)) {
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
        runtime.temperature24hAgo = closest.value;
        runtime.temperature24hSamples
          ..clear()
          ..addAll(
            yesterday
                .where((sample) => sample.value.isFinite)
                .map((sample) => PressurePoint(sample.time, sample.value)),
          );
      }
      final startOfDay = DateTime(now.year, now.month, now.day);
      final midnightUtc = startOfDay.toUtc();
      var window = const <TemperatureSample>[];
      try {
        window = await client.temperaturesBetween(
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
        AppLog.instance.warn(
          'Five minute station history lookup failed '
          '(${error.runtimeType})',
        );
      }
      if (!_runtimeIsCurrent(runtime)) {
        return;
      }
      final today = <TemperatureSample>[
        for (final sample in window)
          if (!sample.time.toUtc().isBefore(startOfDay.toUtc())) sample,
      ];
      var measuredToday = today;
      var exactToday = const <TemperatureSample>[];
      try {
        final dayEnd = startOfDay.add(const Duration(days: 1));
        final wantedEnd = now.toUtc().add(const Duration(minutes: 5));
        final exact = await client.temperaturesBetween(
          stationId,
          startOfDay.toUtc(),
          wantedEnd.isBefore(dayEnd) ? wantedEnd : dayEnd,
          bucket: 1,
          wantedFields: const <String>[
            'timestamp',
            'air_temp',
            'sea_level_pressure',
            'station_pressure',
          ],
        );
        if (!_runtimeIsCurrent(runtime)) {
          return;
        }
        final rows = <TemperatureSample>[
          for (final sample in exact)
            if (_isToday(sample.time)) sample,
        ];
        if (rows.isNotEmpty) {
          exactToday = rows;
          measuredToday = <TemperatureSample>[...rows, ...today]
            ..sort((a, b) => a.time.compareTo(b.time));
        }
        if (rows.isEmpty) {
          needOneMinuteRetry = true;
        }
      } catch (error) {
        AppLog.instance.warn(
          'One minute temperature lookup failed (${error.runtimeType})',
        );
        needOneMinuteRetry = true;
      }
      var beforeMidnight = const <TemperatureSample>[];
      if (now.hour < 3) {
        try {
          final before = await client.temperaturesBetween(
            stationId,
            startOfDay.toUtc().subtract(
              const Duration(hours: 3, minutes: 30),
            ),
            startOfDay.toUtc(),
            bucket: 1,
            wantedFields: const <String>[
              'timestamp',
              'air_temp',
              'sea_level_pressure',
              'station_pressure',
            ],
          );
          if (!_runtimeIsCurrent(runtime)) {
            return;
          }
          beforeMidnight = <TemperatureSample>[
            for (final sample in before)
              if (sample.time.toUtc().isBefore(midnightUtc)) sample,
          ];
        } catch (error) {
          AppLog.instance.warn(
            'One minute midnight temperature lookup failed '
            '(${error.runtimeType})',
          );
          needOneMinuteRetry = true;
        }
        if (beforeMidnight.isEmpty) {
          needOneMinuteRetry = true;
        }
      }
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
      final uniqueRows = minuteSamples(granular);
      double? historyPressureFor(TemperatureSample sample) =>
          seaLevelPressureForHistorySample(
            sample,
            elevation: runtime.station?.elevation,
            height: runtime.station?.deviceAgl,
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
          final live = runtime.pressureHistory
              .where(
                (point) =>
                    point.value.isFinite &&
                    point.value > 0 &&
                    point.time.toUtc().isAfter(cutoff),
              )
              .toList(growable: false);
          final merged = <PressurePoint>[...seeded];
          for (final point in live) {
            final minute = point.time.toUtc().millisecondsSinceEpoch ~/ 60000;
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
          runtime.pressureHistory
            ..clear()
            ..addAll(merged);
          runtime.lastSeaLevelPressure ??= seeded.last.value;
        }
      }
      final dayPressure = <PressurePoint>[];
      for (final sample in uniqueRows) {
        final pressure = historyPressureFor(sample);
        if (pressure != null && _isToday(sample.time)) {
          dayPressure.add(PressurePoint(sample.time, pressure));
        }
      }
      if (dayPressure.isNotEmpty) {
        final liveDay = runtime.pressureDayHistory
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
        runtime.pressureDayHistory
          ..clear()
          ..addAll(mergedDay);
      }
      final trendRows = trendHistoryFrom(granular);
      if (trendRows.length >= 2) {
        final live = runtime.temperatureHistory
            .where(
              (point) =>
                  (now.toUtc().difference(point.time.toUtc())).abs() <
                  const Duration(minutes: 15),
            )
            .toList(growable: false);
        runtime.temperatureHistory
          ..clear()
          ..addAll(trendRows)
          ..addAll(live)
          ..sort((a, b) => a.time.compareTo(b.time));
        while (runtime.temperatureHistory.length > 2000) {
          runtime.temperatureHistory.removeAt(0);
        }
      }
      final points = <TemperatureSample>[...measuredToday];
      final high = dayExtremeFrom(points, high: true);
      final low = dayExtremeFrom(points, high: false);
      if (high != null) {
        runtime.todayHighMeasured = high;
      }
      if (low != null) {
        runtime.todayLowMeasured = low;
      }
      if (needOneMinuteRetry) {
        _scheduleStationHistoryRetry(runtime);
      } else {
        runtime.historyRetryCount = 0;
      }
      if (!_disposed) {
        notifyListeners();
      }
    } catch (error) {
      AppLog.instance.warn(
        'Temperature history lookup failed (${error.runtimeType})',
      );
    }
  }
  */

  // FB Changed (20261226): the temperature history of one bound station. It
  // uses the shared loader above with the account client and the runtime's
  // station id, and drops a reply that comes after the runtime left the
  // layout.
  Future<void> loadTemperatureHistoryFor(StationRuntime runtime) async {
    if (runtime.isLegacy) {
      // FB Changed (20261226): the old delegation lines are kept, commented,
      // for history.
      // await _loadTemperatureHistory();
      await _loadTemperatureHistory();
      return;
    }
    final sourceId = runtime.key.sourceId;
    final stationId = runtime.key.stationId;
    _stationHistoryRetries.remove(runtime.key.id)?.cancel();
    try {
      final client = await _clientForSource(sourceId);
      if (client == null) {
        return;
      }
      // FB Changed (20261226): the shared loader does the whole history read
      // and write for this runtime.
      await _loadTemperatureHistory(
        targetRuntime: runtime,
        client: client,
        stationIdOverride: stationId,
        stillCurrent: () => _runtimeIsCurrent(runtime),
      );
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old lines are kept, commented, for history.
      // AppLog.instance.warn(
      //   'Temperature history lookup failed (${error.runtimeType})',
      // );
      AppLog.instance.warn(
        'Temperature tile: history lookup failed (${error.runtimeType})',
      );
    }
  }

  // FB Changed (20261226): the short one minute history retry of one runtime,
  // five minutes apart and three tries at most, like the legacy retry.
  void _scheduleStationHistoryRetry(StationRuntime runtime) {
    final id = runtime.key.id;
    _stationHistoryRetries.remove(id)?.cancel();
    if (_disposed || !_runtimeIsCurrent(runtime)) {
      return;
    }
    if (runtime.historyRetryCount >= 3) {
      return;
    }
    runtime.historyRetryCount++;
    try {
      _stationHistoryRetries[id] = Timer(const Duration(minutes: 5), () {
        _stationHistoryRetries.remove(id);
        unawaited(loadTemperatureHistoryFor(runtime));
      });
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name.
      // The old line is kept, commented, for history.
      // AppLog.instance.warn('History retry could not start: $error');
      AppLog.instance.warn(
        'Temperature tile: history retry could not start: $error',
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
        // FB Changed (20261228): saved accounts took over while the request
        // ran, so a late answer must not mark the hidden legacy entry. These
        // lines are new.
        if (profile.stationSources.isNotEmpty) {
          return;
        }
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
      // FB Changed (20261228): the warning now names the tiles that use the
      // station statistics. The old lines are kept, commented, for history.
      // AppLog.instance.warn(
      //   'Lightning statistics failed (${error.runtimeType})',
      // );
      AppLog.instance.warn(
        'Lightning/Rain/Wind tiles: station statistics fetch failed '
        '(${error.runtimeType})',
      );
      // FB Changed (20261228): saved accounts took over while the request ran,
      // so a late failure must not mark the hidden legacy entry. These lines
      // are new.
      if (profile.stationSources.isNotEmpty) {
        return;
      }
      lightningStatsMessage = 'Lightning statistics are not available';
      // FB Changed (20261228): the health message now keeps the masked cause,
      // so the footer Data status dialog shows why the statistics failed. The
      // old line is kept, commented, for history.
      // health.markError('lightning', lightningStatsMessage!);
      health.markError(
        'lightning',
        '$lightningStatsMessage: ${_causeText(error)}',
      );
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
      // FB Changed (20261228): the warning now names the tiles that use the
      // station statistics. The old line is kept, commented, for history.
      // AppLog.instance.warn('Lightning stats retry could not start: $error');
      AppLog.instance.warn(
        'Lightning/Rain/Wind tiles: stats retry could not start: $error',
      );
    }
  }

  // FB Changed (20261226): reads the station statistics for one bound station
  // with its account client. The busy flag, the message and the health entry
  // belong to that runtime only. The legacy _loadLightningStats above stays for
  // the old single station path.
  Future<void> loadLightningStatsFor(StationRuntime runtime) async {
    if (runtime.isLegacy) {
      await _loadLightningStats();
      return;
    }
    final sourceId = runtime.key.sourceId;
    final pauseKey = 'weatherflow:$sourceId';
    if (runtime.busyLightning ||
        !_statsWantedForRuntime(runtime) ||
        _isPaused(pauseKey)) {
      return;
    }
    runtime.busyLightning = true;
    try {
      final client = await _clientForSource(sourceId);
      if (client == null) {
        return;
      }
      final stats = await client.stationStats(
        runtime.key.stationId,
        timezoneOffsetMinutes: runtime.station?.timezoneOffsetMinutes,
      );
      if (!_runtimeIsCurrent(runtime)) {
        return;
      }
      if (stats != null) {
        _stationStatsRetries.remove(runtime.key.id)?.cancel();
        runtime.statsRetryCount = 0;
        runtime.lightningStats = stats;
        runtime.lightningStatsTime = _now();
        runtime.lightningStatsMessage = null;
        runtime.health.markOk(
          runtime.statsHealthId,
          message: 'Rain totals and strike counts',
          staleAfter: const Duration(minutes: 40),
        );
      } else {
        runtime.lightningStatsMessage = 'Lightning statistics are not readable';
        runtime.health.markError(
          runtime.statsHealthId,
          runtime.lightningStatsMessage!,
        );
        _scheduleStationStatsRetry(runtime);
      }
      if (!_disposed) {
        notifyListeners();
      }
    } on RateLimited catch (error) {
      _pauseFor(pauseKey, error);
      final wait = error.retryAt.difference(DateTime.now());
      _scheduleStationStatsRetry(
        runtime,
        after: wait > Duration.zero ? wait + const Duration(seconds: 5) : null,
      );
    } on WeatherFlowException catch (error) {
      // FB Changed (20261228): the warning now names the tiles that use the
      // station statistics. The old lines are kept, commented, for history.
      // AppLog.instance.warn(
      //   'Lightning statistics failed (${error.runtimeType})',
      // );
      AppLog.instance.warn(
        'Lightning/Rain/Wind tiles: station statistics fetch failed '
        '(${error.runtimeType})',
      );
      runtime.lightningStatsMessage = 'Lightning statistics are not available';
      // FB Changed (20261228): the health message now keeps the service reason,
      // so the footer Data status dialog shows why the statistics failed. The
      // old lines are kept, commented, for history.
      // runtime.health.markError(
      //   runtime.statsHealthId,
      //   runtime.lightningStatsMessage!,
      // );
      runtime.health.markError(
        runtime.statsHealthId,
        '${runtime.lightningStatsMessage!}: ${error.message}',
      );
      if (error.fatal) {
        _markSourceAuthError(sourceId, error.message);
      }
      if (!_disposed) {
        notifyListeners();
      }
      if (!error.fatal) {
        _scheduleStationStatsRetry(runtime);
      }
    } catch (error) {
      // FB Changed (20261228): the warning now names the tiles that use the
      // station statistics. The old lines are kept, commented, for history.
      // AppLog.instance.warn(
      //   'Lightning statistics failed (${error.runtimeType})',
      // );
      AppLog.instance.warn(
        'Lightning/Rain/Wind tiles: station statistics fetch failed '
        '(${error.runtimeType})',
      );
      runtime.lightningStatsMessage = 'Lightning statistics are not available';
      // FB Changed (20261228): the health message now keeps the masked cause,
      // so the footer Data status dialog shows why the statistics failed. The
      // old lines are kept, commented, for history.
      // runtime.health.markError(
      //   runtime.statsHealthId,
      //   runtime.lightningStatsMessage!,
      // );
      runtime.health.markError(
        runtime.statsHealthId,
        '${runtime.lightningStatsMessage!}: ${_causeText(error)}',
      );
      if (!_disposed) {
        notifyListeners();
      }
      _scheduleStationStatsRetry(runtime);
    } finally {
      runtime.busyLightning = false;
    }
  }

  // FB Changed (20261226): plan a short retry for the statistics of one
  // station runtime. The wait grows from 1 to 2 and then 5 minutes, like the
  // legacy retry. The timer stops with the app or when the runtime is gone.
  void _scheduleStationStatsRetry(StationRuntime runtime, {Duration? after}) {
    final id = runtime.key.id;
    _stationStatsRetries.remove(id)?.cancel();
    if (_disposed ||
        !_runtimeIsCurrent(runtime) ||
        !_statsWantedForRuntime(runtime)) {
      return;
    }
    runtime.statsRetryCount++;
    final backoff = runtime.statsRetryCount <= 1
        ? const Duration(minutes: 1)
        : runtime.statsRetryCount == 2
        ? const Duration(minutes: 2)
        : const Duration(minutes: 5);
    final delay = after != null && after > backoff ? after : backoff;
    try {
      _stationStatsRetries[id] = Timer(delay, () {
        _stationStatsRetries.remove(id);
        unawaited(loadLightningStatsFor(runtime));
      });
    } catch (error) {
      // FB Changed (20261228): the warning now names the tiles that use the
      // station statistics. The old line is kept, commented, for history.
      // AppLog.instance.warn('Lightning stats retry could not start: $error');
      AppLog.instance.warn(
        'Lightning/Rain/Wind tiles: stats retry could not start: $error',
      );
    }
  }

  // FB Changed (20261226): true when any active tile bound to this station is a
  // lightning, rain or wind tile. The legacy getters above stay for the old
  // single station tests.
  bool _statsWantedForRuntime(StationRuntime runtime) {
    if (runtime.isLegacy) {
      return statsWanted;
    }
    final current = layout;
    if (current == null) {
      return false;
    }
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type != 'lightning' &&
            tile.type != 'rain' &&
            tile.type != 'wind') {
          continue;
        }
        final key = stationKeyForTile(tile);
        if (key == runtime.key) {
          return true;
        }
      }
    }
    return false;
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
        // FB Changed (20261226): every active station runtime polls its own
        // station on its own account.
        for (final runtime in _activeSourceRuntimes()) {
          unawaited(pollWeatherFor(runtime));
        }
        health.sweep(const Duration(minutes: 15));
      }),
    );
    _timers.add(
      Timer.periodic(const Duration(minutes: 30), (_) {
        unawaited(_loadTemperatureHistory());
        // FB Changed (20261226): history for every active station runtime.
        for (final runtime in _activeSourceRuntimes()) {
          unawaited(loadTemperatureHistoryFor(runtime));
        }
      }),
    );
    // FB Changed (20261214): the statistics change slowly, so one read every
    // half hour is enough. A failure keeps the last good totals.
    _timers.add(
      Timer.periodic(const Duration(minutes: 30), (_) {
        unawaited(_loadLightningStats());
        // FB Changed (20261226): stats for every active station runtime whose
        // bound tiles need them.
        for (final runtime in _activeSourceRuntimes()) {
          if (_statsWantedForRuntime(runtime)) {
            unawaited(loadLightningStatsFor(runtime));
          }
        }
      }),
    );
    _timers.add(
      Timer.periodic(const Duration(minutes: 15), (_) {
        unawaited(pollForecast());
        // FB Changed (20261226): forecast for every active station runtime.
        for (final runtime in _activeSourceRuntimes()) {
          unawaited(pollForecastFor(runtime));
        }
      }),
    );
    _timers.add(
      Timer.periodic(
        Duration(seconds: _refreshFor('alerts', 300)),
        // FB Changed (20261226): old single-location callback line kept,
        // commented, for history. Every active location runtime polls its own
        // alerts now.
        // (_) => unawaited(pollAlerts()),
        (_) {
          for (final location in _activeLocationRuntimes()) {
            unawaited(pollAlertsFor(location));
          }
        },
      ),
    );
    _timers.add(
      Timer.periodic(
        Duration(seconds: _refreshFor('radar', 300)),
        // FB Changed (20261226): old single-feed callback line kept,
        // commented, for history. Every radar tile feed polls its own point.
        // (_) => unawaited(pollRadar()),
        (_) => _pollActiveRadarFeeds(),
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
        // FB Changed (20261226): old callback line kept, commented, for
        // history. Every local radar tile feed polls its own point.
        // (_) => unawaited(pollLocalRadar()),
        (_) => _pollActiveLocalRadarFeeds(),
      ),
    );
    // FB Changed (20261228): the NWS alert overlays have their own two-minute
    // timer while a local radar map view is visible. It does not poll the
    // radar frames. The old inline timer block is kept, commented, for history.
    /*
    _timers.add(
      Timer.periodic(localRadarAlertsRefreshInterval, (_) {
        unawaited(pollLocalRadarAlertOverlays());
      }),
    );
    */
    _addLocalRadarAlertOverlayTimer();
    _timers.add(
      Timer.periodic(
        Duration(seconds: _refreshFor('satellite', 600)),
        // FB Changed (20261226): old callback line kept, commented, for
        // history. Every satellite tile feed polls its own point.
        // (_) => unawaited(pollSatellite()),
        (_) => _pollActiveSatelliteFeeds(),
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
        // FB Changed (20261226): old single-location callback line kept,
        // commented, for history. Every active location runtime polls its own
        // air quality now.
        // (_) => unawaited(pollAir()),
        (_) {
          for (final location in _activeLocationRuntimes()) {
            unawaited(pollAirFor(location));
          }
        },
      ),
    );
    // FB Changed (20261228): refresh the Open-Meteo forecast every 30 minutes
    // for each location runtime that has an Open-Meteo tile. These lines are
    // new and follow the air quality timer.
    _timers.add(
      Timer.periodic(
        Duration(seconds: _refreshFor('openMeteo', 1800)),
        (_) {
          for (final location in _activeLocationRuntimes()) {
            if (_openMeteoWantedFor(location)) {
              unawaited(pollOpenMeteoFor(location));
            }
          }
        },
      ),
    );
    // FB Changed (20261220): the ISS orbit record refreshes every six hours,
    // as CelesTrak asks. Between fetches the pass list uses the saved record.
    _timers.add(
      Timer.periodic(
        issTleRefresh,
        // FB Changed (20261226): old single-location callback line kept,
        // commented, for history. Every active location runtime calculates
        // its own ISS passes now.
        // (_) => unawaited(pollIss()),
        (_) {
          for (final location in _activeLocationRuntimes()) {
            unawaited(pollIssFor(location));
          }
        },
      ),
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
      // FB Changed (20261226): the old single-location start calls are kept,
      // commented, for history. The loops below poll every active location
      // runtime once at start.
      // unawaited(pollAlerts());
      for (final location in _activeLocationRuntimes()) {
        unawaited(pollAlertsFor(location));
      }
      // FB Changed (20261226): old single-feed start lines are kept,
      // commented, for history. Every tile feed starts its own poll.
      // unawaited(pollRadar());
      // unawaited(pollLocalRadar());
      _pollActiveRadarFeeds();
      _pollActiveLocalRadarFeeds();
      // FB Changed (20261220): calculate the ISS pass list at start when the
      // layout has an ISS tile.
      // FB Changed (20261226): old start line kept, commented, for history.
      // unawaited(pollIss());
      for (final location in _activeLocationRuntimes()) {
        unawaited(pollIssFor(location));
      }
      // FB Changed (20261225): load the Santa route at start when the layout
      // has a Santa tile.
      unawaited(pollSanta());
      // FB Changed (20261226): old start line kept, commented, for history.
      // unawaited(pollSatellite());
      _pollActiveSatelliteFeeds();
      unawaited(pollStorms());
      // FB Changed (20261226): old start line kept, commented, for history.
      // unawaited(pollAir());
      for (final location in _activeLocationRuntimes()) {
        unawaited(pollAirFor(location));
      }
      // FB Changed (20261228): start the Open-Meteo poll at start only for a
      // location runtime that has an Open-Meteo tile. These lines are new.
      for (final location in _activeLocationRuntimes()) {
        if (_openMeteoWantedFor(location)) {
          unawaited(pollOpenMeteoFor(location));
        }
      }
    }
  }

  // FB Changed (20261226): starts the poll of every distinct radar tile feed.
  // FB Changed (20261230): the optional pending list collects poll futures so a
  // Data status retry can close when no tile starts a poll. The old signature
  // is kept, commented, for history. This parameter is new.
  // void _pollActiveRadarFeeds() {
  void _pollActiveRadarFeeds({List<Future<void>>? pending}) {
    final current = layout;
    if (current == null) {
      return;
    }
    final seen = <String>{};
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type != 'radar') {
          continue;
        }
        final runtime = locationRuntimeForTile(tile);
        final option = tile.optionString('source', '');
        if (!seen.add(imageFeedKey('radar', runtime.key, option))) {
          continue;
        }
        // FB Changed (20261230): keep the poll future for a retry when asked.
        // The old line is kept, commented, for history.
        // unawaited(pollRadarFor(runtime, option, 'radar'));
        final poll = pollRadarFor(runtime, option, 'radar');
        if (pending != null) {
          pending.add(poll);
        } else {
          unawaited(poll);
        }
      }
    }
  }

  // FB Changed (20261226): starts the poll of every distinct satellite feed.
  // FB Changed (20261230): the optional pending list collects poll futures so a
  // Data status retry can close when no tile starts a poll. The old signature
  // is kept, commented, for history. This parameter is new.
  // void _pollActiveSatelliteFeeds() {
  void _pollActiveSatelliteFeeds({List<Future<void>>? pending}) {
    final current = layout;
    if (current == null) {
      return;
    }
    final seen = <String>{};
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type != 'satellite') {
          continue;
        }
        final runtime = locationRuntimeForTile(tile);
        final option = tile.optionString('source', '');
        if (!seen.add(imageFeedKey('satellite', runtime.key, option))) {
          continue;
        }
        // FB Changed (20261230): keep the poll future for a retry when asked.
        // The old line is kept, commented, for history.
        // unawaited(pollSatelliteFor(runtime, option));
        final poll = pollSatelliteFor(runtime, option);
        if (pending != null) {
          pending.add(poll);
        } else {
          unawaited(poll);
        }
      }
    }
  }

  // FB Changed (20261226): starts the poll of every distinct local radar feed.
  // FB Changed (20261230): the optional pending list collects poll futures so a
  // Data status retry can close when no tile starts a poll. The old signature
  // is kept, commented, for history. This parameter is new.
  // void _pollActiveLocalRadarFeeds() {
  void _pollActiveLocalRadarFeeds({List<Future<void>>? pending}) {
    final current = layout;
    if (current == null) {
      return;
    }
    final seen = <String>{};
    for (final page in current.pages) {
      for (final tile in page.tiles) {
        if (tile.type != 'localRadar') {
          continue;
        }
        final runtime = locationRuntimeForTile(tile);
        if (!seen.add(runtime.key.id)) {
          continue;
        }
        // FB Changed (20261230): keep the poll future for a retry when asked.
        // The old line is kept, commented, for history.
        // unawaited(pollLocalRadarFor(runtime));
        final poll = pollLocalRadarFor(runtime);
        if (pending != null) {
          pending.add(poll);
        } else {
          unawaited(poll);
        }
      }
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
  // FB Changed (20261226): the source lookup now takes the tile point, so two
  // location tiles pick the source that covers their own point. The old
  // signature line is kept, commented, for history.
  // SourceSpec? _sourceFor(String kind, {String? wanted}) {
  SourceSpec? _sourceFor(String kind, {LatLng? point, String? wanted}) {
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
    // FB Changed (20261226): the old line read the station point. The caller
    // now passes the point of the location it resolves for.
    // final point = stationPoint;
    final target = point;
    for (final item in registry.enabled) {
      if (target == null ||
          item.bounds == null ||
          item.bounds!.contains(target)) {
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

  // FB Changed (20261230): retries one failed or paused health source. It clears
  // the matching pause, restarts the socket or poll for that source, and keeps
  // every error inside the log so the Data status dialog stays alive. This
  // method is new.
  Future<void> retryHealthSource(String id) async {
    try {
      // FB Changed (20261230): the retry path now runs through the dispatcher
      // below, so each source kind has one clear retry owner. The old body
      // lines are kept, commented, for history.
      /*
      final clean = id.trim();
      if (clean.isEmpty) {
        return;
      }
      final parts = clean.split(':');
      final kind = parts.first;
      // FB Changed (20261230): the Local radar alerts row retries the alert
      // layers themselves. Pause keys live under localRadar:<layer id>, so
      // clear both, mark retry progress and poll the alert overlays. This block
      // is new.
      if (kind == 'localRadarAlerts') {
        _pauseUntil.remove('localRadar:nws_alert_warnings');
        _pauseUntil.remove('localRadar:nws_alert_hazards');
        health.beginRetry(clean);
        await pollLocalRadarAlertOverlays();
        if (!_disposed) {
          // FB Changed (20261230): when no local radar view is active, no
          // alert refresh runs, so close the retry progress here instead of
          // leaving it open. These lines are new.
          SourceHealth? row;
          for (final item in health.items) {
            if (item.id == clean) {
              row = item;
              break;
            }
          }
          if (row != null && row.retrying) {
            if (!profile.showLocalRadarAlerts) {
              health.markDisabled(clean, 'Local radar alerts are off');
            } else {
              health.endRetry(
                clean,
                'Retry requested; no local radar view is active',
              );
            }
          }
          notifyListeners();
        }
        return;
      }
      // FB Changed (20261230): clear every pause key for this source row,
      // including per-feed keys such as radar:<id>, localRadar:<id> and
      // localRadar:<layerId>, so Retry now restarts a paused feed. The old
      // lines are kept, commented, for history.
      // Clear the pause for this source and for its account, when one exists.
      // _pauseUntil.remove(kind);
      // _pauseUntil.remove(clean);
      // if (parts.length >= 2) {
      //   _pauseUntil.remove('$kind:${parts[1]}');
      // }
      final retrySourceId = parts.length >= 2 ? parts[1] : '';
      final retryPauseKeys = _pauseUntil.keys.where((key) {
        if (key == kind || key == clean) {
          return true;
        }
        if (kind == 'weatherflow' || kind == 'lightning') {
          if (key == 'weatherflow' ||
              key == 'forecast' ||
              key == 'lightning') {
            return true;
          }
          if (retrySourceId.isEmpty) {
            return key.startsWith('weatherflow:');
          }
          return key == 'weatherflow:$retrySourceId';
        }
        if (key.startsWith('$kind:')) {
          if (retrySourceId.isEmpty) {
            return true;
          }
          return key == '$kind:$retrySourceId';
        }
        return false;
      }).toList(growable: false);
      for (final key in retryPauseKeys) {
        _pauseUntil.remove(key);
      }
      // FB Changed (20261230): mark retry progress on this row until the next
      // good read or error. These lines are new.
      health.beginRetry(kind);
      if (clean != kind) {
        health.beginRetry(clean);
      }
      if (kind == 'weatherflow' || kind == 'lightning') {
        // FB Changed (20261230): a live station or lightning retry now tracks
        // whether any socket or poll really starts, so it can close retry
        // progress when neither starts. These lines are new.
        var socketStarted = false;
        final stationPending = <Future<void>>[];
        // FB Changed (20261230): the pause keys for this source were already
        // cleared by retryPauseKeys above, so these duplicate removals are no
        // longer needed. The old lines are kept, commented, for history.
        // _pauseUntil.remove('weatherflow');
        // if (parts.length >= 2) {
        //   _pauseUntil.remove('weatherflow:${parts[1]}');
        // }
        final sourceId = parts.length >= 2 ? parts[1] : '';
        if (sourceId.isNotEmpty) {
          final socket = _sourceSockets[sourceId];
          if (socket != null) {
            // FB Changed (20261230): the retry helper starts the socket and
            // reports whether it started. The old line is kept, commented, for
            // history.
            // socket.start();
            if (_retryStartSocket(socket)) {
              socketStarted = true;
            }
          } else {
            // FB Changed (20261230): socket sync may or may not build and start
            // an account socket, so the row checks the map after the sync. The
            // old line is kept, commented, for history.
            // _syncSourceSockets();
            // FB Changed (20261230): a sync error is logged and keeps the retry
            // closable instead of leaving Retry in progress open. These lines
            // are new.
            try {
              _syncSourceSockets();
            } catch (error) {
              AppLog.instance.warn(
                'Data status retry socket sync failed: $error',
              );
            }
            if (_sourceSockets.containsKey(sourceId)) {
              socketStarted = true;
            }
          }
          var matched = false;
          for (final runtime in _activeSourceRuntimes()) {
            if (runtime.key.sourceId != sourceId) {
              continue;
            }
            matched = true;
            // FB Changed (20261230): each poll starts through the retry helper,
            // so a started poll is tracked and a skipped poll starts no work.
            // The old lines are kept, commented, for history.
            // unawaited(pollWeatherFor(runtime));
            // unawaited(pollForecastFor(runtime));
            _retryStartPoll(
              stationPending,
              () => runtime.busyWeather,
              () => pollWeatherFor(runtime),
            );
            _retryStartPoll(
              stationPending,
              () => runtime.busyForecast,
              () => pollForecastFor(runtime),
            );
            // FB Changed (20261230): the Lightning Stats loop below already
            // loads the stats for this source, so this inner duplicate load is
            // no longer needed. The old lines are kept, commented, for
            // history.
            // if (kind == 'lightning' && _statsWantedForRuntime(runtime)) {
            //   unawaited(loadLightningStatsFor(runtime));
            // }
          }
          if (!matched) {
            // FB Changed (20261230): the legacy polls start through the retry
            // helper, so a skipped poll counts as no poll. The old lines are
            // kept, commented, for history.
            // unawaited(pollWeather());
            // unawaited(pollForecast());
            _retryStartPoll(
              stationPending,
              () => _busyWeather,
              () => pollWeather(),
            );
            _retryStartPoll(
              stationPending,
              () => _busyForecast,
              () => pollForecast(),
            );
          }
        } else {
          if (profile.stationSources.isEmpty) {
            final legacy = _socket;
            if (legacy != null) {
              // FB Changed (20261230): record a started legacy socket. The old
              // line is kept, commented, for history.
              // legacy.start();
              if (_retryStartSocket(legacy)) {
                socketStarted = true;
              }
            } else if (station != null) {
              // FB Changed (20261230): start the legacy socket in a guard, so a
              // failed start still lets the retry close. The old line is kept,
              // commented, for history.
              // _startSocket(station!);
              var startOk = false;
              try {
                _startSocket(station!);
                startOk = true;
              } catch (error) {
                AppLog.instance.warn(
                  'Data status retry socket failed to start: $error',
                );
              }
              if (startOk && _socket != null) {
                socketStarted = true;
              }
            }
            // FB Changed (20261230): the legacy polls start through the retry
            // helper. The old lines are kept, commented, for history.
            // unawaited(pollWeather());
            // unawaited(pollForecast());
            _retryStartPoll(
              stationPending,
              () => _busyWeather,
              () => pollWeather(),
            );
            _retryStartPoll(
              stationPending,
              () => _busyForecast,
              () => pollForecast(),
            );
          } else {
            for (final socket in _sourceSockets.values) {
              // FB Changed (20261230): record each started account socket. The
              // old line is kept, commented, for history.
              // socket.start();
              if (_retryStartSocket(socket)) {
                socketStarted = true;
              }
            }
            // FB Changed (20261230): socket sync may build and start account
            // sockets, so the map is checked after it. The old line is kept,
            // commented, for history.
            // _syncSourceSockets();
            // FB Changed (20261230): a sync error is logged and keeps the retry
            // closable instead of leaving Retry in progress open. These lines
            // are new.
            try {
              _syncSourceSockets();
            } catch (error) {
              AppLog.instance.warn(
                'Data status retry socket sync failed: $error',
              );
            }
            if (_sourceSockets.isNotEmpty) {
              socketStarted = true;
            }
            for (final runtime in _activeSourceRuntimes()) {
              // FB Changed (20261230): each runtime poll starts through the
              // retry helper. The old lines are kept, commented, for history.
              // unawaited(pollWeatherFor(runtime));
              // unawaited(pollForecastFor(runtime));
              _retryStartPoll(
                stationPending,
                () => runtime.busyWeather,
                () => pollWeatherFor(runtime),
              );
              _retryStartPoll(
                stationPending,
                () => runtime.busyForecast,
                () => pollForecastFor(runtime),
              );
            }
          }
        }
        if (kind == 'lightning') {
          for (final runtime in _activeSourceRuntimes()) {
            if (sourceId.isEmpty || runtime.key.sourceId == sourceId) {
              if (_statsWantedForRuntime(runtime)) {
                // FB Changed (20261230): the stats poll starts through the
                // retry helper. The old line is kept, commented, for history.
                // unawaited(loadLightningStatsFor(runtime));
                _retryStartPoll(
                  stationPending,
                  () => runtime.busyLightning,
                  () => loadLightningStatsFor(runtime),
                );
              }
            }
          }
          // FB Changed (20261230): the legacy stats poll starts through the
          // retry helper. The old line is kept, commented, for history.
          // unawaited(_loadLightningStats());
          _retryStartPoll(
            stationPending,
            () => _busyLightning,
            () => _loadLightningStats(),
          );
        }
        // FB Changed (20261230): close retry progress when this retry starts no
        // socket or poll, or when started polls finish without a health result,
        // so the row cannot stay on Retry in progress.... Only a live station
        // row receives socket results, so a started socket keeps only that row
        // open. These lines are new.
        final retryPollStarted = stationPending.isNotEmpty;
        _finishRetryWhenIdle(
          clean,
          kind,
          stationPending,
          socketStarted: kind == 'weatherflow' && socketStarted,
          idleResult: retryPollStarted || socketStarted
              ? 'Retry finished without a result'
              : 'No socket or poll to retry',
        );
        if (!_disposed) {
          notifyListeners();
        }
        return;
      }
      // FB Changed (20261230): collect each poll future for this retry, so a
      // retry with no active view closes instead of staying in progress. This
      // list is new.
      final pending = <Future<void>>[];
      switch (kind) {
        case 'alerts':
          for (final location in _activeLocationRuntimes()) {
            // FB Changed (20261230): keep the poll future for the retry finish
            // check. The old line is kept, commented, for history.
            // unawaited(pollAlertsFor(location));
            pending.add(pollAlertsFor(location));
          }
          break;
        case 'radar':
          // FB Changed (20261230): pass the pending list to the poll start. The
          // old line is kept, commented, for history.
          // _pollActiveRadarFeeds();
          _pollActiveRadarFeeds(pending: pending);
          break;
        case 'localRadar':
          // FB Changed (20261230): pass the pending list to the poll start. The
          // old line is kept, commented, for history.
          // _pollActiveLocalRadarFeeds();
          _pollActiveLocalRadarFeeds(pending: pending);
          // FB Changed (20261230): the radar poll refreshes the alert layers
          // after it clears their pause, so no separate overlay poll is needed.
          // The old break line is kept, commented, for history.
          // break;
          break;
        case 'satellite':
          // FB Changed (20261230): pass the pending list to the poll start. The
          // old line is kept, commented, for history.
          // _pollActiveSatelliteFeeds();
          _pollActiveSatelliteFeeds(pending: pending);
          break;
        case 'cyclone':
          // FB Changed (20261230): keep the poll future for the retry finish
          // check. The old line is kept, commented, for history.
          // unawaited(pollStorms());
          pending.add(pollStorms());
          break;
        case 'air':
          for (final location in _activeLocationRuntimes()) {
            // FB Changed (20261230): keep the poll future for the retry finish
            // check. The old line is kept, commented, for history.
            // unawaited(pollAirFor(location));
            pending.add(pollAirFor(location));
          }
          break;
        case 'openMeteo':
          for (final location in _activeLocationRuntimes()) {
            if (_openMeteoWantedFor(location)) {
              // FB Changed (20261230): keep the poll future for the retry finish
              // check. The old line is kept, commented, for history.
              // unawaited(pollOpenMeteoFor(location));
              pending.add(pollOpenMeteoFor(location));
            }
          }
          break;
        case 'iss':
          for (final location in _activeLocationRuntimes()) {
            // FB Changed (20261230): keep the poll future for the retry finish
            // check. The old line is kept, commented, for history.
            // unawaited(pollIssFor(location));
            pending.add(pollIssFor(location));
          }
          break;
        case 'santa':
          // FB Changed (20261230): keep the poll future for the retry finish
          // check. The old line is kept, commented, for history.
          // unawaited(pollSanta());
          pending.add(pollSanta());
          break;
        default:
          AppLog.instance.warn('Data source retry skipped for $clean');
          return;
      }
      // FB Changed (20261230): close retry progress when no poll started or
      // every poll returned without a health result. This call is new.
      _finishRetryWhenIdle(clean, kind, pending);
      if (!_disposed) {
        notifyListeners();
      }
      */
      // FB Changed (20261230): run the retry through the dispatcher. This line
      // is new.
      await _runHealthSourceRetry(id);
    } catch (error) {
      AppLog.instance.warn('Data source retry failed for $id: $error');
    }
  }

  // FB Changed (20261230): the small retry dispatcher. It clears the pause keys
  // once, runs the single owner for the source kind, then closes retry
  // progress and notifies in one place. Local radar alerts keep their own await
  // path. This method is new.
  Future<void> _runHealthSourceRetry(String id) async {
    final clean = id.trim();
    if (clean.isEmpty) {
      return;
    }
    final parts = clean.split(':');
    final kind = parts.first;
    final sourceId = parts.length >= 2 ? parts[1] : '';
    // FB Changed (20261230): pause clearing now runs directly here. The
    // single-use _clearRetryPauses call is kept, commented, for history.
    // _clearRetryPauses(kind, clean, sourceId);
    final pauseKeys = _pauseUntil.keys
        .where((key) => _retryPauseMatches(kind, clean, sourceId, key))
        .toList(growable: false);
    for (final key in pauseKeys) {
      _pauseUntil.remove(key);
    }
    if (kind == 'localRadarAlerts') {
      await _retryLocalRadarAlerts(clean);
      return;
    }
    health.beginRetry(kind);
    if (clean != kind) {
      health.beginRetry(clean);
    }
    final owner = _retryOwners[kind];
    if (owner == null) {
      AppLog.instance.warn('Data source retry skipped for $clean');
      return;
    }
    // FB Changed (20261230): only the source id is passed now, because the
    // clean and kind fields were unused. The old line is kept, commented, for
    // history.
    // final retry = _SourceRetry(clean: clean, kind: kind, sourceId: sourceId);
    final retry = _SourceRetry(sourceId: sourceId);
    owner(retry);
    final stationKind = _isStationRetryKind(kind);
    _finishRetryWhenIdle(
      clean,
      kind,
      retry.pending,
      socketStarted: kind == 'weatherflow' && retry.socketStarted,
      idleResult: stationKind
          ? (retry.pending.isNotEmpty || retry.socketStarted
                ? 'Retry finished without a result'
                : 'No socket or poll to retry')
          : 'No active view to retry',
    );
    if (!_disposed) {
      notifyListeners();
    }
  }

  // FB Changed (20261230): one retry owner entry for every source kind other
  // than Local radar alerts. Standard owners start their polls into the retry
  // list. The live station and lightning entries use the shared station helper,
  // so both keep one entry here with no repeated socket or poll code. This
  // field is new.
  late final Map<String, void Function(_SourceRetry retry)> _retryOwners =
      <String, void Function(_SourceRetry retry)>{
        'weatherflow': (retry) =>
            _retryStationSource(retry, withStats: false),
        'lightning': (retry) =>
            _retryStationSource(retry, withStats: true),
        'alerts': (retry) =>
            _addLocationRetryPolls(retry.pending, pollAlertsFor),
        'radar': (retry) => _pollActiveRadarFeeds(pending: retry.pending),
        'localRadar': (retry) =>
            _pollActiveLocalRadarFeeds(pending: retry.pending),
        'satellite': (retry) =>
            _pollActiveSatelliteFeeds(pending: retry.pending),
        'cyclone': (retry) => retry.pending.add(pollStorms()),
        'air': (retry) =>
            _addLocationRetryPolls(retry.pending, pollAirFor),
        'openMeteo': (retry) => _addLocationRetryPolls(
          retry.pending,
          pollOpenMeteoFor,
          wanted: _openMeteoWantedFor,
        ),
        'iss': (retry) =>
            _addLocationRetryPolls(retry.pending, pollIssFor),
        'santa': (retry) => retry.pending.add(pollSanta()),
      };

  // FB Changed (20261230): owns the Local radar alerts retry. It marks the row,
  // polls the alert overlays, then closes retry progress when no local radar
  // view ran the poll. This method is new.
  Future<void> _retryLocalRadarAlerts(String clean) async {
    health.beginRetry(clean);
    await pollLocalRadarAlertOverlays();
    if (_disposed) {
      return;
    }
    SourceHealth? row;
    for (final item in health.items) {
      if (item.id == clean) {
        row = item;
        break;
      }
    }
    if (row != null && row.retrying) {
      if (!profile.showLocalRadarAlerts) {
        health.markDisabled(clean, 'Local radar alerts are off');
      } else {
        health.endRetry(
          clean,
          'Retry requested; no local radar view is active',
        );
      }
    }
    notifyListeners();
  }

  // FB Changed (20261230): clears every pause key for one retry row. All source
  // owners use this one helper, so pause handling is written once. This method
  // is new.
  // FB Changed (20261230): this single-use helper was cut. Pause clearing now
  // runs in the dispatcher next to the pause match check. The old lines are
  // kept, commented, for history.
  // void _clearRetryPauses(String kind, String clean, String sourceId) {
  //   final keys = _pauseUntil.keys
  //       .where((key) => _retryPauseMatches(kind, clean, sourceId, key))
  //       .toList(growable: false);
  //   for (final key in keys) {
  //     _pauseUntil.remove(key);
  //   }
  // }

  // FB Changed (20261230): true when a pause key belongs to this retry row.
  // Local radar alerts own their two layer keys. A live station or lightning
  // retry owns the station, forecast and lightning keys and its account
  // weatherflow key. Other kinds own their kind, full row id and matching feed
  // keys. This method is new.
  bool _retryPauseMatches(
    String kind,
    String clean,
    String sourceId,
    String key,
  ) {
    if (kind == 'localRadarAlerts') {
      return key == 'localRadar:nws_alert_warnings' ||
          key == 'localRadar:nws_alert_hazards';
    }
    if (key == kind || key == clean) {
      return true;
    }
    final stationKind = _isStationRetryKind(kind);
    if (stationKind &&
        (key == 'weatherflow' || key == 'forecast' || key == 'lightning')) {
      return true;
    }
    final prefix = stationKind ? 'weatherflow' : kind;
    if (key.startsWith('$prefix:')) {
      return sourceId.isEmpty || key == '$prefix:$sourceId';
    }
    return false;
  }

  // FB Changed (20261230): true for the live station data and station
  // statistics rows that share the station socket and poll helper. This helper
  // is new.
  bool _isStationRetryKind(String kind) =>
      kind == 'weatherflow' || kind == 'lightning';

  // FB Changed (20261230): owner for the live station and lightning retry. It
  // starts the socket, the station polls and, when withStats is true, the
  // lightning statistics polls. The dispatcher closes retry progress in one
  // place. This method is new.
  void _retryStationSource(_SourceRetry retry, {required bool withStats}) {
    // FB Changed (20261230): the account mode is read once, as in the old
    // body, and passed to the socket helper. The old call line is kept,
    // commented, for history.
    // retry.socketStarted = _retryStationSocket(retry);
    final useAccounts = profile.stationSources.isNotEmpty;
    retry.socketStarted = _retryStationSocket(retry, accounts: useAccounts);
    if (retry.sourceId.isNotEmpty) {
      var matched = false;
      for (final runtime in _activeSourceRuntimes()) {
        if (runtime.key.sourceId != retry.sourceId) {
          continue;
        }
        matched = true;
        _startRuntimeRetryPolls(runtime, retry.pending);
      }
      if (!matched) {
        _startLegacyRetryPolls(retry.pending);
      }
    // FB Changed (20261230): reuse the account mode read above. The old line is
    // kept, commented, for history.
    // } else if (profile.stationSources.isEmpty) {
    } else if (!useAccounts) {
      _startLegacyRetryPolls(retry.pending);
    } else {
      for (final runtime in _activeSourceRuntimes()) {
        _startRuntimeRetryPolls(runtime, retry.pending);
      }
    }
    if (withStats) {
      // FB Changed (20261230): the single-use _startLightningRetryPolls helper
      // was cut. Its stats loop now runs here. The old call line is kept,
      // commented, for history.
      // _startLightningRetryPolls(retry.sourceId, retry.pending);
      for (final runtime in _activeSourceRuntimes()) {
        if (retry.sourceId.isNotEmpty &&
            runtime.key.sourceId != retry.sourceId) {
          continue;
        }
        if (!_statsWantedForRuntime(runtime)) {
          continue;
        }
        _retryStartPoll(
          retry.pending,
          () => runtime.busyLightning,
          () => loadLightningStatsFor(runtime),
        );
      }
      _retryStartPoll(
        retry.pending,
        () => _busyLightning,
        () => _loadLightningStats(),
      );
    }
  }

  // FB Changed (20261230): starts the socket for one station or lightning
  // retry and reports whether a connection attempt or retry timer runs. It
  // keeps the account, legacy single station and all account cases in one
  // place. Socket sync errors are logged and count as no started socket. This
  // method is new.
  // FB Changed (20261230): the old signature lines are kept, commented, for
  // history. The new signature takes the account mode already read by the
  // owner.
  // bool _retryStationSocket(_SourceRetry retry) {
  bool _retryStationSocket(_SourceRetry retry, {required bool accounts}) {
    // FB Changed (20261230): the single-use _syncSourceSocketsForRetry helper
    // was cut and folded into this local function. It logs a sync error, so the
    // retry can still close its progress.
    void syncSourceSockets() {
      try {
        _syncSourceSockets();
      } catch (error) {
        AppLog.instance.warn('Data status retry socket sync failed: $error');
      }
    }
    if (retry.sourceId.isNotEmpty) {
      final socket = _sourceSockets[retry.sourceId];
      if (socket != null) {
        return _retryStartSocket(socket);
      }
      // FB Changed (20261230): use the local sync guard. The old call line is
      // kept, commented, for history.
      // _syncSourceSocketsForRetry();
      syncSourceSockets();
      return _sourceSockets.containsKey(retry.sourceId);
    }
    // FB Changed (20261230): use the account mode passed by the owner. The old
    // line is kept, commented, for history.
    // if (profile.stationSources.isEmpty) {
    if (!accounts) {
      final legacy = _socket;
      if (legacy != null) {
        return _retryStartSocket(legacy);
      }
      if (station == null) {
        return false;
      }
      var startOk = false;
      try {
        _startSocket(station!);
        startOk = true;
      } catch (error) {
        AppLog.instance.warn('Data status retry socket failed to start: $error');
      }
      return startOk && _socket != null;
    }
    var started = false;
    for (final socket in _sourceSockets.values) {
      if (_retryStartSocket(socket)) {
        started = true;
      }
    }
    // FB Changed (20261230): use the local sync guard. The old call line is
    // kept, commented, for history.
    // _syncSourceSocketsForRetry();
    syncSourceSockets();
    return started || _sourceSockets.isNotEmpty;
  }

  // FB Changed (20261230): runs the account socket sync for a retry and logs a
  // failure, so the retry can still close its progress. This method is new.
  // FB Changed (20261230): this single-use helper was cut and folded into
  // _retryStationSocket as a local function. The old lines are kept, commented,
  // for history.
  // void _syncSourceSocketsForRetry() {
  //   try {
  //     _syncSourceSockets();
  //   } catch (error) {
  //     AppLog.instance.warn('Data status retry socket sync failed: $error');
  //   }
  // }

  // FB Changed (20261230): starts the weather and forecast polls for one
  // station runtime retry. This method is new.
  void _startRuntimeRetryPolls(
    StationRuntime runtime,
    List<Future<void>> pending,
  ) {
    _retryStartPoll(
      pending,
      () => runtime.busyWeather,
      () => pollWeatherFor(runtime),
    );
    _retryStartPoll(
      pending,
      () => runtime.busyForecast,
      () => pollForecastFor(runtime),
    );
  }

  // FB Changed (20261230): starts the legacy weather and forecast polls for a
  // retry. This method is new.
  void _startLegacyRetryPolls(List<Future<void>> pending) {
    _retryStartPoll(
      pending,
      () => _busyWeather,
      () => pollWeather(),
    );
    _retryStartPoll(
      pending,
      () => _busyForecast,
      () => pollForecast(),
    );
  }

  // FB Changed (20261230): starts the station statistics polls for a lightning
  // retry, one per runtime that needs the statistics and the legacy poll. This
  // method is new.
  // FB Changed (20261230): this single-use helper was cut. The stats loop now
  // runs in _retryStationSource. The old lines are kept, commented, for
  // history.
  // void _startLightningRetryPolls(
  //   String sourceId,
  //   List<Future<void>> pending,
  // ) {
  //   for (final runtime in _activeSourceRuntimes()) {
  //     if (sourceId.isNotEmpty && runtime.key.sourceId != sourceId) {
  //       continue;
  //     }
  //     if (!_statsWantedForRuntime(runtime)) {
  //       continue;
  //     }
  //     _retryStartPoll(
  //       pending,
  //       () => runtime.busyLightning,
  //       () => loadLightningStatsFor(runtime),
  //     );
  //   }
  //   _retryStartPoll(
  //     pending,
  //     () => _busyLightning,
  //     () => _loadLightningStats(),
  //   );
  // }

  // FB Changed (20261230): adds one poll for every active location, with an
  // optional guard for sources that only poll wanted locations. This helper is
  // new.
  void _addLocationRetryPolls(
    List<Future<void>> pending,
    Future<void> Function(LocationRuntime location) poll, {
    bool Function(LocationRuntime location)? wanted,
  }) {
    for (final location in _activeLocationRuntimes()) {
      if (wanted != null && !wanted(location)) {
        continue;
      }
      pending.add(poll(location));
    }
  }

  // FB Changed (20261230): starts one retry poll and adds its future to the
  // pending list only when the poll really runs. A poll that skips because it
  // is busy, paused or has no client starts no work, so this returns false and
  // retry progress can close. Errors are logged and never escape. This method
  // is new.
  bool _retryStartPoll(
    List<Future<void>> pending,
    bool Function() isBusy,
    Future<void> Function() start,
  ) {
    try {
      if (isBusy()) {
        return false;
      }
      final future = start();
      if (isBusy()) {
        pending.add(future);
        return true;
      }
      // FB Changed (20261230): a poll that returned before it set its busy
      // flag started no work. Keep a late error in the log instead of the app
      // zone. These lines are new.
      unawaited(
        future.then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) {
            AppLog.instance.warn('Data status retry poll failed: $error');
          },
        ),
      );
      return false;
    } catch (error) {
      AppLog.instance.warn('Data status retry poll could not start: $error');
      return false;
    }
  }

  // FB Changed (20261230): starts one retry socket and reports whether it
  // started. A start error is logged and counts as no socket start, so retry
  // progress can close. This method is new.
  bool _retryStartSocket(WeatherFlowSocket socket) {
    try {
      socket.start();
      // FB Changed (20261230): count a socket as started only when a
      // connection attempt or retry timer runs. A stopped socket (for example
      // a test run or no device id) or an already live socket starts no new
      // work, so retry progress can close. These lines are new.
      final state = socket.state;
      return state == SocketState.connecting ||
          state == SocketState.waiting;
    } catch (error) {
      AppLog.instance.warn('Data status retry socket failed to start: $error');
      return false;
    }
  }

  // FB Changed (20261230): closes retry progress when a retry starts no poll or
  // every poll returns without a health result, so the row does not stay on
  // Retry in progress.... This method is new.
  // FB Changed (20261230): a live station or lightning retry can now pass
  // whether a socket started and the short result text for a retry with no
  // work. A started socket keeps a live station retry open until a socket
  // result arrives.
  // FB Changed (20261230): the old signature lines are kept, commented, for
  // history. The new signature adds socketStarted and idleResult.
  // void _finishRetryWhenIdle(
  //   String clean,
  //   String kind,
  //   List<Future<void>> pending,
  // ) {
  void _finishRetryWhenIdle(
    String clean,
    String kind,
    List<Future<void>> pending, {
    bool socketStarted = false,
    String idleResult = 'No active view to retry',
  }) {
    void close() {
      if (_disposed) {
        return;
      }
      try {
        for (final id in <String>{clean, kind}) {
          SourceHealth? row;
          for (final item in health.items) {
            if (item.id == id) {
              row = item;
              break;
            }
          }
          if (row != null && row.retrying) {
            // FB Changed (20261230): the short result text is now a parameter.
            // The old line is kept, commented, for history.
            // health.endRetry(id, 'No active view to retry');
            health.endRetry(id, idleResult);
          }
        }
        notifyListeners();
      } catch (error) {
        AppLog.instance.warn('Data status retry finish failed: $error');
      }
    }

    try {
      // FB Changed (20261230): a started socket keeps a live station retry
      // open when no poll runs. The old empty-poll block is kept, commented,
      // for history.
      // if (pending.isEmpty) {
      //   close();
      //   return;
      // }
      // FB Changed (20261230): the earlier empty-poll lines are kept,
      // commented, for history. A started socket now keeps retry progress open
      // until the socket callbacks write the result, even when polls finish.
      // if (pending.isEmpty && !socketStarted) {
      //   close();
      //   return;
      // }
      // if (pending.isEmpty) {
      //   return;
      // }
      if (socketStarted) {
        return;
      }
      if (pending.isEmpty) {
        close();
        return;
      }
      unawaited(
        Future.wait(pending)
            .then<void>(
              (_) {},
              onError: (Object error, StackTrace stackTrace) {
                AppLog.instance.warn(
                  'Data status retry poll failed for $clean: $error',
                );
              },
            )
            .whenComplete(close),
      );
    } catch (error) {
      AppLog.instance.warn('Data status retry finish failed: $error');
    }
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

  // FB Changed (20261230): maps a pause key to its Data status row and stores
  // the pause end time there. This method is new.
  void _noteHealthPause(String key, DateTime retryAt) {
    try {
      var id = key;
      if (key == 'localRadar:nws_alert_warnings' ||
          key == 'localRadar:nws_alert_hazards') {
        id = 'localRadarAlerts';
      } else if (key.startsWith('localRadar:')) {
        id = 'localRadar';
      } else if (key.startsWith('weatherflow:')) {
        id = 'weatherflow';
      } else {
        final colon = key.indexOf(':');
        if (colon > 0) {
          id = key.substring(0, colon);
        }
      }
      health.notePause(id, retryAt);
    } catch (error) {
      AppLog.instance.warn('Data status pause note failed ($error)');
    }
  }

  void _pauseFor(String key, RateLimited error) {
    _pauseUntil[key] = error.retryAt;
    // FB Changed (20261230): the pause end is noted after the error state is
    // written below, because markError clears an old pause end. The old call
    // line is kept, commented, for history.
    // _noteHealthPause(key, error.retryAt);
    final message =
        '${error.message}. Next try at ${clock(error.retryAt.toLocal())}';
    // FB Changed (20261226): a pause for one weather station account pauses
    // only that account. The other accounts keep polling. The pause key is
    // `weatherflow:<sourceId>`.
    if (key.startsWith('weatherflow:')) {
      final sourceId = key.substring('weatherflow:'.length);
      for (final runtime in _stationRuntimes.values) {
        if (runtime.key.sourceId != sourceId) {
          continue;
        }
        runtime.health.markError(runtime.dataHealthId, message);
        runtime.health.markError(runtime.statsHealthId, message);
        runtime.lightningStatsMessage = message;
      }
      // FB Changed (20261230): keep the pause end after the error state on the
      // weather station rows. This line is new.
      _noteHealthPause(key, error.retryAt);
      if (!_disposed) {
        notifyListeners();
      }
      return;
    }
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
      // FB Changed (20261228): a paused Open-Meteo poll shows the pause reason
      // on the default location runtime and in health. This case is new.
      case 'openMeteo':
        openMeteoMessage = message;
        health.ensure('openMeteo', 'Open-Meteo forecast');
        health.markError('openMeteo', message);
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
        // FB Changed (20261228): the warning now starts with the tile name, so
        // every pause log line names its tile. The old line is kept,
        // commented, for history.
        // AppLog.instance.warn(message);
        AppLog.instance.warn('${_pauseTileLabel(key)}: $message');
    }
    // FB Changed (20261230): show the pause end in Data status after the error
    // state is written. This line is new.
    _noteHealthPause(key, error.retryAt);
    notifyListeners();
  }

  // FB Changed (20261228): the tile name for a pause key that falls to the
  // default branch of _pauseFor. It keeps the tile name in every pause log
  // line. This method is new.
  String _pauseTileLabel(String key) {
    if (key == 'forecast') {
      return 'Forecast tile';
    }
    if (key == 'iss') {
      return 'ISS tile';
    }
    if (key == 'santa') {
      return 'Santa tracker tile';
    }
    if (key == 'localRadar' || key.startsWith('localRadar:')) {
      return 'Local radar tile';
    }
    if (key == 'radar' || key.startsWith('radar:')) {
      return 'Radar tile';
    }
    if (key == 'satellite' || key.startsWith('satellite:')) {
      return 'Satellite tile';
    }
    if (key == 'alerts') {
      return 'Alerts tile';
    }
    if (key == 'cyclone') {
      return 'Cyclone tile';
    }
    if (key == 'air') {
      return 'Air tile';
    }
    // FB Changed (20261228): the pause log name for the Open-Meteo tile.
    if (key == 'openMeteo') {
      return 'Open-Meteo forecast tile';
    }
    if (key == 'lightning') {
      return 'Lightning tile';
    }
    if (key == 'weatherflow' || key.startsWith('weatherflow:')) {
      return tempestStationTilesLogLabel;
    }
    return tempestStationTilesLogLabel;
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
    // FB Changed (20261226): the old hash lines are kept, commented, for
    // history. The hashes live in the feed states now.
    // _radarImageHash = null;
    // _satelliteImageHash = null;
    _legacyRadarFeed.imageHash = null;
    _legacySatelliteFeed.imageHash = null;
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
    // FB Changed (20261226): the old hash line is kept, commented, for history.
    // _localRadarImageHash = null;
    _legacyLocalRadarFeed.imageHash = null;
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
  // FB Changed (20261226): the old single-location body is kept, commented,
  // for history. The new body resets the default location runtime and keeps
  // the image feed resets. Each location runtime has its own keyed polls.
  /*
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
    // FB Changed (20261226): the decoded NEXRAD loop lives on the location
    // runtime. The old lines are kept, commented, for history.
    // _nexradLoop.clear();
    // _nexradLastKey = null;
    // _nexradStation = null;
    // _nexradBoundsKey = null;
    location.nexradLoop.clear();
    location.nexradLastKey = null;
    location.nexradStation = null;
    location.nexradBoundsKey = null;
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
  */

  // FB Changed (20261226): resets the default location runtime, cancels a late
  // answer, and starts fresh polls for the default location. The image feeds
  // stay single-location for now (Task 9 adds keyed image feeds).
  void _reloadLocationTiles() {
    final location = defaultLocationRuntime;
    location.clearForLocationChange();
    // FB Changed (20261226): with no OpenAQ key the tile keeps its key hint,
    // because pollAir returns before it sets the message.
    if (openAqKey == null) {
      location.airMessage = 'Add a free OpenAQ key in Settings';
    }
    // FB Changed (20261226): the old image reset lines are kept, commented,
    // for history. The legacy getters now update the default location's feeds,
    // and the feed states carry their own hashes and retry stamps.
    radarFrames = <ImageFrame>[];
    radarMessage = null;
    radarBounds = null;
    radarFreshness = const ImageFreshness();
    // _radarImageHash = null;
    _legacyRadarFeed.imageHash = null;
    localRadarFrames = <ImageFrame>[];
    localRadarBorder = null;
    localRadarRoads = null;
    localRadarCounties = null;
    localRadarBounds = null;
    localRadarLabel = null;
    localRadarMessage = null;
    // _roadsFailedAt = null;
    // _countiesFailedAt = null;
    location.roadsFailedAt = null;
    location.countiesFailedAt = null;
    // _localRadarImageHash = null;
    location.localRadarFeed.imageHash = null;
    localRadarFreshness = const ImageFreshness();
    // FB Changed (20261226): the decoded NEXRAD loop lives on the location
    // runtime. The old lines are kept, commented, for history.
    // _nexradLoop.clear();
    // _nexradLastKey = null;
    // _nexradStation = null;
    // _nexradBoundsKey = null;
    location.nexradLoop.clear();
    location.nexradLastKey = null;
    location.nexradStation = null;
    location.nexradBoundsKey = null;
    satelliteFrames = <ImageFrame>[];
    satelliteMessage = null;
    satelliteBounds = null;
    satelliteFreshness = const ImageFreshness();
    // FB Changed (20261226): the old hash line is kept, commented, for history.
    // _satelliteImageHash = null;
    _legacySatelliteFeed.imageHash = null;
    if (!_disposed) {
      notifyListeners();
    }
    unawaited(pollAlertsFor(location));
    unawaited(pollAirFor(location));
    // FB Changed (20261228): poll the Open-Meteo forecast for the default
    // location after a default location change when its tile is present.
    // These lines are new.
    if (_openMeteoWantedFor(location)) {
      unawaited(pollOpenMeteoFor(location));
    }
    if (issWanted) {
      unawaited(pollIssFor(location));
    }
    unawaited(pollRadar());
    unawaited(pollLocalRadar());
    unawaited(pollSatellite());
    unawaited(pollStorms());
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
    // FB Changed (20261226): a new default point can add or drop location
    // runtimes for the tiles before the reload starts.
    _syncLocationRuntimes();
    _reloadLocationTiles();
  }

  // FB Changed (20261226): saves a named latitude and longitude for location
  // tiles. The name is 1 to 40 characters and unique ignoring case; the
  // coordinates must be in range. The profile file stores the entry, so it
  // loads on the next start.
  Future<SavedLocation> saveLocation({
    String? id,
    required String name,
    required double latitude,
    required double longitude,
  }) async {
    if (!isValidLatitude(latitude) || !isValidLongitude(longitude)) {
      throw const FormatException(
        'Enter a latitude from -90 to 90 and a longitude from -180 to 180.',
      );
    }
    final nameError = savedLocationNameError(
      name,
      profile.savedLocations,
      ignoreId: id,
    );
    if (nameError != null) {
      throw FormatException(nameError);
    }
    final trimmed = name.trim();
    // FB Changed (20261226): keep a copy of the saved list, so a failed profile
    // write restores the old list instead of leaving memory and disk apart.
    final before = List<SavedLocation>.from(profile.savedLocations);
    final SavedLocation saved;
    if (id != null) {
      final index = profile.savedLocations.indexWhere(
        (location) => location.id == id,
      );
      if (index < 0) {
        throw const FormatException('The saved location is not found.');
      }
      saved = SavedLocation(
        id: id,
        name: trimmed,
        latitude: latitude,
        longitude: longitude,
      );
      profile.savedLocations[index] = saved;
    } else {
      saved = SavedLocation(
        id: _nextLocationId(),
        name: trimmed,
        latitude: latitude,
        longitude: longitude,
      );
      profile.savedLocations.add(saved);
    }
    try {
      await _saveProfile();
    } catch (error) {
      profile.savedLocations
        ..clear()
        ..addAll(before);
      rethrow;
    }
    notifyListeners();
    return saved;
  }

  String _nextLocationId() {
    var number = 1;
    while (true) {
      final candidate = 'loc-$number';
      if (!profile.savedLocations.any((location) => location.id == candidate)) {
        return candidate;
      }
      number++;
    }
  }

  /// FB Changed (20261226): removes a saved location. Tiles keep their own
  /// copied latitude and longitude options, so they do not move.
  Future<void> removeLocation(String id) async {
    // FB Changed (20261226): restore the list when the profile write fails.
    final before = List<SavedLocation>.from(profile.savedLocations);
    profile.savedLocations.removeWhere((location) => location.id == id);
    if (profile.savedLocations.length == before.length) {
      return;
    }
    try {
      await _saveProfile();
    } catch (error) {
      profile.savedLocations
        ..clear()
        ..addAll(before);
      rethrow;
    }
    notifyListeners();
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
    // FB Changed (20261231): save the last normal desktop window size and the
    // maximized start state with the profile.
    double? windowWidth,
    double? windowHeight,
    bool? windowMaximized,
    // FB Changed (20261220): save the scroll bar choice with the profile.
    bool? alwaysShowScrollbar,
    // FB Changed (20261222): save the alert ticker choice with the profile.
    bool? showAlertTicker,
    // FB Changed (20261228): save the local radar alert overlay choice with
    // the profile.
    bool? showLocalRadarAlerts,
    // FB Changed (20261228): save the two alert layer switches and the overlay
    // opacity with the profile.
    bool? showLocalRadarAlertWarnings,
    bool? showLocalRadarAlertHazards,
    double? localRadarAlertOpacity,
    // FB Changed (20261224): save the ISS tile default view with the profile.
    bool? issListView,
  }) async {
    final stationChanged =
        stationId != null && stationId.trim() != profile.stationId;
    final radarChanged =
        radarSource != null && radarSource != profile.radarSource;
    final satelliteChanged =
        satelliteSource != null && satelliteSource != profile.satelliteSource;
    // FB Changed (20261228): remember a local radar alert overlay change, so
    // the overlays clear or load now.
    final radarAlertsChanged =
        showLocalRadarAlerts != null &&
        showLocalRadarAlerts != profile.showLocalRadarAlerts;
    // FB Changed (20261228): remember a switch change of either alert layer,
    // so the stored layer clears and the enabled layers reload now.
    final radarAlertLayersChanged =
        (showLocalRadarAlertWarnings != null &&
            showLocalRadarAlertWarnings !=
                profile.showLocalRadarAlertWarnings) ||
        (showLocalRadarAlertHazards != null &&
            showLocalRadarAlertHazards != profile.showLocalRadarAlertHazards);
    // FB Changed (20261228): a layer that turns on needs a load now. A layer
    // that turns off does not reload the layer that stays on.
    final radarAlertLayerTurnedOn =
        (showLocalRadarAlertWarnings != null &&
            showLocalRadarAlertWarnings &&
            !profile.showLocalRadarAlertWarnings) ||
        (showLocalRadarAlertHazards != null &&
            showLocalRadarAlertHazards &&
            !profile.showLocalRadarAlertHazards);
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
    // FB Changed (20261231): save a valid normal desktop window size. Both
    // values must be in range, so a bad size can never enter the profile.
    if (windowWidth != null &&
        windowHeight != null &&
        isValidSavedWindowDimension(windowWidth) &&
        isValidSavedWindowDimension(windowHeight)) {
      profile.windowWidth = windowWidth;
      profile.windowHeight = windowHeight;
    }
    // FB Changed (20261231): save whether the normal desktop window starts
    // maximized.
    if (windowMaximized != null) {
      profile.windowMaximized = windowMaximized;
    }
    // FB Changed (20261220): save the scroll bar choice.
    if (alwaysShowScrollbar != null) {
      profile.alwaysShowScrollbar = alwaysShowScrollbar;
    }
    // FB Changed (20261222): save the alert ticker choice.
    if (showAlertTicker != null) {
      profile.showAlertTicker = showAlertTicker;
    }
    // FB Changed (20261228): save the local radar alert overlay choice.
    if (showLocalRadarAlerts != null) {
      profile.showLocalRadarAlerts = showLocalRadarAlerts;
    }
    // FB Changed (20261228): save the two alert layer switches and the overlay
    // opacity. A non-finite opacity is ignored, and a value outside the slider
    // range is clamped to it.
    if (showLocalRadarAlertWarnings != null) {
      profile.showLocalRadarAlertWarnings = showLocalRadarAlertWarnings;
    }
    if (showLocalRadarAlertHazards != null) {
      profile.showLocalRadarAlertHazards = showLocalRadarAlertHazards;
    }
    if (localRadarAlertOpacity != null && localRadarAlertOpacity.isFinite) {
      profile.localRadarAlertOpacity = localRadarAlertOpacity
          .clamp(localRadarAlertMinOpacity, localRadarAlertMaxOpacity)
          .toDouble();
    }
    // FB Changed (20261228): turning the overlay off drops the stored alert
    // frames now, so no old warning stays on screen before the next poll.
    if (radarAlertsChanged && !profile.showLocalRadarAlerts) {
      for (final location in _locationRuntimes.values) {
        // FB Changed (20261228): the helper drops the frames and the failure
        // times together, so turning the overlay back on starts without an old
        // failed note. The old lines are kept, commented, for history.
        // location.localRadarWarnings = null;
        // location.localRadarHazards = null;
        // FB Changed (20261228): drop the alert failure times too, so turning
        // the overlay back on starts without an old failed note.
        // location.localRadarWarningsFailedAt = null;
        // location.localRadarHazardsFailedAt = null;
        _clearLocalRadarAlertOverlays(location);
      }
    }
    // FB Changed (20261228): a layer switch change drops the layer that is now
    // off and cancels an in-flight alert refresh, so a late reply cannot bring
    // the old layer back. A layer that turns on during a busy radar poll waits
    // for that poll to end, so its alert layers load right after the map
    // lines finish. The old loop without the reload flags is kept, commented,
    // for history.
    /*
    if (radarAlertLayersChanged) {
      for (final location in _locationRuntimes.values) {
        location.localRadarAlertsRun++;
        location.localRadarAlertsBusy = false;
        if (!profile.showLocalRadarAlerts ||
            !profile.showLocalRadarAlertWarnings) {
          location.localRadarWarnings = null;
        }
        if (!profile.showLocalRadarAlerts ||
            !profile.showLocalRadarAlertHazards) {
          location.localRadarHazards = null;
        }
      }
    }
    */
    var radarAlertReload = radarAlertLayerTurnedOn;
    if (radarAlertLayersChanged) {
      for (final location in _locationRuntimes.values) {
        if (location.localRadarAlertsBusy) {
          radarAlertReload = true;
        }
        if (radarAlertLayerTurnedOn && location.localRadarFeed.busy) {
          location.localRadarAlertsPending = true;
        }
        location.localRadarAlertsRun++;
        location.localRadarAlertsBusy = false;
        if (!profile.showLocalRadarAlerts ||
            !profile.showLocalRadarAlertWarnings) {
          location.localRadarWarnings = null;
          // FB Changed (20261228): a switched off layer also drops its box
          // alert areas, so its old areas are not tappable.
          location.localRadarWarningAreas = <WeatherAlert>[];
          // FB Changed (20261228): a layer switched off drops its failure
          // time, so no failed note stays on the tile.
          location.localRadarWarningsFailedAt = null;
        }
        if (!profile.showLocalRadarAlerts ||
            !profile.showLocalRadarAlertHazards) {
          location.localRadarHazards = null;
          // FB Changed (20261228): same for the hazards box areas.
          location.localRadarHazardAreas = <WeatherAlert>[];
          // FB Changed (20261228): same for the hazards layer.
          location.localRadarHazardsFailedAt = null;
        }
      }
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
    // FB Changed (20261228): turning the overlay on loads the alert layers now
    // when the current layout has a local radar tile.
    if (radarAlertsChanged && profile.showLocalRadarAlerts) {
      _pollActiveLocalRadarFeeds();
    }
    // FB Changed (20261228): a layer that turns on, or an alert refresh that
    // was cancelled by the switch, reloads the enabled alert layers for the
    // visible local radar now, without a full radar poll. The old condition
    // reloaded on every layer switch change, even a switch off; it is kept,
    // commented, for history.
    // if (radarAlertLayersChanged &&
    //     profile.showLocalRadarAlerts &&
    //     (profile.showLocalRadarAlertWarnings ||
    //         profile.showLocalRadarAlertHazards)) {
    //   unawaited(pollLocalRadarAlertOverlays());
    // }
    if (radarAlertReload &&
        profile.showLocalRadarAlerts &&
        (profile.showLocalRadarAlertWarnings ||
            profile.showLocalRadarAlertHazards)) {
      unawaited(pollLocalRadarAlertOverlays());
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
      // FB Changed (20261226): the old hash line is kept, commented, for
      // history.
      // _radarImageHash = null;
      _legacyRadarFeed.imageHash = null;
      unawaited(pollRadar());
    }
    if (satelliteChanged) {
      satelliteFrames = <ImageFrame>[];
      satelliteMessage = null;
      // FB Changed (20261214): a new source has no fetch history yet.
      satelliteFreshness = const ImageFreshness();
      // FB Changed (20261226): the old hash line is kept, commented, for
      // history.
      // _satelliteImageHash = null;
      _legacySatelliteFeed.imageHash = null;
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
    // FB Changed (20261226): a saved layout can bind or drop stations.
    _syncActiveStationRuntimes();
    // FB Changed (20261226): a saved layout can move a location tile, so the
    // location runtimes follow the new tile options.
    _syncLocationRuntimes();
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
    // FB Changed (20261228): a download sends many small progress events. The
    // old callback notified the whole dashboard for every piece, which made the
    // Android update crawl and could trip the idle timeout. The new callback
    // keeps the first event of each stage and then updates at most every 200 ms
    // or 1 percent. The old lines are kept, commented, for history.
    // onProgress: (progress) {
    //   if (_disposed) {
    //     return;
    //   }
    //   updateInstallStage = _updateStageLabel(progress);
    //   updateInstallProgress = progress.fraction;
    //   _notifyUpdate();
    // },
    UpdateInstallStage? lastStage;
    double? lastFraction;
    final progressClock = Stopwatch()..start();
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
          final fraction = progress.fraction;
          final stageChanged = progress.stage != lastStage;
          final fractionChanged =
              fraction == null ||
              lastFraction == null ||
              (fraction - lastFraction!).abs() >= 0.01;
          final due = progressClock.elapsedMilliseconds >= 200;
          if (!stageChanged && !(fractionChanged && due)) {
            return;
          }
          lastStage = progress.stage;
          lastFraction = fraction;
          progressClock.reset();
          updateInstallStage = _updateStageLabel(progress);
          updateInstallProgress = fraction;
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
    // FB Changed (20261226): stop every account socket, its retry timers and
    // its client with the app.
    for (final sourceId in _sourceSockets.keys.toList()) {
      _stopSourceSocket(sourceId);
    }
    for (final timer in _stationHistoryRetries.values) {
      timer.cancel();
    }
    _stationHistoryRetries.clear();
    for (final timer in _stationStatsRetries.values) {
      timer.cancel();
    }
    _stationStatsRetries.clear();
    for (final sourceId in _sourceClients.keys.toList()) {
      _closeSourceClient(sourceId);
    }
    _startedStationPolls.clear();
    _wf?.close();
    _alertsClient?.close();
    // FB Changed (20261228): close the alert area client with the app.
    _alertAreasClient?.close();
    // FB Changed (20261228): close the zone resolver with the app.
    _zonesClient?.close();
    // FB Changed (20261228): drop the saved full alert records of the local
    // radar map with the app. These lines are new.
    _localRadarAlertDetails.clear();
    // FB Changed (20261229): end every waiting alert request with no answer
    // before the maps are dropped, so a caller never waits forever, then drop
    // the waiting and running slot fields. The old clear line is kept,
    // commented, for history.
    // _localRadarAlertDetailsInFlight.clear();
    _cancelLocalRadarAlertDetailsWaiting();
    _localRadarAlertDetailsRunning.clear();
    _localRadarAlertDetailsInFlight.clear();
    _localRadarAlertDetailsFailed.clear();
    _cycloneClient?.close();
    _airClient?.close();
    // FB Changed (20261228): close the Open-Meteo client with the app. This
    // line is new.
    _openMeteoClient?.close();
    _images?.close();
    _nwsRadar?.close();
    // FB Changed (20261220): close the NEXRAD Level 2 and ISS orbit clients.
    _nexradClient?.close();
    _issClient?.close();
    // FB Changed (20261225): close the Santa Tracker route client with the app.
    _santaClient?.close();
    // FB Changed (20261220): the ISS pass list timer stops with the app.
    // FB Changed (20261226): old global timer lines are kept, commented, for
    // history. Each location runtime has its own recompute timer now.
    // _issRecompute?.cancel();
    // _issRecompute = null;
    for (final location in _locationRuntimes.values) {
      location.issRecompute?.cancel();
      location.issRecompute = null;
    }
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
