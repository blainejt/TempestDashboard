// Tempest Dashboard
// FB Changed (20261226): created this file. It holds the pure one-time
// migration from the old single-station profile and layouts to the weather
// station source model. It does no file or network I/O; the controller writes
// the changed layouts and the profile only after every write is ready.

import '../core/profile.dart';
import '../core/saved_location.dart';
import '../core/weather_station_source.dart';
import '../ui/layout/layout_spec.dart';
import 'tile_resolution.dart';

// FB Changed (20261226): the result of one pure migration pass.
class MigrationOutcome {
  const MigrationOutcome({
    required this.changed,
    required this.layouts,
    required this.changedLayoutIds,
    required this.addedLegacySource,
  });

  final bool changed;
  final List<LayoutSpec> layouts;
  final Set<String> changedLayoutIds;
  final bool addedLegacySource;
}

// FB Changed (20261226): the schema written by this release and the id of the
// account created for the old single station.
const String migratedProfileSchema = 'tempest.profile/2';
const String legacyWeatherStationSourceId = 'wf-legacy';

// FB Changed (20261226): true for a tile option with a finite number in range.
bool _validCoordinate(Object? raw, bool Function(double) check) {
  if (raw is! num) {
    return false;
  }
  return check(raw.toDouble());
}

// FB Changed (20261226): true when the tile already has its own valid point.
bool _hasOwnLocation(Map<String, dynamic> options) {
  return _validCoordinate(options[tileLatitudeKey], isValidLatitude) &&
      _validCoordinate(options[tileLongitudeKey], isValidLongitude);
}

// FB Changed (20261226): true when the tile already names a saved account and
// a positive station id. A bound tile is left alone, so the migration is
// idempotent and keeps a user pick.
bool _hasStationBinding(Map<String, dynamic> options) {
  final rawSource = options[tileStationSourceKey];
  final rawId = options[tileStationIdKey];
  final id = rawId is int
      ? rawId
      : (rawId is String ? int.tryParse(rawId.trim()) : null);
  return rawSource is String &&
      isValidStationSourceId(rawSource.trim()) &&
      id != null &&
      id > 0;
}

/// FB Changed (20261226): one-time migration of the old profile and saved
/// layouts. It binds old Tempest tiles to the old station when a legacy token
/// exists, copies the old ISS point or default location into old location
/// tiles, and adds the old ISS days and list view choice to ISS tiles. It
/// never changes [Profile.schema]; the controller sets schema 2 after every
/// file write succeeds.
MigrationOutcome migrateProfileAndLayouts({
  required Profile profile,
  required List<LayoutSpec> layouts,
  required bool hasLegacyToken,
}) {
  if (profile.schema == migratedProfileSchema) {
    return MigrationOutcome(
      changed: false,
      layouts: layouts,
      changedLayoutIds: const <String>{},
      addedLegacySource: false,
    );
  }
  // FB Changed (20261226): the old single station must be a positive number.
  final trimmedId = profile.stationId.trim();
  final stationNumber = int.tryParse(trimmedId);
  final hasLegacyStation = stationNumber != null && stationNumber > 0;
  var addedLegacySource = false;
  String? bindingSourceId;
  // FB Changed (20261226): the old app used the Tempest Home station endpoint,
  // so the legacy account is a Tempest Home account. Without a legacy token no
  // account is added and station tiles stay unbound.
  if (hasLegacyStation && hasLegacyToken) {
    final exists = profile.stationSources.any(
      (source) => source.id == legacyWeatherStationSourceId,
    );
    if (!exists) {
      profile.stationSources.add(
        const WeatherStationSource(
          id: legacyWeatherStationSourceId,
          brand: 'weatherflow',
          model: tempestHomeModel,
          label: 'WeatherFlow',
        ),
      );
      addedLegacySource = true;
    }
    bindingSourceId = legacyWeatherStationSourceId;
  }
  // FB Changed (20261226): the old ISS custom point wins when it is valid.
  final issLat = profile.issLatitude;
  final issLon = profile.issLongitude;
  final hasIssPoint =
      issLat != null &&
      issLon != null &&
      isValidLatitude(issLat) &&
      isValidLongitude(issLon);
  final defaultLat = profile.latitude;
  final defaultLon = profile.longitude;
  final hasDefaultPoint =
      defaultLat != null &&
      defaultLon != null &&
      isValidLatitude(defaultLat) &&
      isValidLongitude(defaultLon);
  final issDays = profile.issDays.clamp(1, 14).toInt();
  final newLayouts = <LayoutSpec>[];
  final changedIds = <String>{};
  for (final layout in layouts) {
    var layoutChanged = false;
    final newPages = <PageSpec>[];
    for (final page in layout.pages) {
      var pageChanged = false;
      final newTiles = <TileSpec>[];
      for (final tile in page.tiles) {
        final options = Map<String, dynamic>.from(tile.options);
        var tileChanged = false;
        if (tempestStationTileTypes.contains(tile.type)) {
          if (!_hasStationBinding(options) &&
              bindingSourceId != null &&
              hasLegacyStation) {
            options[tileStationSourceKey] = bindingSourceId;
            options[tileStationIdKey] = trimmedId;
            tileChanged = true;
          }
        }
        if (tile.type == 'iss') {
          if (options[tileIssDaysKey] is! num) {
            options[tileIssDaysKey] = issDays;
            tileChanged = true;
          }
          if (options[tileIssListViewKey] is! bool) {
            options[tileIssListViewKey] = profile.issListView;
            tileChanged = true;
          }
          if (!_hasOwnLocation(options)) {
            if (hasIssPoint) {
              options[tileLatitudeKey] = issLat;
              options[tileLongitudeKey] = issLon;
              tileChanged = true;
            } else if (hasDefaultPoint) {
              options[tileLatitudeKey] = defaultLat;
              options[tileLongitudeKey] = defaultLon;
              tileChanged = true;
            }
          }
        } else if (locationTileTypes.contains(tile.type)) {
          if (!_hasOwnLocation(options) && hasDefaultPoint) {
            options[tileLatitudeKey] = defaultLat;
            options[tileLongitudeKey] = defaultLon;
            tileChanged = true;
          }
        }
        if (tileChanged) {
          layoutChanged = true;
          pageChanged = true;
          newTiles.add(tile.copyWith(options: options));
        } else {
          newTiles.add(tile);
        }
      }
      newPages.add(pageChanged ? page.copyWith(tiles: newTiles) : page);
    }
    if (layoutChanged) {
      changedIds.add(layout.id);
      newLayouts.add(layout.copyWith(pages: newPages));
    } else {
      newLayouts.add(layout);
    }
  }
  return MigrationOutcome(
    changed: changedIds.isNotEmpty || addedLegacySource,
    layouts: newLayouts,
    changedLayoutIds: changedIds,
    addedLegacySource: addedLegacySource,
  );
}
