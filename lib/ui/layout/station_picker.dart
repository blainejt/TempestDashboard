// Tempest Dashboard
// FB Changed (20261226): created this file. The station picker is the station
// drop-down of tile setup. It lists the stations of every saved account with
// the account label, writes both tile option keys, and keeps a saved binding
// visible when the station list is not loaded yet.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../state/app_controller.dart';
import '../../state/station_catalog.dart';
import '../../state/tile_resolution.dart';
import 'layout_spec.dart';

/// FB Changed (20261226): the shared station label of the picker and the
/// station location shortcut.
String stationListingLabel(StationListing listing) =>
    '${listing.stationName} — ${listing.sourceLabel}';

/// FB Changed (20261226): station listings sorted by station name, then
/// account label, so both pickers show the same order.
List<StationListing> sortedStationListings(AppController controller) {
  final list = List<StationListing>.from(controller.tempestStations);
  list.sort((a, b) {
    final byName = a.stationName.toLowerCase().compareTo(
      b.stationName.toLowerCase(),
    );
    if (byName != 0) {
      return byName;
    }
    return a.sourceLabel.toLowerCase().compareTo(b.sourceLabel.toLowerCase());
  });
  return list;
}

class StationPicker extends StatelessWidget {
  const StationPicker({
    super.key,
    required this.controller,
    required this.tile,
    required this.onChanged,
  });

  final AppController controller;
  final TileSpec tile;
  final void Function(String? sourceId, String? stationId) onChanged;

  // FB Changed (20261226): the tile option pair as a station key id, or an
  // empty string when the tile has no station option.
  String _currentValue() {
    final rawSource = tile.options[tileStationSourceKey];
    final rawId = tile.options[tileStationIdKey];
    if (rawSource is! String || rawSource.isEmpty || rawId == null) {
      return '';
    }
    if (rawId is num) {
      return '$rawSource:${rawId.toInt()}';
    }
    if (rawId is String && rawId.trim().isNotEmpty) {
      return '$rawSource:${rawId.trim()}';
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stations = sortedStationListings(controller);
    final current = _currentValue();
    final known = stations.any((listing) => listing.key.id == current);
    // FB Changed (20261226): the old local value list is kept, commented, for
    // history. The drop-down items below build the same order directly.
    // final values = <String>[
    //   '',
    //   for (final listing in stations) listing.key.id,
    //   if (current.isNotEmpty && !known) current,
    // ];
    final errors = <Widget>[];
    for (final source in controller.profile.stationSources) {
      final error = controller.stationSourceError(source.id);
      if (error == null || error.trim().isEmpty) {
        continue;
      }
      errors.add(
        Text(
          '${source.label}: $error',
          key: ValueKey<String>('station-picker-error-${tile.id}-${source.id}'),
          style: TextStyle(fontSize: 11, color: theme.colorScheme.error),
        ),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        SizedBox(
          width: 250,
          child: DropdownButtonFormField<String>(
            key: ValueKey<String>(
              'station-picker-${tile.id}-$current-${stations.length}',
            ),
            initialValue: current,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Weather station',
              isDense: true,
            ),
            items: <DropdownMenuItem<String>>[
              const DropdownMenuItem<String>(
                value: '',
                child: Text('Choose a station'),
              ),
              for (final listing in stations)
                DropdownMenuItem<String>(
                  value: listing.key.id,
                  child: Text(
                    stationListingLabel(listing),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (current.isNotEmpty && !known)
                DropdownMenuItem<String>(
                  value: current,
                  child: const Text(
                    'Saved station (not loaded)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) {
              if (value == null) {
                return;
              }
              if (value.isEmpty) {
                onChanged(null, null);
                return;
              }
              final key = StationKey.parse(value);
              if (key == null) {
                return;
              }
              onChanged(key.sourceId, '${key.stationId}');
            },
          ),
        ),
        IconButton(
          key: ValueKey<String>('station-picker-refresh-${tile.id}'),
          tooltip: 'Refresh stations',
          icon: const Icon(Icons.refresh, size: 18),
          onPressed: () async {
            // FB Changed (20261226): refreshWeatherStations never throws to its
            // caller; the try block keeps this safe if it ever does.
            try {
              await controller.refreshWeatherStations();
            } catch (_) {
              // The account error stays in the station catalog.
            }
          },
        ),
        if (stations.isEmpty)
          Text(
            'No stations yet. Add a weather station in Settings.',
            key: ValueKey<String>('station-picker-empty-${tile.id}'),
            style: const TextStyle(fontSize: 11, color: Colors.white60),
          ),
        ...errors,
      ],
    );
  }
}
