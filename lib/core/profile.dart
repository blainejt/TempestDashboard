// Tempest Console
// FB Changed (20261212): created this file. It holds the owner's settings and
// saves them as JSON in the config folder. No secret is stored here.
// FB Changed (20261213): added time format, date style, loop speed and the
// chosen radar and satellite sources. Old profiles keep the old defaults.

import 'dart:convert';
import 'dart:io';

import 'log.dart';
// FB Changed (20261226): the profile now holds weather station accounts and
// saved named locations.
import 'saved_location.dart';
import 'time_format.dart';
import 'units.dart';
import 'weather_station_source.dart';

class Profile {
  // FB Changed (20261226): schema 2 adds station accounts and saved locations.
  // An old profile file loads as schema 1 so the one-time migration can run.
  Profile({
    this.schema = 'tempest.profile/2',
    List<WeatherStationSource>? stationSources,
    List<SavedLocation>? savedLocations,
    this.stationId = '',
    this.stationName = '',
    this.latitude,
    this.longitude,
    this.timezone = 'auto',
    this.units = const Units(),
    this.layoutId = 'default',
    this.themeId = 'cockpit',
    this.hour12 = false,
    this.dateStyle = 'weekday',
    // FB Changed (20261221): the title clock and date size choice (normal,
    // large or extraLarge). Old profiles use normal (16 px).
    // FB Changed (20261221): the size list now runs from tiny (8 px) to
    // extraLarge (24 px). Old profiles still use normal (16 px).
    this.titleClockSize = 'normal',
    this.loopMs = 900,
    this.radarSource = '',
    this.satelliteSource = '',
    // FB Changed (20261214): the rain tile uses measured rain by default.
    // Nearcast (Rain Check) is a choice, not the default.
    this.showNearcastRain = false,
    // FB Changed (20261220): remember whether the app opens full screen. Off
    // opens in a normal window, so both modes are available.
    this.fullScreen = false,
    // FB Changed (20261231): remember the normal desktop window size and
    // whether the window was maximized, so the next start opens the same way.
    // Old profiles have no window size and start at the platform default size
    // in a normal window.
    this.windowWidth,
    this.windowHeight,
    this.windowMaximized = false,
    // FB Changed (20261220): true keeps the wide static scroll bar visible.
    // False uses the normal bar that fades in and out.
    this.alwaysShowScrollbar = false,
    // FB Changed (20261222): true shows active alerts in a scrolling ticker
    // in the dashboard footer on every page. Old profiles default to true.
    this.showAlertTicker = true,
    // FB Changed (20261228): true draws the NWS warning and hazard map layers
    // over the local radar for USA locations. Old profiles default to true.
    this.showLocalRadarAlerts = true,
    // FB Changed (20261228): separate on and off choices for the two NWS alert
    // overlay layers and the opacity of both layers. Old profiles keep both
    // layers on at full opacity.
    this.showLocalRadarAlertWarnings = true,
    this.showLocalRadarAlertHazards = true,
    this.localRadarAlertOpacity = 1.0,
    // FB Changed (20261220): ISS spotting choices. issDays is the length of
    // the pass list (1 to 14, default 7). The optional issLatitude and
    // issLongitude replace the weather station location when both are set.
    // FB Changed (20261224): the default is now 10 days, because NASA Spot
    // the Station lists about 10 days of passes and 10 passes can span 9 days.
    // this.issDays = 7,
    this.issDays = 10,
    this.issLatitude,
    this.issLongitude,
    // FB Changed (20261224): the default ISS tile view. False starts with the
    // next pass details; true starts with the pass list when more than one
    // pass is ahead. With one pass the tile always shows its details.
    this.issListView = false,
    // FB Changed (20261225): the app version whose What's new dialog the owner
    // has already seen. Empty means the dialog has not shown yet, so it opens
    // after the first start.
    this.whatsNewSeenVersion = '',
  }) : stationSources = stationSources ?? <WeatherStationSource>[],
       savedLocations = savedLocations ?? <SavedLocation>[];

  // FB Changed (20261226): the profile schema. Old files use
  // 'tempest.profile/1'; schema 2 adds stationSources and savedLocations.
  String schema;

  // FB Changed (20261226): saved weather station accounts. Each account keeps
  // only its brand, model and label here; credentials stay in secret files.
  List<WeatherStationSource> stationSources;

  // FB Changed (20261226): named latitude and longitude entries the user can
  // pick on a location tile.
  List<SavedLocation> savedLocations;

  String stationId;
  String stationName;
  double? latitude;
  double? longitude;
  String timezone;
  Units units;
  String layoutId;
  String themeId;

  /// True shows 1:05 PM. False shows 13:05.
  bool hour12;

  /// One of the keys in [dateStyleLabels].
  String dateStyle;

  /// FB Changed (20261221): one of the keys in [titleClockSizeLabels]. It
  /// sets the size of the date and the time in the title bar.
  String titleClockSize;

  /// Time each radar or satellite frame is shown, in milliseconds.
  int loopMs;

  /// Empty means pick the first source that covers the station.
  String radarSource;
  String satelliteSource;

  /// FB Changed (20261223): true shows the WeatherFlow nearcast (Rain Check)
  /// rain totals. False shows the measured REST forecast rain total, not the
  /// WebSocket daily rain value. The default is false, because this console
  /// exists to show the actual rain. The old lines are kept, commented, for
  /// history.
  // /// FB Changed (20261214): true shows the WeatherFlow nearcast (Rain Check)
  // /// rain totals. False shows the measured station rain. The default is false,
  // /// because this console exists to show the actual rain.
  bool showNearcastRain;

  /// FB Changed (20261220): true starts the desktop app full screen. False
  /// starts it in a normal window. Old profiles without this key start in a
  /// window.
  bool fullScreen;

  /// FB Changed (20261231): the last normal desktop window width in logical
  /// pixels. Null means no saved size, so the app uses the platform default.
  double? windowWidth;

  /// FB Changed (20261231): the last normal desktop window height in logical
  /// pixels. Null means no saved size, so the app uses the platform default.
  double? windowHeight;

  /// FB Changed (20261231): true starts a normal desktop window maximized.
  /// False starts it at the saved window size. A full screen start uses
  /// [fullScreen] instead.
  bool windowMaximized;

  /// FB Changed (20261220): true keeps the wide static scroll bar visible on
  /// the dashboard and other scroll areas. False uses the platform default
  /// bar, which shows while scrolling and then fades away.
  bool alwaysShowScrollbar;

  /// FB Changed (20261222): true shows a scrolling ticker in the dashboard
  /// footer while one or more alerts are active. False hides the ticker and
  /// leaves the footer as it was.
  bool showAlertTicker;

  /// FB Changed (20261228): true draws the NWS warning and hazard map layers
  /// over the local radar for USA locations. False hides the alert overlay.
  bool showLocalRadarAlerts;

  /// FB Changed (20261228): true draws the NWS short-fuse warnings layer
  /// (tornado, severe thunderstorm, flash flood and special marine warnings)
  /// over the local radar while the master switch is on.
  bool showLocalRadarAlertWarnings;

  /// FB Changed (20261228): true draws the NWS hazards layer (watches,
  /// advisories and long-duration hazards) over the local radar while the
  /// master switch is on.
  bool showLocalRadarAlertHazards;

  /// FB Changed (20261228): opacity of both alert overlay layers, from
  /// [localRadarAlertMinOpacity] (faint) to [localRadarAlertMaxOpacity]
  /// (solid).
  double localRadarAlertOpacity;

  /// FB Changed (20261220): number of days in the ISS pass list, 1 to 14.
  int issDays;

  /// FB Changed (20261220): optional custom point for the ISS pass list.
  /// Null means use the weather station location.
  double? issLatitude;
  double? issLongitude;

  /// FB Changed (20261224): true starts the ISS tile in the pass list when
  /// more than one pass is ahead. False starts with the next pass details.
  bool issListView;

  /// FB Changed (20261225): the app version whose What's new dialog was shown
  /// and closed. An empty value means it has not shown yet.
  String whatsNewSeenVersion;

  Map<String, dynamic> toJson() => <String, dynamic>{
    // FB Changed (20261226): save the profile schema field. The old line always
    // wrote schema 1; it is kept, commented, for history.
    // 'schema': 'tempest.profile/1',
    'schema': schema,
    // FB Changed (20261226): save the station accounts and saved locations.
    'stationSources': stationSources.map((source) => source.toJson()).toList(),
    'savedLocations': savedLocations
        .map((location) => location.toJson())
        .toList(),
    'stationId': stationId,
    'stationName': stationName,
    'latitude': latitude,
    'longitude': longitude,
    'timezone': timezone,
    'units': <String, String>{
      'temperature': units.temp.name,
      'wind': units.wind.name,
      'rain': units.rain.name,
      // FB Changed (20261214): save the pressure unit. An old profile has no
      // key and loads millibar.
      'pressure': units.pressureUnit.name,
    },
    'layoutId': layoutId,
    'themeId': themeId,
    'hour12': hour12,
    'dateStyle': dateStyle,
    // FB Changed (20261221): save the title clock size choice.
    'titleClockSize': titleClockSize,
    'loopMs': loopMs,
    'radarSource': radarSource,
    'satelliteSource': satelliteSource,
    // FB Changed (20261214): save the rain source choice.
    'showNearcastRain': showNearcastRain,
    // FB Changed (20261220): save the full screen start choice.
    'fullScreen': fullScreen,
    // FB Changed (20261231): save the normal desktop window size and the
    // maximized start state.
    'windowWidth': windowWidth,
    'windowHeight': windowHeight,
    'windowMaximized': windowMaximized,
    // FB Changed (20261220): save the scroll bar choice.
    'alwaysShowScrollbar': alwaysShowScrollbar,
    // FB Changed (20261222): save the alert ticker choice.
    'showAlertTicker': showAlertTicker,
    // FB Changed (20261228): save the local radar alert overlay choice.
    'showLocalRadarAlerts': showLocalRadarAlerts,
    // FB Changed (20261228): save the two alert layer switches and the overlay
    // opacity.
    'showLocalRadarAlertWarnings': showLocalRadarAlertWarnings,
    'showLocalRadarAlertHazards': showLocalRadarAlertHazards,
    'localRadarAlertOpacity': localRadarAlertOpacity,
    // FB Changed (20261220): save the ISS spotting choices.
    'issDays': issDays,
    'issLatitude': issLatitude,
    'issLongitude': issLongitude,
    // FB Changed (20261224): save the default ISS tile view.
    'issListView': issListView,
    // FB Changed (20261225): save the version whose What's new dialog was seen.
    'whatsNewSeenVersion': whatsNewSeenVersion,
  };

  static Profile fromJson(Map<String, dynamic> json) {
    final units = json['units'];
    var parsed = const Units();
    if (units is Map<String, dynamic>) {
      parsed = Units(
        temp: TempUnit.values.firstWhere(
          (value) => value.name == units['temperature'],
          orElse: () => TempUnit.fahrenheit,
        ),
        wind: WindUnit.values.firstWhere(
          (value) => value.name == units['wind'],
          orElse: () => WindUnit.mph,
        ),
        rain: RainUnit.values.firstWhere(
          (value) => value.name == units['rain'],
          orElse: () => RainUnit.inch,
        ),
        // FB Changed (20261214): the old profile had no pressure unit. It
        // keeps millibar, the unit the station sends.
        pressureUnit: PressureUnit.values.firstWhere(
          (value) => value.name == units['pressure'],
          orElse: () => PressureUnit.mbar,
        ),
      );
    }
    final dateStyle = json['dateStyle'] is String
        ? json['dateStyle'] as String
        : 'weekday';
    // FB Changed (20261221): an old profile has no title clock size, so it
    // uses normal (16 px). An unknown key falls back to normal too.
    final titleClockSize = json['titleClockSize'] is String
        ? json['titleClockSize'] as String
        : 'normal';
    return Profile(
      // FB Changed (20261226): an old profile file has no schema key, so it
      // loads as schema 1 and the one-time migration runs. The new lists drop
      // bad or duplicate entries. The old constructor call is kept, commented,
      // for history.
      schema: json['schema'] is String
          ? json['schema'] as String
          : 'tempest.profile/1',
      stationSources: _stationSourcesFromJson(json['stationSources']),
      savedLocations: _savedLocationsFromJson(json['savedLocations']),
      stationId: json['stationId'] is String ? json['stationId'] as String : '',
      stationName: json['stationName'] is String
          ? json['stationName'] as String
          : '',
      latitude: json['latitude'] is num
          ? (json['latitude'] as num).toDouble()
          : null,
      longitude: json['longitude'] is num
          ? (json['longitude'] as num).toDouble()
          : null,
      timezone: json['timezone'] is String
          ? json['timezone'] as String
          : 'auto',
      units: parsed,
      layoutId: json['layoutId'] is String
          ? json['layoutId'] as String
          : 'default',
      themeId: json['themeId'] is String
          ? json['themeId'] as String
          : 'cockpit',
      hour12: json['hour12'] is bool ? json['hour12'] as bool : false,
      dateStyle: dateStyleLabels.containsKey(dateStyle) ? dateStyle : 'weekday',
      // FB Changed (20261221): keep a known title clock size, else normal.
      titleClockSize: titleClockSizeLabels.containsKey(titleClockSize)
          ? titleClockSize
          : 'normal',
      loopMs: json['loopMs'] is num
          ? (json['loopMs'] as num).toInt().clamp(200, 5000)
          : 900,
      radarSource: json['radarSource'] is String
          ? json['radarSource'] as String
          : '',
      satelliteSource: json['satelliteSource'] is String
          ? json['satelliteSource'] as String
          : '',
      // FB Changed (20261214): an old profile has no rain choice, so it keeps
      // the measured rain that this app is for.
      showNearcastRain: json['showNearcastRain'] is bool
          ? json['showNearcastRain'] as bool
          : false,
      // FB Changed (20261220): an old profile has no full screen choice, so it
      // starts in a normal window.
      fullScreen: json['fullScreen'] is bool
          ? json['fullScreen'] as bool
          : false,
      // FB Changed (20261231): an old profile has no window size, so it opens
      // at the platform default size. A bad or out-of-range size is ignored.
      windowWidth: _savedWindowDimension(json['windowWidth']),
      windowHeight: _savedWindowDimension(json['windowHeight']),
      // FB Changed (20261231): an old profile opens in a normal window, not
      // maximized.
      windowMaximized: json['windowMaximized'] is bool
          ? json['windowMaximized'] as bool
          : false,
      // FB Changed (20261220): an old profile has no scroll bar choice, so it
      // uses the normal bar that fades in and out.
      alwaysShowScrollbar: json['alwaysShowScrollbar'] is bool
          ? json['alwaysShowScrollbar'] as bool
          : false,
      // FB Changed (20261222): an old profile has no alert ticker choice, so
      // the ticker is on. It only shows while alerts are active.
      showAlertTicker: json['showAlertTicker'] is bool
          ? json['showAlertTicker'] as bool
          : true,
      // FB Changed (20261228): an old profile has no local radar alert overlay
      // choice, so the overlay is on for USA locations.
      showLocalRadarAlerts: json['showLocalRadarAlerts'] is bool
          ? json['showLocalRadarAlerts'] as bool
          : true,
      // FB Changed (20261228): an old profile has no layer switches or
      // opacity, so both layers stay on at full opacity. A bad opacity value
      // falls back to a safe value.
      showLocalRadarAlertWarnings: json['showLocalRadarAlertWarnings'] is bool
          ? json['showLocalRadarAlertWarnings'] as bool
          : true,
      showLocalRadarAlertHazards: json['showLocalRadarAlertHazards'] is bool
          ? json['showLocalRadarAlertHazards'] as bool
          : true,
      localRadarAlertOpacity: _localRadarAlertOpacityFromJson(
        json['localRadarAlertOpacity'],
      ),
      // FB Changed (20261220): an old profile has no ISS choices, so it uses
      // the station location for 7 days.
      // FB Changed (20261224): an old profile with no days choice now uses the
      // 10 day default, the same as a new profile. The old fallback line is
      // kept, commented, for history.
      issDays: json['issDays'] is num
          ? (json['issDays'] as num).toInt().clamp(1, 14)
          // : 7,
          : 10,
      issLatitude: _issCoordinate(json['issLatitude'], 90),
      issLongitude: _issCoordinate(json['issLongitude'], 180),
      // FB Changed (20261224): an old profile has no ISS view choice, so the
      // tile starts with the next pass details.
      issListView: json['issListView'] is bool
          ? json['issListView'] as bool
          : false,
      // FB Changed (20261225): an old profile has no seen version, so the
      // What's new dialog opens once after the first start on this version.
      whatsNewSeenVersion: json['whatsNewSeenVersion'] is String
          ? json['whatsNewSeenVersion'] as String
          : '',
    );
  }

  static Future<Profile> load(File file) async {
    try {
      if (!await file.exists()) {
        return Profile();
      }
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        return Profile.fromJson(decoded);
      }
      return Profile();
    } on FileSystemException catch (error) {
      AppLog.instance.warn('Profile read failed: ${error.message}');
      return Profile();
    } on FormatException catch (error) {
      AppLog.instance.warn('Profile is damaged: ${error.message}');
      return Profile();
    }
  }

  Future<void> save(File file) async {
    try {
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(toJson()),
        flush: true,
      );
    } on FileSystemException catch (error) {
      AppLog.instance.error('Profile save failed', error);
    }
  }
}

// FB Changed (20261226): reads the saved weather station accounts. Bad entries
// and duplicate ids are dropped, so one bad row never blocks the profile.
List<WeatherStationSource> _stationSourcesFromJson(Object? raw) {
  final result = <WeatherStationSource>[];
  if (raw is! List) {
    return result;
  }
  final seen = <String>{};
  for (final item in raw) {
    final source = WeatherStationSource.fromJson(item);
    if (source == null || !seen.add(source.id)) {
      continue;
    }
    result.add(source);
  }
  return result;
}

// FB Changed (20261226): reads the saved named locations. Bad entries, duplicate
// ids and duplicate names ignoring case are dropped.
List<SavedLocation> _savedLocationsFromJson(Object? raw) {
  final result = <SavedLocation>[];
  if (raw is! List) {
    return result;
  }
  final seenIds = <String>{};
  for (final item in raw) {
    final location = SavedLocation.fromJson(item);
    if (location == null || !seenIds.add(location.id)) {
      continue;
    }
    if (savedLocationNameError(location.name, result) != null) {
      continue;
    }
    result.add(location);
  }
  return result;
}

// FB Changed (20261220): reads one saved ISS coordinate. A bad value is null,
// so the pass list falls back to the weather station location.
double? _issCoordinate(Object? value, double limit) {
  if (value is! num) {
    return null;
  }
  final number = value.toDouble();
  if (!number.isFinite || number < -limit || number > limit) {
    return null;
  }
  return number;
}

// FB Changed (20261228): the opacity range of the NWS alert overlay layers.
// The Settings slider, the profile parser and the caller clamp use the same
// limits.
const double localRadarAlertMinOpacity = 0.1;
const double localRadarAlertMaxOpacity = 1.0;

// FB Changed (20261228): reads the saved alert overlay opacity. A missing,
// non-numeric or non-finite value falls back to full opacity. A value outside
// the slider range is clamped to the nearest limit.
double _localRadarAlertOpacityFromJson(Object? value) {
  if (value is! num) {
    return localRadarAlertMaxOpacity;
  }
  final opacity = value.toDouble();
  if (!opacity.isFinite) {
    return localRadarAlertMaxOpacity;
  }
  return opacity
      .clamp(localRadarAlertMinOpacity, localRadarAlertMaxOpacity)
      .toDouble();
}

// FB Changed (20261231): the valid range for a saved desktop window width or
// height, in logical pixels. A value outside this range is ignored.
const double minSavedWindowSize = 200.0;
const double maxSavedWindowSize = 16384.0;

// FB Changed (20261231): true when a saved window width or height is a finite
// number in the valid range. The profile parser and the caller use this check.
bool isValidSavedWindowDimension(double value) =>
    value.isFinite && value >= minSavedWindowSize && value <= maxSavedWindowSize;

// FB Changed (20261231): reads one saved window width or height. A missing,
// non-numeric, non-finite or out-of-range value returns null.
double? _savedWindowDimension(Object? value) {
  if (value is! num) {
    return null;
  }
  final number = value.toDouble();
  if (!isValidSavedWindowDimension(number)) {
    return null;
  }
  return number;
}
