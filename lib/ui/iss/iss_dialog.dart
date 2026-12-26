// Tempest Dashboard
// FB Changed (20261220): created this file. The ISS spotting dialog shows the
// list of visible ISS passes and lets the owner set the number of days and an
// optional latitude and longitude. Passes are calculated on this device.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/iss_orbit.dart';
import '../../core/time_format.dart';
import '../../state/app_controller.dart';
// FB Changed (20261226): a tile dialog stores its values in the tile options.
import '../../state/tile_resolution.dart';
import '../layout/layout_spec.dart';
import '../scroll_area.dart';

/// FB Changed (20261220): a pass duration in whole minutes, at least 1.
String issDurationLabel(Duration value) {
  final minutes = (value.inSeconds / 60.0).round().clamp(1, 999);
  return '$minutes min';
}

/// FB Changed (20261220): the local day and start time of a pass.
String issPassStartLabel(DateTime timeUtc, bool hour12) {
  return '${dayShort(timeUtc)} · ${clock(timeUtc, hour12: hour12)}';
}

class IssDialog extends StatefulWidget {
  // FB Changed (20261226): the old constructor stays for the profile ISS
  // settings dialog. forTile edits one tile's options and calls onApply.
  // const IssDialog({super.key, required this.controller});
  const IssDialog({super.key, required this.controller})
    : tile = null,
      onApply = null;

  // FB Changed (20261226): the layout editor dialog of one ISS tile.
  const IssDialog.forTile({
    super.key,
    required this.controller,
    required TileSpec this.tile,
    required this.onApply,
  });

  final AppController controller;
  // FB Changed (20261226): the edited tile, or null for the profile dialog, and
  // the callback that applies the tile values.
  final TileSpec? tile;
  final void Function(
    double? latitude,
    double? longitude,
    int days,
    bool listView,
  )?
  onApply;

  @override
  State<IssDialog> createState() => _IssDialogState();
}

class _IssDialogState extends State<IssDialog> {
  late int _days;
  // FB Changed (20261224): the default tile view choice, next pass or list.
  late bool _listView;
  late final TextEditingController _lat;
  late final TextEditingController _lon;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final tile = widget.tile;
    // FB Changed (20261226): the tile dialog starts from the tile options and
    // falls back to the profile defaults. The old lines are kept, commented,
    // for history.
    // _days = widget.controller.profile.issDays.clamp(1, 14).toInt();
    _days = tile == null
        ? widget.controller.profile.issDays.clamp(1, 14).toInt()
        : tile
              .optionInt(tileIssDaysKey, widget.controller.profile.issDays)
              .clamp(1, 14)
              .toInt();
    // FB Changed (20261224): start with the saved default tile view.
    // FB Changed (20261226): the tile option wins in a tile dialog.
    // _listView = widget.controller.profile.issListView;
    _listView = tile == null
        ? widget.controller.profile.issListView
        : tile.optionBool(
            tileIssListViewKey,
            widget.controller.profile.issListView,
          );
    // FB Changed (20261226): the tile location option pair wins over the
    // profile ISS point. The old lines are kept, commented, for history.
    // final lat = widget.controller.profile.issLatitude;
    // final lon = widget.controller.profile.issLongitude;
    double? lat;
    double? lon;
    if (tile == null) {
      lat = widget.controller.profile.issLatitude;
      lon = widget.controller.profile.issLongitude;
    } else if (tile.options[tileLatitudeKey] is num &&
        tile.options[tileLongitudeKey] is num) {
      lat = (tile.options[tileLatitudeKey] as num).toDouble();
      lon = (tile.options[tileLongitudeKey] as num).toDouble();
    }
    _lat = TextEditingController(
      text: lat == null ? '' : lat.toStringAsFixed(4),
    );
    _lon = TextEditingController(
      text: lon == null ? '' : lon.toStringAsFixed(4),
    );
  }

  @override
  void dispose() {
    _lat.dispose();
    _lon.dispose();
    super.dispose();
  }

  Future<void> _apply({bool useStation = false}) async {
    if (_saving) {
      return;
    }
    double? latitude;
    double? longitude;
    var station = useStation;
    if (!station) {
      final latText = _lat.text.trim();
      final lonText = _lon.text.trim();
      if (latText.isEmpty && lonText.isEmpty) {
        station = true;
      } else if (latText.isEmpty || lonText.isEmpty) {
        setState(() {
          // FB Changed (20261226): the tile dialog uses the shared tile
          // coordinate message. The old line is kept, commented, for history.
          // _error = 'Enter both latitude and longitude, or leave both blank for '
          //     'the station.';
          _error = widget.tile == null
              ? 'Enter both latitude and longitude, or leave both blank for '
                    'the station.'
              : 'Enter both latitude and longitude, or leave both empty.';
        });
        return;
      } else {
        latitude = double.tryParse(latText);
        longitude = double.tryParse(lonText);
        if (latitude == null ||
            longitude == null ||
            !latitude.isFinite ||
            !longitude.isFinite ||
            latitude < -90 ||
            latitude > 90 ||
            longitude < -180 ||
            longitude > 180) {
          setState(() {
            _error =
                'Enter a latitude from -90 to 90 and a longitude from -180 '
                'to 180.';
          });
          return;
        }
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    // FB Changed (20261226): a tile dialog applies its values to the tile
    // options and closes. It never writes the profile.
    final applyTile = widget.onApply;
    if (applyTile != null) {
      try {
        applyTile(latitude, longitude, _days, _listView);
        if (mounted) {
          setState(() {
            _saving = false;
          });
          Navigator.of(context).pop();
        }
      } catch (error) {
        if (!mounted) {
          return;
        }
        setState(() {
          _saving = false;
          _error = 'The ISS settings are not valid.';
        });
      }
      return;
    }
    try {
      // FB Changed (20261224): apply also saves the default tile view. The
      // old call is kept, commented, for history.
      // await widget.controller.updateIssSettings(
      //   days: _days,
      //   latitude: latitude,
      //   longitude: longitude,
      //   useStationLocation: station,
      // );
      await widget.controller.updateIssSettings(
        days: _days,
        latitude: latitude,
        longitude: longitude,
        useStationLocation: station,
        listView: _listView,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _error = error is FormatException
            ? (error.message.isEmpty == false
                  ? error.message
                  : 'The ISS settings are not valid.')
            : 'The ISS settings did not save.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: AnimatedBuilder(
            animation: widget.controller,
            builder: (context, _) {
              final controller = widget.controller;
              final hour12 = controller.profile.hour12;
              // FB Changed (20261220): old line kept for history. Ended passes
              // are left out of the list.
              // final passes = controller.issPasses;
              // FB Changed (20261226): the tile dialog reads its own location
              // runtime and tile passes. The old lines are kept, commented, for
              // history.
              // final passes = controller.issUpcomingPasses;
              // final point = controller.issLocationPoint;
              // final custom = controller.issUsesCustomPoint;
              // final busy = _saving || controller.issBusy;
              final tile = widget.tile;
              final passes = tile == null
                  ? controller.issUpcomingPasses
                  : controller.issPassesForTile(tile).toList()
                    ..sort((a, b) => a.riseUtc.compareTo(b.riseUtc));
              final point = tile == null
                  ? controller.issLocationPoint
                  : controller.locationPointForTile(tile);
              final custom = tile == null
                  ? controller.issUsesCustomPoint
                  : tileHasOwnLocation(tile);
              final issBusy = tile == null
                  ? controller.issBusy
                  : controller.locationRuntimeForTile(tile).issBusy;
              final issMessage = tile == null
                  ? controller.issMessage
                  : controller.locationRuntimeForTile(tile).issMessage;
              final busy = _saving || issBusy;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Icon(Icons.satellite_alt_outlined, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'ISS spotting',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  // FB Changed (20261222): the location can come from the
                  // latitude and longitude fields in Settings, so the text names
                  // the location, not the station. The old lines are kept,
                  // commented, for history.
                  // Text(
                  //   point == null
                  //       ? 'Add your station location in Settings first.'
                  //       : custom
                  //       ? 'Custom point: '
                  //             '${point.latitude.toStringAsFixed(2)}°, '
                  //             '${point.longitude.toStringAsFixed(2)}°'
                  //       : 'Station location: '
                  //             '${point.latitude.toStringAsFixed(2)}°, '
                  //             '${point.longitude.toStringAsFixed(2)}°',
                  //   style: theme.textTheme.bodySmall,
                  // ),
                  Text(
                    point == null
                        ? 'Add your latitude and longitude in Settings first.'
                        : custom
                        ? 'Custom point: '
                              '${point.latitude.toStringAsFixed(2)}°, '
                              '${point.longitude.toStringAsFixed(2)}°'
                        : 'Location: '
                              '${point.latitude.toStringAsFixed(2)}°, '
                              '${point.longitude.toStringAsFixed(2)}°',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      const Text('Days ahead'),
                      const Spacer(),
                      IconButton(
                        key: const Key('iss-days-less'),
                        tooltip: 'Fewer days',
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: _days > 1
                            ? () => setState(() => _days--)
                            : null,
                      ),
                      Text('$_days', style: theme.textTheme.titleMedium),
                      IconButton(
                        key: const Key('iss-days-more'),
                        tooltip: 'More days',
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: _days < 14
                            ? () => setState(() => _days++)
                            : null,
                      ),
                    ],
                  ),
                  // FB Changed (20261224): the dialog sets the default tile
                  // view. The tile itself also has a button to switch views.
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        'Default tile view',
                        style: theme.textTheme.bodyMedium,
                      ),
                      ChoiceChip(
                        key: const Key('iss-default-details'),
                        label: const Text('Next pass'),
                        selected: !_listView,
                        onSelected: busy
                            ? null
                            : (_) => setState(() => _listView = false),
                      ),
                      ChoiceChip(
                        key: const Key('iss-default-list'),
                        label: const Text('Pass list'),
                        selected: _listView,
                        onSelected: busy
                            ? null
                            : (_) => setState(() => _listView = true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          key: const Key('iss-lat'),
                          controller: _lat,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Latitude (optional)',
                            hintText: 'Station',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          key: const Key('iss-lon'),
                          controller: _lon,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Longitude (optional)',
                            hintText: 'Station',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  // FB Changed (20261226): the dialog shows the message of its
                  // own location runtime. The old lines are kept, commented,
                  // for history.
                  // if (controller.issMessage != null)
                  //   Padding(
                  //     padding: const EdgeInsets.only(top: 8),
                  //     child: Text(
                  //       controller.issMessage!,
                  //       style: theme.textTheme.bodySmall,
                  //     ),
                  //   ),
                  if (issMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        issMessage,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    alignment: WrapAlignment.end,
                    children: <Widget>[
                      TextButton(
                        onPressed: busy
                            ? null
                            : () {
                                _lat.clear();
                                _lon.clear();
                                _apply(useStation: true);
                              },
                        // FB Changed (20261222): the button clears the custom
                        // ISS point and uses the Settings location. The old
                        // label is kept, commented, for history.
                        // child: const Text('Use station location'),
                        child: const Text('Use Settings location'),
                      ),
                      FilledButton(
                        key: const Key('iss-apply'),
                        onPressed: busy ? null : _apply,
                        child: Text(busy ? 'Calculating…' : 'Apply'),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Flexible(
                    child: ScrollArea(
                      builder: (context, scrollController) =>
                          SingleChildScrollView(
                            controller: scrollController,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                // FB Changed (20261226): the busy flag and the
                                // message come from the dialog's runtime. The old
                                // lines are kept, commented, for history.
                                // if (controller.issBusy)
                                //   const Padding(
                                //     padding: EdgeInsets.symmetric(vertical: 8),
                                //     child: LinearProgressIndicator(),
                                //   ),
                                // if (passes.isEmpty)
                                //   Padding(
                                //     padding: const EdgeInsets.symmetric(
                                //       vertical: 12,
                                //     ),
                                //     child: Text(
                                //       controller.issMessage ??
                                //           'No visible passes in the next '
                                //               '$_days days for this point.',
                                //       style: theme.textTheme.bodyMedium,
                                //     ),
                                //   )
                                if (issBusy)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 8),
                                    child: LinearProgressIndicator(),
                                  ),
                                if (passes.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: Text(
                                      issMessage ??
                                          'No visible passes in the next '
                                              '$_days days for this point.',
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  )
                                else
                                  for (final pass in passes)
                                    _PassRow(pass: pass, hour12: hour12),
                                const SizedBox(height: 10),
                                // FB Changed (20261224): the filter now follows
                                // NASA Spot the Station and the footer names the
                                // magnitude. The old text is kept, commented,
                                // for history.
                                // Text(
                                //   'Calculated on this device from CelesTrak '
                                //   'orbit data for the ISS (NORAD 25544). A '
                                //   'pass is listed only when the station is '
                                //   'sunlit, the sky is at least civil twilight '
                                //   'dark, and the highest point is 10° or more '
                                //   'above the horizon.',
                                //   style: theme.textTheme.bodySmall,
                                // ),
                                // FB Changed (20261224): the footer now defines
                                // the visible time, the appear and disappear
                                // heights, and the magnitude. The old text is
                                // kept, commented, for history.
                                // Text(
                                //   'Calculated on this device from CelesTrak '
                                //   'orbit data for the ISS (NORAD 25544). A '
                                //   'pass is listed for each sunlit part above '
                                //   '5° where the Sun is at least 6° below the '
                                //   'horizon at the highest point of that part, '
                                //   'as on NASA Spot the Station. V mag is an '
                                //   'estimate at the highest visible point.',
                                //   style: theme.textTheme.bodySmall,
                                // ),
                                Text(
                                  'Calculated on this device from CelesTrak '
                                  'orbit data for the ISS (NORAD 25544). A '
                                  'pass is listed for each sunlit part above '
                                  '${issVisibleElevationDeg.round()}° where the '
                                  'Sun is at least 6° below the horizon at the '
                                  'highest point of that part, as on NASA Spot '
                                  'the Station. Visible time counts only that '
                                  'part above ${issVisibleElevationDeg.round()}°. '
                                  'Appears and Disappears give the compass '
                                  'direction and the height above the horizon. '
                                  'V mag is an estimate at the highest visible '
                                  'point.',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PassRow extends StatelessWidget {
  const _PassRow({required this.pass, required this.hour12});

  final IssPass pass;
  final bool hour12;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  issPassStartLabel(pass.riseUtc, hour12),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                // FB Changed (20261224): labels each value and shows the height
                // above the horizon where the station appears and disappears.
                // The old line is kept, commented, for history.
                // Text(
                //   'Appears ${pass.appearsDirection} · Disappears '
                //   '${pass.disappearsDirection} · peak '
                //   '${clock(pass.peakUtc, hour12: hour12)} · '
                //   '${issDurationLabel(pass.duration)}',
                //   style: theme.textTheme.bodySmall,
                // ),
                Text(
                  'Appears ${pass.riseElevationDeg.round()}° above '
                  '${pass.appearsDirection} · Disappears '
                  '${pass.setElevationDeg.round()}° above '
                  '${pass.disappearsDirection}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 2),
                Text(
                  'Visible ${issDurationLabel(pass.duration)} above '
                  '${issVisibleElevationDeg.round()}° · highest point '
                  '${clock(pass.peakUtc, hour12: hour12)}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // FB Changed (20261224): the row shows the calculated visual
          // magnitude under the maximum height. The old single Text is kept,
          // commented, for history.
          // Text(
          //   'Max ${pass.maxElevationDeg.round()}°',
          //   style: theme.textTheme.titleMedium,
          // ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              // FB Changed (20261224): label the maximum height. The old line
              // is kept, commented, for history.
              // Text(
              //   'Max ${pass.maxElevationDeg.round()}°',
              //   style: theme.textTheme.titleMedium,
              // ),
              Text(
                'Max height ${pass.maxElevationDeg.round()}°',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(
                issMagnitudeLabel(pass.visualMagnitude),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
