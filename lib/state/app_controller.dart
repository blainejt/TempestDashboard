// Tempest Console
// FB Changed (20261212): created this file. It owns the app state: loaded
// config, profile, WeatherFlow live data, alerts, radar, satellite, storms and
// air quality. Each worker has its own timer, its own guard and its own health
// entry, so one slow source cannot stop the rest.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/health.dart';
import '../core/log.dart';
import '../core/paths.dart';
import '../core/profile.dart';
import '../core/rate_limit.dart';
import '../core/secrets.dart';
import '../core/time_format.dart';
import '../core/units.dart';
import '../data/map/land.dart';
// FB Changed (20261213): the satellite tile draws the bundled country lines.
import '../data/map/borders.dart';
// FB Changed (20261213): the local radar tile adds the US Census road image.
import '../data/sources/roads.dart';
import '../data/sources/air.dart';
import '../data/sources/alerts.dart';
import '../data/sources/cyclone.dart';
import '../data/sources/image_source.dart';
// FB Changed (20261213): the local radar tile finds the nearest NWS station.
import '../data/sources/nws_radar.dart';
import '../data/sources/registry.dart';
import '../data/sources/wms.dart';
import '../data/weatherflow/models.dart';
import '../data/weatherflow/rain.dart';
import '../data/weatherflow/weatherflow_client.dart';
import '../data/weatherflow/weatherflow_socket.dart';
import '../ui/layout/layout_spec.dart';
import '../ui/theme/theme_spec.dart';

class AppController extends ChangeNotifier {
  AppController({required this.paths, required this.bundle});

  final AppPaths paths;
  final AssetBundle bundle;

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

  List<LayoutSpec> layouts = <LayoutSpec>[];
  List<ThemeSpec> themes = <ThemeSpec>[];
  final Map<String, SourceRegistry> registries = <String, SourceRegistry>{};

  Observation? observation;
  Forecast? forecast;
  RapidWind? rapidWind;
  Strike? lastStrike;
  double? rainRate;
  // FB Changed (20261213): a day that saw rain or snow keeps that fact, so a
  // wet day below the measurable amount can still say Trace when it is dry
  // again. The flag drops when the local date changes.
  bool _sawRainToday = false;
  DateTime? _sawRainDay;

  /// FB Changed (20261213): true when the station saw rain or snow today,
  /// even if the day total is zero.
  bool get sawRainToday {
    // FB Changed (20261214): the forecast current block gives the measured
    // rain minutes for today. It says a trace day was wet even when every
    // one-minute step was too small to mark in this run.
    if ((forecast?.current?.precipMinutesToday ?? 0) > 0) {
      return true;
    }
    final day = _sawRainDay;
    if (day == null || !_sawRainToday) {
      return false;
    }
    return _isToday(day);
  }

  // FB Changed (20261214): the station API now sends Rain Check (nearcast)
  // rain totals. The measured value is in the forecast current block, with a
  // flag that says if WeatherFlow replaced it with a nearcast value. The rain
  // tile asks for one of these two totals through the profile switch.
  double? get measuredRainToday {
    final current = forecast?.current;
    final value = current?.precipToday;
    if (current == null || value == null) {
      return null;
    }
    if (current.precipTodayIsRainCheck) {
      return null;
    }
    return value;
  }

  double? get nearcastRainToday {
    final obs = observation;
    final finalValue = obs?.dayRainFinal;
    if (finalValue != null) {
      return finalValue;
    }
    final current = forecast?.current;
    if (current != null && current.precipTodayIsRainCheck) {
      return current.precipToday;
    }
    return obs?.dayRain;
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
    final current = forecast?.current;
    if (current == null || current.precipYesterdayIsRainCheck) {
      return null;
    }
    return current.yesterdayRain;
  }

  double? get nearcastRainYesterday {
    final current = forecast?.current;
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
  LatLngBounds? localRadarBounds;
  String? localRadarLabel;
  final List<PressurePoint> pressureHistory = <PressurePoint>[];
  // FB Changed (20261213): keep the temperature too, so the temperature tile
  // can show a measured 24-hour change even before the forecast loads.
  final List<PressurePoint> temperatureHistory = <PressurePoint>[];
  double? temperature24hAgo;
  DayExtreme? todayHighMeasured;
  DayExtreme? todayLowMeasured;

  String? radarMessage;
  String? satelliteMessage;
  // FB Changed (20261213): a message just for the local radar tile.
  String? localRadarMessage;
  String? alertsMessage;
  String? stormMessage;
  String? airMessage;

  SocketState socketState = SocketState.stopped;
  String? socketMessage;
  String? setupMessage;
  bool ready = false;

  Station? station;

  WeatherFlowClient? _wf;
  WeatherFlowSocket? _socket;
  AlertsClient? _alertsClient;
  CycloneClient? _cycloneClient;
  AirClient? _airClient;
  ImageSourceLoader? _images;
  // FB Changed (20261213): the official NWS radar station list client.
  NwsRadarClient? _nwsRadar;
  List<RadarSite> _radarSites = <RadarSite>[];
  DateTime? _radarSitesTime;

  final List<Timer> _timers = <Timer>[];
  // FB Changed (20261212): a source that answers 429 is not called again
  // before the time it gave in Retry-After.
  final Map<String, DateTime> _pauseUntil = <String, DateTime>{};
  DateTime? _configStamp;
  bool _busyWeather = false;
  bool _busyForecast = false;
  bool _busyAlerts = false;
  bool _busyRadar = false;
  bool _busySatellite = false;
  bool _busyStorms = false;
  bool _busyAir = false;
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
  bool _localRadarPending = false;

  bool get hasStation =>
      (profile.latitude != null && profile.longitude != null) ||
      station != null;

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
    AppLog.instance.info('Tempest Console starting');
    profile = await Profile.load(File('${paths.supportDir.path}/profile.json'));
    token = await _secrets.read(paths.tokenFile);
    openAqKey = await _secrets.read(paths.openAqKeyFile);
    land = await LandOutline.load(bundle);
    // FB Changed (20261213): load the country boundary lines once, with the
    // land outline. A missing file leaves an empty list, not an error.
    borders = (await CountryBorders.load(bundle)).lines;
    // FB Changed (20261213): the state and province lines load with the
    // country lines, so the satellite tile never waits on a map service.
    stateBorders = (await StateBorders.load(bundle)).lines;
    // FB Changed (20261213): old lines kept for history. The config result was
    // reported before its health entry existed, so the strip said "waiting".
    // await _loadConfig();
    // _registerHealth();
    _registerHealth();
    await _loadConfig();
    _registerHealth();
    _images = ImageSourceLoader();
    _alertsClient = AlertsClient();
    _cycloneClient = CycloneClient();
    _airClient = AirClient();
    _nwsRadar = NwsRadarClient();
    ready = true;
    notifyListeners();
    if (token == null || profile.stationId.isEmpty) {
      setupMessage =
          'Add your station number and WeatherFlow token in Settings.';
      health.markDisabled('weatherflow', 'No token or station yet');
    } else {
      await _startWeather();
    }
    // FB Changed (20261212): old line kept for history.
    // _startTimers();
    _startTimers(initial: true);
  }

  void _registerHealth() {
    health.ensure('weatherflow', 'WeatherFlow');
    health.ensure('alerts', 'Alerts');
    health.ensure('radar', 'Radar');
    health.ensure('satellite', 'Satellite');
    health.ensure('cyclone', 'Tropical storms');
    health.ensure('air', 'Air quality');
    health.ensure('config', 'Config files');
    for (final source in registries.values.expand(
      (registry) => registry.sources,
    )) {
      if (!source.enabled) {
        health.markDisabled(source.id, source.disabledReason ?? 'Off');
      }
    }
  }

  Future<void> _loadConfig() async {
    final newLayouts = <LayoutSpec>[];
    final newThemes = <ThemeSpec>[];
    final newRegistries = <String, SourceRegistry>{};
    try {
      for (final file in _jsonFiles(paths.layoutsDir)) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          newLayouts.add(LayoutSpec.fromJson(decoded));
        }
      }
      for (final file in _jsonFiles(paths.themesDir)) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          newThemes.add(ThemeSpec.fromJson(decoded));
        }
      }
      for (final file in _jsonFiles(paths.sourcesDir)) {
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
      health.markError('config', 'A config file is wrong: $error');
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
    }
    notifyListeners();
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
    _wf = WeatherFlowClient(token: token!);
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
      station = found;
      profile
        ..stationName = found.name
        ..latitude = found.latitude
        ..longitude = found.longitude;
      await _saveProfile();
      health.markOk('weatherflow', message: found.name);
      setupMessage = null;
      notifyListeners();
      _startSocket(found);
      unawaited(pollWeather());
      unawaited(pollForecast());
      unawaited(_loadTemperatureHistory());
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
    _socket = WeatherFlowSocket(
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
    _socket!.start();
  }

  void _applyObservation(Observation observation) {
    this.observation = observation;
    rainRate = _rain.add(observation.time, observation.rainAccumulated);
    // FB Changed (20261213): a measured rate or a precipitation type marks
    // the day as wet, so the tile can say Trace after the rain stops.
    if (observation.rainAccumulated > 0.02 || observation.precipType != 0) {
      _sawRainToday = true;
      _sawRainDay = observation.time;
    }
    pressureHistory.add(PressurePoint(observation.time, observation.pressure));
    while (pressureHistory.length > 120) {
      pressureHistory.removeAt(0);
    }
    temperatureHistory.add(
      PressurePoint(observation.time, observation.temperature),
    );
    while (temperatureHistory.length > 2000) {
      temperatureHistory.removeAt(0);
    }
    health.markOk('weatherflow', message: 'Live');
    notifyListeners();
  }

  /// The difference from the same time yesterday, as a signed value in °C.
  /// The forecast hour nearest to 24 hours ago is used first. A measured
  /// value is used when this run has watched the station for 23 hours.
  double? get temperatureChange24h {
    final current = observation;
    if (current == null) {
      return null;
    }
    // FB Changed (20261213): the station history gives a real value from 24
    // hours ago. It is the best choice when the request succeeds.
    if (temperature24hAgo != null) {
      return current.temperature - temperature24hAgo!;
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
  }

  /// Today's high. The station history covers the hours before now and the
  /// hourly forecast covers the rest of today, so the time is real. The live
  /// reading can also set a new high between history refreshes.
  DayExtreme? get todayHigh {
    final measured = todayHighMeasured;
    final base = measured != null && _isToday(measured.time)
        ? measured
        : _hourlyHigh();
    final current = observation;
    if (current == null) {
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
    final base = measured != null && _isToday(measured.time)
        ? measured
        : _hourlyLow();
    final current = observation;
    if (current == null) {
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
    var best = hours.first;
    for (final hour in hours) {
      if (hour.temperature > best.temperature) {
        best = hour;
      }
    }
    return DayExtreme(best.temperature, best.time);
  }

  DayExtreme? _hourlyLow() {
    final hours = _todayHours();
    if (hours.isEmpty) {
      return null;
    }
    var best = hours.first;
    for (final hour in hours) {
      if (hour.temperature < best.temperature) {
        best = hour;
      }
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

  Future<void> pollForecast() async {
    // FB Changed (20261212): skip while a 429 pause is active.
    if (_busyForecast || _wf == null || _isPaused('forecast')) {
      return;
    }
    _busyForecast = true;
    try {
      final stationId = int.tryParse(profile.stationId);
      if (stationId != null) {
        forecast = await _wf!.forecast(stationId);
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
              collected.addAll(await _alertsClient!.fetchNws(point));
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
              collected.addAll(await _alertsClient!.fetchEccc(box));
              used++;
            }
          } on RateLimited catch (error) {
            AppLog.instance.warn('Alert source ${source.id} paused: $error');
            _pauseFor('alerts', error);
            paused = true;
            break;
          } catch (error) {
            AppLog.instance.warn('Alert source ${source.id} failed: $error');
          }
        }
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
      _busyAlerts = false;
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
    _busyAir = true;
    try {
      air = await _airClient!.fetch(point, key);
      airMessage = air == null ? 'No OpenAQ station within 25 km' : null;
      if (air != null) {
        health.markOk('air', message: air!.stationName);
      } else {
        health.markDisabled('air', airMessage!);
      }
      notifyListeners();
    } on RateLimited catch (error) {
      _pauseFor('air', error);
    } on AirException catch (error) {
      health.markError('air', error.message);
      airMessage = error.message;
      notifyListeners();
    } catch (error) {
      AppLog.instance.error('Air poll failed', error);
      health.markError('air', 'Air request failed');
    } finally {
      _busyAir = false;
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
      radarMessage = 'Not available in this region';
      health.markDisabled('radar', radarMessage!);
      notifyListeners();
      return;
    }
    if (source.adapter == 'edr-geotiff') {
      radarFrames = <ImageFrame>[];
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
      health.markOk('radar', message: source.name);
      notifyListeners();
    } on RateLimited catch (error) {
      if (run == _radarRun) {
        _pauseFor('radar', error);
      }
    } catch (error) {
      if (run == _radarRun) {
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
            source = superResolutionRadarSourceFor(site, point);
            label = '${site.id} · ${site.name} · super resolution';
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
        localRadarBounds = null;
        localRadarLabel = null;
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
          frames = await _loadLocalRadarFrames(candidate, candidateBounds);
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
      if (chosen.id.startsWith('noaa_sr_') && _inNwsCoverage(point)) {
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
      if (chosen.id.startsWith('noaa_sr_') && _inNwsCoverage(point)) {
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
        localRadarBounds = null;
        localRadarLabel = null;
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

  /// The NWS API covers the United States and its territories. The site
  /// distance check still rejects a point that is far from every station.
  // FB Changed (20261213): skip the road call for 30 minutes after a failure.
  bool get _roadsPaused {
    final at = _roadsFailedAt;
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
      health.markOk('satellite', message: source.name);
      notifyListeners();
    } on RateLimited catch (error) {
      if (run == _satelliteRun) {
        _pauseFor('satellite', error);
      }
    } catch (error) {
      if (run == _satelliteRun) {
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
    try {
      final yesterday = await wf.temperaturesBetween(
        stationId,
        now.toUtc().subtract(const Duration(hours: 24, minutes: 15)),
        now.toUtc().subtract(const Duration(hours: 23, minutes: 45)),
      );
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
      }
      final startOfDay = DateTime(now.year, now.month, now.day);
      final today = await wf.temperaturesBetween(
        stationId,
        startOfDay.toUtc(),
        now.toUtc().add(const Duration(minutes: 5)),
      );
      // FB Changed (20261213): seed the pressure history from the same station
      // history. The trend is then visible at startup instead of after the
      // first 15 minutes of live reports. A live report may already be in the
      // list, so replace the buffer with the denser history rows.
      if (today.length >= 2) {
        final cutoff = now.toUtc().subtract(
          const Duration(hours: 3, minutes: 30),
        );
        final seeded = <PressurePoint>[
          for (final sample in today)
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
      final points = <TemperatureSample>[...today];
      for (final hour in _todayHours()) {
        points.add(TemperatureSample(hour.time.toUtc(), hour.temperature));
      }
      if (points.isNotEmpty) {
        var high = points.first;
        var low = points.first;
        for (final point in points) {
          if (point.value > high.value) {
            high = point;
          }
          if (point.value < low.value) {
            low = point;
          }
        }
        todayHighMeasured = DayExtreme(high.value, high.time);
        todayLowMeasured = DayExtreme(low.value, low.time);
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
    _timers.add(
      Timer.periodic(const Duration(seconds: 5), (_) {
        _checkConfig();
      }),
    );
    if (initial) {
      unawaited(pollAlerts());
      unawaited(pollRadar());
      unawaited(pollLocalRadar());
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
        health.markError('radar', message);
        break;
      // FB Changed (20261213): the local radar worker has its own pause.
      case 'localRadar':
        localRadarMessage = message;
        health.markError('localRadar', message);
        break;
      case 'satellite':
        satelliteMessage = message;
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
      default:
        AppLog.instance.warn(message);
    }
    notifyListeners();
  }

  void _checkConfig() {
    final stamp = _newestStamp();
    if (stamp == null) {
      return;
    }
    if (_configStamp == null || stamp.isAfter(_configStamp!)) {
      _configStamp = stamp;
      unawaited(_loadConfig());
    }
  }

  Future<void> setToken(String value) async {
    final trimmed = value.trim();
    token = trimmed.isEmpty ? null : trimmed;
    if (token == null) {
      await _secrets.clear(paths.tokenFile);
    } else {
      await _secrets.write(paths.tokenFile, token!);
    }
    _socket?.stop();
    if (token == null) {
      health.markDisabled('weatherflow', 'No token');
      notifyListeners();
      return;
    }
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
    rapidWind = null;
    lastStrike = null;
    pressureHistory.clear();
    radarFrames = <ImageFrame>[];
    satelliteFrames = <ImageFrame>[];
    radarBounds = null;
    satelliteBounds = null;
    // FB Changed (20261213): clear the local radar with the other live data.
    localRadarFrames = <ImageFrame>[];
    localRadarBorder = null;
    localRadarRoads = null;
    localRadarBounds = null;
    localRadarLabel = null;
    localRadarMessage = null;
    temperature24hAgo = null;
    todayHighMeasured = null;
    todayLowMeasured = null;
    temperatureHistory.clear();
    // FB Changed (20261212): socket state must not stay 'live' after a reset.
    socketState = SocketState.stopped;
    socketMessage = null;
    setupMessage = 'Add your station number and WeatherFlow token in Settings.';
    health.markDisabled('weatherflow', 'No token');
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

  Future<void> updateProfile({
    String? stationId,
    Units? units,
    String? layoutId,
    String? themeId,
    bool? hour12,
    String? dateStyle,
    int? loopMs,
    String? radarSource,
    String? satelliteSource,
    // FB Changed (20261214): the rain source is saved with the other choices.
    bool? showNearcastRain,
  }) async {
    final stationChanged =
        stationId != null && stationId.trim() != profile.stationId;
    final radarChanged =
        radarSource != null && radarSource != profile.radarSource;
    final satelliteChanged =
        satelliteSource != null && satelliteSource != profile.satelliteSource;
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
    await _saveProfile();
    notifyListeners();
    if (stationChanged && token != null) {
      observation = null;
      forecast = null;
      temperature24hAgo = null;
      todayHighMeasured = null;
      todayLowMeasured = null;
      temperatureHistory.clear();
      radarFrames = <ImageFrame>[];
      satelliteFrames = <ImageFrame>[];
      // FB Changed (20261213): the nearest radar station changes with the
      // station, so drop the old local frame and label.
      localRadarFrames = <ImageFrame>[];
      localRadarBorder = null;
      localRadarRoads = null;
      _roadsFailedAt = null;
      localRadarBounds = null;
      localRadarLabel = null;
      localRadarMessage = null;
      await _startWeather();
      // FB Changed (20261212): a new station changes the radar and satellite
      // source, so rebuild the timers from the new refreshSeconds.
      _startTimers();
      unawaited(pollRadar());
      unawaited(pollLocalRadar());
      unawaited(pollSatellite());
    }
    // FB Changed (20261213): a source change must take effect now, not after
    // the old timer fires. The old frames belong to the old source.
    if (radarChanged) {
      radarFrames = <ImageFrame>[];
      radarMessage = null;
      unawaited(pollRadar());
    }
    if (satelliteChanged) {
      satelliteFrames = <ImageFrame>[];
      satelliteMessage = null;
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

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    _socket?.stop();
    _wf?.close();
    _alertsClient?.close();
    _cycloneClient?.close();
    _airClient?.close();
    _images?.close();
    _nwsRadar?.close();
    super.dispose();
  }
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
