// Tempest Dashboard
// FB Changed (20261226): created this file for per-location state. One
// LocationRuntime holds the alerts, air quality and ISS passes of one point.
// A tile without its own point uses the default location runtime, so the old
// single-location controller fields keep working through getters and setters.

import 'dart:async';

import '../core/iss_orbit.dart';
import '../data/sources/air.dart';
import '../data/sources/alerts.dart';
// FB Changed (20261228): the Open-Meteo daily forecast of this location.
import '../data/sources/open_meteo.dart';
// FB Changed (20261226): image feed state uses the image frame and freshness
// types.
import '../data/sources/image_source.dart';
import '../data/sources/registry.dart';

class LocationKey {
  const LocationKey._(this.id, this.point);

  // FB Changed (20261226): the key for no known point.
  static const LocationKey none = LocationKey._('default', null);

  // FB Changed (20261226): the key of one point, normalized to five decimal
  // places. -0.0 becomes 0.0 so the id text is stable.
  static LocationKey fromPoint(LatLng point) {
    final lat = _fixed(point.latitude);
    final lon = _fixed(point.longitude);
    return LocationKey._('$lat,$lon', LatLng(lat, lon));
  }

  static double _fixed(double value) {
    final rounded = double.parse(value.toStringAsFixed(5));
    return rounded == 0 ? 0.0 : rounded;
  }

  final String id;
  final LatLng? point;

  @override
  bool operator ==(Object other) => other is LocationKey && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'LocationKey($id)';
}

// FB Changed (20261226): one radar or satellite feed of one location. The
// feed key also names the tile source option, so two tiles at the same point
// can show different sources. Run, busy and pending guards drop a late reply
// for an old point or source.
class ImageFeedState {
  List<ImageFrame> frames = <ImageFrame>[];
  LatLngBounds? bounds;
  ImageFreshness freshness = const ImageFreshness();
  String? message;
  int? imageHash;
  bool busy = false;
  bool pending = false;
  int run = 0;
}

// FB Changed (20261226): the map key of one image feed. An empty source option
// means the first enabled source that covers the point.
String imageFeedKey(String kind, LocationKey key, String sourceOption) =>
    '$kind|${key.id}|$sourceOption';

// FB Changed (20261226): all data of one location point. The controller owns
// file, network and timer work; this class stores the values and the guards
// that drop a late answer for an old point.
class LocationRuntime {
  LocationRuntime({required this.key, required this.now})
    : point = key.point;

  final LocationKey key;
  final LatLng? point;
  final DateTime Function() now;

  // Alerts feed of this location.
  List<WeatherAlert> alerts = <WeatherAlert>[];
  String? alertsMessage;
  bool busyAlerts = false;
  int alertsRun = 0;

  // Air quality of this location.
  AirQuality? air;
  String? airMessage;
  bool busyAir = false;
  int airRun = 0;

  // FB Changed (20261228): the Open-Meteo daily forecast of this location.
  // These lines are new and follow the air fields.
  OpenMeteoForecast? openMeteo;
  String? openMeteoMessage;
  bool busyOpenMeteo = false;
  int openMeteoRun = 0;

  // ISS passes of this location, calculated for up to 14 days.
  List<IssPass> issPasses = <IssPass>[];
  DateTime? issPassesAt;
  String? issMessage;
  bool issBusy = false;
  int issRun = 0;
  Timer? issRecompute;

  // FB Changed (20261226): image feeds of this location. Radar and satellite
  // feeds are keyed by kind, location and source option; the local radar keeps
  // its own feed and overlays.
  final Map<String, ImageFeedState> radarFeeds = <String, ImageFeedState>{};
  final Map<String, ImageFeedState> satelliteFeeds =
      <String, ImageFeedState>{};
  ImageFeedState localRadarFeed = ImageFeedState();
  ImageFrame? localRadarBorder;
  ImageFrame? localRadarRoads;
  ImageFrame? localRadarCounties;
  // FB Changed (20261228): NWS warning and hazard overlay frames for the
  // local radar of this location. Null means no overlay or the setting is off.
  ImageFrame? localRadarWarnings;
  ImageFrame? localRadarHazards;
  // FB Changed (20261228): the alerts with their polygons across the whole
  // local radar box, one list per alert layer, loaded with the layer frame. The
  // tap lookup uses these for areas away from the tile point.
  List<WeatherAlert> localRadarWarningAreas = <WeatherAlert>[];
  List<WeatherAlert> localRadarHazardAreas = <WeatherAlert>[];
  // FB Changed (20261228): when the last load of each alert layer failed or
  // was paused. Null after a good load, so the tile can tell a failed layer
  // from one that is still loading. The tile and the large view read these
  // fields for the alert area status note.
  DateTime? localRadarWarningsFailedAt;
  DateTime? localRadarHazardsFailedAt;
  // FB Changed (20261228): the chosen local radar source id and the guard for
  // the two-minute alert overlay refresh. The source id lets the timer skip
  // RIDGE fallback images, which have no shared map box.
  String? localRadarSourceId;
  int localRadarAlertsRun = 0;
  bool localRadarAlertsBusy = false;
  // FB Changed (20261228): true when an alert layer switch turned on while a
  // radar poll was still busy, so the alert layers reload when that poll ends.
  // FB Changed (20261228): the flag is also set when the alert list of the
  // location gains or drops an alert during a busy radar poll or alert refresh,
  // so one reload runs at the end.
  bool localRadarAlertsPending = false;
  String? localRadarLabel;
  DateTime? roadsFailedAt;
  DateTime? countiesFailedAt;
  // FB Changed (20261226): NEXRAD Level 2 loop of this location. The old
  // controller shared fields are kept, commented, for history. Each location
  // keeps its own decoded scans, so two local radar tiles never replace each
  // other's loop.
  final List<ImageFrame> nexradLoop = <ImageFrame>[];
  String? nexradLastKey;
  String? nexradStation;
  String? nexradBoundsKey;

  // FB Changed (20261226): the legacy station-change path clears the default
  // location runtime. Run counters increase, so a reply still on its way for
  // the old point is dropped. The old ISS recompute timer stops too.
  void clearForLocationChange() {
    alertsRun++;
    busyAlerts = false;
    alerts = <WeatherAlert>[];
    alertsMessage = null;
    airRun++;
    busyAir = false;
    air = null;
    airMessage = null;
    // FB Changed (20261228): drop the Open-Meteo forecast with the old point.
    // These lines are new and follow the air reset.
    openMeteoRun++;
    busyOpenMeteo = false;
    openMeteo = null;
    openMeteoMessage = null;
    issRun++;
    issBusy = false;
    issPasses = <IssPass>[];
    issPassesAt = null;
    issMessage = null;
    issRecompute?.cancel();
    issRecompute = null;
    // FB Changed (20261226): image feeds are dropped too. The run counters go
    // up, so a late reply for the old point cannot write over the new one.
    for (final feed in radarFeeds.values) {
      _clearFeed(feed);
    }
    radarFeeds.clear();
    for (final feed in satelliteFeeds.values) {
      _clearFeed(feed);
    }
    satelliteFeeds.clear();
    _clearFeed(localRadarFeed);
    localRadarBorder = null;
    localRadarRoads = null;
    localRadarCounties = null;
    // FB Changed (20261228): drop the alert overlays with the old point.
    localRadarWarnings = null;
    localRadarHazards = null;
    // FB Changed (20261228): drop the box alert area polygons with the old
    // point.
    localRadarWarningAreas = <WeatherAlert>[];
    localRadarHazardAreas = <WeatherAlert>[];
    // FB Changed (20261228): drop the alert failure times with the old point.
    localRadarWarningsFailedAt = null;
    localRadarHazardsFailedAt = null;
    // FB Changed (20261228): cancel an in-flight alert overlay refresh and
    // drop the source id with the old point.
    localRadarAlertsRun++;
    localRadarAlertsBusy = false;
    // FB Changed (20261228): drop a pending alert layer reload with the old
    // point.
    localRadarAlertsPending = false;
    localRadarSourceId = null;
    localRadarLabel = null;
    roadsFailedAt = null;
    countiesFailedAt = null;
    // FB Changed (20261226): the decoded NEXRAD loop is dropped with the old
    // point.
    nexradLoop.clear();
    nexradLastKey = null;
    nexradStation = null;
    nexradBoundsKey = null;
  }

  // FB Changed (20261226): clears one image feed and invalidates any reply on
  // its way, without dropping the feed entry itself (the UI holds it).
  void _clearFeed(ImageFeedState feed) {
    feed.run++;
    feed.busy = false;
    feed.pending = false;
    feed.frames = <ImageFrame>[];
    feed.bounds = null;
    feed.freshness = const ImageFreshness();
    feed.message = null;
    feed.imageHash = null;
  }
}
