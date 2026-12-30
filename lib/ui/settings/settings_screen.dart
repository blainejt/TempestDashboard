// Tempest Console
// FB Changed (20261212): created this file. It lets the owner set the station,
// the token, the OpenAQ key, units, theme and layout. It also shows source
// health and the theme share code. Secrets are written to disk, never printed.
// FB Changed (20261213): the saved token and key are shown in their fields,
// with show/hide and copy buttons. Time format, date style, loop speed, radar
// source and satellite source are now choices. The layout editor opens here.

// FB Changed (20261218): unawaited lets the Install update button start the
// install and open the dialog without waiting for the download.
import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// FB Changed (20261215): the OpenAQ button opens the official sign-up page.
import 'package:url_launcher/url_launcher.dart';

// FB Changed (20261217): the Updates section shows the current version and
// opens the update dialog.
import '../../core/app_info.dart';
// FB Changed (20261228): the alert overlay opacity slider uses the shared
// opacity limits from the profile.
import '../../core/profile.dart';
// FB Changed (20261221): the report block at the top of Settings reads and
// deletes local error reports and opens the report window.
import '../../core/report.dart';
// FB Changed (20261226): the station point filter uses the shared coordinate
// checks. This import is new.
import '../../core/saved_location.dart';
import '../../core/share_code.dart';
import '../../core/time_format.dart';
// FB Changed (20261226): weather station accounts and their add/edit dialog.
import '../../core/weather_station_source.dart';
import 'weather_station_dialog.dart';
// FB Changed (20261220): the Start full screen switch changes the window mode
// at once on a desktop.
import '../../core/window_mode.dart';
import '../../core/units.dart';
import '../../data/sources/registry.dart';
import '../../state/app_controller.dart';
import '../../state/providers.dart';
// FB Changed (20261221): the About section opens the About dialog with the
// app details and the full data credit list.
import '../about/about_dialog.dart';
import '../help/help_window.dart';
import '../layout/layout_editor.dart';
// FB Changed (20261226): the default location can copy a station point from
// the sorted station listings of the layout station picker.
import '../layout/station_picker.dart';
// FB Changed (20261221): the report block opens the one report window.
import '../report/report_dialog.dart';
// FB Changed (20261220): the Settings content now scrolls inside a wide,
// always visible scrollbar that works on a touch screen.
import '../scroll_area.dart';
import '../theme/theme_spec.dart';
import '../update/update_dialog.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _station;
  // FB Changed (20261222): the location fields for the tiles that do not need
  // a Tempest station. The station lookup fills them when they are empty.
  late final TextEditingController _latitude;
  late final TextEditingController _longitude;
  late final TextEditingController _token;
  late final TextEditingController _openAq;
  late final TextEditingController _importCode;
  String? _themeId;
  String? _layoutId;
  Units _units = const Units();
  // FB Changed (20261226): the old single-token field is replaced by the
  // weather station account list. The old flag is kept, commented, for
  // history.
  // bool _hideToken = false;
  bool _hideOpenAq = false;
  // FB Changed (20261215): true while a save runs. The header Save button is
  // disabled during that time, so a fast second press cannot save twice.
  bool _saving = false;
  bool _hour12 = false;
  String _dateStyle = 'weekday';
  // FB Changed (20261221): the saved title clock and date size choice.
  String _titleClockSize = 'normal';
  int _loopMs = 900;
  String _radarSource = '';
  String _satelliteSource = '';
  // FB Changed (20261214): measured rain stays the default.
  bool _showNearcastRain = false;
  // FB Changed (20261220): the saved start mode: true opens full screen.
  bool _fullScreen = false;
  // FB Changed (20261220): true keeps the wide static scroll bar visible.
  bool _alwaysShowScrollbar = false;
  // FB Changed (20261222): true shows the scrolling alert ticker in the footer
  // while alerts are active.
  bool _showAlertTicker = true;
  // FB Changed (20261228): true draws the NWS warning and hazard map layers
  // over the local radar for USA locations.
  bool _showLocalRadarAlerts = true;
  // FB Changed (20261228): saved switches for the warning layer and the
  // watches and advisories (hazards) layer, plus the opacity of both layers.
  bool _showLocalRadarAlertWarnings = true;
  bool _showLocalRadarAlertHazards = true;
  double _localRadarAlertOpacity = 1.0;
  // FB Changed (20261224): true starts the ISS tile in the pass list when more
  // than one pass is ahead.
  bool _issListView = false;
  // FB Changed (20261221): saved local error reports shown at the top of
  // Settings, newest first.
  List<SavedErrorReport> _savedReports = const <SavedErrorReport>[];
  // FB Changed (20261221): a plain line when saved reports could not be read
  // or deleted, so the report code never fails silently in Settings.
  String? _savedReportsError;

  @override
  void initState() {
    super.initState();
    final controller = ref.read(appControllerProvider);
    _station = TextEditingController(text: controller.profile.stationId);
    // FB Changed (20261222): show the saved location, or an empty field.
    _latitude = TextEditingController(
      text: _coordinateText(controller.profile.latitude),
    );
    _longitude = TextEditingController(
      text: _coordinateText(controller.profile.longitude),
    );
    // FB Changed (20261213): show the saved values instead of two empty boxes.
    _token = TextEditingController(text: controller.token ?? '');
    _openAq = TextEditingController(text: controller.openAqKey ?? '');
    _importCode = TextEditingController();
    _themeId = controller.theme?.id;
    _layoutId = controller.layout?.id;
    _units = controller.profile.units;
    _hour12 = controller.profile.hour12;
    _dateStyle = controller.profile.dateStyle;
    // FB Changed (20261221): show the saved title clock size choice.
    _titleClockSize = controller.profile.titleClockSize;
    _loopMs = controller.profile.loopMs;
    _radarSource = controller.profile.radarSource;
    _satelliteSource = controller.profile.satelliteSource;
    // FB Changed (20261214): show the saved rain source choice.
    _showNearcastRain = controller.profile.showNearcastRain;
    // FB Changed (20261220): show the saved start mode.
    _fullScreen = controller.profile.fullScreen;
    // FB Changed (20261220): show the saved scroll bar choice.
    _alwaysShowScrollbar = controller.profile.alwaysShowScrollbar;
    // FB Changed (20261222): show the saved alert ticker choice.
    _showAlertTicker = controller.profile.showAlertTicker;
    // FB Changed (20261228): show the saved local radar alert overlay choice.
    _showLocalRadarAlerts = controller.profile.showLocalRadarAlerts;
    // FB Changed (20261228): show the saved alert layer switches and opacity.
    _showLocalRadarAlertWarnings =
        controller.profile.showLocalRadarAlertWarnings;
    _showLocalRadarAlertHazards =
        controller.profile.showLocalRadarAlertHazards;
    _localRadarAlertOpacity = controller.profile.localRadarAlertOpacity;
    // FB Changed (20261224): show the saved ISS tile default view.
    _issListView = controller.profile.issListView;
    // FB Changed (20261221): load the saved local error reports for the notice
    // at the top of Settings.
    _savedReports = _readSavedReports(controller);
  }

  // FB Changed (20261215): the dialog route that owns this screen. The help
  // window opened from this screen closes with it, and help opened from
  // another dialog stays open.
  ModalRoute<dynamic>? _helpRoute;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _helpRoute = ModalRoute.of(context);
  }

  @override
  void dispose() {
    // FB Changed (20261215): closes the help window only if this dialog
    // opened it. The old unconditional close is kept, commented, for history.
    // closeHelpWindow();
    closeHelpWindow(_helpRoute);
    _station.dispose();
    // FB Changed (20261222): the location field controllers close with the
    // dialog too.
    _latitude.dispose();
    _longitude.dispose();
    _token.dispose();
    _openAq.dispose();
    _importCode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final healthItems = controller.health.items;
    final radars =
        controller.registries['radar']?.enabled ?? const <SourceSpec>[];
    final satellites =
        controller.registries['satellite']?.enabled ?? const <SourceSpec>[];
    // FB Changed (20261214): the dialog asks before it closes with unsaved
    // changes, including the system back key. The old return is kept for
    // history.
    // return Dialog(
    //   insetPadding: const EdgeInsets.all(24),
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _requestClose(controller);
        }
      },
      child: Dialog(
        insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 760),
        // FB Changed (20261215): the title row now sits above the scroll view,
        // so the close X stays put when the dialog scrolls. The old single
        // scroll view around the whole dialog is kept, commented, for
        // history.
        // child: SingleChildScrollView(
        //   padding: const EdgeInsets.all(20),
        //   child: Column(
        //     crossAxisAlignment: CrossAxisAlignment.start,
        //     mainAxisSize: MainAxisSize.min,
        //     children: [
        //       Row(
        //         children: [
        //           const Text(
        //             'Settings',
        //             style: TextStyle(
        //               fontSize: 20,
        //               fontWeight: FontWeight.w600,
        //             ),
        //           ),
        //           const Spacer(),
        //           IconButton(
        //             // FB Changed (20261214): the close button now runs the
        //             // unsaved check instead of closing at once.
        //             // onPressed: () => Navigator.of(context).pop(),
        //             onPressed: () => _requestClose(controller),
        //             icon: const Icon(Icons.close),
        //           ),
        //         ],
        //       ),
        //       const SizedBox(height: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
              child: Row(
                children: <Widget>[
                  // FB Changed (20261215): the title takes the free room, so
                  // the Save and close button, the info icon and the close X
                  // sit flush on the right side of the header. The old title
                  // and Spacer are kept, commented, for history.
                  // const Text(
                  //   'Settings',
                  //   style: TextStyle(
                  //     fontSize: 20,
                  //     fontWeight: FontWeight.w600,
                  //   ),
                  // ),
                  // const Spacer(),
                  const Expanded(
                    child: Text(
                      'Settings',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  // FB Changed (20261215): the Save and close button moved
                  // from the bottom of the dialog to the header, next to the
                  // info icon and the close X.
                  FilledButton(
                    // FB Changed (20261215): the button is disabled while a
                    // save runs. The old line is kept, commented, for history.
                    // onPressed: () => _save(controller),
                    onPressed: _saving ? null : () => _save(controller),
                    child: const Text('Save and close'),
                  ),
                  const SizedBox(width: 6),
                  // FB Changed (20261215): help for the whole Settings dialog.
                  const HelpButton(topic: 'settings'),
                  const SizedBox(width: 4),
                  IconButton(
                    // FB Changed (20261214): the close button now runs the
                    // unsaved check instead of closing at once.
                    // onPressed: () => Navigator.of(context).pop(),
                    onPressed: () => _requestClose(controller),
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            Flexible(
              // FB Changed (20261220): the Settings content now sits inside a
              // wide, always visible scrollbar for touch screens. The old
              // direct SingleChildScrollView is kept, commented, for history.
              // child: SingleChildScrollView(
              child: ScrollArea(
                // FB Changed (20261221): the Settings dialog keeps its wide,
                // always visible scroll bar for touch screens now. The old
                // call had no choice, so it followed only the saved setting
                // and lost the bar when that setting was off.
                alwaysVisible: true,
                builder: (context, scrollController) =>
                    SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
              // FB Changed (20261221): the report block sits first, right under
              // the Settings header, so it is easy to see.
              const _Section('Report a problem or idea', help: 'report'),
              const Text(
                'Tell us about a bug, a change you want or a new feature. '
                'GitHub opens in your browser and the issue is public. The '
                'app posts nothing by itself.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  FilledButton.icon(
                    key: const Key('report-button'),
                    onPressed: () => _openReportWindow(),
                    icon: const Icon(Icons.bug_report_outlined, size: 16),
                    label: const Text('Report a problem or idea'),
                  ),
                ],
              ),
              // FB Changed (20261221): when the app saved an error report, the
              // notice names the count and the newest time with Open report
              // and Delete buttons.
              if (_savedReports.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  _savedReportsLabel(_savedReports),
                  key: const Key('saved-report-notice'),
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    OutlinedButton.icon(
                      key: const Key('open-saved-report'),
                      onPressed: () => _openSavedReport(),
                      icon: const Icon(Icons.description_outlined, size: 16),
                      label: const Text('Open report'),
                    ),
                    TextButton.icon(
                      key: const Key('delete-saved-reports'),
                      onPressed: () => _deleteSavedReports(),
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Delete'),
                    ),
                  ],
                ),
              ],
              // FB Changed (20261221): a failed read or delete of saved reports
              // shows a plain line here instead of failing silently.
              if (_savedReportsError != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  _savedReportsError!,
                  key: const Key('saved-report-error'),
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              // FB Changed (20261226): the single station number and token
              // fields are replaced by the weather station account list. The
              // old block is kept, commented, for history.
              /*
              const _Section('Station and credentials', help: 'station'),
              _field(_station, 'Station number', TextInputType.number),
              _keyField(
                controller: _token,
                label: 'WeatherFlow token (saved)',
                hidden: _hideToken,
                onToggle: () => setState(() => _hideToken = !_hideToken),
                onCopy: () =>
                    _copyValue(_token.text, 'WeatherFlow token copied'),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _forgetToken(controller),
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('Forget saved token'),
                ),
              ),
              */
              _weatherStationsSection(controller),
              _keyField(
                controller: _openAq,
                label: 'OpenAQ key (optional, saved)',
                hidden: _hideOpenAq,
                onToggle: () => setState(() => _hideOpenAq = !_hideOpenAq),
                onCopy: () => _copyValue(_openAq.text, 'OpenAQ key copied'),
              ),
              // FB Changed (20261215): a button that opens the official OpenAQ
              // sign-up page for a free key, plus the help button for the air
              // quality key.
              // FB Changed (20261221): the OpenAQ key row now wraps, because
              // the always visible Settings scroll bar takes 16 px from the
              // content width and the old Row overflowed on a narrow window.
              // The old Row is kept, commented, for history.
              /*
              Row(
                children: <Widget>[
                  TextButton.icon(
                    onPressed: _openOpenAqSignUp,
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('Get an OpenAQ key'),
                  ),
                  const HelpButton(topic: 'airkey'),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Needed for the Air quality tile',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                ],
              ),
              */
              Wrap(
                spacing: 4,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  TextButton.icon(
                    onPressed: _openOpenAqSignUp,
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('Get an OpenAQ key'),
                  ),
                  const HelpButton(topic: 'airkey'),
                  Text(
                    'Needed for the Air quality tile',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _forgetOpenAq(controller),
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('Forget saved OpenAQ key'),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'These are the only keys this app uses. They stay on this device '
                'and are never written to the log.',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.5),
                ),
              ),
              // FB Changed (20261226): the section is the default location now.
              // Each location tile can set its own point and override this one.
              // The old section line is kept, commented, for history.
              // // FB Changed (20261222): the Location section for the tiles that
              // // do not need a Tempest station. The station lookup fills these
              // // fields when they are empty.
              // const _Section('Location', help: 'location'),
              const _Section('Default location', help: 'location'),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _locationField(
                      key: const Key('settings-latitude'),
                      controller: _latitude,
                      label: 'Latitude',
                      hint: '-90 to 90',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _locationField(
                      key: const Key('settings-longitude'),
                      controller: _longitude,
                      label: 'Longitude',
                      hint: '-180 to 180',
                    ),
                  ),
                ],
              ),
              // FB Changed (20261226): a station shortcut under the two
              // coordinate fields copies a saved station point into them.
              const SizedBox(height: 8),
              _stationLocationPicker(controller),
              // FB Changed (20261226): the helper text says the default point is
              // for tiles without their own point. The old text is kept,
              // commented, for history.
              /*
              Text(
                'Used by alerts, radar, satellite, sun, moon, ISS, tropical '
                'storms and air quality. The station lookup fills these when '
                'they are empty. Decimal degrees; south and west are negative.',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.5),
                ),
              ),
              */
              Text(
                'Used by location tiles that do not set their own latitude and '
                'longitude. You can override it on each tile.',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(height: 14),
              const _Section('Units', help: 'units'),
              Row(
                children: [
                  Expanded(
                    child: _dropdown<String>(
                      label: 'Temperature',
                      value: _units.temp.name,
                      items: TempUnit.values
                          .map((value) => MapEntry(value.name, value.name))
                          .toList(),
                      onChanged: (value) => setState(() {
                        _units = _units.copyWith(
                          temp: TempUnit.values.firstWhere(
                            (item) => item.name == value,
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _dropdown<String>(
                      label: 'Wind',
                      value: _units.wind.name,
                      items: WindUnit.values
                          .map((value) => MapEntry(value.name, value.name))
                          .toList(),
                      onChanged: (value) => setState(() {
                        _units = _units.copyWith(
                          wind: WindUnit.values.firstWhere(
                            (item) => item.name == value,
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _dropdown<String>(
                      label: 'Rain',
                      value: _units.rain.name,
                      items: RainUnit.values
                          .map((value) => MapEntry(value.name, value.name))
                          .toList(),
                      onChanged: (value) => setState(() {
                        _units = _units.copyWith(
                          rain: RainUnit.values.firstWhere(
                            (item) => item.name == value,
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // FB Changed (20261214): pressure unit for the profile
                  // default. A tile can still override it.
                  Expanded(
                    child: _dropdown<String>(
                      label: 'Pressure',
                      value: _units.pressureUnit.name,
                      // FB Changed (20261214): the four units use the names
                      // the owner asked for, not the enum keys.
                      items: const <MapEntry<String, String>>[
                        MapEntry<String, String>('mbar', 'Millibar'),
                        MapEntry<String, String>('hpa', 'Hectopascals'),
                        MapEntry<String, String>('inhg', 'Inches of mercury'),
                        MapEntry<String, String>(
                          'mmhg',
                          'Millimetres of mercury',
                        ),
                      ],
                      onChanged: (value) => setState(() {
                        _units = _units.copyWith(
                          pressureUnit: PressureUnit.values.firstWhere(
                            (item) => item.name == value,
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // FB Changed (20261223): the default measured total comes from
              // the REST forecast, not the WebSocket. The old comment is kept,
              // commented, for history.
              // // FB Changed (20261214): a clear switch for the rain source. It
              // // is off by default, so the tile shows the measured station rain.
              const _Section('Rain', help: 'rain'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show nearcast rain'),
                // FB Changed (20261223): the measured total now comes from the
                // REST forecast, not the WebSocket. The old subtitle is kept,
                // commented, for history.
                // subtitle: const Text(
                //   'Off shows the measured station rain. On shows the WeatherFlow '
                //   'nearcast (Rain Check) totals.',
                // ),
                subtitle: const Text(
                  'Off shows the REST forecast measured rain. On shows the '
                  'WeatherFlow nearcast (Rain Check) totals.',
                ),
                value: _showNearcastRain,
                onChanged: (value) => setState(() => _showNearcastRain = value),
              ),
              const SizedBox(height: 14),
              const _Section('Time and date', help: 'time'),
              Row(
                children: [
                  Expanded(
                    child: _dropdown<String>(
                      label: 'Clock',
                      value: _hour12 ? '12' : '24',
                      items: const <MapEntry<String, String>>[
                        MapEntry<String, String>('24', '24-hour (13:05)'),
                        MapEntry<String, String>('12', '12-hour (1:05 PM)'),
                      ],
                      onChanged: (value) =>
                          setState(() => _hour12 = value == '12'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _dropdown<String>(
                      label: 'Date',
                      value: _dateStyle,
                      items: dateStyleLabels.entries
                          .map((entry) => MapEntry(entry.key, entry.value))
                          .toList(),
                      onChanged: (value) => setState(() => _dateStyle = value),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // FB Changed (20261221): the title clock and date size choice.
              // The date and the time sit on one row, so one size sets both.
              _dropdown<String>(
                label: 'Title clock size',
                value: _titleClockSize,
                items: titleClockSizeLabels.entries
                    .map((entry) => MapEntry(entry.key, entry.value))
                    .toList(),
                onChanged: (value) =>
                    setState(() => _titleClockSize = value),
              ),
              const SizedBox(height: 14),
              const _Section('Look and layout', help: 'theme'),
              Row(
                children: [
                  Expanded(
                    child: _dropdown<String>(
                      label: 'Theme',
                      value: _themeId ?? '',
                      items: controller.themes
                          .map((theme) => MapEntry(theme.id, theme.name))
                          .toList(),
                      onChanged: (value) => setState(() => _themeId = value),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _dropdown<String>(
                      label: 'Layout',
                      value: _layoutId ?? '',
                      items: controller.layouts
                          .map((layout) => MapEntry(layout.id, layout.name))
                          .toList(),
                      onChanged: (value) => setState(() => _layoutId = value),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // FB Changed (20261215): the layout editor has its own help
              // button next to its button. The old single button is kept,
              // commented, for history.
              // OutlinedButton.icon(
              //   onPressed: () => _openLayoutEditor(controller),
              //   icon: const Icon(Icons.dashboard_customize_outlined, size: 16),
              //   label: const Text('Open layout editor'),
              // ),
              // FB Changed (20261215): the button and its help icon sit in a
              // Wrap, so they move to a second line on a narrow dialog instead
              // of overflowing. The old Row is kept, commented, for history.
              // Row(
              //   children: <Widget>[
              //     OutlinedButton.icon(
              //       onPressed: () => _openLayoutEditor(controller),
              //       icon: const Icon(
              //         Icons.dashboard_customize_outlined,
              //         size: 16,
              //       ),
              //       label: const Text('Open layout editor'),
              //     ),
              //     const SizedBox(width: 4),
              //     const HelpButton(topic: 'layout'),
              //   ],
              // ),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: () => _openLayoutEditor(controller),
                    icon: const Icon(
                      Icons.dashboard_customize_outlined,
                      size: 16,
                    ),
                    label: const Text('Open layout editor'),
                  ),
                  const HelpButton(topic: 'layout'),
                ],
              ),
              // FB Changed (20261220): the owner can choose whether the app
              // opens full screen or in a normal window. The top bar button
              // switches now and saves the same choice.
              // FB Changed (20261220): show the switch only on desktop builds,
              // where the window mode can change.
              const SizedBox(height: 8),
              if (WindowMode.isSupported)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Start full screen'),
                  subtitle: const Text(
                    'On opens the app full screen. Off opens a normal window. '
                    'You can switch at any time with the full screen button in '
                    'the top bar.',
                  ),
                  value: _fullScreen,
                  onChanged: (value) => setState(() => _fullScreen = value),
                ),
              // FB Changed (20261220): scroll bar switch for Windows, Linux and
              // Pi touch screens. Off keeps the normal bar that fades in and
              // out. On keeps the wide static bar beside the content.
              if (WindowMode.isSupported)
                SwitchListTile(
                  key: const Key('always-show-scrollbar'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Always show scroll bar'),
                  subtitle: const Text(
                    'Off uses the normal scroll bar that fades in and out. On '
                    'keeps a wide scroll bar visible for touch screens. The '
                    'bar sits beside the tiles and does not cover them.',
                  ),
                  value: _alwaysShowScrollbar,
                  onChanged: (value) =>
                      setState(() => _alwaysShowScrollbar = value),
                ),
              // FB Changed (20261222): alert ticker switch. On shows active
              // alerts in a scrolling footer ticker on every page. Off leaves
              // the normal footer. The ticker only shows while alerts exist.
              SwitchListTile(
                key: const Key('show-alert-ticker'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Show alert ticker'),
                // FB Changed (20261222): the text names the ticker close
                // button, the footer alert button and the data status icon.
                // The old lines are kept, commented, for history.
                // subtitle: const Text(
                //   'On shows active weather alerts in a scrolling ticker in the '
                //   'footer on every page, even without an Alerts tile. Press '
                //   'the ticker to see all alerts when there is more than one. '
                //   'Off hides the ticker.',
                // ),
                // FB Changed (20261222): X now hides the ticker for this
                // session only, and Off leaves a normal footer with no alert
                // button. The old lines are kept, commented, for history.
                // subtitle: const Text(
                //   'On shows active weather alerts in a scrolling ticker in the '
                //   'footer on every page, even without an Alerts tile. Press '
                //   'the ticker to open the alert dialog. X on the ticker hides '
                //   'it and keeps a data status icon in the footer. Off hides '
                //   'the ticker; when alerts are active, a small alert button in '
                //   'the footer turns it back on.',
                // ),
                subtitle: const Text(
                  'On shows active weather alerts in a scrolling ticker in the '
                  'footer on every page, even without an Alerts tile. Press '
                  'the ticker to open the alert dialog. X on the ticker hides '
                  'it for this session; a small alert button in the footer '
                  'turns it back on. A data status icon sits at the left of '
                  'the ticker. Off hides the ticker and leaves the normal '
                  'footer.',
                ),
                value: _showAlertTicker,
                onChanged: (value) =>
                    setState(() => _showAlertTicker = value),
              ),
              // FB Changed (20261228): local radar alert overlay switch. On
              // draws the NWS warning and hazard areas over the local radar for
              // USA locations. Off shows the radar without alert areas.
              SwitchListTile(
                key: const Key('show-local-radar-alerts'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Show alerts on local radar'),
                // FB Changed (20261228): the master switch subtitle now names
                // the alert count badge, the two layer switches and the
                // opacity slider below it. The old lines are kept, commented,
                // for history.
                // subtitle: const Text(
                //   'On draws NWS warning and hazard areas over the local radar '
                //   'for USA locations. Off shows the radar without alert '
                //   'areas.',
                // ),
                // FB Changed (20261230): alert areas are outlines only now,
                // so the subtitle says the slider sets how strong the outline
                // colors look. The old lines are kept, commented, for history.
                // subtitle: const Text(
                //   'On draws NWS alert areas over the local radar for USA '
                //   'locations and shows an alert count badge. The switches '
                //   'below pick the warning layer or the watches and advisories '
                //   'layer, and the slider sets how solid the areas look. Off '
                //   'shows the radar without alert areas or the badge.',
                // ),
                subtitle: const Text(
                  'On draws NWS alert areas as outlines over the local radar '
                  'for USA locations and shows an alert count badge. The '
                  'switches below pick the warning layer or the watches and '
                  'advisories layer, and the slider sets how strong the '
                  'outline colors look. Off shows the radar without alert '
                  'areas or the badge.',
                ),
                value: _showLocalRadarAlerts,
                onChanged: (value) =>
                    setState(() => _showLocalRadarAlerts = value),
              ),
              // FB Changed (20261228): separate switches for the two NWS alert
              // overlay layers. Warnings draws the short-fuse warning areas.
              // Watches and advisories draws the hazards layer. Both follow
              // the master switch above.
              // FB Changed (20261228): the switch title now says Short-fuse
              // warnings, to match the NWS layer title and keep it apart from
              // the long-duration hazards in the next switch. The old block is
              // kept, commented, for history.
              /*
              SwitchListTile(
                key: const Key('local-radar-alert-warnings'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Warnings'),
                subtitle: const Text(
                  'On draws short-fuse warning areas: tornado, severe '
                  'thunderstorm, flash flood and special marine warnings. Off '
                  'hides the warning areas.',
                ),
                value: _showLocalRadarAlertWarnings,
                onChanged: (value) =>
                    setState(() => _showLocalRadarAlertWarnings = value),
              ),
              */
              SwitchListTile(
                key: const Key('local-radar-alert-warnings'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Short-fuse warnings'),
                subtitle: const Text(
                  'On draws tornado, severe thunderstorm, flash flood and '
                  'special marine warning areas. Off hides the warning areas.',
                ),
                value: _showLocalRadarAlertWarnings,
                onChanged: (value) =>
                    setState(() => _showLocalRadarAlertWarnings = value),
              ),
              SwitchListTile(
                key: const Key('local-radar-alert-watches'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Watches and advisories'),
                subtitle: const Text(
                  'On draws NWS watches, advisories and long-duration hazard '
                  'areas. Off hides these areas.',
                ),
                value: _showLocalRadarAlertHazards,
                onChanged: (value) =>
                    setState(() => _showLocalRadarAlertHazards = value),
              ),
              // FB Changed (20261228): opacity slider for both alert overlay
              // layers. 10% is faint and 100% is solid.
              Row(
                children: <Widget>[
                  const Expanded(child: Text('Alert overlay opacity')),
                  Text('${(_localRadarAlertOpacity * 100).round()}%'),
                ],
              ),
              // FB Changed (20261228): the slider now carries its own screen
              // reader label and announces its value as a percentage. The old
              // plain Slider block is kept, commented, for history.
              /*
              Slider(
                key: const Key('local-radar-alert-opacity'),
                min: localRadarAlertMinOpacity,
                max: localRadarAlertMaxOpacity,
                divisions: 18,
                value: _localRadarAlertOpacity
                    .clamp(
                      localRadarAlertMinOpacity,
                      localRadarAlertMaxOpacity,
                    )
                    .toDouble(),
                label: '${(_localRadarAlertOpacity * 100).round()}%',
                onChanged: (value) =>
                    setState(() => _localRadarAlertOpacity = value),
              ),
              */
              Semantics(
                label: 'Alert overlay opacity',
                child: Slider(
                  key: const Key('local-radar-alert-opacity'),
                  min: localRadarAlertMinOpacity,
                  max: localRadarAlertMaxOpacity,
                  divisions: 18,
                  value: _localRadarAlertOpacity
                      .clamp(
                        localRadarAlertMinOpacity,
                        localRadarAlertMaxOpacity,
                      )
                      .toDouble(),
                  label: '${(_localRadarAlertOpacity * 100).round()}%',
                  semanticFormatterCallback: (value) =>
                      '${(value * 100).round()}%',
                  onChanged: (value) =>
                      setState(() => _localRadarAlertOpacity = value),
                ),
              ),
              // FB Changed (20261224): the ISS tile default view switch. Off
              // starts with the next pass details; on starts with the pass
              // list when more than one pass is ahead.
              SwitchListTile(
                key: const Key('iss-list-default'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Start ISS tile with pass list'),
                subtitle: const Text(
                  'Off starts with the next pass details. On starts with the '
                  'pass list when more than one pass is ahead. With one pass '
                  'the tile shows its details.',
                ),
                value: _issListView,
                onChanged: (value) => setState(() => _issListView = value),
              ),
              const SizedBox(height: 14),
              const _Section('Loops and image sources', help: 'loops'),
              Row(
                children: [
                  Expanded(
                    child: _dropdown<int>(
                      label: 'Loop speed',
                      value: _loopMs,
                      items: const <MapEntry<int, String>>[
                        MapEntry<int, String>(400, 'Fast (0.4 s per frame)'),
                        MapEntry<int, String>(700, '0.7 s per frame'),
                        MapEntry<int, String>(900, 'Normal (0.9 s per frame)'),
                        MapEntry<int, String>(1400, 'Slow (1.4 s per frame)'),
                        MapEntry<int, String>(2000, 'Very slow (2.0 s)'),
                      ],
                      onChanged: (value) => setState(() => _loopMs = value),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _dropdown<String>(
                      label: 'Radar source',
                      value: _radarSource,
                      items: <MapEntry<String, String>>[
                        const MapEntry<String, String>(
                          '',
                          'Automatic (nearest coverage)',
                        ),
                        for (final source in radars)
                          MapEntry<String, String>(source.id, source.name),
                      ],
                      onChanged: (value) =>
                          setState(() => _radarSource = value),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _dropdown<String>(
                label: 'Satellite source',
                value: _satelliteSource,
                items: <MapEntry<String, String>>[
                  const MapEntry<String, String>(
                    '',
                    'Automatic (nearest coverage)',
                  ),
                  for (final source in satellites)
                    MapEntry<String, String>(source.id, source.name),
                ],
                onChanged: (value) => setState(() => _satelliteSource = value),
              ),
              // FB Changed (20261215): the Save and close button now sits in
              // the header. The old bottom button is kept, commented, for
              // history.
              // const SizedBox(height: 16),
              // FilledButton(
              //   onPressed: () => _save(controller),
              //   child: const Text('Save and close'),
              // ),
              const Divider(height: 32),
              // FB Changed (20261215): the Theme share heading has a help
              // button. The old heading Text is kept, commented, for history.
              // const Text(
              //   'Theme share',
              //   style: TextStyle(fontWeight: FontWeight.w600),
              // ),
              const Row(
                children: <Widget>[
                  Text(
                    'Theme share',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  SizedBox(width: 4),
                  HelpButton(topic: 'themeshare'),
                ],
              ),
              const SizedBox(height: 6),
              // FB Changed (20261215): the two theme share buttons sit in a
              // Wrap, so the second button moves to a new line on a narrow
              // dialog instead of overflowing. The old Row is kept,
              // commented, for history.
              // Row(
              //   children: [
              //     OutlinedButton.icon(
              //       onPressed: () => _copyTheme(controller),
              //       icon: const Icon(Icons.copy, size: 16),
              //       label: const Text('Copy WX1 code'),
              //     ),
              //     const SizedBox(width: 8),
              //     OutlinedButton.icon(
              //       onPressed: () => _importThemeFile(controller),
              //       icon: const Icon(Icons.upload_file, size: 16),
              //       label: const Text('Import JSON file'),
              //     ),
              //   ],
              // ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: () => _copyTheme(controller),
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Copy WX1 code'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _importThemeFile(controller),
                    icon: const Icon(Icons.upload_file, size: 16),
                    label: const Text('Import JSON file'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _importCode,
                decoration: const InputDecoration(
                  labelText: 'Paste a WX1 code to add a theme',
                  isDense: true,
                ),
                maxLines: 2,
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 6),
              OutlinedButton(
                onPressed: () => _importTheme(controller),
                child: const Text('Import theme'),
              ),
              const Divider(height: 32),
              // FB Changed (20261215): the Source health heading has a help
              // button. The old heading Text is kept, commented, for history.
              // const Text(
              //   'Source health',
              //   style: TextStyle(fontWeight: FontWeight.w600),
              // ),
              const Row(
                children: <Widget>[
                  Text(
                    'Source health',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  SizedBox(width: 4),
                  HelpButton(topic: 'health'),
                ],
              ),
              const SizedBox(height: 6),
              for (final item in healthItems)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    '${item.label}: ${item.state.name}'
                    '${item.message == null ? '' : ' · ${item.message}'}',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              const SizedBox(height: 10),
              // FB Changed (20261215): the Config folder heading has a help
              // button. The old heading Text is kept, commented, for history.
              // const Text(
              //   'Config folder',
              //   style: TextStyle(fontWeight: FontWeight.w600),
              // ),
              const Row(
                children: <Widget>[
                  Text(
                    'Config folder',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  SizedBox(width: 4),
                  HelpButton(topic: 'configfolder'),
                ],
              ),
              const SizedBox(height: 4),
              SelectableText(
                controller.paths.supportDir.path,
                style: const TextStyle(fontSize: 11.5),
              ),
              const SizedBox(height: 6),
              const Text(
                'Radar, satellite and storm sources are data-only JSON files in '
                'that folder. Edit one, then wait five seconds.',
                style: TextStyle(fontSize: 11),
              ),
              // FB Changed (20261217): the Updates section shows the current
              // version, the last check result and the Check for updates
              // button. When a newer release exists it also offers the update
              // dialog.
              const Divider(height: 32),
              const _Section('Updates'),
              Text(
                'Current version: $appVersionWithStage',
                style: const TextStyle(fontSize: 12),
              ),
              // FB Changed (20261217): show the commit the app was built from
              // under the version line, so the app can be tracked back to its
              // source commit.
              // FB Changed (20261217): Text is used here so the Config folder
              // path stays the only SelectableText in Settings. The old lines
              // are kept, commented, for history.
              // SelectableText(
              //   'Commit: $appCommitLabel',
              //   style: const TextStyle(fontSize: 12),
              // ),
              Text(
                'Commit: $appCommitLabel',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 4),
              Text(
                _updateStatusText(controller),
                style: const TextStyle(fontSize: 12),
              ),
              // FB Changed (20261217): when a newer release is known and the
              // last check failed, the reason shows on its own line. The
              // status line above keeps the update offer.
              if (controller.availableUpdate != null &&
                  controller.updateError != null &&
                  !controller.updateChecking) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  'Last check failed: ${controller.updateError}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
              // FB Changed (20261218): show the last install failure or the
              // Android installer message under the update status.
              if (controller.updateInstallError != null) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  'Update install failed: ${controller.updateInstallError}',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
              if (controller.updateInstallMessage != null) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  controller.updateInstallMessage!,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: controller.updateChecking
                        ? null
                        : () => _checkForUpdates(),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Check for updates'),
                  ),
                  if (controller.availableUpdate != null)
                    FilledButton.icon(
                      onPressed: () => _openUpdateDialog(),
                      icon: const Icon(Icons.system_update_alt, size: 16),
                      label: const Text('View update'),
                    ),
                  // FB Changed (20261218): Install update starts the download
                  // and opens the update dialog to show progress.
                  if (controller.availableUpdate != null)
                    FilledButton.icon(
                      onPressed: controller.updateInstalling
                          ? null
                          : () => _installUpdate(),
                      icon: const Icon(Icons.download, size: 16),
                      label: const Text('Install update'),
                    ),
                ],
              ),
              // FB Changed (20261221): the About section opens the About
              // dialog with the app name, version, release date and the full
              // list of data credits.
              const Divider(height: 32),
              const _Section('About'),
              const Text(
                'App name, version, release date and the credits for all data '
                'sources used by the app.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('about-button'),
                  onPressed: _openAbout,
                  icon: const Icon(Icons.info_outline, size: 16),
                  label: const Text('About Tempest Dashboard'),
                ),
              ),
              // FB Changed (20261217): the Licenses section opens Flutter's
              // built-in license page. It lists the open-source licenses of
              // Flutter and the Dart packages the app uses.
              const Divider(height: 32),
              const _Section('Licenses'),
              const Text(
                'Open-source licenses for Flutter and the Dart packages used '
                'by the app.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _openLicenses,
                  icon: const Icon(Icons.description_outlined, size: 16),
                  label: const Text('View open-source licenses'),
                ),
              ),
                  ],
                ),
              ),
              // FB Changed (20261220): closes the Settings scroll view inside
              // ScrollArea.
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  // FB Changed (20261221): reads the saved local error reports for the notice
  // at the top of Settings. A read error shows no notice and never breaks the
  // dialog.
  // FB Changed (20261221): the old method returned an empty list on every
  // failure. It is kept, commented, for history.
  /*
  List<SavedErrorReport> _readSavedReports(AppController controller) {
    try {
      return ReportStore(reportsDir: controller.paths.reportsDir).listSync();
    } catch (_) {
      return const <SavedErrorReport>[];
    }
  }
  */
  List<SavedErrorReport> _readSavedReports(AppController controller) {
    _savedReportsError = null;
    try {
      final store = ReportStore(reportsDir: controller.paths.reportsDir);
      final reports = store.listSync();
      _savedReportsError = store.lastError;
      return reports;
    } catch (_) {
      _savedReportsError = 'Saved error reports could not be read.';
      return const <SavedErrorReport>[];
    }
  }

  // FB Changed (20261221): the saved error notice text. One report names its
  // time; more show the count and the newest time.
  String _savedReportsLabel(List<SavedErrorReport> reports) {
    final newest = reports.first.savedAtUtc.toLocal();
    final when = '${dayMonth(newest)}, ${clock(newest)}';
    if (reports.length == 1) {
      return '1 saved error report from $when.';
    }
    return '${reports.length} saved error reports, newest from $when.';
  }

  // FB Changed (20261221): opens the report window above Settings. A saved
  // error fills it as a Bug. Current keys and the station number are passed
  // only for masking; they are never added to the report.
  Future<void> _openReportWindow({SavedErrorReport? saved}) async {
    try {
      final controller = ref.read(appControllerProvider);
      final size = MediaQuery.sizeOf(context);
      // FB Changed (20261228): a new report reads the Android version number
      // first, so the OS line names the release and API level. The old facts
      // line is kept, commented, for history.
      // final facts = saved?.facts ??
      //     ReportFacts.capture(
      //       screen: reportScreenLabel(size.width, size.height),
      //     );
      final ReportFacts facts;
      if (saved != null) {
        facts = saved.facts;
      } else {
        final androidVersion = await readAndroidOsVersion();
        facts = ReportFacts.capture(
          screen: reportScreenLabel(size.width, size.height),
          osVersion: androidVersion,
        );
      }
      // FB Changed (20261228): the version read is async, so the window can
      // close before it ends. Stop here when the screen is gone. This line is
      // new.
      if (!mounted) {
        return;
      }
      final secrets = <String>[
        if (controller.token != null) controller.token!,
        if (controller.openAqKey != null) controller.openAqKey!,
        _token.text,
        _openAq.text,
      ].where((value) => value.trim().isNotEmpty).toList();
      await showDialog<void>(
        context: context,
        builder: (_) => ReportDialog(
          facts: facts,
          saved: saved,
          secrets: secrets,
          stationId: controller.profile.stationId,
        ),
      );
      if (!mounted) {
        return;
      }
      setState(() => _savedReports = _readSavedReports(controller));
    } catch (_) {
      _showError('The report window did not open.');
    }
  }

  Future<void> _openSavedReport() async {
    if (_savedReports.isEmpty) {
      return;
    }
    await _openReportWindow(saved: _savedReports.first);
  }

  // FB Changed (20261221): deletes the local saved error reports after a
  // clear question. Nothing was sent anywhere, so this only removes local
  // files from this device.
  Future<void> _deleteSavedReports() async {
    if (_savedReports.isEmpty) {
      return;
    }
    final count = _savedReports.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete saved error reports?'),
        content: Text(
          'This removes $count saved error report '
          '${count == 1 ? 'file' : 'files'} from this device. Nothing was '
          'sent to GitHub.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final controller = ref.read(appControllerProvider);
    // FB Changed (20261221): a failed delete is remembered and shown as a
    // plain line. The old lines are kept, commented, for history.
    // try {
    //   ReportStore(reportsDir: controller.paths.reportsDir).deleteAllSync();
    // } catch (_) {
    //   _showError('Saved error reports were not deleted.');
    // }
    // if (!mounted) {
    //   return;
    // }
    // setState(() => _savedReports = _readSavedReports(controller));
    var failed = false;
    try {
      final store = ReportStore(reportsDir: controller.paths.reportsDir);
      store.deleteAllSync();
      failed = store.lastError != null;
    } catch (_) {
      failed = true;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _savedReports = _readSavedReports(controller);
      if (failed) {
        _savedReportsError = 'Saved error reports were not deleted.';
      }
    });
    if (failed) {
      _showError('Saved error reports were not deleted.');
    }
  }

  // FB Changed (20261215): opens the official OpenAQ sign-up page, where the
  // free API key is made. Only an https link is opened. An error shows a
  // short message with the address instead of a crash.
  Future<void> _openOpenAqSignUp() async {
    const address = 'https://explore.openaq.org/register';
    // FB Changed (20261215): one failure message for every error path.
    const failed = 'The browser did not open. Open $address';
    final uri = Uri.tryParse(address);
    if (uri == null || !uri.isScheme('https')) {
      _showError(failed);
      return;
    }
    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        _showError(failed);
      }
    } catch (error) {
      _showError(failed);
    }
  }

  // FB Changed (20261217): the line under the Updates heading. It shows
  // Checking while a check runs, the newer version when one is ready, the
  // last failure in plain words, or the time of the last good check.
  String _updateStatusText(AppController controller) {
    if (controller.updateChecking) {
      return 'Checking for updates…';
    }
    // FB Changed (20261218): show the install stage while an update runs.
    if (controller.updateInstalling) {
      return controller.updateInstallStage ?? 'Installing update…';
    }
    final update = controller.availableUpdate;
    if (update != null) {
      return 'Update available: ${update.versionLabel}';
    }
    final error = controller.updateError;
    if (error != null) {
      return 'Could not check for updates: $error';
    }
    final checked = controller.updateLastCheckedUtc;
    if (checked != null) {
      final local = checked.toLocal();
      return 'Up to date. Last checked ${dateLabel(local, 'monthDay')} '
          'at ${clock(local)}.';
    }
    return 'Not checked yet.';
  }

  // FB Changed (20261217): the Check for updates button asks GitHub at once,
  // even when the last check is less than a day old. The controller keeps the
  // result in its status fields; a failure here shows a short message.
  Future<void> _checkForUpdates() async {
    try {
      await ref.read(appControllerProvider).checkForUpdatesNow();
    } catch (error) {
      _showError('The update check failed.');
    }
  }

  // FB Changed (20261217): opens the update dialog above the Settings dialog.
  // Only called when a newer release is known.
  Future<void> _openUpdateDialog() async {
    final update = ref.read(appControllerProvider).availableUpdate;
    if (update == null) {
      return;
    }
    try {
      // FB Changed (20261218): pass the controller so the dialog shows the
      // install progress and buttons. The old builder is kept, commented, for
      // history.
      // await showDialog<void>(
      //   context: context,
      //   builder: (_) => UpdateDialog(update: update),
      // );
      await showDialog<void>(
        context: context,
        builder: (_) => UpdateDialog(
          update: update,
          controller: ref.read(appControllerProvider),
        ),
      );
    } catch (error) {
      _showError('The update dialog did not open.');
    }
  }

  // FB Changed (20261218): starts the install and opens the update dialog so
  // the progress and Cancel button show. A failure stays in the dialog.
  Future<void> _installUpdate() async {
    final controller = ref.read(appControllerProvider);
    final update = controller.availableUpdate;
    if (update == null || controller.updateInstalling) {
      return;
    }
    unawaited(controller.installUpdate());
    await _openUpdateDialog();
  }

  // FB Changed (20261221): opens the About dialog above Settings. A failure
  // shows a short message, never a crash.
  Future<void> _openAbout() async {
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => const AppAboutDialog(),
      );
    } catch (error) {
      _showError('The About dialog did not open.');
    }
  }

  // FB Changed (20261217): opens Flutter's built-in license page above
  // Settings. Four parameters are passed: context, the app name, the version
  // and a short license line. The page reads the package licenses from
  // LicenseRegistry. A failure shows a short message instead of a crash.
  // FB Changed (20261221): the About dialog uses the same opener now, so the
  // old inline license page call is kept, commented, for history.
  /*
  void _openLicenses() {
    try {
      showLicensePage(
        context: context,
        applicationName: appName,
        applicationVersion: appVersionWithStage,
        // FB Changed (20261217): the license page is the app's about page and
        // now shows the build commit id too. The old lines are kept,
        // commented, for history.
        // applicationLegalese:
        //     'Licensed under the GNU General Public License v3.0.',
        applicationLegalese: appLicenseLegalese,
      );
    } catch (error) {
      _showError('The licenses page did not open.');
    }
  }
  */
  void _openLicenses() {
    if (!showAppLicensePage(context)) {
      _showError('The licenses page did not open.');
    }
  }

  // FB Changed (20261222): a location field accepts decimal degrees with a
  // sign.
  Widget _locationField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required String hint,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        key: key,
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(
          decimal: true,
          signed: true,
        ),
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          isDense: true,
        ),
      ),
    );
  }

  // FB Changed (20261226): the old plain text field helper was only used by the
  // removed Station number field. It is kept, commented, for history.
  /*
  Widget _field(
    TextEditingController controller,
    String label,
    TextInputType keyboard, {
    bool obscure = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        keyboardType: keyboard,
        obscureText: obscure,
        decoration: InputDecoration(labelText: label, isDense: true),
      ),
    );
  }
  */

  Widget _keyField({
    required TextEditingController controller,
    required String label,
    required bool hidden,
    required VoidCallback onToggle,
    required VoidCallback onCopy,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: TextField(
        controller: controller,
        obscureText: hidden,
        autocorrect: false,
        enableSuggestions: false,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          suffixIconConstraints: const BoxConstraints(
            minWidth: 74,
            minHeight: 36,
          ),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: onToggle,
                icon: Icon(
                  hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 18,
                ),
                tooltip: hidden ? 'Show' : 'Hide',
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                onPressed: onCopy,
                icon: const Icon(Icons.copy, size: 16),
                tooltip: 'Copy',
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dropdown<T>({
    required String label,
    required T value,
    required List<MapEntry<T, String>> items,
    required ValueChanged<T> onChanged,
  }) {
    final hasValue = items.any((item) => item.key == value);
    return DropdownButtonFormField<T>(
      initialValue: hasValue ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: <DropdownMenuItem<T>>[
        for (final item in items)
          DropdownMenuItem<T>(
            value: item.key,
            child: Text(item.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (selected) {
        if (selected != null) {
          onChanged(selected);
        }
      },
    );
  }

  // FB Changed (20261215): the Save and close button now sits in the header
  // and is easy to press twice. The guard stops a second save while one runs,
  // and a failed save shows a message and turns the button back on. The old
  // method is kept, commented, for history.
  /*
  Future<void> _save(AppController controller) async {
    final token = _token.text.trim();
    final openAq = _openAq.text.trim();
    if (token.isNotEmpty && token != controller.token) {
      await controller.setToken(token);
    }
    if (openAq.isNotEmpty && openAq != controller.openAqKey) {
      await controller.setOpenAqKey(openAq);
    }
    await controller.updateProfile(
      stationId: _station.text,
      units: _units,
      themeId: _themeId,
      layoutId: _layoutId,
      hour12: _hour12,
      dateStyle: _dateStyle,
      loopMs: _loopMs,
      radarSource: _radarSource,
      satelliteSource: _satelliteSource,
      // FB Changed (20261214): save the rain source choice.
      showNearcastRain: _showNearcastRain,
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }
  */
  // FB Changed (20261222): shows a saved coordinate without a long tail of
  // zeros. No saved value shows an empty field.
  String _coordinateText(double? value) {
    if (value == null) {
      return '';
    }
    var text = value.toStringAsFixed(6);
    text = text.replaceFirst(RegExp(r'0+$'), '');
    if (text.endsWith('.')) {
      text = text.substring(0, text.length - 1);
    }
    return text == '-0' ? '0' : text;
  }

  // FB Changed (20261226): the default location drops down that copies one
  // saved station point into the latitude and longitude fields. Only stations
  // with valid coordinates are listed. Save and close keeps the copied point.
  Widget _stationLocationPicker(AppController controller) {
    final stations = sortedStationListings(controller)
        // FB Changed (20261226): use the shared coordinate checks. The old
        // filter lines are kept, commented, for history.
        // .where(
        //   (listing) =>
        //       listing.latitude.isFinite &&
        //       listing.longitude.isFinite &&
        //       listing.latitude >= -90 &&
        //       listing.latitude <= 90 &&
        //       listing.longitude >= -180 &&
        //       listing.longitude <= 180,
        // )
        .where(
          (listing) =>
              isValidLatitude(listing.latitude) &&
              isValidLongitude(listing.longitude),
        )
        .toList(growable: false);
    return DropdownButtonFormField<String>(
      // FB Changed (20261226): the key follows the station list, so removing
      // or editing an account resets a selected value that is no longer in the
      // items instead of tripping the dropdown assertion. The old fixed key is
      // kept, commented, for history.
      // key: const Key('settings-station-location'),
      key: ValueKey<String>(
        'settings-station-location-${stations.map((listing) => listing.key.id).join(',')}',
      ),
      initialValue: '',
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Use station location',
        isDense: true,
        helperMaxLines: 2,
        helperText: stations.isEmpty
            ? 'Add a weather station account to copy its latitude and longitude.'
            : 'Copies the station latitude and longitude into the fields above.',
      ),
      items: <DropdownMenuItem<String>>[
        DropdownMenuItem<String>(
          value: '',
          child: Text(
            stations.isEmpty ? 'No stations loaded' : 'Choose a station',
          ),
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
      onChanged: stations.isEmpty
          ? null
          : (value) {
              if (value == null || value.isEmpty) {
                return;
              }
              for (final listing in stations) {
                if (listing.key.id != value) {
                  continue;
                }
                setState(() {
                  _latitude.text = _coordinateText(listing.latitude);
                  _longitude.text = _coordinateText(listing.longitude);
                });
                return;
              }
            },
    );
  }

  // FB Changed (20261222): reads the Location fields. Both empty clears the
  // point. One empty or a value out of range throws a FormatException with a
  // plain message for the Settings dialog.
  ({double? latitude, double? longitude}) _readLocation() {
    final latText = _latitude.text.trim();
    final lonText = _longitude.text.trim();
    if (latText.isEmpty && lonText.isEmpty) {
      return (latitude: null, longitude: null);
    }
    if (latText.isEmpty || lonText.isEmpty) {
      throw const FormatException(
        'Enter both latitude and longitude, or leave both empty.',
      );
    }
    final lat = double.tryParse(latText);
    if (lat == null || !lat.isFinite || lat < -90 || lat > 90) {
      throw const FormatException(
        'Latitude must be a number from -90 to 90.',
      );
    }
    final lon = double.tryParse(lonText);
    if (lon == null || !lon.isFinite || lon < -180 || lon > 180) {
      throw const FormatException(
        'Longitude must be a number from -180 to 180.',
      );
    }
    return (latitude: lat, longitude: lon);
  }

  // FB Changed (20261226): the weather station account list. Each account
  // shows its label, model and station count (or its error) with Refresh, Edit
  // and Remove buttons. Add weather station opens the add dialog.
  Widget _weatherStationsSection(AppController controller) {
    final sources = controller.profile.stationSources;
    final hintStyle = TextStyle(
      fontSize: 11,
      color: Colors.white.withValues(alpha: 0.5),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _Section('Weather stations', help: 'station'),
        if (sources.isEmpty)
          Text('Add a WeatherFlow token to list your stations.', style: hintStyle)
        else
          for (final source in sources) _weatherStationRow(controller, source),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('add-weather-station'),
            onPressed: () => _addWeatherStation(controller),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add weather station'),
          ),
        ),
      ],
    );
  }

  Widget _weatherStationRow(
    AppController controller,
    WeatherStationSource source,
  ) {
    final spec = weatherStationModelFor(source.brand, source.model);
    final modelText =
        '${spec?.brandLabel ?? source.brand} · ${spec?.modelLabel ?? source.model}';
    final error = controller.stationSourceError(source.id);
    final count = controller.stationCatalog.stationsForSource(source.id).length;
    final countText = count == 1 ? '1 station' : '$count stations';
    final detailStyle = TextStyle(
      fontSize: 11,
      color: Colors.white.withValues(alpha: 0.65),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            source.label,
            key: Key('weather-station-label-${source.id}'),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          Text(modelText, style: detailStyle),
          if (error != null)
            Text(
              error,
              key: Key('weather-station-error-${source.id}'),
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.error,
              ),
            )
          else
            Text(countText, style: detailStyle),
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              TextButton.icon(
                key: Key('refresh-weather-station-${source.id}'),
                onPressed: () => _refreshWeatherStation(controller, source.id),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Refresh'),
              ),
              TextButton.icon(
                key: Key('edit-weather-station-${source.id}'),
                onPressed: () => _editWeatherStation(controller, source),
                icon: const Icon(Icons.edit, size: 16),
                label: const Text('Edit'),
              ),
              TextButton.icon(
                key: Key('remove-weather-station-${source.id}'),
                onPressed: () => _removeWeatherStation(controller, source),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Remove'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _addWeatherStation(AppController controller) async {
    await showWeatherStationDialog(context, controller);
  }

  Future<void> _editWeatherStation(
    AppController controller,
    WeatherStationSource source,
  ) async {
    await showWeatherStationDialog(context, controller, existing: source);
  }

  Future<void> _refreshWeatherStation(
    AppController controller,
    String sourceId,
  ) async {
    await controller.refreshWeatherStations(sourceId: sourceId);
  }

  Future<void> _removeWeatherStation(
    AppController controller,
    WeatherStationSource source,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove weather station?'),
        content: Text(
          'Remove "${source.label}"? This stops the account and deletes its '
          'saved token from this device. Tiles that use it will ask for a '
          'station again.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    try {
      await controller.removeWeatherStation(source.id);
    } on WeatherStationSourceException catch (error) {
      _showError(error.message);
    } catch (error) {
      _showError('The weather station did not remove.');
    }
  }

  Future<void> _save(AppController controller) async {
    if (_saving) {
      return;
    }
    // FB Changed (20261222): check the location fields before anything is
    // saved, so a bad number shows a plain message and leaves the dialog open.
    double? latitude;
    double? longitude;
    try {
      final location = _readLocation();
      latitude = location.latitude;
      longitude = location.longitude;
    } on FormatException catch (error) {
      _showError(error.message);
      return;
    }
    setState(() => _saving = true);
    try {
      // FB Changed (20261226): the single token field is gone; accounts save
      // their secrets in the weather station dialog. The old token lines are
      // kept, commented, for history.
      // final token = _token.text.trim();
      final openAq = _openAq.text.trim();
      // if (token.isNotEmpty && token != controller.token) {
      //   await controller.setToken(token);
      // }
      if (openAq.isNotEmpty && openAq != controller.openAqKey) {
        await controller.setOpenAqKey(openAq);
      }
      // FB Changed (20261222): save the location only when its text changed.
      // A saved coordinate with more than 6 decimals is shown rounded, so an
      // unrelated Save must not rewrite it and reload the location tiles. The
      // old call is kept, commented, for history.
      // await controller.updateLocation(
      //   latitude: latitude,
      //   longitude: longitude,
      // );
      final locationChanged =
          _latitude.text.trim() !=
              _coordinateText(controller.profile.latitude) ||
          _longitude.text.trim() !=
              _coordinateText(controller.profile.longitude);
      if (locationChanged) {
        await controller.updateLocation(
          latitude: latitude,
          longitude: longitude,
        );
      }
      // FB Changed (20261220): remember the old start mode, so the window
      // changes at once only when the switch changed.
      final wasFullScreen = controller.profile.fullScreen;
      await controller.updateProfile(
        // FB Changed (20261226): the station number is no longer saved here.
        // The old line is kept, commented, for history.
        // stationId: _station.text,
        units: _units,
        themeId: _themeId,
        layoutId: _layoutId,
        hour12: _hour12,
        dateStyle: _dateStyle,
        // FB Changed (20261221): save the title clock size choice.
        titleClockSize: _titleClockSize,
        loopMs: _loopMs,
        radarSource: _radarSource,
        satelliteSource: _satelliteSource,
        // FB Changed (20261214): save the rain source choice.
        showNearcastRain: _showNearcastRain,
        // FB Changed (20261220): save the full screen start choice.
        fullScreen: _fullScreen,
        // FB Changed (20261220): save the scroll bar choice.
        alwaysShowScrollbar: _alwaysShowScrollbar,
        // FB Changed (20261222): save the alert ticker choice.
        showAlertTicker: _showAlertTicker,
        // FB Changed (20261228): save the local radar alert overlay choice.
        showLocalRadarAlerts: _showLocalRadarAlerts,
        // FB Changed (20261228): save the two alert layer switches and the
        // overlay opacity.
        showLocalRadarAlertWarnings: _showLocalRadarAlertWarnings,
        showLocalRadarAlertHazards: _showLocalRadarAlertHazards,
        localRadarAlertOpacity: _localRadarAlertOpacity,
        // FB Changed (20261224): save the ISS tile default view choice.
        issListView: _issListView,
      );
      // FB Changed (20261220): apply the chosen window mode at once on a
      // desktop. A failed change is logged and shown; the settings stay saved.
      if (WindowMode.isSupported && _fullScreen != wasFullScreen) {
        final changed = await WindowMode.setFullScreen(_fullScreen);
        if (!changed) {
          _showError('Settings saved, but the window mode did not change.');
        }
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _saving = false);
      _showError('Settings did not save: $error');
    }
  }

  // FB Changed (20261214): compare the fields with the saved values, so the
  // close button can warn that changes are not saved.
  bool _hasChanges(AppController controller) {
    final profile = controller.profile;
    // FB Changed (20261226): the old single station number and token fields are
    // not part of the form any more. The old checks are kept, commented, for
    // history.
    // if (_station.text.trim() != profile.stationId) {
    //   return true;
    // }
    // FB Changed (20261222): a changed Location field counts as an unsaved
    // change too.
    if (_latitude.text.trim() != _coordinateText(profile.latitude) ||
        _longitude.text.trim() != _coordinateText(profile.longitude)) {
      return true;
    }
    // FB Changed (20261226): the token check is gone with the old field.
    // if (_token.text.trim() != (controller.token ?? '')) {
    //   return true;
    // }
    if (_openAq.text.trim() != (controller.openAqKey ?? '')) {
      return true;
    }
    if (_themeId != controller.theme?.id || _layoutId != controller.layout?.id) {
      return true;
    }
    // FB Changed (20261220): a changed full screen switch also counts as an
    // unsaved change. The old condition stays below.
    if (_fullScreen != profile.fullScreen) {
      return true;
    }
    // FB Changed (20261220): a changed scroll bar switch counts as an unsaved
    // change too.
    if (_alwaysShowScrollbar != profile.alwaysShowScrollbar) {
      return true;
    }
    // FB Changed (20261222): a changed alert ticker switch counts as an
    // unsaved change too.
    if (_showAlertTicker != profile.showAlertTicker) {
      return true;
    }
    // FB Changed (20261228): a changed local radar alert overlay switch counts
    // as an unsaved change too.
    if (_showLocalRadarAlerts != profile.showLocalRadarAlerts) {
      return true;
    }
    // FB Changed (20261228): a changed alert layer switch or opacity slider
    // counts as an unsaved change too.
    if (_showLocalRadarAlertWarnings != profile.showLocalRadarAlertWarnings ||
        _showLocalRadarAlertHazards != profile.showLocalRadarAlertHazards ||
        _localRadarAlertOpacity != profile.localRadarAlertOpacity) {
      return true;
    }
    // FB Changed (20261224): a changed ISS tile default view counts as an
    // unsaved change too.
    if (_issListView != profile.issListView) {
      return true;
    }
    // FB Changed (20261221): a changed title clock size counts as an unsaved
    // change too.
    if (_titleClockSize != profile.titleClockSize) {
      return true;
    }
    if (_hour12 != profile.hour12 ||
        _dateStyle != profile.dateStyle ||
        _loopMs != profile.loopMs ||
        _radarSource != profile.radarSource ||
        _satelliteSource != profile.satelliteSource ||
        _showNearcastRain != profile.showNearcastRain) {
      return true;
    }
    final units = profile.units;
    return _units.temp != units.temp ||
        _units.wind != units.wind ||
        _units.rain != units.rain ||
        _units.pressureUnit != units.pressureUnit;
  }

  /// FB Changed (20261214): close asks before unsaved work is lost. Keep
  /// editing leaves the dialog open, discard closes it, save writes the
  /// settings and then closes it.
  Future<void> _requestClose(AppController controller) async {
    if (!_hasChanges(controller)) {
      Navigator.of(context).pop();
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save your settings?'),
        content: const Text(
          'This dialog has changes that are not saved. Discard them or save '
          'them now.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop('cancel'),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('discard'),
            child: const Text('Discard changes'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('save'),
            child: const Text('Save changes'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null || choice == 'cancel') {
      return;
    }
    if (choice == 'discard') {
      Navigator.of(context).pop();
      return;
    }
    await _save(controller);
  }

  Future<void> _openLayoutEditor(AppController controller) async {
    // FB Changed (20261215): the editor dialog opens above the overlay, so a
    // help window from this dialog is closed first. The editor has its own
    // help buttons.
    closeHelpWindow();
    await showDialog<void>(
      context: context,
      builder: (_) => const LayoutEditorScreen(),
    );
    if (!mounted) {
      return;
    }
    setState(() => _layoutId = controller.profile.layoutId);
  }

  // FB Changed (20261226): the old single-token Forget button is gone with the
  // single token field; account removal now uses removeWeatherStation. The old
  // method is kept, commented, for history.
  /*
  Future<void> _forgetToken(AppController controller) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Forget the saved token?'),
        content: const Text(
          'The token is deleted from this device and live data stops. To revoke '
          'it everywhere, remove it in your WeatherFlow account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Forget'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await controller.forgetToken();
    _token.clear();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved token removed')));
  }
  */

  Future<void> _forgetOpenAq(AppController controller) async {
    await controller.forgetOpenAqKey();
    _openAq.clear();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Saved OpenAQ key removed')));
  }

  Future<void> _copyValue(String value, String message) async {
    if (value.trim().isEmpty) {
      _showError('There is no saved value to copy.');
      return;
    }
    await Clipboard.setData(ClipboardData(text: value.trim()));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _importThemeFile(AppController controller) async {
    try {
      // FB Changed (20261217): file_picker 13 returns the picked files as a
      // list and reads the bytes on demand. The old calls are kept, commented,
      // for history. A read error goes to the catch blocks at the end of this
      // method.
      // final result = await FilePicker.platform.pickFiles(
      //   type: FileType.custom,
      //   allowedExtensions: const <String>['json'],
      //   withData: true,
      // );
      // if (result == null || result.files.isEmpty) {
      //   return;
      // }
      // final bytes = result.files.first.bytes;
      // if (bytes == null) {
      //   _showError('The theme file could not be read');
      //   return;
      // }
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const <String>['json'],
      );
      if (files.isEmpty) {
        return;
      }
      // FB Changed (20261217): check the file size before the app reads the
      // whole file into memory. A failed size check falls through to the size
      // check after the read.
      int? declaredLength;
      try {
        declaredLength = await files.first.length();
      } catch (_) {
        declaredLength = null;
      }
      if (declaredLength != null && declaredLength > 64 * 1024) {
        _showError('Theme file is larger than 64 KB');
        return;
      }
      final bytes = await files.first.readAsBytes();
      if (bytes.length > 64 * 1024) {
        _showError('Theme file is larger than 64 KB');
        return;
      }
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        _showError('Theme file must hold one JSON object');
        return;
      }
      final imported = ThemeSpec.fromJson(decoded);
      var id = imported.id;
      var suffix = 1;
      while (controller.themes.any((theme) => theme.id == id)) {
        id = suffix == 1
            ? '${imported.id}-copy'
            : '${imported.id}-copy-$suffix';
        suffix++;
        if (suffix > 50) {
          break;
        }
      }
      await controller.saveTheme(
        imported.copyWith(id: id, name: '${imported.name} (imported)'),
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Theme ${imported.name} added')));
    } on PlatformException catch (error) {
      _showError('File picker failed: ${error.message}');
    } on FormatException catch (error) {
      _showError(error.message);
    } catch (error) {
      _showError('Theme import failed: $error');
    }
  }

  Future<void> _copyTheme(AppController controller) async {
    final theme = controller.theme;
    if (theme == null) {
      return;
    }
    final code = ShareCode.encode(theme.toJson());
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Theme code copied')));
  }

  Future<void> _importTheme(AppController controller) async {
    try {
      final decoded = ShareCode.decode(_importCode.text);
      final imported = ThemeSpec.fromJson(decoded);
      final copy = ThemeSpec(
        id: '${imported.id}-copy',
        name: '${imported.name} (copy)',
        background: imported.background,
        surface: imported.surface,
        surfaceAlt: imported.surfaceAlt,
        text: imported.text,
        textDim: imported.textDim,
        accent: imported.accent,
        accentAlt: imported.accentAlt,
        warning: imported.warning,
        danger: imported.danger,
        grid: imported.grid,
        radius: imported.radius,
        titleSize: imported.titleSize,
        valueSize: imported.valueSize,
        letterSpacing: imported.letterSpacing,
        glow: imported.glow,
        tileOverrides: imported.tileOverrides,
      );
      await controller.saveTheme(copy);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Theme added')));
    } on ShareCodeException catch (error) {
      _showError(error.message);
    } on FormatException catch (error) {
      _showError(error.message);
    }
  }

  void _showError(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _Section extends StatelessWidget {
  // FB Changed (20261215): a section can name a help topic. The old single
  // argument constructor is kept, commented, for history.
  // const _Section(this.title);
  const _Section(this.title, {this.help});

  final String title;
  // FB Changed (20261215): the help topic for this section. Null shows no i.
  final String? help;

  @override
  Widget build(BuildContext context) {
    // FB Changed (20261215): the heading row holds the text and, when a topic
    // is set, the info button that opens its help window. The old heading is
    // kept, commented, for history.
    /*
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
    */
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          if (help != null) ...<Widget>[
            const SizedBox(width: 2),
            HelpButton(topic: help!),
          ],
        ],
      ),
    );
  }
}
