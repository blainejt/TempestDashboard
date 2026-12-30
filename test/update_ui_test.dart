// Tempest Dashboard
// FB Changed (20261225): the app version is 0.7.2 now, so the demo update values in this file are 0.7.3 to stay newer than the app. The expected "You have" text is v0.7.2 Beta now. Old values stay in the history comments.
// FB Changed (20261225): the app version is 0.7.3 now, so the demo update values in this file are 0.7.4 to stay newer than the app. The expected "You have" text is v0.7.3 Beta now. Old values stay in the history comments.
// FB Changed (20261217): added widget tests for the update notice. They cover
// the orange dot and update dialog on the dashboard, the release page button
// and its error line, and the Updates section in Settings with its status
// lines and Check for updates button. No real network or browser is used.
// FB Changed (20261217): the app version is 0.0.2 now, so the demo update in
// these tests is 0.0.3. The old lines are kept, commented, for history.
// FB Changed (20261217): the app version is 0.0.3 now, so the demo update in
// these tests is 0.0.4. The old lines are kept, commented, for history.
// FB Changed (20261220): the app version is 0.0.5 now, so the demo update in
// these tests is 0.0.6. The old lines are kept, commented, for history.
// FB Changed (20261221): the app version is 0.0.6 now, so the demo update in
// these tests is 0.0.7. The old lines are kept, commented, for history.
// FB Changed (20261221): the app version is 0.0.7 now, so the demo update in
// these tests is 0.0.8. The old lines are kept, commented, for history.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// FB Changed (20261217): the package name is tempest_dashboard now.
import 'package:tempest_dashboard/core/app_info.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/update/update_cache.dart';
import 'package:tempest_dashboard/data/update/update_client.dart';
// FB Changed (20261220): the fake installer lets the timer test use the real
// startUpdateCheck path without real file work.
import 'package:tempest_dashboard/data/update/update_installer.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// FB Changed (20261220): the footer button test wraps the dashboard in the
// scroll area scope, like the real app does.
import 'package:tempest_dashboard/ui/scroll_area.dart';
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';
import 'package:tempest_dashboard/ui/shell/dashboard.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';
import 'package:tempest_dashboard/ui/update/update_dialog.dart';
// FB Changed (20261228): import the shared next patch helper, so the demo
// update and its labels follow the running app version after a release bump.
import 'version_test_support.dart';

const String _hex =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

// FB Changed (20261228): the demo update uses the next patch version after
// the running app, so a release bump does not need edits in this file.
final String _nextVersion = nextPatchVersion();
// FB Changed (20261228): derive the label from the next version with the
// shared stage label helper, so the next version is computed once. The old
// line is kept, commented, for history.
// final String _nextLabel = nextVersionLabel();
final String _nextLabel = versionStageLabel(_nextVersion);
// FB Changed (20261217): the demo update is 0.0.3 now. The old lines are kept,
// commented, for history.
// FB Changed (20261217): the app version is 0.0.3 now, so the demo update is
// 0.0.4. The old lines are kept, commented, for history.
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.2-alpha';
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.3-alpha';
// FB Changed (20261218): the app version is 0.0.4 now, so the demo update is
// 0.0.5. The old line is kept, commented, for history.
// FB Changed (20261220): the demo update is 0.0.6 now. The old lines are
// kept, commented, for history.
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.4-alpha';
// FB Changed (20261221): the demo update is 0.0.7 now. The old line is kept,
// commented, for history.
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.5-alpha';
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.6-alpha';
// FB Changed (20261221): the demo update is 0.0.8 now. The old line is kept,
// commented, for history.
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.7-alpha';
// FB Changed (20261221): the app version is 0.0.8 now, so the demo update is
// 0.0.9 to stay newer than the app. The old line is kept, commented, for
// history.
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.8-alpha';
// FB Changed (20261221): the app version is 0.0.9 now, so the demo update is
// 0.0.10 to stay newer than the app. The old line is kept, commented, for
// history.
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.9-alpha';
// FB Changed (20261221): the app version is 0.0.10 now, so the demo update is
// 0.0.11 to stay newer than the app. The old lines are kept, commented, for
// history.
// const String _pageUrl =
//     'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.10-alpha';
// FB Changed (20261228): the release page URL now uses the next patch
// version from the shared helper, so it is final and not const. The old
// line is kept, commented, for history.
// const String _pageUrl =
final String _pageUrl =
    // FB Changed (20261222): the app version is 0.5.0 now, so the demo update
    // is 0.5.1 Beta to stay newer than the app. The old line is kept,
    // commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.11-alpha';
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.5.1-beta';
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.5.2-beta';
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.1-beta';
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.2-beta';
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.3-beta';
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.4-beta';
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.5-beta';
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.7-beta';
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.7.3-beta';
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.7.4-beta';
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.7.5-beta';
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.8.1-beta';
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.8.2-beta';
    // FB Changed (20261228): build the release page URL from the shared next
    // patch helper. The old line is kept, commented, for history.
    // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.8.3-beta';
    'https://github.com/blainejt/TempestDashboard/releases/tag/v$_nextVersion-beta';

UpdateInfo _demoUpdate({
  String notes = "What's new\n\n• Update check added.",
  // FB Changed (20261228): the page default now comes from the next patch
  // URL, so it is filled inside the function and the parameter can be null.
  // The old line is kept, commented, for history.
  // String page = _pageUrl,
  String? page,
}) {
  return UpdateInfo(
    // FB Changed (20261217): the demo update is 0.0.3 now. The old lines are
    // kept, commented, for history.
    // FB Changed (20261217): the app version is 0.0.3 now, so the demo update
    // is 0.0.4. The old lines are kept, commented, for history.
    // tag: 'v0.0.2-alpha',
    // tag: 'v0.0.3-alpha',
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261220): the demo update is 0.0.6 now. The old lines are
    // kept, commented, for history.
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // tag: 'v0.0.4-alpha',
    // tag: 'v0.0.5-alpha',
    // tag: 'v0.0.6-alpha',
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // tag: 'v0.0.7-alpha',
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // tag: 'v0.0.8-alpha',
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // tag: 'v0.0.9-alpha',
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // tag: 'v0.0.10-alpha',
    // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old line is
    // kept, commented, for history.
    // tag: 'v0.0.11-alpha',
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // tag: 'v0.5.1-beta',
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // tag: 'v0.5.2-beta',
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // tag: 'v0.6.1-beta',
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // tag: 'v0.6.2-beta',
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // tag: 'v0.6.3-beta',
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // tag: 'v0.6.4-beta',
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // tag: 'v0.6.5-beta',
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // tag: 'v0.6.7-beta',
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // tag: 'v0.7.3-beta',
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // tag: 'v0.7.4-beta',
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // tag: 'v0.7.5-beta',
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // tag: 'v0.8.1-beta',
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // tag: 'v0.8.2-beta',
    // FB Changed (20261228): use the shared next patch helper for the demo tag.
    // The old line is kept, commented, for history.
    // tag: 'v0.8.3-beta',
    tag: 'v$_nextVersion-beta',
    // version: '0.0.2',
    // version: '0.0.3',
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // version: '0.0.4',
    // version: '0.0.5',
    // version: '0.0.6',
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // version: '0.0.7',
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // version: '0.0.8',
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // version: '0.0.9',
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // version: '0.0.10',
    // FB Changed (20261222): the demo update is 0.5.1 now. The old line is
    // kept, commented, for history.
    // version: '0.0.11',
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // version: '0.5.1',
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // version: '0.5.2',
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // version: '0.6.1',
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // version: '0.6.2',
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // version: '0.6.3',
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // version: '0.6.4',
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // version: '0.6.5',
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // version: '0.6.7',
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // version: '0.7.3',
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // version: '0.7.4',
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // version: '0.7.5',
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // version: '0.8.1',
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // version: '0.8.2',
    // FB Changed (20261228): use the shared next patch helper for the demo
    // version. The old line is kept, commented, for history.
    // version: '0.8.3',
    version: _nextVersion,
    notes: notes,
    // FB Changed (20261228): use the passed page or the next patch release
    // page URL. The old line is kept, commented, for history.
    // releasePageUrl: page,
    releasePageUrl: page ?? _pageUrl,
    // FB Changed (20261228): the asset fields now use the next patch helper,
    // so the asset is not const. The old line is kept, commented, for history.
    // asset: const UpdateAsset(
    asset: UpdateAsset(
      // name: 'tempest-dashboard-0.0.2-windows-x64.zip',
      // name: 'tempest-dashboard-0.0.3-windows-x64.zip',
      // FB Changed (20261220): the demo update is 0.0.6 now. The old lines are
      // kept, commented, for history.
      // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
      // kept, commented, for history.
      // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
      // kept, commented, for history.
      // name: 'tempest-dashboard-0.0.4-windows-x64.zip',
      // name: 'tempest-dashboard-0.0.5-windows-x64.zip',
      // name: 'tempest-dashboard-0.0.6-windows-x64.zip',
      // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
      // kept, commented, for history.
      // name: 'tempest-dashboard-0.0.7-windows-x64.zip',
      // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
      // kept, commented, for history.
      // name: 'tempest-dashboard-0.0.8-windows-x64.zip',
      // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
      // kept, commented, for history.
      // name: 'tempest-dashboard-0.0.9-windows-x64.zip',
      // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
      // kept, commented, for history.
      // name: 'tempest-dashboard-0.0.10-windows-x64.zip',
      // FB Changed (20261222): the demo update is 0.5.1 now. The old line is
      // kept, commented, for history.
      // name: 'tempest-dashboard-0.0.11-windows-x64.zip',
      // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.5.1-windows-x64.zip',
      // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.5.2-windows-x64.zip',
      // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.6.1-windows-x64.zip',
      // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.6.2-windows-x64.zip',
      // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.6.3-windows-x64.zip',
      // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.6.4-windows-x64.zip',
      // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.6.5-windows-x64.zip',
      // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
      // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.6.7-windows-x64.zip',
      // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.7.3-windows-x64.zip',
      // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.7.4-windows-x64.zip',
      // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.7.5-windows-x64.zip',
      // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.8.1-windows-x64.zip',
      // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.8.2-windows-x64.zip',
      // FB Changed (20261228): build the asset name from the shared next patch
      // helper. The old line is kept, commented, for history.
      // name: 'tempest-dashboard-0.8.3-windows-x64.zip',
      name: 'tempest-dashboard-$_nextVersion-windows-x64.zip',
      downloadUrl:
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.2-alpha/tempest-dashboard-0.0.2-windows-x64.zip',
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.3-alpha/tempest-dashboard-0.0.3-windows-x64.zip',
          // FB Changed (20261218): the demo update is 0.0.5 now. The old line
          // is kept, commented, for history.
          // FB Changed (20261221): the demo update is 0.0.7 now. The old line
          // is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.4-alpha/tempest-dashboard-0.0.4-windows-x64.zip',
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.5-alpha/tempest-dashboard-0.0.5-windows-x64.zip',
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.6-alpha/tempest-dashboard-0.0.6-windows-x64.zip',
          // FB Changed (20261221): the demo update is 0.0.8 now. The old line
          // is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.7-alpha/tempest-dashboard-0.0.7-windows-x64.zip',
          // FB Changed (20261221): the demo update is 0.0.9 now. The old line
          // is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.8-alpha/tempest-dashboard-0.0.8-windows-x64.zip',
          // FB Changed (20261221): the demo update is 0.0.10 now. The old line
          // is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.9-alpha/tempest-dashboard-0.0.9-windows-x64.zip',
          // FB Changed (20261221): the demo update is 0.0.11 now. The old line
          // is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.10-alpha/tempest-dashboard-0.0.10-windows-x64.zip',
          // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old
          // line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.11-alpha/tempest-dashboard-0.0.11-windows-x64.zip',
          // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.5.1-beta/tempest-dashboard-0.5.1-windows-x64.zip',
          // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.5.2-beta/tempest-dashboard-0.5.2-windows-x64.zip',
          // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.1-beta/tempest-dashboard-0.6.1-windows-x64.zip',
          // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.2-beta/tempest-dashboard-0.6.2-windows-x64.zip',
          // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.3-beta/tempest-dashboard-0.6.3-windows-x64.zip',
          // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.4-beta/tempest-dashboard-0.6.4-windows-x64.zip',
          // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.5-beta/tempest-dashboard-0.6.5-windows-x64.zip',
          // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
          // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.7-beta/tempest-dashboard-0.6.7-windows-x64.zip',
          // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.7.3-beta/tempest-dashboard-0.7.3-windows-x64.zip',
          // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.7.4-beta/tempest-dashboard-0.7.4-windows-x64.zip',
          // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.7.5-beta/tempest-dashboard-0.7.5-windows-x64.zip',
          // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.8.1-beta/tempest-dashboard-0.8.1-windows-x64.zip',
          // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.8.2-beta/tempest-dashboard-0.8.2-windows-x64.zip',
          // FB Changed (20261228): build the download URL from the shared next
          // patch helper. The old line is kept, commented, for history.
          // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.8.3-beta/tempest-dashboard-0.8.3-windows-x64.zip',
          'https://github.com/blainejt/TempestDashboard/releases/download/v$_nextVersion-beta/tempest-dashboard-$_nextVersion-windows-x64.zip',
      size: 12345,
      sha256: _hex,
    ),
  );
}

String _releaseJson() {
  return jsonEncode(<String, dynamic>{
    // FB Changed (20261217): the demo update is 0.0.3 now. The old lines are
    // kept, commented, for history.
    // FB Changed (20261217): the app version is 0.0.3 now, so the demo update
    // is 0.0.4. The old lines are kept, commented, for history.
    // 'tag_name': 'v0.0.2-alpha',
    // 'tag_name': 'v0.0.3-alpha',
    // FB Changed (20261220): the demo update is 0.0.6 now. The old lines are
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // 'tag_name': 'v0.0.4-alpha',
    // 'tag_name': 'v0.0.5-alpha',
    // 'tag_name': 'v0.0.6-alpha',
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // 'tag_name': 'v0.0.7-alpha',
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // 'tag_name': 'v0.0.8-alpha',
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // 'tag_name': 'v0.0.9-alpha',
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // 'tag_name': 'v0.0.10-alpha',
    // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old line is
    // kept, commented, for history.
    // 'tag_name': 'v0.0.11-alpha',
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // 'tag_name': 'v0.5.1-beta',
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // 'tag_name': 'v0.5.2-beta',
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // 'tag_name': 'v0.6.1-beta',
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // 'tag_name': 'v0.6.2-beta',
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // 'tag_name': 'v0.6.3-beta',
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // 'tag_name': 'v0.6.4-beta',
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // 'tag_name': 'v0.6.5-beta',
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // 'tag_name': 'v0.6.7-beta',
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // 'tag_name': 'v0.7.3-beta',
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // 'tag_name': 'v0.7.4-beta',
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // 'tag_name': 'v0.7.5-beta',
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // 'tag_name': 'v0.8.1-beta',
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // 'tag_name': 'v0.8.2-beta',
    // FB Changed (20261228): use the shared next patch helper for the release
    // tag in the test JSON. The old line is kept, commented, for history.
    // 'tag_name': 'v0.8.3-beta',
    'tag_name': 'v$_nextVersion-beta',
    // 'name': 'Tempest Dashboard 0.0.2 Alpha',
    // 'name': 'Tempest Dashboard 0.0.3 Alpha',
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.0.4 Alpha',
    // 'name': 'Tempest Dashboard 0.0.5 Alpha',
    // 'name': 'Tempest Dashboard 0.0.6 Alpha',
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.0.7 Alpha',
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.0.8 Alpha',
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.0.9 Alpha',
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.0.10 Alpha',
    // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old line is
    // kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.0.11 Alpha',
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.5.1 Beta',
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.5.2 Beta',
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.6.1 Beta',
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.6.2 Beta',
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.6.3 Beta',
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.6.4 Beta',
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.6.5 Beta',
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.6.7 Beta',
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.7.3 Beta',
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.7.4 Beta',
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.7.5 Beta',
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.8.1 Beta',
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.8.2 Beta',
    // FB Changed (20261228): build the release title from the shared next
    // patch helper. The old line is kept, commented, for history.
    // 'name': 'Tempest Dashboard 0.8.3 Beta',
    'name': nextVersionTitle(),
    'body': "## What's new\n\n* **Update check** added.",
    'html_url': _pageUrl,
    'draft': false,
    'prerelease': false,
    'assets': <Map<String, dynamic>>[
      <String, dynamic>{
        // 'name': 'tempest-dashboard-0.0.2-windows-x64.zip',
        // 'name': 'tempest-dashboard-0.0.3-windows-x64.zip',
        // FB Changed (20261220): the demo update is 0.0.6 now. The old lines
        // are kept, commented, for history.
        // FB Changed (20261218): the demo update is 0.0.5 now. The old line
        // is kept, commented, for history.
        // FB Changed (20261221): the demo update is 0.0.7 now. The old line
        // is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.0.4-windows-x64.zip',
        // 'name': 'tempest-dashboard-0.0.5-windows-x64.zip',
        // 'name': 'tempest-dashboard-0.0.6-windows-x64.zip',
        // FB Changed (20261221): the demo update is 0.0.8 now. The old line
        // is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.0.7-windows-x64.zip',
        // FB Changed (20261221): the demo update is 0.0.9 now. The old line
        // is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.0.8-windows-x64.zip',
        // FB Changed (20261221): the demo update is 0.0.10 now. The old line
        // is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.0.9-windows-x64.zip',
        // FB Changed (20261221): the demo update is 0.0.11 now. The old line
        // is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.0.10-windows-x64.zip',
        // FB Changed (20261222): the demo update is 0.5.1 now. The old line is
        // kept, commented, for history.
        // 'name': 'tempest-dashboard-0.0.11-windows-x64.zip',
        // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.5.1-windows-x64.zip',
        // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.5.2-windows-x64.zip',
        // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.6.1-windows-x64.zip',
        // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.6.2-windows-x64.zip',
        // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.6.3-windows-x64.zip',
        // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.6.4-windows-x64.zip',
        // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.6.5-windows-x64.zip',
        // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
        // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.6.7-windows-x64.zip',
        // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.7.3-windows-x64.zip',
        // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.7.4-windows-x64.zip',
        // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.7.5-windows-x64.zip',
        // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.8.1-windows-x64.zip',
        // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.8.2-windows-x64.zip',
        // FB Changed (20261228): build the asset name from the shared next
        // patch helper. The old line is kept, commented, for history.
        // 'name': 'tempest-dashboard-0.8.3-windows-x64.zip',
        'name': 'tempest-dashboard-$_nextVersion-windows-x64.zip',
        'browser_download_url':
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.2-alpha/tempest-dashboard-0.0.2-windows-x64.zip',
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.3-alpha/tempest-dashboard-0.0.3-windows-x64.zip',
            // FB Changed (20261218): the demo update is 0.0.5 now. The old
            // line is kept, commented, for history.
            // FB Changed (20261221): the demo update is 0.0.7 now. The old line
            // is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.4-alpha/tempest-dashboard-0.0.4-windows-x64.zip',
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.5-alpha/tempest-dashboard-0.0.5-windows-x64.zip',
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.6-alpha/tempest-dashboard-0.0.6-windows-x64.zip',
            // FB Changed (20261221): the demo update is 0.0.8 now. The old
            // line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.7-alpha/tempest-dashboard-0.0.7-windows-x64.zip',
            // FB Changed (20261221): the demo update is 0.0.9 now. The old
            // line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.8-alpha/tempest-dashboard-0.0.8-windows-x64.zip',
            // FB Changed (20261221): the demo update is 0.0.10 now. The old
            // line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.9-alpha/tempest-dashboard-0.0.9-windows-x64.zip',
            // FB Changed (20261221): the demo update is 0.0.11 now. The old
            // line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.10-alpha/tempest-dashboard-0.0.10-windows-x64.zip',
            // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old
            // line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.11-alpha/tempest-dashboard-0.0.11-windows-x64.zip',
            // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.5.1-beta/tempest-dashboard-0.5.1-windows-x64.zip',
            // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.5.2-beta/tempest-dashboard-0.5.2-windows-x64.zip',
            // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.1-beta/tempest-dashboard-0.6.1-windows-x64.zip',
            // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.2-beta/tempest-dashboard-0.6.2-windows-x64.zip',
            // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.3-beta/tempest-dashboard-0.6.3-windows-x64.zip',
            // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.4-beta/tempest-dashboard-0.6.4-windows-x64.zip',
            // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.5-beta/tempest-dashboard-0.6.5-windows-x64.zip',
            // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
            // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.7-beta/tempest-dashboard-0.6.7-windows-x64.zip',
            // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.7.3-beta/tempest-dashboard-0.7.3-windows-x64.zip',
            // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.7.4-beta/tempest-dashboard-0.7.4-windows-x64.zip',
            // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.7.5-beta/tempest-dashboard-0.7.5-windows-x64.zip',
            // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.8.1-beta/tempest-dashboard-0.8.1-windows-x64.zip',
            // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.8.2-beta/tempest-dashboard-0.8.2-windows-x64.zip',
            // FB Changed (20261228): build the download URL from the shared next
            // patch helper. The old line is kept, commented, for history.
            // 'https://github.com/blainejt/TempestDashboard/releases/download/v0.8.3-beta/tempest-dashboard-0.8.3-windows-x64.zip',
            'https://github.com/blainejt/TempestDashboard/releases/download/v$_nextVersion-beta/tempest-dashboard-$_nextVersion-windows-x64.zip',
        'size': 12345,
        'digest': 'sha256:$_hex',
      },
    ],
  });
}

// FB Changed (20261217): the widget tests run on Flutter's fake clock, where
// a real cache file write never finishes. This cache keeps the saved answer
// in memory; the real file cache is covered by the unit tests.
class _MemoryUpdateCache extends UpdateCache {
  _MemoryUpdateCache() : super(File('tempest_update_memory_cache.json'));

  UpdateSnapshot? saved;

  @override
  Future<UpdateSnapshot?> read() async => saved;

  @override
  Future<void> write(UpdateSnapshot snapshot) async {
    saved = snapshot;
  }
}

// FB Changed (20261220): finishPendingUpdate does real file work that never
// ends on the fake widget test clock. This installer answers at once, so the
// real startUpdateCheck path can be tested.
class _NoFileInstallService extends UpdateInstallService {
  @override
  Future<String?> finishPendingUpdate({
    required Directory supportDir,
    required Directory cacheDir,
  }) async {
    return null;
  }
}

AppController _controller(
  Directory support, {
  http.Client? client,
  DateTime? checkedAt,
  // FB Changed (20261220): the timer test passes a fake installer, so the
  // launch path needs no real file work on the fake test clock.
  UpdateInstallService? installer,
}) {
  for (final name in <String>['layouts', 'themes', 'sources', 'secrets', 'logs']) {
    Directory('${support.path}/$name').createSync(recursive: true);
  }
  final controller = AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
    updateClient: UpdateClient(
      httpClient: client ??
          MockClient((request) async => http.Response('{}', 500)),
      currentVersion: appVersion,
      platformKey: 'windows-x64',
    ),
    // FB Changed (20261217): the widget tests use the in-memory cache above
    // and never write the cache file inside the fake test clock.
    updateCache: _MemoryUpdateCache(),
    // FB Changed (20261220): lets the timer test start without real file work.
    updateInstaller: installer,
    now: () => checkedAt ?? DateTime.utc(2026, 12, 17, 12),
  );
  // A spacer tile is enough to draw the dashboard; the theme comes from the
  // built-in minimal theme.
  controller.layout = const LayoutSpec(
    id: 'test',
    name: 'Test',
    grid: GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
    pages: <PageSpec>[
      PageSpec(
        id: 'main',
        name: 'Main',
        tiles: <TileSpec>[
          TileSpec(
            id: 'gap',
            type: 'spacer',
            title: 'Spacer',
            x: 0,
            y: 0,
            w: 12,
            h: 1,
          ),
        ],
      ),
    ],
  );
  controller.theme = ThemeSpec.fromJson(
    jsonDecode(File('config/themes/minimal.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  return controller;
}

Future<void> _openSettings(
  WidgetTester tester,
  AppController controller,
) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: <Override>[
        appControllerProvider.overrideWith((ref) => controller),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const SettingsScreen(),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  // FB Changed (20261220): the update link moved from the top bar to the
  // bottom strip. The old test name is kept, commented, for history.
  // testWidgets('the top bar shows an update dot and opens the update dialog',
  testWidgets('the footer shows a Click to update link and opens the dialog',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_bar');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support)
      ..availableUpdate = _demoUpdate()
      ..updateLastCheckedUtc = DateTime.utc(2026, 12, 17, 12);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    // The version text stays, now with the update tooltip.
    // FB Changed (20261220): the version keeps its own app tooltip when an
    // update is known; the update notice is separate yellow text between the
    // clock and the version. The old line is kept, commented, for history.
    expect(find.text(appVersionWithStage), findsOneWidget);
    // expect(find.byTooltip(appVersionTooltip), findsNothing);
    expect(find.byTooltip(appVersionTooltip), findsOneWidget);
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.byTooltip('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.byTooltip('Update available: v0.0.5 Alpha'), findsOneWidget);
    // FB Changed (20261220): the update link moved from the top bar to the
    // bottom strip. The old tooltip, yellow notice and position checks are
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.6 Alpha'), findsOneWidget);
    // expect(find.text('Update'), findsOneWidget);
    // final noticeText = tester.widget<Text>(find.text('Update'));
    // expect(noticeText.style?.color, updateNoticeYellow);
    // final noticeLeft = tester.getTopLeft(find.text('Update')).dx;
    // final noticeRight = tester.getTopRight(find.text('Update')).dx;
    // final versionLeft =
    //     tester.getTopLeft(find.text(appVersionWithStage)).dx;
    // expect(
    //   noticeLeft,
    //   greaterThan(tester.getCenter(find.byType(MaterialApp)).dx),
    // );
    // expect(noticeRight, lessThanOrEqualTo(versionLeft));
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.6 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.7 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.8 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.9 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.10 Alpha'), findsNothing);
    // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.11 Alpha'), findsNothing);
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.5.1 Beta'), findsNothing);
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.5.2 Beta'), findsNothing);
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.1 Beta'), findsNothing);
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.2 Beta'), findsNothing);
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.3 Beta'), findsNothing);
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.4 Beta'), findsNothing);
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.5 Beta'), findsNothing);
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.7 Beta'), findsNothing);
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.7.3 Beta'), findsNothing);
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.7.4 Beta'), findsNothing);
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.7.5 Beta'), findsNothing);
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.8.1 Beta'), findsNothing);
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.8.2 Beta'), findsNothing);
    // FB Changed (20261228): use the next version label from the shared
    // helper instead of a fixed label. The old line is kept, commented, for
    // history.
    // expect(find.byTooltip('Update available: v0.8.3 Beta'), findsNothing);
    expect(find.byTooltip('Update available: $_nextLabel'), findsNothing);
    expect(find.text('Update'), findsNothing);
    expect(find.text('Click to update'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Click to update')).style?.color,
      updateNoticeYellow,
    );
    final linkRect =
        tester.getRect(find.byKey(const Key('footer-update-link')));
    final ageRect = tester.getRect(find.textContaining('age ').last);
    final toggleRect =
        tester.getRect(find.byKey(const Key('footer-scrollbar-toggle')));
    expect(
      linkRect.center.dy,
      greaterThan(tester.getCenter(find.byType(MaterialApp)).dy),
    );
    // FB Changed (20261220): the age moved to the far left first, the update
    // link and the scroll bar button sit on the right with touch sizes and a
    // clear gap. The old 10 character age-link gap checks are kept, commented,
    // for history.
    // expect(ageRect.left - linkRect.right, greaterThanOrEqualTo(60));
    // expect(ageRect.left - linkRect.right, lessThanOrEqualTo(120));
    // expect(ageRect.left - linkTextRect.right, greaterThanOrEqualTo(55));
    // expect(ageRect.left - linkTextRect.right, lessThanOrEqualTo(80));
    expect(ageRect.left, lessThan(30));
    expect(ageRect.right, lessThan(linkRect.left));
    expect(linkRect.height, greaterThanOrEqualTo(44));
    expect(toggleRect.width, greaterThanOrEqualTo(48));
    expect(toggleRect.height, greaterThanOrEqualTo(48));
    expect(toggleRect.left, greaterThan(linkRect.right));
    expect(toggleRect.left - linkRect.right, greaterThanOrEqualTo(16));
    expect(toggleRect.right, greaterThanOrEqualTo(800 - 24));

    // Pressing the footer link opens the update dialog with the release notes.
    // The old top bar taps are kept, commented, for history.
    // await tester.tap(find.text(appVersionWithStage));
    // await tester.tap(find.text('Update'));
    await tester.tap(find.text('Click to update'));
    await tester.pumpAndSettle();
    // FB Changed (20261220): the notice now says Update, so the dialog title
    // is the only text that says Update available. The old note is kept,
    // commented, for history.
    expect(find.text('Update available'), findsOneWidget);
    expect(
      // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
      // kept, commented, for history.
      // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
      // kept, commented, for history.
      // find.text('Tempest Dashboard v0.0.2 Alpha is ready to download.'),
      // find.text('Tempest Dashboard v0.0.3 Alpha is ready to download.'),
      // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
      // kept, commented, for history.
      // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
      // kept, commented, for history.
      // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
      // kept, commented, for history.
      // find.text('Tempest Dashboard v0.0.4 Alpha is ready to download.'),
      // find.text('Tempest Dashboard v0.0.5 Alpha is ready to download.'),
      // find.text('Tempest Dashboard v0.0.6 Alpha is ready to download.'),
      // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
      // kept, commented, for history.
      // find.text('Tempest Dashboard v0.0.7 Alpha is ready to download.'),
      // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
      // kept, commented, for history.
      // find.text('Tempest Dashboard v0.0.8 Alpha is ready to download.'),
      // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
      // kept, commented, for history.
      // find.text('Tempest Dashboard v0.0.9 Alpha is ready to download.'),
      // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
      // kept, commented, for history.
      // find.text('Tempest Dashboard v0.0.10 Alpha is ready to download.'),
      // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old line
      // is kept, commented, for history.
      // find.text('Tempest Dashboard v0.0.11 Alpha is ready to download.'),
      // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.5.1 Beta is ready to download.'),
      // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.5.2 Beta is ready to download.'),
      // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.6.1 Beta is ready to download.'),
      // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.6.2 Beta is ready to download.'),
      // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.6.3 Beta is ready to download.'),
      // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.6.4 Beta is ready to download.'),
      // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.6.5 Beta is ready to download.'),
      // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
      // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.6.7 Beta is ready to download.'),
      // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.7.3 Beta is ready to download.'),
      // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.7.4 Beta is ready to download.'),
      // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.7.5 Beta is ready to download.'),
      // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.8.1 Beta is ready to download.'),
      // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
      // find.text('Tempest Dashboard v0.8.2 Beta is ready to download.'),
      // FB Changed (20261228): use the next version label from the shared
      // helper for the ready banner. The old line is kept, commented, for
      // history.
      // find.text('Tempest Dashboard v0.8.3 Beta is ready to download.'),
      find.text('Tempest Dashboard $_nextLabel is ready to download.'),
      findsOneWidget,
    );
    // FB Changed (20261217): the app version is 0.0.2 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the app version is 0.0.3 now. The old line is
    // kept, commented, for history.
    // expect(find.text('You have v0.0.1 Alpha.'), findsOneWidget);
    // expect(find.text('You have v0.0.2 Alpha.'), findsOneWidget);
    // FB Changed (20261220): the app version is 0.0.5 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the app version is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.text('You have v0.0.3 Alpha.'), findsOneWidget);
    // expect(find.text('You have v0.0.4 Alpha.'), findsOneWidget);
    // FB Changed (20261221): the app version is 0.0.6 now, so the dialog says
    // "You have v0.0.6 Alpha.". The old line is kept, commented, for history.
    // FB Changed (20261221): the app version is 0.0.7 now, so the dialog says
    // "You have v0.0.7 Alpha.". The old line is kept, commented, for history.
    // expect(find.text('You have v0.0.5 Alpha.'), findsOneWidget);
    // expect(find.text('You have v0.0.6 Alpha.'), findsOneWidget);
    // FB Changed (20261221): the app version is 0.0.8 now, so the dialog says
    // "You have v0.0.8 Alpha.". The old line is kept, commented, for history.
    // expect(find.text('You have v0.0.7 Alpha.'), findsOneWidget);
    // FB Changed (20261221): the app version is 0.0.9 now, so the dialog says
    // "You have v0.0.9 Alpha.". The old line is kept, commented, for history.
    // expect(find.text('You have v0.0.8 Alpha.'), findsOneWidget);
    // FB Changed (20261221): the app version is 0.0.10 now, so the dialog says
    // "You have v0.0.10 Alpha.". The old line is kept, commented, for history.
    // expect(find.text('You have v0.0.9 Alpha.'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.5.0 Beta now, so the dialog
    // says "You have v0.5.0 Beta.". The old line is kept, commented, for
    // history.
    // expect(find.text('You have v0.0.10 Alpha.'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('You have v0.5.0 Beta.'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.6.0 now, so the dialog says "You have v0.6.0 Beta.". The old line is kept, commented, for history.
    // expect(find.text('You have v0.5.1 Beta.'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.6.1 now, so the dialog says "You have v0.6.1 Beta.". The old line is kept, commented, for history.
    // expect(find.text('You have v0.6.0 Beta.'), findsOneWidget);
    // FB Changed (20261223): the app version is 0.6.2 now, so the dialog says "You have v0.6.2 Beta.". The old line is kept, commented, for history.
    // expect(find.text('You have v0.6.1 Beta.'), findsOneWidget);
    // FB Changed (20261223): the app version is 0.6.3 now, so the dialog says "You have v0.6.3 Beta.". The old line is kept, commented, for history.
    // expect(find.text('You have v0.6.2 Beta.'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.4 now, so the dialog says "You have v0.6.4 Beta.". The old line is kept, commented, for history.
    // expect(find.text('You have v0.6.3 Beta.'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.5 now, so the dialog says "You have v0.6.5 Beta.". The old line is kept, commented, for history.
    // expect(find.text('You have v0.6.4 Beta.'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.6 now, so the dialog says "You have v0.6.6 Beta.". The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the dialog says "You have v0.6.7 Beta.". The old line is kept, commented, for history.
    // expect(find.text('You have v0.6.6 Beta.'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.3 now, so the dialog shows v0.7.3 Beta for the current app. The old line is kept, commented, for history.
    // expect(find.text('You have v0.7.2 Beta.'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.4 now, so the dialog shows v0.7.4 Beta for the current app. The old line is kept, commented, for history.
    // expect(find.text('You have v0.7.3 Beta.'), findsOneWidget);
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('You have v0.7.4 Beta.'), findsOneWidget);
    // FB Changed (20261227): the app version is 0.8.1 now, so the dialog says v0.8.1 Beta. The old line is kept, commented, for history.
    // expect(find.text('You have v0.8.0 Beta.'), findsOneWidget);
    // FB Changed (20261227): the app version is 0.8.2 now, so the current version banner changes. The old line is kept, commented, for history.
    // expect(find.text('You have v0.8.1 Beta.'), findsOneWidget);
    // FB Changed (20261228): use appVersionWithStage for the current version
    // banner instead of a fixed version. The old line is kept, commented, for
    // history.
    // expect(find.text('You have v0.8.2 Beta.'), findsOneWidget);
    expect(find.text('You have $appVersionWithStage.'), findsOneWidget);
    // FB Changed (20261220): the dialog asks a yes or no question now.
    expect(find.text('Install it now?'), findsOneWidget);
    expect(find.text("What's new"), findsOneWidget);
    expect(find.textContaining('Update check added.'), findsOneWidget);
    // FB Changed (20261220): Later and Install update are No and Yes now. The
    // old lines are kept, commented, for history.
    // expect(find.text('Later'), findsOneWidget);
    expect(find.text('No'), findsOneWidget);
    expect(find.text('Yes'), findsOneWidget);
    expect(find.text('Open release page'), findsOneWidget);

    // No closes the dialog and leaves the footer link in place.
    // FB Changed (20261220): the old Later tap is kept, commented, for history.
    // await tester.tap(find.text('Later'));
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
    // FB Changed (20261220): the footer Click to update link stays after the
    // dialog closes. The old yellow Update notice line is kept, commented, for
    // history.
    // expect(find.text('Update'), findsOneWidget);
    expect(find.text('Click to update'), findsOneWidget);
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.byTooltip('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.byTooltip('Update available: v0.0.5 Alpha'), findsOneWidget);
    // FB Changed (20261220): the footer link has no update tooltip now. The
    // old tooltip line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.6 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.6 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.7 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.8 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.9 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.10 Alpha'), findsNothing);
    // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.11 Alpha'), findsNothing);
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.5.1 Beta'), findsNothing);
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.5.2 Beta'), findsNothing);
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.1 Beta'), findsNothing);
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.2 Beta'), findsNothing);
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.3 Beta'), findsNothing);
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.4 Beta'), findsNothing);
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.5 Beta'), findsNothing);
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.7 Beta'), findsNothing);
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.7.3 Beta'), findsNothing);
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.7.4 Beta'), findsNothing);
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.7.5 Beta'), findsNothing);
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.8.1 Beta'), findsNothing);
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.8.2 Beta'), findsNothing);
    // FB Changed (20261228): use the next version label from the shared
    // helper instead of a fixed label. The old line is kept, commented, for
    // history.
    // expect(find.byTooltip('Update available: v0.8.3 Beta'), findsNothing);
    expect(find.byTooltip('Update available: $_nextLabel'), findsNothing);

    // Remove the screen so the clock timer stops before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261220): the health items scroll sideways in the footer, so
  // the Click to update link and the age stay on screen on a narrow Pi window.
  testWidgets('the footer stays on screen on a narrow Pi window', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_footer_pi');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support)
      ..availableUpdate = _demoUpdate()
      ..updateLastCheckedUtc = DateTime.utc(2026, 12, 17, 12);
    for (final label in <String>[
      'WeatherFlow',
      'Station statistics',
      'Alerts',
      'Radar',
      'Satellite',
      'Tropical storms',
      'Air quality',
      'Config files',
    ]) {
      final id = label.toLowerCase().replaceAll(' ', '_');
      controller.health.ensure(id, label);
      controller.health.markOk(id);
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final link = tester.getRect(find.text('Click to update'));
    final ageText = tester.getRect(find.textContaining('age ').last);
    final toggle =
        tester.getRect(find.byKey(const Key('footer-scrollbar-toggle')));
    final firstUpdate = tester.getRect(find.textContaining('WeatherFlow').first);
    expect(link.left, greaterThanOrEqualTo(0));
    expect(link.right, lessThanOrEqualTo(760));
    expect(ageText.left, lessThan(30));
    expect(ageText.right, lessThan(firstUpdate.left));
    expect(toggle.right, lessThanOrEqualTo(760));
    expect(toggle.left, greaterThan(link.right));
    expect(toggle.width, greaterThanOrEqualTo(48));
    expect(toggle.height, greaterThanOrEqualTo(48));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261220): the footer scroll bar button switches the dashboard
  // scroll bar between dynamic and always visible for touch screens.
  testWidgets('the footer scroll bar button toggles the static scroll bar', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_footer_bar');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: MaterialApp(
          builder: (context, child) => AnimatedBuilder(
            animation: controller,
            builder: (context, _) => ScrollAreaScope(
              alwaysVisible: controller.profile.alwaysShowScrollbar,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pump();
    expect(controller.profile.alwaysShowScrollbar, isFalse);
    expect(find.byKey(const Key('footer-scrollbar-toggle')), findsOneWidget);
    await tester.tap(find.byKey(const Key('footer-scrollbar-toggle')));
    // FB Changed (20261220): the profile field changes at once, but the save
    // finishes on real file work and then the scope rebuilds. Wait for the
    // static bar to show. The old field-only wait is kept, commented, for
    // history.
    // for (var i = 0; i < 60 && !controller.profile.alwaysShowScrollbar; i++) {
    for (var i = 0;
        i < 80 && tester.widgetList(find.byType(Scrollbar)).isEmpty;
        i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(controller.profile.alwaysShowScrollbar, isTrue);
    expect(find.byType(Scrollbar), findsWidgets);
    final staticBar = tester.widget<Scrollbar>(
      find.byType(Scrollbar).first,
    );
    expect(staticBar.thumbVisibility, isTrue);
    await tester.tap(find.byKey(const Key('footer-scrollbar-toggle')));
    for (var i = 0;
        i < 80 && tester.widgetList(find.byType(Scrollbar)).isNotEmpty;
        i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(controller.profile.alwaysShowScrollbar, isFalse);
    expect(find.byType(Scrollbar), findsNothing);
    // FB Changed (20261220): wait for the save to close the file before the
    // temp folder cleanup. The old direct pump is kept, commented, for history.
    // await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the dot appears on the dashboard when a check finds an update',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_live');
    addTearDown(() => support.deleteSync(recursive: true));
    final client = MockClient(
      (request) async => http.Response.bytes(utf8.encode(_releaseJson()), 200),
    );
    final controller = _controller(support, client: client);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pump();
    expect(find.byTooltip(appVersionTooltip), findsOneWidget);
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.2 Alpha'), findsNothing);
    // expect(find.byTooltip('Update available: v0.0.3 Alpha'), findsNothing);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.4 Alpha'), findsNothing);
    // expect(find.byTooltip('Update available: v0.0.5 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.6 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.7 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.8 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.9 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.10 Alpha'), findsNothing);
    // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.11 Alpha'), findsNothing);
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.5.1 Beta'), findsNothing);
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.5.2 Beta'), findsNothing);
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.1 Beta'), findsNothing);
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.2 Beta'), findsNothing);
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.3 Beta'), findsNothing);
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.4 Beta'), findsNothing);
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.5 Beta'), findsNothing);
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.7 Beta'), findsNothing);
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.7.3 Beta'), findsNothing);
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.7.4 Beta'), findsNothing);
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.7.5 Beta'), findsNothing);
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.8.1 Beta'), findsNothing);
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.8.2 Beta'), findsNothing);
    // FB Changed (20261228): use the next version label from the shared
    // helper instead of a fixed label. The old line is kept, commented, for
    // history.
    // expect(find.byTooltip('Update available: v0.8.3 Beta'), findsNothing);
    expect(find.byTooltip('Update available: $_nextLabel'), findsNothing);

    // A finished check with a newer release turns the version into the dot.
    await controller.checkForUpdatesNow();
    await tester.pump();
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.byTooltip('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.byTooltip('Update available: v0.0.5 Alpha'), findsOneWidget);
    // FB Changed (20261220): the footer Click to update link replaces the top
    // bar update notice. The old tooltip line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.6 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.6 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.7 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.8 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.9 Alpha'), findsNothing);
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.10 Alpha'), findsNothing);
    // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old line is
    // kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.0.11 Alpha'), findsNothing);
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.5.1 Beta'), findsNothing);
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.5.2 Beta'), findsNothing);
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.1 Beta'), findsNothing);
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.2 Beta'), findsNothing);
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.3 Beta'), findsNothing);
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.4 Beta'), findsNothing);
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.5 Beta'), findsNothing);
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.6.7 Beta'), findsNothing);
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.7.3 Beta'), findsNothing);
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.7.4 Beta'), findsNothing);
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.7.5 Beta'), findsNothing);
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.8.1 Beta'), findsNothing);
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.byTooltip('Update available: v0.8.2 Beta'), findsNothing);
    // FB Changed (20261228): use the next version label from the shared
    // helper instead of a fixed label. The old line is kept, commented, for
    // history.
    // expect(find.byTooltip('Update available: v0.8.3 Beta'), findsNothing);
    expect(find.byTooltip('Update available: $_nextLabel'), findsNothing);
    // FB Changed (20261220): the version keeps its own tooltip; the update
    // notice is separate. The old line is kept, commented, for history.
    // expect(find.byTooltip(appVersionTooltip), findsNothing);
    expect(find.byTooltip(appVersionTooltip), findsOneWidget);
    expect(find.text(appVersionWithStage), findsOneWidget);
    // FB Changed (20261220): the footer Click to update link appears when a
    // new release is found. The old yellow notice line is kept, commented,
    // for history.
    // expect(find.text('Update'), findsOneWidget);
    expect(find.text('Click to update'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261220): the open app now repeats the update check every 12
  // hours after launch. The widget test clock lets 12 hours pass at once.
  testWidgets('the open app checks again 12 hours after launch', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_timer');
    addTearDown(() => support.deleteSync(recursive: true));
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response.bytes(utf8.encode(_releaseJson()), 200);
    });
    final controller = _controller(
      support,
      client: client,
      installer: _NoFileInstallService(),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(const SizedBox.shrink());

    // FB Changed (20261220): startUpdateCheck is the real launch path. It
    // checks at launch and sets the 12 hour timer.
    await controller.startUpdateCheck();
    await tester.pump();
    expect(calls, 1);
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.6');
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.7');
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.8');
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.9');
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.10');
    // FB Changed (20261222): the demo update is 0.5.1 now. The old line is
    // kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.11');
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.5.1');
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.5.2');
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.1');
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.2');
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.3');
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.4');
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.5');
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.7');
    // FB Changed (20261225): the demo release is 0.7.4 now. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.7.3');
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.7.4');
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.7.5');
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.8.1');
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.8.2');
    // FB Changed (20261228): expect the next patch version from the shared
    // helper instead of a fixed number. The old line is kept, commented, for
    // history.
    // expect(controller.availableUpdate?.version, '0.8.3');
    expect(controller.availableUpdate?.version, _nextVersion);

    // 11 hours later no check has run.
    await tester.pump(const Duration(hours: 11));
    expect(calls, 1);

    // 12 hours after the launch check the timer asks GitHub again.
    await tester.pump(const Duration(hours: 1));
    await tester.pump();
    expect(calls, 2);

    // The next timer is set, so another 12 hours gives a third check.
    await tester.pump(const Duration(hours: 12));
    await tester.pump();
    expect(calls, 3);
  });

  testWidgets('settings disables Check for updates while a check runs',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_busy');
    addTearDown(() => support.deleteSync(recursive: true));
    final completer = Completer<http.Response>();
    var calls = 0;
    final client = MockClient((request) {
      calls++;
      return completer.future;
    });
    final controller = _controller(support, client: client);
    await _openSettings(tester, controller);
    await tester.ensureVisible(find.text('Check for updates'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check for updates'));
    await tester.pump();

    expect(calls, 1);
    expect(find.text('Checking for updates…'), findsOneWidget);
    final busy = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Check for updates'),
    );
    expect(busy.onPressed, isNull);

    completer.complete(http.Response.bytes(utf8.encode(_releaseJson()), 200));
    await tester.pumpAndSettle();
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.5 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.6 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.7 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.8 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.9 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.10 Alpha'), findsOneWidget);
    // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.11 Alpha'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.5.1 Beta'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.5.2 Beta'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.1 Beta'), findsOneWidget);
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.2 Beta'), findsOneWidget);
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.3 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.4 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.5 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.7 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.7.3 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.7.4 Beta'), findsOneWidget);
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.7.5 Beta'), findsOneWidget);
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.8.1 Beta'), findsOneWidget);
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.8.2 Beta'), findsOneWidget);
    // FB Changed (20261228): use the next version label from the shared
    // helper instead of a fixed label. The old line is kept, commented, for
    // history.
    // expect(find.text('Update available: v0.8.3 Beta'), findsOneWidget);
    expect(find.text('Update available: $_nextLabel'), findsOneWidget);
    final ready = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Check for updates'),
    );
    expect(ready.onPressed, isNotNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the update dialog opens the release page in the browser',
      (WidgetTester tester) async {
    Uri? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateDialog(
            update: _demoUpdate(),
            openUrl: (uri) async {
              opened = uri;
              return true;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open release page'));
    await tester.pumpAndSettle();
    expect(opened.toString(), _pageUrl);
    expect(find.textContaining('The browser did not open.'), findsNothing);
    // The dialog stays open for a second look or for No.
    // FB Changed (20261220): Later is No now. The old line is kept, commented,
    // for history.
    // expect(find.text('Later'), findsOneWidget);
    expect(find.text('No'), findsOneWidget);
  });

  testWidgets('the update dialog shows a clear error when the browser fails',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateDialog(
            update: _demoUpdate(),
            openUrl: (uri) async => throw StateError('no browser'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open release page'));
    await tester.pumpAndSettle();
    expect(
      find.text('The browser did not open. Open $_pageUrl'),
      findsOneWidget,
    );
    // FB Changed (20261220): Later is No now. The old line is kept, commented,
    // for history.
    // expect(find.text('Later'), findsOneWidget);
    expect(find.text('No'), findsOneWidget);
  });

  testWidgets('an update dialog with no notes or a bad link stays safe',
      (WidgetTester tester) async {
    var called = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateDialog(
            update: _demoUpdate(notes: '', page: 'http://example.com/update'),
            openUrl: (uri) async {
              called = true;
              return true;
            },
          ),
        ),
      ),
    );
    expect(
      find.text('See the release page for what is new in this version.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Open release page'));
    await tester.pumpAndSettle();
    expect(called, isFalse);
    expect(
      find.text('The browser did not open. Open http://example.com/update'),
      findsOneWidget,
    );
  });

  // FB Changed (20261221): the Update dialog must keep its wide, always visible
  // scroll bar even when the saved dashboard scroll bar setting is off.
  testWidgets('the update dialog keeps a wide visible scroll bar', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ScrollAreaScope(
        alwaysVisible: false,
        child: MaterialApp(
          home: Scaffold(
            body: UpdateDialog(
              update: _demoUpdate(),
              openUrl: (uri) async => true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final barFinder = find.descendant(
      of: find.byType(UpdateDialog),
      matching: find.byType(Scrollbar),
    );
    expect(barFinder, findsOneWidget);
    final bar = tester.widget<Scrollbar>(barFinder);
    expect(bar.thumbVisibility, isTrue);
    expect(bar.trackVisibility, isTrue);
    expect(bar.thickness, appScrollbarThickness);
    expect(bar.interactive, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings shows the Updates section and checks on the button',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_set');
    addTearDown(() => support.deleteSync(recursive: true));
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response.bytes(utf8.encode(_releaseJson()), 200);
    });
    final controller = _controller(support, client: client);
    await _openSettings(tester, controller);

    // The new section sits at the bottom of Settings with the current
    // version and the first-run status.
    expect(find.text('UPDATES'), findsOneWidget);
    expect(find.text('Current version: $appVersionWithStage'), findsOneWidget);
    // FB Changed (20261217): the Updates section now shows the build commit
    // id under the version line.
    expect(find.text('Commit: $appCommitLabel'), findsOneWidget);
    expect(find.text('Not checked yet.'), findsOneWidget);
    expect(find.text('Check for updates'), findsOneWidget);
    expect(find.text('View update'), findsNothing);

    await tester.ensureVisible(find.text('Check for updates'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.5 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.6 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.7 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.8 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.9 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.10 Alpha'), findsOneWidget);
    // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.11 Alpha'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.5.1 Beta'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.5.2 Beta'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.1 Beta'), findsOneWidget);
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.2 Beta'), findsOneWidget);
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.3 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.4 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.5 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.7 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.7.3 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.7.4 Beta'), findsOneWidget);
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.7.5 Beta'), findsOneWidget);
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.8.1 Beta'), findsOneWidget);
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.8.2 Beta'), findsOneWidget);
    // FB Changed (20261228): use the next version label from the shared
    // helper instead of a fixed label. The old line is kept, commented, for
    // history.
    // expect(find.text('Update available: v0.8.3 Beta'), findsOneWidget);
    expect(find.text('Update available: $_nextLabel'), findsOneWidget);
    expect(find.text('View update'), findsOneWidget);

    // View update opens the same dialog above the Settings dialog.
    await tester.ensureVisible(find.text('View update'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View update'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsOneWidget);
    expect(find.textContaining('Update check added.'), findsOneWidget);
    expect(find.text('Open release page'), findsOneWidget);
    // FB Changed (20261220): the dialog now has No and Yes buttons.
    expect(find.text('No'), findsOneWidget);
    expect(find.text('Yes'), findsOneWidget);

    // FB Changed (20261220): Later is No now. The old tap is kept, commented,
    // for history.
    // await tester.tap(find.text('Later'));
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
    expect(find.text('Current version: $appVersionWithStage'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('settings shows the error line and the up-to-date line',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_update_line');
    addTearDown(() => support.deleteSync(recursive: true));

    final failing = _controller(support)..updateError = 'No internet connection.';
    await _openSettings(tester, failing);
    expect(find.text('UPDATES'), findsOneWidget);
    expect(
      find.text('Could not check for updates: No internet connection.'),
      findsOneWidget,
    );

    final fresh = _controller(support)
      ..updateLastCheckedUtc = DateTime.utc(2026, 12, 17, 12);
    await _openSettings(tester, fresh);
    expect(find.textContaining('Up to date. Last checked '), findsOneWidget);

    final ready = _controller(support)
      ..availableUpdate = _demoUpdate()
      ..updateLastCheckedUtc = DateTime.utc(2026, 12, 17, 12);
    await _openSettings(tester, ready);
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.5 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.6 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.7 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.8 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.9 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.10 Alpha'), findsOneWidget);
    // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.11 Alpha'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.5.1 Beta'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.5.2 Beta'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.1 Beta'), findsOneWidget);
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.2 Beta'), findsOneWidget);
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.3 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.4 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.5 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.7 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.7.3 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.7.4 Beta'), findsOneWidget);
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.7.5 Beta'), findsOneWidget);
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.8.1 Beta'), findsOneWidget);
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.8.2 Beta'), findsOneWidget);
    // FB Changed (20261228): use the next version label from the shared
    // helper instead of a fixed label. The old line is kept, commented, for
    // history.
    // expect(find.text('Update available: v0.8.3 Beta'), findsOneWidget);
    expect(find.text('Update available: $_nextLabel'), findsOneWidget);
    expect(find.text('View update'), findsOneWidget);
    expect(find.textContaining('Last check failed:'), findsNothing);

    // A known update stays on offer when a later check fails, and the reason
    // shows on its own line.
    final readyFailed = _controller(support)
      ..availableUpdate = _demoUpdate()
      ..updateError = 'No internet connection.';
    await _openSettings(tester, readyFailed);
    // FB Changed (20261217): the demo update is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the demo update is 0.0.4 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.2 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.3 Alpha'), findsOneWidget);
    // FB Changed (20261220): the demo update is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the demo update is 0.0.5 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.4 Alpha'), findsOneWidget);
    // expect(find.text('Update available: v0.0.5 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.7 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.6 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.8 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.7 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.9 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.8 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.10 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.9 Alpha'), findsOneWidget);
    // FB Changed (20261221): the demo update is 0.0.11 now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.10 Alpha'), findsOneWidget);
    // FB Changed (20261222): the demo update is 0.5.1 Beta now. The old line is
    // kept, commented, for history.
    // expect(find.text('Update available: v0.0.11 Alpha'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.5.1 Beta'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.5.2 Beta'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.1 Beta'), findsOneWidget);
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.2 Beta'), findsOneWidget);
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.3 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.4 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.5 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.6.7 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.7.3 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.7.4 Beta'), findsOneWidget);
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.7.5 Beta'), findsOneWidget);
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.8.1 Beta'), findsOneWidget);
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(find.text('Update available: v0.8.2 Beta'), findsOneWidget);
    // FB Changed (20261228): use the next version label from the shared
    // helper instead of a fixed label. The old line is kept, commented, for
    // history.
    // expect(find.text('Update available: v0.8.3 Beta'), findsOneWidget);
    expect(find.text('Update available: $_nextLabel'), findsOneWidget);
    expect(find.text('Last check failed: No internet connection.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261230): the top bar menu Check for updates item runs a
  // manual check and opens the update dialog when a newer release is found.
  // This test is new.
  testWidgets('the menu Check for updates item opens the update dialog', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_menu_update');
    addTearDown(() => support.deleteSync(recursive: true));
    final client = MockClient(
      (request) async => http.Response.bytes(utf8.encode(_releaseJson()), 200),
    );
    final controller = _controller(support, client: client);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('top-menu')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('top-menu-check-updates')), findsOneWidget);
    await tester.tap(find.byKey(const Key('top-menu-check-updates')));
    for (var i = 0; i < 30 && find.byType(UpdateDialog).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(controller.availableUpdate, isNotNull);
    expect(find.byType(UpdateDialog), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
