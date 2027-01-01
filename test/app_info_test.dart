// Tempest Dashboard
// FB Changed (20261215): added tests for the app name, the version, the match
// with pubspec.yaml, the version compare used by an update check and the
// version line in the dashboard caption.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/app_info.dart';
import 'package:tempest_dashboard/core/app_info.dart';
// import 'package:tempest_console/core/paths.dart';
import 'package:tempest_dashboard/core/paths.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// import 'package:tempest_console/state/providers.dart';
import 'package:tempest_dashboard/state/providers.dart';
// import 'package:tempest_console/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// import 'package:tempest_console/ui/shell/dashboard.dart';
import 'package:tempest_dashboard/ui/shell/dashboard.dart';
// import 'package:tempest_console/ui/theme/theme_spec.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';

void main() {
  // FB Changed (20261216): the caption shows only the app name now. The old
  // test name is kept, commented, for history.
  // test('the app name is Tempest Dashboard and the caption shows the version', () {
  test('the app name is Tempest Dashboard and the caption shows only the name', () {
    expect(appName, 'Tempest Dashboard');
    // FB Changed (20261216): the caption no longer holds the version. The old
    // check is kept, commented, for history.
    // expect(appCaption, 'Tempest Dashboard $appVersionLabel');
    expect(appCaption, appName);
    expect(appCaption, 'Tempest Dashboard');
    expect(appVersionLabel, 'v$appVersion');
    // FB Changed (20261216): the app version is 0.0.1 now.
    // FB Changed (20261217): the app version is 0.0.2 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261217): the app version is 0.0.3 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261218): the app version is 0.0.4 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261220): the app version is 0.0.5 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261221): the app version is 0.0.6 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261221): the app version is 0.0.7 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261221): the app version is 0.0.8 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261221): the app version is 0.0.9 now. The old line is
    // kept, commented, for history.
    // FB Changed (20261221): the app version is 0.0.10 now. The old line is
    // kept, commented, for history.
    // expect(appVersion, '0.0.1');
    // expect(appVersion, '0.0.2');
    // expect(appVersion, '0.0.3');
    // expect(appVersion, '0.0.4');
    // expect(appVersion, '0.0.5');
    // expect(appVersion, '0.0.6');
    // expect(appVersion, '0.0.7');
    // expect(appVersion, '0.0.8');
    // expect(appVersion, '0.0.9');
    // FB Changed (20261222): the app version is 0.5.0 now. The old line is
    // kept, commented, for history.
    // expect(appVersion, '0.0.10');
    // FB Changed (20261222): the app version is 0.5.1 now, so it shows v0.5.1 Beta and 0.5.2 is the next update. The old line is kept, commented, for history.
    // expect(appVersion, '0.5.0');
    // FB Changed (20261222): the app version is 0.6.0 now, so it shows v0.6.0 Beta and 0.6.1 is the next update. The old line is kept, commented, for history.
    // expect(appVersion, '0.5.1');
    // FB Changed (20261222): the app version is 0.6.1 now, so it shows v0.6.1 Beta and 0.6.2 is the next update. The old line is kept, commented, for history.
    // expect(appVersion, '0.6.0');
    // FB Changed (20261223): the app version is 0.6.2 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.6.1');
    // FB Changed (20261223): the app version is 0.6.3 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.6.2');
    // FB Changed (20261224): the app version is 0.6.4 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.6.3');
    // FB Changed (20261224): the app version is 0.6.5 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.6.4');
    // FB Changed (20261224): the app version is 0.6.6 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.6.5');
    // FB Changed (20261224): the app version is 0.6.7 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.6.6');
    // FB Changed (20261225): the app version is 0.7.0 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.6.7');
    // FB Changed (20261225): the app version is 0.7.1 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.7.0');
    // FB Changed (20261225): the app version is 0.7.2 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.7.1');
    // FB Changed (20261225): the app version is 0.7.3 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.7.2');
    // FB Changed (20261225): the app version is 0.7.4 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.7.3');
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersion, '0.7.4');
    // FB Changed (20261227): the app version is 0.8.1 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersion, '0.8.0');
    // FB Changed (20261227): the app version is 0.8.2 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersion, '0.8.1');
    // FB Changed (20261228): the app version is 0.8.3 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersion, '0.8.2');
    // FB Changed (20261229): the app version is 0.8.4 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersion, '0.8.3');
    // FB Changed (20261229): the app version is 0.8.5 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersion, '0.8.4');
    // FB Changed (20261230): the app version is 0.8.6 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersion, '0.8.5');
    // FB Changed (20261230): the app version is 0.8.7 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersion, '0.8.6');
    // FB Changed (20261231): the app version is 0.8.8 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.8.7');
    // FB Changed (20261231): the app version is 0.8.9 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.8.8');
    // FB Changed (20270101): the app version is 0.8.10 now. The old line is kept, commented, for history.
    // expect(appVersion, '0.8.9');
    expect(appVersion, '0.8.10');
    expect(appVersion, matches(RegExp(r'^\d+\.\d+\.\d+$')));
  });

  // FB Changed (20261221): the About dialog shows a release date. It must be a
  // real ISO date in the same year as the version's release.
  test('the release date is an ISO date', () {
    expect(appReleaseDate, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    final parsed = DateTime.tryParse(appReleaseDate);
    expect(parsed, isNotNull);
    expect(parsed!.toIso8601String().substring(0, 10), appReleaseDate);
  });

  // FB Changed (20261216): the release stage comes from the version number:
  // Beta below 0.5.0, Alpha from 0.5.0 up below 1.0.0, and no label from 1.0.0.
  // FB Changed (20261216): the stage order is fixed now: Alpha below 0.5.0,
  // Beta from 0.5.0 up below 1.0.0, and no label from 1.0.0 up. The old test
  // is kept, commented, for history.
  // test('the release stage follows the version number', () {
  //   expect(versionStage('0.0.1'), 'Beta');
  //   expect(versionStage('0.4.9'), 'Beta');
  //   expect(versionStage('0.5.0'), 'Alpha');
  //   expect(versionStage('0.9.9'), 'Alpha');
  //   expect(versionStage('1.0.0'), '');
  //   expect(versionStage('2.3.4'), '');
  //   expect(versionStage('0.0.1+5'), 'Beta');
  //   expect(versionStage('v0.6.0'), 'Alpha');
  //   expect(versionStage('bad'), '');
  //   expect(versionStage(''), '');
  //   expect(appStage, 'Beta');
  //   expect(appVersionWithStage, 'v0.0.1 Beta');
  //   expect(appVersionTooltip, 'Tempest Dashboard v0.0.1 Beta');
  // });
  test('the release stage follows the version number', () {
    expect(versionStage('0.0.1'), 'Alpha');
    expect(versionStage('0.4.9'), 'Alpha');
    expect(versionStage('0.5.0'), 'Beta');
    expect(versionStage('0.9.9'), 'Beta');
    expect(versionStage('1.0.0'), '');
    expect(versionStage('2.3.4'), '');
    expect(versionStage('0.0.1+5'), 'Alpha');
    expect(versionStage('v0.6.0'), 'Beta');
    expect(versionStage('bad'), '');
    expect(versionStage(''), '');
    // FB Changed (20261222): the app version is 0.5.0 now, so the stage is
    // Beta. The old line is kept, commented, for history.
    // expect(appStage, 'Alpha');
    expect(appStage, 'Beta');
    // FB Changed (20261217): the app version is 0.0.2 now, so the version
    // text and tooltip show 0.0.2. The old lines are kept, commented, for
    // history.
    // FB Changed (20261217): the app version is 0.0.3 now, so the version
    // text and tooltip show 0.0.3. The old lines are kept, commented, for
    // history.
    // FB Changed (20261218): the app version is 0.0.4 now, so the version
    // text and tooltip show 0.0.4. The old lines are kept, commented, for
    // history.
    // FB Changed (20261220): the app version is 0.0.5 now, so the version
    // text and tooltip show 0.0.5. The old lines are kept, commented, for
    // history.
    // FB Changed (20261221): the app version is 0.0.6 now, so the version
    // text and tooltip show 0.0.6. The old lines are kept, commented, for
    // history.
    // FB Changed (20261221): the app version is 0.0.7 now, so the version
    // text and tooltip show 0.0.7. The old lines are kept, commented, for
    // history.
    // FB Changed (20261221): the app version is 0.0.8 now, so the version
    // text and tooltip show 0.0.8. The old lines are kept, commented, for
    // history.
    // FB Changed (20261221): the app version is 0.0.9 now, so the version
    // text and tooltip show 0.0.9. The old lines are kept, commented, for
    // history.
    // FB Changed (20261221): the app version is 0.0.10 now, so the version
    // text and tooltip show 0.0.10. The old lines are kept, commented, for
    // history.
    // expect(appVersionWithStage, 'v0.0.1 Alpha');
    // expect(appVersionWithStage, 'v0.0.2 Alpha');
    // expect(appVersionWithStage, 'v0.0.3 Alpha');
    // expect(appVersionWithStage, 'v0.0.4 Alpha');
    // expect(appVersionWithStage, 'v0.0.5 Alpha');
    // expect(appVersionWithStage, 'v0.0.6 Alpha');
    // expect(appVersionWithStage, 'v0.0.7 Alpha');
    // expect(appVersionWithStage, 'v0.0.8 Alpha');
    // expect(appVersionWithStage, 'v0.0.9 Alpha');
    // FB Changed (20261222): the app version is 0.5.0 Beta now. The old line is
    // kept, commented, for history.
    // expect(appVersionWithStage, 'v0.0.10 Alpha');
    // FB Changed (20261222): the app version is 0.5.1 now, so it shows v0.5.1 Beta and 0.5.2 is the next update. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.5.0 Beta');
    // FB Changed (20261222): the app version is 0.6.0 now, so it shows v0.6.0 Beta and 0.6.1 is the next update. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.5.1 Beta');
    // FB Changed (20261222): the app version is 0.6.1 now, so it shows v0.6.1 Beta and 0.6.2 is the next update. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.6.0 Beta');
    // FB Changed (20261223): the app version is 0.6.2 now, so it shows v0.6.2 Beta and 0.6.3 is the next update. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.6.1 Beta');
    // FB Changed (20261223): the app version is 0.6.3 now, so it shows v0.6.3 Beta and 0.6.4 is the next update. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.6.2 Beta');
    // FB Changed (20261224): the app version is 0.6.4 now, so it shows v0.6.4 Beta and 0.6.5 is the next update. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.6.3 Beta');
    // FB Changed (20261224): the app version is 0.6.5 now, so it shows v0.6.5 Beta and 0.6.6 is the next update. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.6.4 Beta');
    // FB Changed (20261224): the app version is 0.6.6 now, so it shows v0.6.6 Beta and 0.6.7 is the next update. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.6.5 Beta');
    // FB Changed (20261224): the app version is 0.6.7 now, so it shows v0.6.7 Beta and 0.6.8 is the next update. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.6.6 Beta');
    // FB Changed (20261225): the app version is 0.7.0 now, so it shows v0.7.0 Beta. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.6.7 Beta');
    // FB Changed (20261225): the app version is 0.7.1 now, so it shows v0.7.1 Beta. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.7.0 Beta');
    // FB Changed (20261225): the app version is 0.7.2 now, so it shows v0.7.2 Beta. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.7.1 Beta');
    // FB Changed (20261225): the app version is 0.7.3 now, so it shows v0.7.3 Beta. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.7.2 Beta');
    // FB Changed (20261225): the app version is 0.7.4 now, so it shows v0.7.4 Beta. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.7.3 Beta');
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.7.4 Beta');
    // FB Changed (20261227): the app version is 0.8.1 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.8.0 Beta');
    // FB Changed (20261227): the app version is 0.8.2 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.8.1 Beta');
    // FB Changed (20261228): the app version is 0.8.3 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.8.2 Beta');
    // FB Changed (20261229): the app version is 0.8.4 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.8.3 Beta');
    // FB Changed (20261229): the app version is 0.8.5 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.8.4 Beta');
    // FB Changed (20261230): the app version is 0.8.6 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.8.5 Beta');
    // FB Changed (20261230): the app version is 0.8.7 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.8.6 Beta');
    // FB Changed (20261231): the app version is 0.8.8 now, so the version label changes. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.8.7 Beta');
    // FB Changed (20261231): the app version is 0.8.9 now, so the version label changes. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.8.8 Beta');
    // FB Changed (20270101): the app version is 0.8.10 now, so the version label changes. The old line is kept, commented, for history.
    // expect(appVersionWithStage, 'v0.8.9 Beta');
    expect(appVersionWithStage, 'v0.8.10 Beta');
    // expect(appVersionTooltip, 'Tempest Dashboard v0.0.1 Alpha');
    // expect(appVersionTooltip, 'Tempest Dashboard v0.0.2 Alpha');
    // expect(appVersionTooltip, 'Tempest Dashboard v0.0.3 Alpha');
    // expect(appVersionTooltip, 'Tempest Dashboard v0.0.4 Alpha');
    // expect(appVersionTooltip, 'Tempest Dashboard v0.0.5 Alpha');
    // expect(appVersionTooltip, 'Tempest Dashboard v0.0.6 Alpha');
    // expect(appVersionTooltip, 'Tempest Dashboard v0.0.7 Alpha');
    // expect(appVersionTooltip, 'Tempest Dashboard v0.0.8 Alpha');
    // FB Changed (20261221): the app version is 0.0.10 now, so the tooltip
    // shows 0.0.10. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.0.9 Alpha');
    // FB Changed (20261222): the app version is 0.5.0 Beta now. The old line is
    // kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.0.10 Alpha');
    // FB Changed (20261222): the app version is 0.5.1 now, so it shows v0.5.1 Beta and 0.5.2 is the next update. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.5.0 Beta');
    // FB Changed (20261222): the app version is 0.6.0 now, so it shows v0.6.0 Beta and 0.6.1 is the next update. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.5.1 Beta');
    // FB Changed (20261222): the app version is 0.6.1 now, so it shows v0.6.1 Beta and 0.6.2 is the next update. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.6.0 Beta');
    // FB Changed (20261223): the app version is 0.6.2 now, so it shows v0.6.2 Beta and 0.6.3 is the next update. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.6.1 Beta');
    // FB Changed (20261223): the app version is 0.6.3 now, so it shows v0.6.3 Beta and 0.6.4 is the next update. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.6.2 Beta');
    // FB Changed (20261224): the app version is 0.6.4 now, so the tooltip shows v0.6.4 Beta and 0.6.5 is the next update. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.6.3 Beta');
    // FB Changed (20261224): the app version is 0.6.5 now, so the tooltip shows v0.6.5 Beta and 0.6.6 is the next update. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.6.4 Beta');
    // FB Changed (20261224): the app version is 0.6.6 now, so the tooltip shows v0.6.6 Beta and 0.6.7 is the next update. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.6.5 Beta');
    // FB Changed (20261224): the app version is 0.6.7 now, so the tooltip shows v0.6.7 Beta and 0.6.8 is the next update. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.6.6 Beta');
    // FB Changed (20261225): the app version is 0.7.0 now, so the tooltip shows v0.7.0 Beta. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.6.7 Beta');
    // FB Changed (20261225): the app version is 0.7.1 now, so the tooltip shows v0.7.1 Beta. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.7.0 Beta');
    // FB Changed (20261225): the app version is 0.7.2 now, so the tooltip shows v0.7.2 Beta. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.7.1 Beta');
    // FB Changed (20261225): the app version is 0.7.3 now, so the tooltip shows v0.7.3 Beta. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.7.2 Beta');
    // FB Changed (20261225): the app version is 0.7.4 now, so the tooltip shows v0.7.4 Beta. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.7.3 Beta');
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.7.4 Beta');
    // FB Changed (20261227): the app version is 0.8.1 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.8.0 Beta');
    // FB Changed (20261227): the app version is 0.8.2 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.8.1 Beta');
    // FB Changed (20261228): the app version is 0.8.3 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.8.2 Beta');
    // FB Changed (20261229): the app version is 0.8.4 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.8.3 Beta');
    // FB Changed (20261229): the app version is 0.8.5 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.8.4 Beta');
    // FB Changed (20261230): the app version is 0.8.6 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.8.5 Beta');
    // FB Changed (20261230): the app version is 0.8.7 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.8.6 Beta');
    // FB Changed (20261231): the app version is 0.8.8 now, so the tooltip changes. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.8.7 Beta');
    // FB Changed (20261231): the app version is 0.8.9 now, so the tooltip changes. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.8.8 Beta');
    // FB Changed (20270101): the app version is 0.8.10 now, so the tooltip changes. The old line is kept, commented, for history.
    // expect(appVersionTooltip, 'Tempest Dashboard v0.8.9 Beta');
    expect(appVersionTooltip, 'Tempest Dashboard v0.8.10 Beta');
  });

  test('the app version matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match, isNotNull);
    expect(match!.group(1), appVersion);
    expect(match.group(2), appBuild);
  });

  // FB Changed (20261217): the build commit comes from the APP_COMMIT define.
  // The label shows the commit, or "unknown" for a build without the define.
  test('the build commit label and license text show the commit', () {
    if (appCommit.isEmpty) {
      expect(appCommitLabel, 'unknown');
    } else {
      expect(appCommitLabel, appCommit);
    }
    expect(
      appLicenseLegalese,
      'Licensed under the GNU General Public License v3.0.\n'
      'Commit: $appCommitLabel',
    );
  });

  test('a newer version is found for an update', () {
    expect(isNewerVersion('1.0.1'), isTrue);
    expect(isNewerVersion('1.1.0'), isTrue);
    expect(isNewerVersion('2.0.0'), isTrue);
    expect(isNewerVersion('1.0.0.1'), isTrue);
    expect(isNewerVersion('v1.2.3'), isTrue);
    expect(isNewerVersion('1.2.3+7'), isTrue);
    // FB Changed (20261216): the default current version is 0.0.1 now, so the
    // same-version checks pass 1.0.0 as the current version. The old lines
    // are kept, commented, for history.
    // expect(isNewerVersion('1.0.0'), isFalse);
    // expect(isNewerVersion('1.0'), isFalse);
    // expect(isNewerVersion('0.9.9'), isFalse);
    expect(isNewerVersion('1.0.0', current: '1.0.0'), isFalse);
    expect(isNewerVersion('1.0', current: '1.0.0'), isFalse);
    expect(isNewerVersion('0.9.9', current: '1.0.0'), isFalse);
    expect(isNewerVersion('0.0.1'), isFalse);
    expect(isNewerVersion('0.0.0'), isFalse);
    // FB Changed (20261217): the app version is 0.0.2 now, so 0.0.2 is not an
    // update and 0.0.3 is. The old line is kept, commented, for history.
    // FB Changed (20261217): the app version is 0.0.3 now, so 0.0.3 is not an
    // update and 0.0.4 is. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.0.2'), isTrue);
    expect(isNewerVersion('0.0.2'), isFalse);
    // expect(isNewerVersion('0.0.3'), isTrue);
    // FB Changed (20261218): the app version is 0.0.4 now, so 0.0.4 is not an
    // update and 0.0.5 is. The old lines are kept, commented, for history.
    // FB Changed (20261220): the app version is 0.0.5 now, so 0.0.5 is not an
    // update and 0.0.6 is. The old lines are kept, commented, for history.
    // FB Changed (20261221): the app version is 0.0.6 now, so 0.0.6 is not an
    // update and 0.0.7 is. The old lines are kept, commented, for history.
    // FB Changed (20261221): the app version is 0.0.7 now, so 0.0.7 is not an
    // update and 0.0.8 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.0.3'), isFalse);
    // expect(isNewerVersion('0.0.4'), isTrue);
    // expect(isNewerVersion('0.0.4'), isFalse);
    // expect(isNewerVersion('0.0.5'), isTrue);
    // expect(isNewerVersion('0.0.5'), isFalse);
    // expect(isNewerVersion('0.0.6'), isTrue);
    // expect(isNewerVersion('0.0.6'), isFalse);
    // expect(isNewerVersion('0.0.7'), isTrue);
    expect(isNewerVersion('0.0.7'), isFalse);
    // FB Changed (20261221): the app version is 0.0.8 now, so 0.0.8 is not an
    // update and 0.0.9 is. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.0.8'), isTrue);
    expect(isNewerVersion('0.0.8'), isFalse);
    // FB Changed (20261221): the app version is 0.0.9 now, so 0.0.9 is not an
    // update and 0.0.10 is. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.0.9'), isTrue);
    expect(isNewerVersion('0.0.9'), isFalse);
    // FB Changed (20261221): the app version is 0.0.10 now, so 0.0.10 is not
    // an update and 0.0.11 is. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.0.10'), isTrue);
    expect(isNewerVersion('0.0.10'), isFalse);
    // FB Changed (20261222): the app version is 0.5.0 now, so 0.5.0 is not
    // an update and 0.5.1 is. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.0.11'), isTrue);
    expect(isNewerVersion('0.0.11'), isFalse);
    // FB Changed (20261222): the app version is 0.5.1 now, so it shows v0.5.1 Beta and 0.5.2 is the next update. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.5.0'), isFalse);
    // FB Changed (20261222): the app version is 0.6.0 now, so 0.6.0 is not an update and 0.6.1 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.5.1'), isFalse);
    expect(isNewerVersion('0.6.0'), isFalse);
    // expect(isNewerVersion('0.5.1'), isTrue);
    // FB Changed (20261222): the version is 0.6.1 now. The old line is kept,
    // commented, for history.
    // expect(isNewerVersion('0.5.2'), isTrue);
    // FB Changed (20261222): the app version is 0.6.1 now, so 0.6.1 is not an update and 0.6.2 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.6.0'), isFalse);
    // FB Changed (20261223): the app version is 0.6.2 now, so 0.6.2 is not an update and 0.6.3 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.6.1'), isFalse);
    // expect(isNewerVersion('0.6.1'), isTrue);
    // expect(isNewerVersion('0.6.2'), isTrue);
    // FB Changed (20261223): the app version is 0.6.3 now, so 0.6.3 is not an update and 0.6.4 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.6.2'), isFalse);
    // expect(isNewerVersion('0.6.3'), isTrue);
    // FB Changed (20261224): the app version is 0.6.4 now, so 0.6.4 is not an update and 0.6.5 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.6.3'), isFalse);
    // expect(isNewerVersion('0.6.4'), isTrue);
    // FB Changed (20261224): the app version is 0.6.5 now, so 0.6.5 is not an update and 0.6.6 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.6.4'), isFalse);
    // expect(isNewerVersion('0.6.5'), isTrue);
    // FB Changed (20261224): the app version is 0.6.6 now, so 0.6.6 is not an update and 0.6.7 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.6.5'), isFalse);
    // expect(isNewerVersion('0.6.6'), isTrue);
    // FB Changed (20261224): the app version is 0.6.7 now, so 0.6.7 is not an update and 0.6.8 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.6.6'), isFalse);
    // expect(isNewerVersion('0.6.7'), isTrue);
    // FB Changed (20261225): the app version is 0.7.0 now, so 0.7.0 is not an update and 0.7.1 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.6.7'), isFalse);
    // expect(isNewerVersion('0.6.8'), isTrue);
    // FB Changed (20261225): the app version is 0.7.1 now, so 0.7.1 is not an update and 0.7.2 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.7.0'), isFalse);
    // expect(isNewerVersion('0.7.1'), isTrue);
    // FB Changed (20261225): the app version is 0.7.2 now, so 0.7.2 is not an update and 0.7.3 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.7.1'), isFalse);
    // expect(isNewerVersion('0.7.2'), isTrue);
    // FB Changed (20261225): the app version is 0.7.3 now, so 0.7.3 is not an update and 0.7.4 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.7.2'), isFalse);
    // expect(isNewerVersion('0.7.3'), isTrue);
    // FB Changed (20261225): the app version is 0.7.4 now, so 0.7.4 is not an update and 0.7.5 is. The old lines are kept, commented, for history.
    // expect(isNewerVersion('0.7.3'), isFalse);
    // expect(isNewerVersion('0.7.4'), isTrue);
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.7.4'), isFalse);
    // FB Changed (20261227): the app version is 0.8.1 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.0'), isFalse);
    // FB Changed (20261227): the app version is 0.8.2 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.1'), isFalse);
    // FB Changed (20261228): the app version is 0.8.3 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.2'), isFalse);
    // FB Changed (20261229): the app version is 0.8.4 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.3'), isFalse);
    // FB Changed (20261229): the app version is 0.8.5 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.4'), isFalse);
    // FB Changed (20261230): the app version is 0.8.6 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.5'), isFalse);
    // FB Changed (20261230): the app version is 0.8.7 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.6'), isFalse);
    // FB Changed (20261231): the app version is 0.8.8 now. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.7'), isFalse);
    // FB Changed (20261231): the app version is 0.8.9 now. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.8'), isFalse);
    // FB Changed (20270101): the app version is 0.8.10 now. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.9'), isFalse);
    expect(isNewerVersion('0.8.10'), isFalse);
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.7.5'), isTrue);
    // FB Changed (20261227): the app version is 0.8.1 now, so the next newer patch is 0.8.2. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.1'), isTrue);
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.2'), isTrue);
    // FB Changed (20261228): the app version is 0.8.3 now, so the demo update is 0.8.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.3'), isTrue);
    // FB Changed (20261229): the app version is 0.8.4 now, so the demo update is 0.8.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.4'), isTrue);
    // FB Changed (20261229): the app version is 0.8.5 now, so the demo update is 0.8.6 to stay newer than the app. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.5'), isTrue);
    // FB Changed (20261230): the app version is 0.8.6 now, so the demo update is 0.8.7 to stay newer than the app. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.6'), isTrue);
    // FB Changed (20261230): the app version is 0.8.7 now, so the demo update is 0.8.8 to stay newer than the app. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.7'), isTrue);
    // FB Changed (20261231): the app version is 0.8.8 now, so the next patch is 0.8.9. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.8'), isTrue);
    // FB Changed (20261231): the app version is 0.8.9 now, so the next patch is 0.8.10. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.9'), isTrue);
    // FB Changed (20270101): the app version is 0.8.10 now, so the next patch is 0.8.11. The old line is kept, commented, for history.
    // expect(isNewerVersion('0.8.10'), isTrue);
    expect(isNewerVersion('0.8.11'), isTrue);
    expect(isNewerVersion('bad'), isFalse);
    expect(isNewerVersion(''), isFalse);
    expect(isNewerVersion('1.-1.0'), isFalse);
    expect(isNewerVersion('1.0.0', current: '2.0.0'), isFalse);
    expect(isNewerVersion('1.1', current: '1.0.9'), isTrue);
  });

  // FB Changed (20261215): the top bar shows the app name when the station
  // has no name, and the version sits in the caption on the right.
  // FB Changed (20261216): the top bar now shows the version with its release
  // stage. The old test name is kept, commented, for history.
  // testWidgets('the dashboard caption shows the app name and version', (
  testWidgets('the dashboard top bar shows the app name, version and stage', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_caption');
    addTearDown(() => support.deleteSync(recursive: true));
    for (final name in <String>['layouts', 'themes', 'sources', 'secrets', 'logs']) {
      Directory('${support.path}/$name').createSync(recursive: true);
    }
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    // A spacer tile is enough to draw the dashboard and its caption.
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
    // No station name is set, so the caption shows the app name.
    expect(find.text('Tempest Dashboard'), findsOneWidget);
    // The version sits in the caption, with the full name and version in its
    // tooltip.
    // FB Changed (20261216): the version text now adds the release stage,
    // and the hover text gives the app name, version and stage. The old
    // checks are kept, commented, for history.
    // expect(find.text(appVersionLabel), findsOneWidget);
    // expect(find.byTooltip(appCaption), findsOneWidget);
    expect(find.text(appVersionWithStage), findsOneWidget);
    // FB Changed (20261216): the stage for 0.0.1 is "Alpha" now. The old
    // check is kept, commented, for history.
    // expect(find.text('v0.0.1 Beta'), findsOneWidget);
    // FB Changed (20261217): the version is 0.0.2 now. The old line is kept,
    // commented, for history.
    // FB Changed (20261217): the version is 0.0.3 now. The old line is kept,
    // commented, for history.
    // FB Changed (20261218): the version is 0.0.4 now. The old line is kept,
    // commented, for history.
    // FB Changed (20261220): the version is 0.0.5 now. The old line is kept,
    // commented, for history.
    // FB Changed (20261221): the version is 0.0.6 now. The old line is kept,
    // commented, for history.
    // FB Changed (20261221): the version is 0.0.7 now. The old line is kept,
    // commented, for history.
    // FB Changed (20261221): the version is 0.0.8 now. The old line is kept,
    // commented, for history.
    // FB Changed (20261221): the version is 0.0.9 now. The old line is kept,
    // commented, for history.
    // FB Changed (20261221): the version is 0.0.10 now. The old line is kept,
    // commented, for history.
    // expect(find.text('v0.0.1 Alpha'), findsOneWidget);
    // expect(find.text('v0.0.2 Alpha'), findsOneWidget);
    // expect(find.text('v0.0.3 Alpha'), findsOneWidget);
    // expect(find.text('v0.0.4 Alpha'), findsOneWidget);
    // expect(find.text('v0.0.5 Alpha'), findsOneWidget);
    // expect(find.text('v0.0.6 Alpha'), findsOneWidget);
    // expect(find.text('v0.0.7 Alpha'), findsOneWidget);
    // expect(find.text('v0.0.8 Alpha'), findsOneWidget);
    // expect(find.text('v0.0.9 Alpha'), findsOneWidget);
    // FB Changed (20261222): the version is 0.5.0 Beta now. The old line is
    // kept, commented, for history.
    // expect(find.text('v0.0.10 Alpha'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.5.1 now, so it shows v0.5.1 Beta and 0.5.2 is the next update. The old line is kept, commented, for history.
    // expect(find.text('v0.5.0 Beta'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.6.0 now, so it shows v0.6.0 Beta and 0.6.1 is the next update. The old line is kept, commented, for history.
    // expect(find.text('v0.5.1 Beta'), findsOneWidget);
    // FB Changed (20261222): the app version is 0.6.1 now, so it shows v0.6.1 Beta and 0.6.2 is the next update. The old line is kept, commented, for history.
    // expect(find.text('v0.6.0 Beta'), findsOneWidget);
    // FB Changed (20261223): the app version is 0.6.2 now, so it shows v0.6.2 Beta and 0.6.3 is the next update. The old line is kept, commented, for history.
    // expect(find.text('v0.6.1 Beta'), findsOneWidget);
    // FB Changed (20261223): the app version is 0.6.3 now, so it shows v0.6.3 Beta and 0.6.4 is the next update. The old line is kept, commented, for history.
    // expect(find.text('v0.6.2 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.4 now, so the top bar shows v0.6.4 Beta. The old line is kept, commented, for history.
    // expect(find.text('v0.6.3 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.5 now, so the top bar shows v0.6.5 Beta. The old line is kept, commented, for history.
    // expect(find.text('v0.6.4 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.6 now, so the top bar shows v0.6.6 Beta. The old line is kept, commented, for history.
    // expect(find.text('v0.6.5 Beta'), findsOneWidget);
    // FB Changed (20261224): the app version is 0.6.7 now, so the top bar shows v0.6.7 Beta. The old line is kept, commented, for history.
    // expect(find.text('v0.6.6 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.0 now, so the top bar shows v0.7.0 Beta. The old line is kept, commented, for history.
    // expect(find.text('v0.6.7 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.1 now, so the top bar shows v0.7.1 Beta. The old line is kept, commented, for history.
    // expect(find.text('v0.7.0 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.2 now, so the top bar shows v0.7.2 Beta. The old line is kept, commented, for history.
    // expect(find.text('v0.7.1 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.3 now, so the top bar shows v0.7.3 Beta. The old line is kept, commented, for history.
    // expect(find.text('v0.7.2 Beta'), findsOneWidget);
    // FB Changed (20261225): the app version is 0.7.4 now, so the top bar shows v0.7.4 Beta. The old line is kept, commented, for history.
    // expect(find.text('v0.7.3 Beta'), findsOneWidget);
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('v0.7.4 Beta'), findsOneWidget);
    // FB Changed (20261227): the app version is 0.8.1 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('v0.8.0 Beta'), findsOneWidget);
    // FB Changed (20261227): the app version is 0.8.2 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('v0.8.1 Beta'), findsOneWidget);
    // FB Changed (20261228): the app version is 0.8.3 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('v0.8.2 Beta'), findsOneWidget);
    // FB Changed (20261229): the app version is 0.8.4 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('v0.8.3 Beta'), findsOneWidget);
    // FB Changed (20261229): the app version is 0.8.5 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('v0.8.4 Beta'), findsOneWidget);
    // FB Changed (20261230): the app version is 0.8.6 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('v0.8.5 Beta'), findsOneWidget);
    // FB Changed (20261230): the app version is 0.8.7 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(find.text('v0.8.6 Beta'), findsOneWidget);
    // FB Changed (20261231): the app version is 0.8.8 now, so the top bar label changes. The old line is kept, commented, for history.
    // expect(find.text('v0.8.7 Beta'), findsOneWidget);
    // FB Changed (20261231): the app version is 0.8.9 now, so the top bar label changes. The old line is kept, commented, for history.
    // expect(find.text('v0.8.8 Beta'), findsOneWidget);
    // FB Changed (20270101): the app version is 0.8.10 now, so the top bar label changes. The old line is kept, commented, for history.
    // expect(find.text('v0.8.9 Beta'), findsOneWidget);
    expect(find.text('v0.8.10 Beta'), findsOneWidget);
    expect(find.byTooltip(appVersionTooltip), findsOneWidget);
    // Remove the screen, so the clock timer stops before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
