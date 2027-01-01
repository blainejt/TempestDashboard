// Tempest Dashboard
// FB Changed (20261215): created this file. It holds the app name and the app
// version in one place. The window caption and the top bar show them, and a
// later update check compares appVersion with the newest version it finds.
// Keep appVersion and appBuild equal to the version in pubspec.yaml; a test
// checks that they match.
// FB Changed (20261216): the version is 0.0.1 now, the window caption shows
// only the app name, and the top bar adds the release stage from the version.
// FB Changed (20261217): the version is 0.0.2 now.
// FB Changed (20261217): the version is 0.0.3 now.
// FB Changed (20261218): the version is 0.0.4 now.
// FB Changed (20261220): the version is 0.0.5 now.
// FB Changed (20261221): the version is 0.0.6 now. The release date constant
// was added for the About dialog.
// FB Changed (20261221): the version is 0.0.7 now. The release date stays
// 2026-12-21; the updater window and script-free update arrived in this
// version.
// FB Changed (20261221): the version is 0.0.8 now. The release date stays
// 2026-12-21; the Settings scroll bar fix arrived in this version.
// FB Changed (20261221): the version is 0.0.9 now. The release date stays
// 2026-12-21; the Help and Update scroll bar fixes and the ISS tile tap
// removal arrived in this version.
// FB Changed (20261221): the version is 0.0.10 now. The release date stays
// 2026-12-21; the CRLF layout hash fix arrived in this version.
// FB Changed (20261222): the version is 0.5.0 now. The release date is
// 2026-12-22; the app moves to the Beta stage. This version adds the report
// window, the ISS spotting tile, radar county lines, the title clock changes
// and the pressure gauge fill.
// FB Changed (20261222): the version is 0.5.1 now. The release date stays
// 2026-12-22; this version adds the weather alert ticker, the alert dialogs,
// the footer data status icon and the closable ticker with a footer alert
// button.
// FB Changed (20261222): the version is 0.6.0 now. The release date stays
// 2026-12-22; this version adds the latitude and longitude location setting
// for stationless use, hides the setup banner when a location is saved, and
// shows the station tile messages when no Tempest station is set.
// FB Changed (20261222): the version is 0.6.1 now. The release date stays
// 2026-12-22; this version adds help on how to get the latitude and longitude
// from Google Maps or Bing Maps.
// FB Changed (20261223): the version is 0.6.2 now. The release date is
// 2026-12-23; this version fixes live wind, rain and lightning tiles and adds
// release automation for GitHub Pages.
// FB Changed (20261223): the version is 0.6.3 now. The release date stays
// 2026-12-23; this version makes the Rain tile measured total use the REST
// forecast current value and not the WebSocket daily rain value.
// FB Changed (20261224): the version is 0.6.4 now. The release date is
// 2026-12-24; this version adds the NASA Spot the Station ISS pass rule, the
// estimated V magnitude and labels for each pass, a lighter night shade on
// the maps, and half-step tile sizes in the layout editor.
// FB Changed (20261224): the version is 0.6.5 now. The release date stays
// 2026-12-24; this version makes the night shade dark again so day and night
// are easy to tell apart, and keeps the updater window on screen for at least
// 3 seconds so it can be seen on Windows.
// FB Changed (20261224): the version is 0.6.6 now. The release date stays
// 2026-12-24; this version makes the updater put the old files back when the
// new version starts but then stops or does not confirm its first screen.
// FB Changed (20261224): the version is 0.6.7 now. The release date stays
// 2026-12-24; this version adds the ISS pass list on the tile with a count
// button and a view switch, the map caption, the wind compass that fills
// the tile, and a readable one column ISS tile.
// FB Changed (20261225): the version is 0.7.0 now. The release date is
// 2026-12-25; this version adds the Santa tracker tile and the ISS map fill
// and Text size fixes.
// FB Changed (20261225): the version is 0.7.1 now. The release date stays
// 2026-12-25; this version makes the Santa map fill the tile and adds the
// clock times to the Santa location.
// FB Changed (20261225): the version is 0.7.2 now. The release date stays
// 2026-12-25; this version adds the What's new dialog and gear menu, the
// separate installer window, the GitHub Pages sync on every main change and
// the Santa location arrival time.
// FB Changed (20261225): the version is 0.7.3 now. The release date stays
// 2026-12-25; this version makes the dashboard wait for the installer window
// to show its first screen before it closes, brings the installer window to
// the front after its first frame, writes each installer step to the app log
// and names the SHA-256 check in the installer window.
// FB Changed (20261225): the version is 0.7.4 now. The release date stays
// 2026-12-25; this version adds the real NASA Moon picture, the southern
// hemisphere Moon view, the shared globe map for the Sun, ISS and Santa tiles
// with country borders, and the shared map data cache.
// FB Changed (20261226): the version is 0.8.0 with build 26 now. The release
// date is 2026-12-26; this version adds several Tempest station accounts,
// per-tile stations and locations, saved locations, the alert ticker for
// Alerts tiles, and the one-time migration of old layouts.
// FB Changed (20261227): the version is 0.8.1 with build 27 now. The release
// date is 2026-12-27; this version shows live Air quality readings, adds the
// layout editor preview and the station location fill, and makes the editor
// tile rows match the preview tile border, fill tint and corner radius.
// FB Changed (20261227): the version is 0.8.2 with build 28 now. The release
// date stays 2026-12-27; this version changes the top bar menu button to a
// three-line hamburger menu icon and refreshes the docs screenshots.
// FB Changed (20261228): the version is 0.8.3 with build 29 now. The release
// date is 2026-12-28; this version adds NWS alert overlays and an alert count
// badge to the local radar tile, the footer Data status dialog with error
// causes, and socket error reporting and recovery fixes.
// FB Changed (20261229): the version is 0.8.4 with build 30 now. The release
// date is 2026-12-29; this version adds the Open-Meteo forecast tile, full
// details for every local radar box alert with a capped request queue, live
// WebSocket lines in the Data status row, resumable update downloads, and
// still sky icons on clear and dry looks.
// FB Changed (20261229): the version is 0.8.5 with build 31 now. The release
// date stays 2026-12-29; this version adds the installer Cancel button with
// prompt stop and restart for slow or stalled downloads, automatic reopen of
// the old dashboard after a failed or cancelled update, and clear Try again
// and Exit choices when the old app cannot start.
// FB Changed (20261230): the version is 0.8.6 with build 32 now. The release
// date is 2026-12-30; this version adds the radar view and set point alert
// counts, the radar alert list scope, distance and Show on map actions, the
// alert outline patterns, Data status retry and status copy actions, the
// top bar menu update check, and quieter repeated socket log lines.
// FB Changed (20261230): the version is 0.8.7 with build 33 now. The release
// date stays 2026-12-30; this version shows local radar alert areas as
// outlines only, moves the alert legend beside the frame and update times and
// keeps it visible with no active alerts, and closes Data status retry
// progress when a live socket retry starts, fails or has no work to start.

import 'dart:math' as math;

// FB Changed (20261215): the app is called Tempest Dashboard now. The old name
// is kept, commented, for history.
// const String appName = 'Tempest Console';
const String appName = 'Tempest Dashboard';

// FB Changed (20261215): the first version number of the app.
// FB Changed (20261216): the version is 0.0.1 now. The old line is kept,
// commented, for history.
// FB Changed (20261217): the version is 0.0.2 now. The old lines are kept,
// commented, for history.
// FB Changed (20261217): the version is 0.0.3 now. The old lines are kept,
// commented, for history.
// FB Changed (20261218): the version is 0.0.4 now. The old lines are kept,
// commented, for history.
// FB Changed (20261220): the version is 0.0.5 now. The old lines are kept,
// commented, for history.
// FB Changed (20261221): the version is 0.0.6 now. The old lines are kept,
// commented, for history.
// FB Changed (20261221): the version is 0.0.7 now. The old lines are kept,
// commented, for history.
// FB Changed (20261221): the version is 0.0.8 now. The old lines are kept,
// commented, for history.
// FB Changed (20261221): the version is 0.0.9 now. The old lines are kept,
// commented, for history.
// FB Changed (20261221): the version is 0.0.10 now. The old line is kept,
// commented, for history.
// FB Changed (20261222): the version is 0.5.0 now. The old line is kept,
// commented, for history.
// const String appVersion = '1.0.0';
// const String appVersion = '0.0.1';
// const String appVersion = '0.0.2';
// const String appVersion = '0.0.3';
// const String appVersion = '0.0.4';
// const String appVersion = '0.0.5';
// const String appVersion = '0.0.6';
// const String appVersion = '0.0.7';
// const String appVersion = '0.0.8';
// const String appVersion = '0.0.9';
// const String appVersion = '0.0.10';
// FB Changed (20261222): the version is 0.5.1 with build 12 now. The old line is kept, commented, for history.
// const String appVersion = '0.5.0';
// FB Changed (20261222): the version is 0.6.0 with build 13 now. The old line is kept, commented, for history.
// const String appVersion = '0.5.1';
// FB Changed (20261222): the version is 0.6.1 with build 14 now. The old line is kept, commented, for history.
// const String appVersion = '0.6.0';
// FB Changed (20261223): the version is 0.6.2 with build 15 now. The old line is kept, commented, for history.
// const String appVersion = '0.6.1';
// FB Changed (20261223): the version is 0.6.3 with build 16 now. The old line is kept, commented, for history.
// const String appVersion = '0.6.2';
// FB Changed (20261224): the version is 0.6.4 with build 17 now. The old line is kept, commented, for history.
// const String appVersion = '0.6.3';
// FB Changed (20261224): the version is 0.6.5 with build 18 now. The old line is kept, commented, for history.
// const String appVersion = '0.6.4';
// FB Changed (20261224): the version is 0.6.6 with build 19 now. The old line is kept, commented, for history.
// const String appVersion = '0.6.5';
// FB Changed (20261224): the version is 0.6.7 with build 20 now. The old line is kept, commented, for history.
// const String appVersion = '0.6.6';
// FB Changed (20261225): the version is 0.7.0 with build 21 now. The old line is kept, commented, for history.
// const String appVersion = '0.6.7';
// FB Changed (20261225): the version is 0.7.1 with build 22 now. The old line is kept, commented, for history.
// const String appVersion = '0.7.0';
// FB Changed (20261225): the version is 0.7.2 with build 23 now. The old line is kept, commented, for history.
// const String appVersion = '0.7.1';
// FB Changed (20261225): the version is 0.7.3 with build 24 now. The old line is kept, commented, for history.
// const String appVersion = '0.7.2';
// FB Changed (20261225): the version is 0.7.4 now. The old line is kept, commented, for history.
// const String appVersion = '0.7.3';
// FB Changed (20261226): the version is 0.8.0 now. The old line is kept, commented, for history.
// const String appVersion = '0.7.4';
// FB Changed (20261227): the version is 0.8.1 now. The old line is kept, commented, for history.
// const String appVersion = '0.8.0';
// FB Changed (20261227): the version is 0.8.2 now. The old line is kept, commented, for history.
// const String appVersion = '0.8.1';
// FB Changed (20261228): the version is 0.8.3 now. The old line is kept, commented, for history.
// const String appVersion = '0.8.2';
// FB Changed (20261229): the version is 0.8.4 now. The old line is kept, commented, for history.
// const String appVersion = '0.8.3';
// FB Changed (20261229): the version is 0.8.5 now. The old line is kept, commented, for history.
// const String appVersion = '0.8.4';
// FB Changed (20261230): the version is 0.8.6 now. The old line is kept, commented, for history.
// const String appVersion = '0.8.5';
// FB Changed (20261230): the version is 0.8.7 now. The old line is kept, commented, for history.
// const String appVersion = '0.8.6';
// FB Changed (20261231): the version is 0.8.8 now. The old line is kept, commented, for history.
// const String appVersion = '0.8.7';
// FB Changed (20261231): the version is 0.8.9 now. The old line is kept, commented, for history.
// const String appVersion = '0.8.8';
// FB Changed (20270101): the version is 0.8.10 now. The old line is kept, commented, for history.
// const String appVersion = '0.8.9';
const String appVersion = '0.8.10';

// FB Changed (20261221): the public release date of this version, as an ISO
// date. The About dialog shows it. Update it with appVersion on every release.
// FB Changed (20261222): the release date is the 0.5.0 release date now. The
// old line is kept, commented, for history.
// const String appReleaseDate = '2026-12-21';
// FB Changed (20261222): 0.5.1 is released on the same day as 0.5.0, so the
// release date stays 2026-12-22.
// FB Changed (20261222): 0.6.0 is released on the same day as 0.5.1, so the
// release date stays 2026-12-22.
// FB Changed (20261222): 0.6.1 is released on the same day as 0.6.0, so the
// release date stays 2026-12-22.
// FB Changed (20261223): 0.6.2 is released on 2026-12-23 now. The old line is kept, commented, for history.
// const String appReleaseDate = '2026-12-22';
// FB Changed (20261223): 0.6.3 is released on the same day as 0.6.2, so the release date stays 2026-12-23.
// FB Changed (20261224): 0.6.4 is released on 2026-12-24 now. The old line is kept, commented, for history.
// const String appReleaseDate = '2026-12-23';
// FB Changed (20261224): 0.6.5 is released on the same day as 0.6.4, so the release date stays 2026-12-24.
// FB Changed (20261224): 0.6.6 is released on the same day as 0.6.5, so the release date stays 2026-12-24.
// FB Changed (20261224): 0.6.7 is released on the same day as 0.6.6, so the release date stays 2026-12-24.
// FB Changed (20261225): 0.7.0 is released on 2026-12-25, so the release date is 2026-12-25. The old line is kept, commented, for history.
// const String appReleaseDate = '2026-12-24';
// FB Changed (20261225): 0.7.1 is released on the same day as 0.7.0, so the release date stays 2026-12-25.
// FB Changed (20261225): 0.7.2 is released on the same day as 0.7.1, so the release date stays 2026-12-25.
// FB Changed (20261225): 0.7.3 is released on the same day as 0.7.2, so the release date stays 2026-12-25.
// FB Changed (20261225): 0.7.4 is released on the same day as 0.7.3, so the release date stays 2026-12-25.
// FB Changed (20261226): 0.8.0 is released on 2026-12-26, so the release date is 2026-12-26. The old line is kept, commented, for history.
// const String appReleaseDate = '2026-12-25';
// FB Changed (20261227): 0.8.1 is released on 2026-12-27, so the release date is 2026-12-27. The old line is kept, commented, for history.
// const String appReleaseDate = '2026-12-26';
// FB Changed (20261227): 0.8.2 is released on the same day as 0.8.1, so the release date stays 2026-12-27.
// FB Changed (20261228): 0.8.3 is released on 2026-12-28, so the release date is 2026-12-28. The old line is kept, commented, for history.
// const String appReleaseDate = '2026-12-27';
// FB Changed (20261229): 0.8.4 is released on 2026-12-29, so the release date is 2026-12-29. The old line is kept, commented, for history.
// const String appReleaseDate = '2026-12-28';
// FB Changed (20261229): 0.8.5 is released on the same day as 0.8.4, so the release date stays 2026-12-29.
// const String appReleaseDate = '2026-12-29';
// FB Changed (20261230): 0.8.6 is released on 2026-12-30. The old line is kept, commented, for history.
// const String appReleaseDate = '2026-12-29';
// FB Changed (20261230): 0.8.7 is released on the same day as 0.8.6, so the release date stays 2026-12-30.
// FB Changed (20261231): 0.8.8 is released on 2026-12-31 now. The old line is kept, commented, for history.
// const String appReleaseDate = '2026-12-30';
// FB Changed (20261231): 0.8.9 is released on the same day as 0.8.8, so the release date stays 2026-12-31.
// FB Changed (20270101): 0.8.10 is released on 2027-01-01 now. The old line is kept, commented, for history.
// const String appReleaseDate = '2026-12-31';
const String appReleaseDate = '2027-01-01';

// FB Changed (20261217): the build number is 2 now. The old line is kept,
// commented, for history.
// FB Changed (20261217): the build number is 3 now. The old line is kept,
// commented, for history.
// FB Changed (20261218): the build number is 4 now. The old line is kept,
// commented, for history.
// FB Changed (20261220): the build number is 5 now. The old line is kept,
// commented, for history.
// FB Changed (20261221): the build number is 6 now. The old line is kept,
// commented, for history.
// FB Changed (20261221): the build number is 7 now. The old line is kept,
// commented, for history.
// FB Changed (20261221): the build number is 8 now. The old line is kept,
// commented, for history.
// FB Changed (20261221): the build number is 9 now. The old line is kept,
// commented, for history.
// FB Changed (20261221): the build number is 10 now. The old line is kept,
// commented, for history.
// FB Changed (20261222): the build number is 11 now. The old line is kept,
// commented, for history.
/// FB Changed (20261215): the build number, the part after "+" in pubspec.yaml.
// const String appBuild = '1';
// const String appBuild = '2';
// const String appBuild = '3';
// const String appBuild = '4';
// const String appBuild = '5';
// const String appBuild = '6';
// const String appBuild = '7';
// const String appBuild = '8';
// const String appBuild = '9';
// const String appBuild = '10';
// FB Changed (20261222): the version is 0.5.1 with build 12 now. The old line is kept, commented, for history.
// const String appBuild = '11';
// FB Changed (20261222): the version is 0.6.0 with build 13 now. The old line is kept, commented, for history.
// const String appBuild = '12';
// FB Changed (20261222): the version is 0.6.1 with build 14 now. The old line is kept, commented, for history.
// const String appBuild = '13';
// FB Changed (20261223): the version is 0.6.2 with build 15 now. The old line is kept, commented, for history.
// const String appBuild = '14';
// FB Changed (20261223): the version is 0.6.3 with build 16 now. The old line is kept, commented, for history.
// const String appBuild = '15';
// FB Changed (20261224): the version is 0.6.4 with build 17 now. The old line is kept, commented, for history.
// const String appBuild = '16';
// FB Changed (20261224): the version is 0.6.5 with build 18 now. The old line is kept, commented, for history.
// const String appBuild = '17';
// FB Changed (20261224): the version is 0.6.6 with build 19 now. The old line is kept, commented, for history.
// const String appBuild = '18';
// FB Changed (20261224): the version is 0.6.7 with build 20 now. The old line is kept, commented, for history.
// const String appBuild = '19';
// FB Changed (20261225): the version is 0.7.0 with build 21 now. The old line is kept, commented, for history.
// const String appBuild = '20';
// FB Changed (20261225): the version is 0.7.1 with build 22 now. The old line is kept, commented, for history.
// const String appBuild = '21';
// FB Changed (20261225): the version is 0.7.2 with build 23 now. The old line is kept, commented, for history.
// const String appBuild = '22';
// FB Changed (20261225): the version is 0.7.3 with build 24 now. The old line is kept, commented, for history.
// const String appBuild = '23';
// FB Changed (20261225): the version is 0.7.4 with build 25 now. The old line is kept, commented, for history.
// const String appBuild = '24';
// FB Changed (20261226): the version is 0.8.0 with build 26 now. The old line is kept, commented, for history.
// const String appBuild = '25';
// FB Changed (20261227): the version is 0.8.1 with build 27 now. The old line is kept, commented, for history.
// const String appBuild = '26';
// FB Changed (20261227): the version is 0.8.2 with build 28 now. The old line is kept, commented, for history.
// const String appBuild = '27';
// FB Changed (20261228): the version is 0.8.3 with build 29 now. The old line is kept, commented, for history.
// const String appBuild = '28';
// FB Changed (20261229): the version is 0.8.4 with build 30 now. The old line is kept, commented, for history.
// const String appBuild = '29';
// FB Changed (20261229): the version is 0.8.5 with build 31 now. The old line is kept, commented, for history.
// const String appBuild = '30';
// FB Changed (20261230): the version is 0.8.6 with build 32 now. The old line is kept, commented, for history.
// const String appBuild = '31';
// FB Changed (20261230): the version is 0.8.7 with build 33 now. The old line is kept, commented, for history.
// const String appBuild = '32';
// FB Changed (20261231): the build is 34 now. The old line is kept, commented, for history.
// const String appBuild = '33';
// FB Changed (20261231): the build is 35 now. The old line is kept, commented, for history.
// const String appBuild = '34';
// FB Changed (20270101): the build is 36 now. The old line is kept, commented, for history.
// const String appBuild = '35';
const String appBuild = '36';

/// FB Changed (20261215): the version in short form, for example "v1.0.0".
const String appVersionLabel = 'v$appVersion';

/// FB Changed (20261215): the window caption text: the app name and version.
/// FB Changed (20261216): the window caption shows only the app name now. The
/// old line is kept, commented, for history.
// const String appCaption = '$appName $appVersionLabel';
const String appCaption = appName;

/// FB Changed (20261215): reads the whole number parts of a version string.
/// A leading "v" and a "+build" part are allowed. Returns null for a bad
/// value, so a wrong answer from a server never looks like a newer version.
List<int>? _versionParts(String value) {
  final clean = value.trim().replaceFirst(RegExp('^[vV]'), '').split('+').first;
  final parts = clean.split('.');
  if (parts.isEmpty || parts.length > 4) {
    return null;
  }
  final result = <int>[];
  for (final part in parts) {
    final number = int.tryParse(part.trim());
    if (number == null || number < 0) {
      return null;
    }
    result.add(number);
  }
  return result;
}

// FB Changed (20261222): the old doc lines said Beta below 0.5.0 and Alpha
// from 0.5.0 up. That order was wrong, so the lines are kept, commented, for
// history.
// /// FB Changed (20261216): the release stage for a version. A version below
// /// 1.0.0 shows "Beta" below 0.5.0, and "Alpha" from 0.5.0 up. A version from
// /// 1.0.0 up, or a bad value, has no stage label.
/// FB Changed (20261216): the stage order is fixed now: "Alpha" below 0.5.0,
/// "Beta" from 0.5.0 up below 1.0.0, and no label from 1.0.0 up.
String versionStage(String version) {
  final parts = _versionParts(version);
  if (parts == null) {
    return '';
  }
  final major = parts[0];
  final minor = parts.length > 1 ? parts[1] : 0;
  if (major >= 1) {
    return '';
  }
  // FB Changed (20261216): below 0.5.0 the stage is "Alpha" and from 0.5.0 up
  // it is "Beta". The old lines are kept, commented, for history.
  // if (minor < 5) {
  //   return 'Beta';
  // }
  // return 'Alpha';
  if (minor < 5) {
    return 'Alpha';
  }
  return 'Beta';
}

// FB Changed (20261216): the examples below are "Alpha" for 0.0.1 now. The
// old doc lines are kept, commented, for history.
// /// FB Changed (20261216): the release stage of the app version, for example
// /// "Beta" for 0.0.1. It is empty from version 1.0.0 up.
/// FB Changed (20261216): the release stage of the app version, for example
/// "Alpha" for 0.0.1. It is empty from version 1.0.0 up.
final String appStage = versionStage(appVersion);

// FB Changed (20261216): the example below is "v0.0.1 Alpha" now. The old doc
// lines are kept, commented, for history.
// /// FB Changed (20261216): the version text for the top bar, with the release
// /// stage when there is one, for example "v0.0.1 Beta".
/// FB Changed (20261216): the version text for the top bar, with the release
/// stage when there is one, for example "v0.0.1 Alpha".
final String appVersionWithStage =
    appStage.isEmpty ? appVersionLabel : '$appVersionLabel $appStage';

/// FB Changed (20261216): the hover text for the version in the top bar: the
/// app name, the version and the release stage.
final String appVersionTooltip = '$appName $appVersionWithStage';

// FB Changed (20261217): the commit the app was built from. Release builds get
// the full commit id from the release workflow with
// --dart-define=APP_COMMIT=<commit id>. A local build without the define has
// an empty value.
const String appCommit = String.fromEnvironment(
  'APP_COMMIT',
  defaultValue: '',
);

// FB Changed (20261217): the commit text shown in Settings and on the license
// page. It is the full commit id, or "unknown" when the build has no commit
// id.
final String appCommitLabel = appCommit.isEmpty ? 'unknown' : appCommit;

// FB Changed (20261217): the license line of the app, shown on the license
// page.
const String appLicenseLine =
    'Licensed under the GNU General Public License v3.0.';

// FB Changed (20261217): the license page text: the license line and the
// build commit id, so the app can be tracked back to its source commit.
final String appLicenseLegalese = '$appLicenseLine\nCommit: $appCommitLabel';

/// FB Changed (20261215): true when [other] is a newer version than [current].
/// A missing part counts as zero, so 1.0 and 1.0.0 are the same version. A
/// bad value counts as not newer. An update check uses this to know when to
/// get an update.
bool isNewerVersion(String other, {String current = appVersion}) {
  final next = _versionParts(other);
  final mine = _versionParts(current);
  if (next == null || mine == null) {
    return false;
  }
  final length = math.max(next.length, mine.length);
  for (var i = 0; i < length; i++) {
    final a = i < next.length ? next[i] : 0;
    final b = i < mine.length ? mine[i] : 0;
    if (a != b) {
      return a > b;
    }
  }
  return false;
}
