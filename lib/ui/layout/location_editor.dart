// Tempest Dashboard
// FB Changed (20261226): created this file. The location editor is the
// latitude and longitude control of a location tile in tile setup. It saves
// named locations, picks a saved location, and copies a station point.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/saved_location.dart';
import '../../state/app_controller.dart';
import '../../state/station_catalog.dart';
import '../../state/tile_resolution.dart';
import 'layout_spec.dart';
import 'station_picker.dart';

class LocationEditor extends StatefulWidget {
  const LocationEditor({
    super.key,
    required this.controller,
    required this.tile,
    required this.onChanged,
  });

  final AppController controller;
  final TileSpec tile;
  final void Function(double? latitude, double? longitude) onChanged;

  @override
  State<LocationEditor> createState() => _LocationEditorState();
}

class _LocationEditorState extends State<LocationEditor> {
  late final TextEditingController _lat;
  late final TextEditingController _lon;
  late final TextEditingController _name;
  String? _error;
  bool _saving = false;

  double? _optionNumber(String key) {
    final raw = widget.tile.options[key];
    if (raw is num && raw.isFinite) {
      return raw.toDouble();
    }
    return null;
  }

  String _textFor(double? value) => value == null ? '' : value.toString();

  @override
  void initState() {
    super.initState();
    final lat = _optionNumber(tileLatitudeKey);
    final lon = _optionNumber(tileLongitudeKey);
    _lat = TextEditingController(text: _textFor(lat));
    _lon = TextEditingController(text: _textFor(lon));
    _name = TextEditingController();
  }

  @override
  void didUpdateWidget(covariant LocationEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    // FB Changed (20261226): a changed tile option pair (another tile, the
    // station shortcut, a saved location or a cleared point) updates the text
    // fields.
    final lat = _optionNumber(tileLatitudeKey);
    final lon = _optionNumber(tileLongitudeKey);
    if (lat != null && lon != null) {
      if (double.tryParse(_lat.text.trim()) != lat) {
        _lat.text = _textFor(lat);
      }
      if (double.tryParse(_lon.text.trim()) != lon) {
        _lon.text = _textFor(lon);
      }
    } else if (tileHasOwnLocation(oldWidget.tile) &&
        !tileHasOwnLocation(widget.tile)) {
      _lat.clear();
      _lon.clear();
    }
  }

  @override
  void dispose() {
    _lat.dispose();
    _lon.dispose();
    _name.dispose();
    super.dispose();
  }

  double? _parseLatitude(String text) {
    final value = double.tryParse(text);
    if (value == null || !value.isFinite || value < -90 || value > 90) {
      return null;
    }
    return value;
  }

  double? _parseLongitude(String text) {
    final value = double.tryParse(text);
    if (value == null || !value.isFinite || value < -180 || value > 180) {
      return null;
    }
    return value;
  }

  void _syncPoint(double? latitude, double? longitude) {
    widget.onChanged(latitude, longitude);
  }

  void _validate() {
    final latText = _lat.text.trim();
    final lonText = _lon.text.trim();
    if (latText.isEmpty && lonText.isEmpty) {
      setState(() => _error = null);
      _syncPoint(null, null);
      return;
    }
    if (latText.isEmpty || lonText.isEmpty) {
      setState(() {
        _error = 'Enter both latitude and longitude, or leave both empty.';
      });
      return;
    }
    final latitude = _parseLatitude(latText);
    if (latitude == null) {
      setState(() => _error = 'Latitude must be a number from -90 to 90.');
      return;
    }
    final longitude = _parseLongitude(lonText);
    if (longitude == null) {
      setState(() => _error = 'Longitude must be a number from -180 to 180.');
      return;
    }
    setState(() => _error = null);
    _syncPoint(latitude, longitude);
  }

  void _fill(double latitude, double longitude, {String? error}) {
    setState(() {
      _lat.text = _textFor(latitude);
      _lon.text = _textFor(longitude);
      _error = error;
    });
    _syncPoint(latitude, longitude);
  }

  SavedLocation? _selectedSaved() {
    final lat = _parseLatitude(_lat.text.trim());
    final lon = _parseLongitude(_lon.text.trim());
    if (lat == null || lon == null) {
      return null;
    }
    for (final saved in widget.controller.profile.savedLocations) {
      if ((saved.latitude - lat).abs() <= 0.000010001 &&
          (saved.longitude - lon).abs() <= 0.000010001) {
        return saved;
      }
    }
    return null;
  }

  Future<void> _saveNamed() async {
    if (_saving) {
      return;
    }
    final latitude = _parseLatitude(_lat.text.trim());
    final lonText = _lon.text.trim();
    final longitude = _parseLongitude(lonText);
    if (latitude == null || longitude == null) {
      setState(() {
        _error = _lat.text.trim().isEmpty || lonText.isEmpty
            ? 'Enter both latitude and longitude, or leave both empty.'
            : (latitude == null
                  ? 'Latitude must be a number from -90 to 90.'
                  : 'Longitude must be a number from -180 to 180.');
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.controller.saveLocation(
        name: _name.text,
        latitude: latitude,
        longitude: longitude,
      );
      _name.clear();
      if (mounted) {
        setState(() => _saving = false);
      }
    } on FormatException catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message.isEmpty
              ? 'The saved location is not valid.'
              : error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'The saved location did not save.';
        });
      }
    }
  }

  Future<void> _deleteSaved(SavedLocation saved) async {
    try {
      await widget.controller.removeLocation(saved.id);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The saved location did not remove.');
      }
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    final saved = _selectedSaved();
    final locations = controller.profile.savedLocations;
    final stations = sortedStationListings(controller);
    final ownLocation = tileHasOwnLocation(widget.tile);
    final defaultLat = controller.profile.latitude;
    final defaultLon = controller.profile.longitude;
    final hasDefault =
        defaultLat != null &&
        defaultLon != null &&
        isValidLatitude(defaultLat) &&
        isValidLongitude(defaultLon);
    return Column(
      key: ValueKey<String>('location-editor-${widget.tile.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 125,
              child: TextField(
                key: ValueKey<String>('tile-latitude-${widget.tile.id}'),
                controller: _lat,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Latitude',
                  isDense: true,
                ),
                onChanged: (_) => _validate(),
              ),
            ),
            SizedBox(
              width: 125,
              child: TextField(
                key: ValueKey<String>('tile-longitude-${widget.tile.id}'),
                controller: _lon,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Longitude',
                  isDense: true,
                ),
                onChanged: (_) => _validate(),
              ),
            ),
            SizedBox(
              width: 170,
              child: DropdownButtonFormField<String>(
                key: ValueKey<String>(
                  'tile-saved-location-${widget.tile.id}-${saved?.id ?? ''}-'
                  '${locations.length}',
                ),
                initialValue: saved?.id ?? '',
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Saved location',
                  isDense: true,
                ),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem<String>(
                    value: '',
                    child: Text('Saved locations'),
                  ),
                  for (final location in locations)
                    DropdownMenuItem<String>(
                      value: location.id,
                      child: Text(
                        location.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value == null || value.isEmpty) {
                    return;
                  }
                  for (final location in locations) {
                    if (location.id == value) {
                      _fill(location.latitude, location.longitude);
                      return;
                    }
                  }
                },
              ),
            ),
            if (saved != null)
              IconButton(
                key: ValueKey<String>(
                  'tile-saved-location-delete-${widget.tile.id}',
                ),
                tooltip: 'Delete saved location',
                icon: const Icon(Icons.delete_outline, size: 18),
                onPressed: () => _deleteSaved(saved),
              ),
            SizedBox(
              width: 210,
              child: DropdownButtonFormField<String>(
                key: ValueKey<String>(
                  'tile-station-location-${widget.tile.id}-${stations.length}',
                ),
                initialValue: '',
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Use station location',
                  isDense: true,
                ),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem<String>(
                    value: '',
                    child: Text('Use station location'),
                  ),
                  for (final listing in stations)
                    DropdownMenuItem<String>(
                      value: listing.key.id,
                      child: Text(
                        stationListingLabel(listing),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value == null || value.isEmpty) {
                    return;
                  }
                  final key = StationKey.parse(value);
                  if (key == null) {
                    return;
                  }
                  for (final listing in stations) {
                    if (listing.key == key) {
                      _fill(listing.latitude, listing.longitude);
                      return;
                    }
                  }
                },
              ),
            ),
            SizedBox(
              width: 130,
              child: TextField(
                key: ValueKey<String>('tile-location-name-${widget.tile.id}'),
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Save as',
                  isDense: true,
                ),
              ),
            ),
            OutlinedButton(
              key: ValueKey<String>('tile-location-save-${widget.tile.id}'),
              onPressed: _saving ? null : _saveNamed,
              child: const Text('Save'),
            ),
          ],
        ),
        if (!ownLocation)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              hasDefault
                  ? 'Using default location: $defaultLat, $defaultLon'
                  // FB Changed (20261226): the empty default hint points to the
                  // station shortcut and Settings. The old line is kept,
                  // commented, for history.
                  // : 'No default location set',
                  : 'No default location set. Use station location above or Settings.',
              key: ValueKey<String>('tile-location-hint-${widget.tile.id}'),
              style: const TextStyle(fontSize: 11, color: Colors.white60),
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              _error!,
              key: ValueKey<String>('tile-location-error-${widget.tile.id}'),
              style: TextStyle(fontSize: 11, color: theme.colorScheme.error),
            ),
          ),
      ],
    );
  }
}
