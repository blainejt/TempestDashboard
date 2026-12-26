// Tempest Console
// FB Changed (20261226): created this file. It holds the station key, the
// station list entry shown in tile setup, and the in-memory station catalog
// filled from each weather station account's model API response. The account
// list owner stays profile.stationSources.

import '../core/weather_station_source.dart';
import '../data/weatherflow/models.dart';

/// Identifies one station on one weather station account.
class StationKey {
  const StationKey({required this.sourceId, required this.stationId});

  final String sourceId;
  final int stationId;

  String get id => '$sourceId:$stationId';

  /// Reads a `sourceId:stationId` key. A bad value returns null.
  static StationKey? parse(String value) {
    final index = value.lastIndexOf(':');
    if (index <= 0 || index == value.length - 1) {
      return null;
    }
    final sourceId = value.substring(0, index);
    final stationId = int.tryParse(value.substring(index + 1));
    if (!isValidStationSourceId(sourceId) ||
        stationId == null ||
        stationId <= 0) {
      return null;
    }
    return StationKey(sourceId: sourceId, stationId: stationId);
  }

  @override
  bool operator ==(Object other) {
    return other is StationKey &&
        other.sourceId == sourceId &&
        other.stationId == stationId;
  }

  @override
  int get hashCode => Object.hash(sourceId, stationId);

  @override
  String toString() => id;
}

/// One station listed in tile setup, with the account label it came from.
class StationListing {
  const StationListing({
    required this.key,
    required this.stationName,
    required this.sourceLabel,
    required this.brand,
    required this.model,
    required this.latitude,
    required this.longitude,
    required this.station,
  });

  final StationKey key;
  final String stationName;
  final String sourceLabel;
  final String brand;
  final String model;
  final double latitude;
  final double longitude;
  final Station station;
}

class _CatalogEntry {
  _CatalogEntry(this.source, this.stations);

  WeatherStationSource source;
  List<Station> stations;
  String? error;
}

/// In-memory station lists per account id. The catalog keeps only the stations
/// and the last error for each account; profile.stationSources owns accounts.
class StationCatalog {
  final Map<String, _CatalogEntry> _entries = <String, _CatalogEntry>{};

  /// Copies the account details for an existing account without touching its
  /// station list or error. Used before a refresh and after a label edit.
  void registerSource(WeatherStationSource source) {
    final existing = _entries[source.id];
    if (existing == null) {
      _entries[source.id] = _CatalogEntry(source, const <Station>[]);
    } else {
      existing.source = source;
    }
  }

  /// Stores the station list from a good response and clears the account error.
  void replaceStations(WeatherStationSource source, List<Station> stations) {
    final list = List<Station>.unmodifiable(stations);
    final existing = _entries[source.id];
    if (existing == null) {
      final entry = _CatalogEntry(source, list);
      _entries[source.id] = entry;
    } else {
      existing.source = source;
      existing.stations = list;
      existing.error = null;
    }
  }

  /// Stores the last error for an account and keeps its last good stations.
  void setError(String sourceId, String? message) {
    final entry = _entries[sourceId];
    if (entry != null) {
      entry.error = message;
    }
  }

  /// Drops an account and its stations, for example after account removal.
  void removeSource(String sourceId) {
    _entries.remove(sourceId);
  }

  List<Station> stationsForSource(String sourceId) {
    return _entries[sourceId]?.stations ?? const <Station>[];
  }

  String? errorFor(String sourceId) => _entries[sourceId]?.error;

  List<StationListing> _listingsWhere(bool Function(_CatalogEntry) test) {
    final result = <StationListing>[];
    for (final entry in _entries.values) {
      if (!test(entry)) {
        continue;
      }
      for (final station in entry.stations) {
        result.add(
          StationListing(
            key: StationKey(sourceId: entry.source.id, stationId: station.id),
            stationName: station.name,
            sourceLabel: entry.source.label,
            brand: entry.source.brand,
            model: entry.source.model,
            latitude: station.latitude,
            longitude: station.longitude,
            station: station,
          ),
        );
      }
    }
    return result;
  }

  /// All stations of one brand, across its models.
  List<StationListing> listingsForBrand(String brand) {
    return _listingsWhere((entry) => entry.source.brand == brand);
  }

  /// Only the stations of accounts saved with this brand and model.
  List<StationListing> listingsForModel(String brand, String model) {
    return _listingsWhere(
      (entry) => entry.source.brand == brand && entry.source.model == model,
    );
  }

  StationListing? listingFor(StationKey key) {
    final entry = _entries[key.sourceId];
    if (entry == null) {
      return null;
    }
    for (final station in entry.stations) {
      if (station.id == key.stationId) {
        return StationListing(
          key: key,
          stationName: station.name,
          sourceLabel: entry.source.label,
          brand: entry.source.brand,
          model: entry.source.model,
          latitude: station.latitude,
          longitude: station.longitude,
          station: station,
        );
      }
    }
    return null;
  }
}
