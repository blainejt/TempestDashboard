// Tempest Console
// FB Changed (20261226): created this file. It holds the tile option keys for
// station and location sources, the tile type sets, and the helpers that pick
// a tile's own point or fall back to the default location.

import '../core/profile.dart';
import '../core/saved_location.dart';
import '../core/validate.dart';
import '../data/sources/registry.dart';
import '../ui/layout/layout_spec.dart';

// FB Changed (20261226): tile option keys for the station and location source.
const String tileStationSourceKey = 'stationSource';
const String tileStationIdKey = 'stationId';
const String tileLatitudeKey = 'latitude';
const String tileLongitudeKey = 'longitude';
const String tileIssDaysKey = 'days';
const String tileIssListViewKey = 'listView';

// FB Changed (20261226): the Tempest station tiles bind to one station each.
const Set<String> tempestStationTileTypes = <String>{
  'temperature',
  'wind',
  'rain',
  'lightning',
  'pressure',
  'forecast',
};

// FB Changed (20261226): the location-driven tiles can set their own point.
const Set<String> locationTileTypes = <String>{
  'sun',
  'moon',
  'iss',
  'santa',
  'alerts',
  'radar',
  'localRadar',
  'satellite',
  'cyclone',
  'air',
  // FB Changed (20261228): the Open-Meteo forecast tile follows the location
  // tile rules, so it can set its own point or use the default location.
  'openMeteo',
};

double? _tileCoordinate(TileSpec tile, String key, double limit) {
  final raw = tile.options[key];
  if (raw is! num) {
    return null;
  }
  final value = raw.toDouble();
  if (!value.isFinite || value < -limit || value > limit) {
    return null;
  }
  return value;
}

/// FB Changed (20261226): true when the tile has its own valid latitude and
/// longitude options.
bool tileHasOwnLocation(TileSpec tile) {
  return _tileCoordinate(tile, tileLatitudeKey, 90) != null &&
      _tileCoordinate(tile, tileLongitudeKey, 180) != null;
}

/// FB Changed (20261226): the point a location tile uses. A valid tile option
/// pair wins; otherwise the profile default location is used; otherwise null.
LatLng? tileLocation(TileSpec tile, Profile profile) {
  final tileLat = _tileCoordinate(tile, tileLatitudeKey, 90);
  final tileLon = _tileCoordinate(tile, tileLongitudeKey, 180);
  if (tileLat != null && tileLon != null) {
    return LatLng(tileLat, tileLon);
  }
  final lat = profile.latitude;
  final lon = profile.longitude;
  if (lat != null &&
      lon != null &&
      isValidLatitude(lat) &&
      isValidLongitude(lon)) {
    return LatLng(lat, lon);
  }
  return null;
}

/// FB Changed (20261226): the label used in the alert ticker and tile titles.
/// A custom tile title wins, then a saved location with the same point, then
/// the point as two decimals. No point and no title gives an empty string.
String tileLocationLabel(TileSpec tile, Profile profile) {
  final title = tile.title.trim();
  final defaultLabel = tileTypeLabels[tile.type] ?? '';
  // FB Changed (20261226): a default title can be the full type label or its
  // short form, which the layout editor and the stock layouts use.
  final cut = defaultLabel.indexOf(' (');
  final shortLabel = cut < 0 ? defaultLabel : defaultLabel.substring(0, cut);
  if (title.isNotEmpty && title != defaultLabel && title != shortLabel) {
    return title;
  }
  final point = tileLocation(tile, profile);
  if (point == null) {
    return '';
  }
  // FB Changed (20261226): the 1e-5 match adds a tiny margin, because a
  // decimal difference of 1e-5 can land just above 1e-5 in binary floating
  // point.
  const double tolerance = 0.000010001;
  for (final location in profile.savedLocations) {
    if ((location.latitude - point.latitude).abs() <= tolerance &&
        (location.longitude - point.longitude).abs() <= tolerance) {
      return location.name;
    }
  }
  return '${point.latitude.toStringAsFixed(2)}, '
      '${point.longitude.toStringAsFixed(2)}';
}
