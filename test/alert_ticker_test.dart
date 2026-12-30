// Tempest Dashboard
// FB Changed (20261222): added these tests for the footer alert ticker, the
// alert list dialog, the saved ticker option and the alert type counts. No
// network or browser is used.

// FB Changed (20261222): the station change test also uses an alert client,
// the WeatherFlow client, HTTP mocks and a memory update cache. No real
// network is used.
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
import 'package:tempest_dashboard/core/paths.dart';
// FB Changed (20261224): the config footer test uses the health registry type
// and states directly.
import 'package:tempest_dashboard/core/health.dart';
// FB Changed (20261230): the Copy status test writes and reads the app log.
// This import line is new.
import 'package:tempest_dashboard/core/log.dart';
import 'package:tempest_dashboard/core/profile.dart';
// FB Changed (20261228): the live WebSocket row test formats retry and live
// times with the shared clock helper. This import line is new.
import 'package:tempest_dashboard/core/time_format.dart';
// FB Changed (20261230): the per-source retry test adds a saved weather station
// source to the profile. This import line is new.
import 'package:tempest_dashboard/core/weather_station_source.dart';
import 'package:tempest_dashboard/data/sources/alerts.dart';
// FB Changed (20261222): the memory update cache type lives in update_cache.
import 'package:tempest_dashboard/data/update/update_cache.dart';
import 'package:tempest_dashboard/data/update/update_client.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
// FB Changed (20261230): the Data status recovery test wraps the dashboard in
// SettingsScope to check Open Settings. This import line is new.
import 'package:tempest_dashboard/app/app.dart';
import 'package:tempest_dashboard/ui/alerts/alert_ticker.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';
import 'package:tempest_dashboard/ui/shell/dashboard.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';
// FB Changed (20261228): import the shared next patch helper, so the demo
// update stays newer than the app after a release bump.
import 'version_test_support.dart';

// FB Changed (20261222): the station change test needs no update cache file.
class _MemoryUpdateCache extends UpdateCache {
  _MemoryUpdateCache() : super(File('tempest_alert_memory_cache.json'));

  UpdateSnapshot? saved;

  @override
  Future<UpdateSnapshot?> read() async => saved;

  @override
  Future<void> write(UpdateSnapshot snapshot) async {
    saved = snapshot;
  }
}

// FB Changed (20261222): a controller with a layout that has no Alerts tile,
// so the ticker tests prove the footer works without that tile.
// FB Changed (20261226): the ticker now follows the Alerts tiles. The test
// layout puts an Alerts tile on the second page, so the first page stays
// empty for the dialog tests, and the profile has the default location that
// the tile uses. The old helper note is kept, commented, for history.
AppController _controller(Directory support) {
  for (final name in <String>[
    'layouts',
    'themes',
    'sources',
    'secrets',
    'logs',
  ]) {
    Directory('${support.path}/$name').createSync(recursive: true);
  }
  final controller = AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
  );
  // FB Changed (20261226): the Alerts tile on page two uses this default
  // location, the same point the test alerts are written to.
  controller.profile
    ..latitude = 40.0
    ..longitude = -89.0;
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
      // FB Changed (20261226): the Alerts tile that feeds the footer ticker.
      // It sits on the second page so the first page keeps its old look.
      // FB Changed (20261226): the page name avoids the text 'Alerts' and the
      // text 'age ' so the old dashboard checks keep working.
      PageSpec(
        id: 'alerts-page',
        name: 'Second',
        tiles: <TileSpec>[
          TileSpec(
            id: 'alerts',
            type: 'alerts',
            title: 'Alerts',
            x: 0,
            y: 0,
            w: 12,
            h: 5,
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

// FB Changed (20261222): the three test alerts cover a warning, a watch and
// an advisory with different issue times.
List<WeatherAlert> _alerts() {
  return <WeatherAlert>[
    WeatherAlert(
      id: 'watch',
      title: 'Winter Storm Watch',
      severity: 'Moderate',
      source: 'NWS',
      event: 'Winter Storm Watch',
      sent: DateTime.utc(2026, 12, 22, 8),
      // FB Changed (20261222): each sample alert carries the covered area,
      // full warning text and safety steps for the dialog and tile tests.
      // FB Changed (20261230): the sample watch ends in the future, so the
      // active-only alert filter keeps it. The old fixed end time is kept,
      // commented, for history.
      // ends: DateTime.utc(2026, 12, 23, 12),
      // FB Changed (20261230): use a fixed far future end time, so the sample
      // watch stays active on every run without a run time clock. The old
      // relative end line is kept, commented, for history.
      // ends: DateTime.now().toUtc().add(const Duration(hours: 12)),
      ends: DateTime.utc(2099, 1, 1, 12),
      area: 'Central Pennsylvania',
      description: 'Heavy snow possible Wednesday night.',
      instruction: 'Monitor later forecasts.',
      // FB Changed (20261222): the issuing office and official page let the
      // dialog tests check both details.
      senderName: 'NWS State College PA',
      url: 'https://www.weather.gov/',
    ),
    WeatherAlert(
      id: 'warning',
      title: 'Flood Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Flood Warning',
      sent: DateTime.utc(2026, 12, 22, 12),
      area: 'Blair County',
      description: 'Flooding in low-lying areas is expected.',
      instruction: 'Turn around, don\'t drown.',
      senderName: 'NWS State College PA',
      url: 'https://www.weather.gov/',
    ),
    WeatherAlert(
      id: 'advisory',
      title: 'Wind Advisory',
      severity: 'Moderate',
      source: 'NWS',
      event: 'Wind Advisory',
      sent: DateTime.utc(2026, 12, 22, 10),
      area: 'Allegheny Front',
      description: 'West winds 20 to 30 mph are expected.',
      instruction: 'Secure outdoor objects.',
      senderName: 'NWS Pittsburgh PA',
      url: 'https://www.weather.gov/',
    ),
  ];
}

// FB Changed (20261228): the demo update uses the next patch version after
// the running app, so a release bump does not need edits in this file.
final String _nextVersion = nextPatchVersion();

// FB Changed (20261222): a small update object proves the ticker stays left of
// the Click to update link on a narrow Pi sized window.
// FB Changed (20261228): the demo update now uses the next patch version
// helper, so it is final and not const. The old line is kept, commented,
// for history.
// const UpdateInfo _demoUpdate = UpdateInfo(
final UpdateInfo _demoUpdate = UpdateInfo(
  // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
  // tag: 'v0.5.1-beta',
  // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old lines are kept, commented, for history.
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
  // tag: 'v0.6.6-beta',
  // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
  // tag: 'v0.6.7-beta',
  // FB Changed (20261225): the app version is 0.7.0 now, so the demo update is 0.7.1 to stay newer than the app. The old line is kept, commented, for history.
  // tag: 'v0.6.8-beta',
  // FB Changed (20261225): the app version is 0.7.1 now, so the demo update is 0.7.2 to stay newer than the app. The old line is kept, commented, for history.
  // tag: 'v0.7.1-beta',
  // FB Changed (20261225): the app version is 0.7.2 now, so the demo update is 0.7.3 to stay newer than the app. The old line is kept, commented, for history.
  // tag: 'v0.7.2-beta',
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
  // version: '0.5.1',
  // FB Changed (20261222): the version is 0.6.1 now. The old line is kept,
  // commented, for history.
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
  // version: '0.6.6',
  // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
  // version: '0.6.7',
  // FB Changed (20261225): the app version is 0.7.0 now, so the demo update is 0.7.1 to stay newer than the app. The old line is kept, commented, for history.
  // version: '0.6.8',
  // FB Changed (20261225): the app version is 0.7.1 now, so the demo update is 0.7.2 to stay newer than the app. The old line is kept, commented, for history.
  // version: '0.7.1',
  // FB Changed (20261225): the app version is 0.7.2 now, so the demo update is 0.7.3 to stay newer than the app. The old line is kept, commented, for history.
  // version: '0.7.2',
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
  notes: 'Test update',
  releasePageUrl:
      // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.5.1-beta',
      // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.5.2-beta',
      // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.1-beta',
      // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.2-beta',
      // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.3-beta',
      // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.4-beta',
      // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.5-beta',
      // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.6-beta',
      // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.7-beta',
      // FB Changed (20261225): the app version is 0.7.0 now, so the demo update is 0.7.1 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.6.8-beta',
      // FB Changed (20261225): the app version is 0.7.1 now, so the demo update is 0.7.2 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.7.1-beta',
      // FB Changed (20261225): the app version is 0.7.2 now, so the demo update is 0.7.3 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.7.2-beta',
      // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.7.3-beta',
      // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.7.4-beta',
      // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.7.5-beta',
      // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.8.1-beta',
      // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.8.2-beta',
      // FB Changed (20261228): build the release page URL from the shared next
      // patch helper. The old line is kept, commented, for history.
      // 'https://github.com/blainejt/TempestDashboard/releases/tag/v0.8.3-beta',
      'https://github.com/blainejt/TempestDashboard/releases/tag/v$_nextVersion-beta',
  asset: UpdateAsset(
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo update is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // name: 'tempest-dashboard-0.5.1-windows-x64.zip',
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo update is 0.6.1 to stay newer than the app. The old lines are kept, commented, for history.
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
    // name: 'tempest-dashboard-0.6.6-windows-x64.zip',
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // name: 'tempest-dashboard-0.6.7-windows-x64.zip',
    // FB Changed (20261225): the app version is 0.7.0 now, so the demo update is 0.7.1 to stay newer than the app. The old line is kept, commented, for history.
    // name: 'tempest-dashboard-0.6.8-windows-x64.zip',
    // FB Changed (20261225): the app version is 0.7.1 now, so the demo update is 0.7.2 to stay newer than the app. The old line is kept, commented, for history.
    // name: 'tempest-dashboard-0.7.1-windows-x64.zip',
    // FB Changed (20261225): the app version is 0.7.2 now, so the demo update is 0.7.3 to stay newer than the app. The old line is kept, commented, for history.
    // name: 'tempest-dashboard-0.7.2-windows-x64.zip',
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
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.5.1-beta/tempest-dashboard-0.5.1-windows-x64.zip',
    // FB Changed (20261222): the version is 0.6.1 now. The old line is kept,
    // commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.5.2-beta/tempest-dashboard-0.5.2-windows-x64.zip',
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo update is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.1-beta/tempest-dashboard-0.6.1-windows-x64.zip',
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo update is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.2-beta/tempest-dashboard-0.6.2-windows-x64.zip',
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo update is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.3-beta/tempest-dashboard-0.6.3-windows-x64.zip',
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo update is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.4-beta/tempest-dashboard-0.6.4-windows-x64.zip',
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo update is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.5-beta/tempest-dashboard-0.6.5-windows-x64.zip',
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo update is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.6-beta/tempest-dashboard-0.6.6-windows-x64.zip',
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo update is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.7-beta/tempest-dashboard-0.6.7-windows-x64.zip',
    // FB Changed (20261225): the app version is 0.7.0 now, so the demo update is 0.7.1 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.6.8-beta/tempest-dashboard-0.6.8-windows-x64.zip',
    // FB Changed (20261225): the app version is 0.7.1 now, so the demo update is 0.7.2 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.7.1-beta/tempest-dashboard-0.7.1-windows-x64.zip',
    // FB Changed (20261225): the app version is 0.7.2 now, so the demo update is 0.7.3 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.7.2-beta/tempest-dashboard-0.7.2-windows-x64.zip',
    // FB Changed (20261225): the app version is 0.7.3 now, so the demo update is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.7.3-beta/tempest-dashboard-0.7.3-windows-x64.zip',
    // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.7.4-beta/tempest-dashboard-0.7.4-windows-x64.zip',
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.7.5-beta/tempest-dashboard-0.7.5-windows-x64.zip',
    // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.8.1-beta/tempest-dashboard-0.8.1-windows-x64.zip',
    // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.8.2-beta/tempest-dashboard-0.8.2-windows-x64.zip',
    // FB Changed (20261228): build the download URL from the shared next patch
    // helper. The old line is kept, commented, for history.
    // downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v0.8.3-beta/tempest-dashboard-0.8.3-windows-x64.zip',
    downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/download/v$_nextVersion-beta/tempest-dashboard-$_nextVersion-windows-x64.zip',
    size: 10,
  ),
);

// FB Changed (20261222): mount the dashboard with the supplied controller and
// wait for its first frame. The ticker animates forever, so the tests never
// use pumpAndSettle while the dashboard is on screen.
Future<void> _pumpDashboard(
  WidgetTester tester,
  AppController controller,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        appControllerProvider.overrideWith((ref) => controller),
      ],
      child: const MaterialApp(home: DashboardScreen()),
    ),
  );
  await tester.pump();
}

// FB Changed (20261222): wait for open files to close, then remove a test temp
// folder. A profile save in a widget test can leave a file busy for a moment.
void _cleanUpTemp(Directory support) {
  addTearDown(() async {
    await pumpEventQueue(times: 10);
    for (var attempt = 0; attempt < 10; attempt++) {
      try {
        if (support.existsSync()) {
          support.deleteSync(recursive: true);
        }
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  });
}

void main() {
  // FB Changed (20261222): the footer ticker takes the age and health space,
  // shows only the total count, scrolls newest to oldest and stays left of
  // the update link and scroll bar button. The old wording is kept,
  // commented, for history.
  // FB Changed (20261222): the footer ticker takes the age and health space,
  // shows the total and type counts, scrolls newest to oldest and stays left
  // of the update link and scroll bar button.
  // FB Changed (20261222): the footer badge now shows only the total count,
  // not the type counts.
  // FB Changed (20261226): the ticker follows the Alerts tiles in the layout
  // now, so this test uses a layout with an Alerts tile on the second page.
  // The old test name (without an Alerts tile) is kept, commented, for
  // history.
  // testWidgets('active alerts scroll in the footer without an Alerts tile', (
  testWidgets('active alerts scroll in the footer from the Alerts tile', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_alert_ticker');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support)
      ..alerts = _alerts()
      ..availableUpdate = _demoUpdate;
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);

    expect(find.byKey(const Key('alert-ticker')), findsOneWidget);
    expect(find.text('Alerts'), findsNothing);
    // FB Changed (20261222): the footer badge shows only the total size of
    // the alert list, not the type counts. The old check is kept, commented,
    // for history.
    // expect(
    //   find.text('3 alerts · 1 warning · 1 watch · 1 advisory'),
    //   findsOneWidget,
    // );
    expect(find.text('3 alerts'), findsOneWidget);
    expect(find.textContaining('warnings'), findsNothing);
    // FB Changed (20261222): the badge wraps its short text instead of taking
    // most of the footer width like the old full type summary did.
    final badge = find.ancestor(
      of: find.text('3 alerts'),
      matching: find.byType(Tooltip),
    );
    expect(badge, findsOneWidget);
    expect(tester.getSize(badge).width, lessThan(120));
    expect(find.textContaining('age '), findsNothing);

    final ticker = find.byKey(const Key('alert-ticker'));
    final tickerText = tester.widget<Text>(
      find.descendant(
        of: ticker,
        matching: find.textContaining('WARNING · Flood Warning'),
      ),
    );
    final content = tickerText.data ?? '';
    expect(content.indexOf('Flood Warning'), greaterThanOrEqualTo(0));
    expect(
      content.indexOf('Flood Warning'),
      lessThan(content.indexOf('Wind Advisory')),
    );
    expect(
      content.indexOf('Wind Advisory'),
      lessThan(content.indexOf('Winter Storm Watch')),
    );

    final tickerRect = tester.getRect(ticker);
    final linkRect = tester.getRect(
      find.byKey(const Key('footer-update-link')),
    );
    final toggleRect = tester.getRect(
      find.byKey(const Key('footer-scrollbar-toggle')),
    );
    expect(tickerRect.left, greaterThanOrEqualTo(0));
    expect(tickerRect.right, lessThanOrEqualTo(linkRect.left));
    expect(linkRect.right, lessThanOrEqualTo(toggleRect.left));
    expect(toggleRect.right, lessThanOrEqualTo(760));

    // FB Changed (20261222): the text moves left over time, which proves the
    // scrolling ticker runs and does not sit still.
    final before = tester.getTopLeft(
      find.descendant(
        of: ticker,
        matching: find.textContaining('WARNING · Flood Warning'),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    final after = tester.getTopLeft(
      find.descendant(
        of: ticker,
        matching: find.textContaining('WARNING · Flood Warning'),
      ),
    );
    expect(after.dx, lessThan(before.dx));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): with more than one alert, pressing the ticker
  // opens a dialog with every alert newest first, and the close button
  // returns to the dashboard.
  testWidgets('tapping the ticker opens and closes the alert dialog', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_alert_dialog');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support)..alerts = _alerts();
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('alert-ticker')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('alerts-dialog')), findsOneWidget);
    expect(find.text('Active alerts (3)'), findsOneWidget);
    expect(find.text('Flood Warning'), findsOneWidget);
    expect(find.text('Wind Advisory'), findsOneWidget);
    expect(find.text('Winter Storm Watch'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Flood Warning')).dy,
      lessThan(tester.getTopLeft(find.text('Wind Advisory')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Wind Advisory')).dy,
      lessThan(tester.getTopLeft(find.text('Winter Storm Watch')).dy),
    );

    // FB Changed (20261222): an alert change while the dialog is open refreshes
    // the list. Removing the watch leaves two alerts and no watch row.
    controller.alerts = <WeatherAlert>[
      controller.alerts[1],
      controller.alerts[2],
    ];
    controller.notifyListeners();
    await tester.pump();
    expect(find.text('Active alerts (2)'), findsOneWidget);
    expect(find.text('Winter Storm Watch'), findsNothing);
    expect(find.text('Flood Warning'), findsOneWidget);

    await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('alerts-dialog')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): a single alert still scrolls, and pressing the
  // ticker opens its details dialog. The old comment is kept, commented, for
  // history.
  // FB Changed (20261222): a single alert still scrolls, but the ticker does
  // not open a dialog because there is nothing more to list.
  testWidgets('a single alert does not open the alert dialog', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_alert_one');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support)
      ..alerts = <WeatherAlert>[
        WeatherAlert(
          id: 'one',
          title: 'Flood Warning',
          severity: 'Severe',
          source: 'NWS',
          event: 'Flood Warning',
          sent: DateTime.utc(2026, 12, 22, 12),
          // FB Changed (20261222): the single alert carries details so the
          // ticker tap test can check them.
          area: 'Blair County',
          description: 'Flooding in low-lying areas is expected.',
          instruction: 'Turn around, don\'t drown.',
        ),
      ];
    await _pumpDashboard(tester, controller);
    // FB Changed (20261222): the badge shows the total only. The old line is
    // kept, commented, for history.
    // expect(find.text('1 alert · 1 warning'), findsOneWidget);
    expect(find.text('1 alert'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alert-ticker')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('alerts-dialog')), findsNothing);
    // FB Changed (20261222): one alert opens its details dialog from the
    // ticker, so the full warning text is reachable without an Alerts tile.
    expect(find.byKey(const Key('alert-detail-dialog')), findsOneWidget);
    expect(find.text('Area: Blair County'), findsOneWidget);
    expect(
      find.text('Flooding in low-lying areas is expected.'),
      findsOneWidget,
    );
    expect(find.text('Turn around, don\'t drown.'), findsOneWidget);
    // FB Changed (20261230): when the alert ends, the open detail dialog keeps
    // its title and shows the ended banner. These lines are new.
    controller.alerts = const <WeatherAlert>[];
    controller.notifyListeners();
    await tester.pump();
    expect(find.byKey(const Key('alert-detail-ended')), findsOneWidget);
    expect(find.text('Flood Warning'), findsWidgets);
    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('alert-detail-dialog')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): turning the option off leaves the normal footer
  // with the data age, even while alerts remain active. No footer alert button
  // shows, because the saved switch is the on/off choice for the ticker. The
  // old test did not check the alert button; it stays, commented, for history.
  // // FB Changed (20261222): turning the option off leaves the normal footer
  // // with the data age, even while alerts remain active.
  testWidgets('the ticker hides when the saved option is off', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_alert_off');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support)
      ..alerts = _alerts()
      ..profile.showAlertTicker = false;
    await _pumpDashboard(tester, controller);
    expect(find.byKey(const Key('alert-ticker')), findsNothing);
    expect(find.textContaining('age '), findsOneWidget);
    expect(find.byKey(const Key('footer-scrollbar-toggle')), findsOneWidget);
    // FB Changed (20261222): the Settings switch off means no ticker and no
    // footer alert button.
    expect(find.byKey(const Key('footer-show-ticker')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): the ticker close button hides the ticker for this
  // session and shows the normal footer with the data age. A small alert
  // button in the footer brings the ticker back. The saved Settings switch
  // keeps its value. The old wording is kept, commented, for history.
  // FB Changed (20261222): the ticker close button hides the ticker and shows
  // the normal footer with the data age. A small alert button in the footer
  // brings the ticker back. Both save the Show alert ticker choice.
  testWidgets('the ticker close button hides it and the footer button shows it', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_alert_close');
    _cleanUpTemp(support);
    final controller = _controller(support)..alerts = _alerts();
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);

    expect(find.byKey(const Key('alert-ticker')), findsOneWidget);
    expect(find.byKey(const Key('alert-ticker-close')), findsOneWidget);
    await tester.tap(find.byKey(const Key('alert-ticker-close')));
    await tester.pump();
    expect(find.byKey(const Key('alert-ticker')), findsNothing);
    expect(find.textContaining('age '), findsOneWidget);
    expect(controller.profile.showAlertTicker, isTrue);
    expect(find.byKey(const Key('footer-show-ticker')), findsOneWidget);

    await tester.tap(find.byKey(const Key('footer-show-ticker')));
    await tester.pump();
    expect(find.byKey(const Key('alert-ticker')), findsOneWidget);
    expect(controller.profile.showAlertTicker, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): the data status icon stays in the footer while the
  // ticker covers the health items. Red marks an error such as no internet or
  // an offline Tempest, and amber marks stale data. The icon is display only;
  // the X button shows the full age and health strip, and the normal footer
  // keeps the icon while a source is stale. The old wording is kept, commented,
  // for history.
  // FB Changed (20261222): the data status icon stays in the footer while the
  // ticker covers the health items. Red marks an error such as no internet or
  // an offline Tempest, and amber marks stale data. Pressing the icon shows
  // the full age and health strip, and the normal footer keeps the icon while
  // a source is stale.
  testWidgets('the footer keeps a data status icon beside the ticker', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_alert_health');
    _cleanUpTemp(support);
    final controller = _controller(support)..alerts = _alerts();
    controller.health.ensure('weatherflow', 'WeatherFlow');
    controller.health.ensure('radar', 'Radar');
    controller.health.markError('weatherflow', 'No internet connection.');
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);

    final status = find.byKey(const Key('footer-data-status'));
    expect(status, findsOneWidget);
    expect(
      find.descendant(of: status, matching: find.byIcon(Icons.error_outline)),
      findsOneWidget,
    );
    expect(
      tester.widget<Tooltip>(status).message,
      contains('WeatherFlow error'),
    );

    // FB Changed (20261222): a stale source turns the icon amber and names
    // the source in the tooltip.
    controller.health.markOk('weatherflow', message: 'Live');
    controller.health.markStale('radar', 'No fresh data');
    await tester.pump();
    expect(
      find.descendant(of: status, matching: find.byIcon(Icons.schedule)),
      findsOneWidget,
    );
    expect(tester.widget<Tooltip>(status).message, contains('Radar stale'));

    // FB Changed (20261222): the status icon is display only, so a tap on it
    // never closes the ticker. Only the X button does.
    // FB Changed (20261228): the status icon now opens the Data status dialog
    // with the cause, while the ticker stays open behind it. Close the dialog
    // before the ticker X press. The old tap checks are kept, commented, for
    // history.
    // await tester.tap(status);
    // await tester.pump();
    await tester.tap(status);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('alert-ticker')), findsOneWidget);
    expect(find.byKey(const Key('data-status-dialog')), findsOneWidget);
    expect(find.text('Data status'), findsOneWidget);
    expect(find.text('No fresh data'), findsOneWidget);
    await tester.tap(find.byKey(const Key('data-status-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('data-status-dialog')), findsNothing);

    await tester.tap(find.byKey(const Key('alert-ticker-close')));
    await tester.pump();
    expect(find.byKey(const Key('alert-ticker')), findsNothing);
    expect(find.textContaining('age '), findsOneWidget);
    expect(find.textContaining('Radar stale'), findsOneWidget);
    expect(find.byKey(const Key('footer-data-status')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('footer-data-status')),
        matching: find.byIcon(Icons.schedule),
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261224): the footer hides the local Config files entry while
  // it is healthy. A bad config file takes over the whole footer with a red
  // error bar, even over the alert ticker, and the bar goes away when the
  // config loads again. The old footer showed Config files as a small item.
  testWidgets('a bad config file shows a full footer error bar', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_config_footer');
    _cleanUpTemp(support);
    final controller = _controller(support)
      ..alerts = _alerts()
      ..availableUpdate = _demoUpdate;
    controller.health.ensure('weatherflow', 'WeatherFlow');
    controller.health.markOk('weatherflow', message: 'Live');
    controller.health.ensure('config', 'Config files', monitorStale: false);
    controller.health.markOk(
      'config',
      message: '1 layouts, 1 themes, 1 source files',
    );
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('alert-ticker')), findsOneWidget);
    expect(find.textContaining('Config files'), findsNothing);
    expect(find.byKey(const Key('footer-config-error')), findsNothing);
    expect(find.byKey(const Key('footer-scrollbar-toggle')), findsOneWidget);

    const message =
        'Config file layouts/bad.json is wrong: FormatException: Unexpected character';
    controller.health.markError('config', message);
    await tester.pump();
    expect(tester.takeException(), isNull);
    final bar = find.byKey(const Key('footer-config-error'));
    expect(bar, findsOneWidget);
    expect(
      find.descendant(of: bar, matching: find.byIcon(Icons.error_outline)),
      findsOneWidget,
    );
    expect(find.descendant(of: bar, matching: find.text(message)), findsOneWidget);
    // FB Changed (20261224): the error bar has a gear button that opens
    // Settings for the full Source health message and the Config folder path.
    expect(
      find.byKey(const Key('footer-config-error-open')),
      findsOneWidget,
    );
    expect(find.byTooltip('Open Settings'), findsOneWidget);
    // FB Changed (20261228): a press on the error bar opens a dialog with the
    // full config error, and its close button hides the dialog. The gear press
    // below stays. These lines are new.
    await tester.tap(find.descendant(of: bar, matching: find.text(message)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('config-error-dialog')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('config-error-dialog')),
        matching: find.text(message),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('config-error-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('config-error-dialog')), findsNothing);
    await tester.tap(find.byKey(const Key('footer-config-error-open')));
    await tester.pump();
    expect(tester.takeException(), isNull);
    // The error bar takes the whole footer: no ticker, age, health text, update
    // link or scroll bar button remains under it.
    expect(find.byKey(const Key('alert-ticker')), findsNothing);
    expect(find.byKey(const Key('footer-data-status')), findsNothing);
    expect(find.byKey(const Key('footer-update-link')), findsNothing);
    expect(find.byKey(const Key('footer-scrollbar-toggle')), findsNothing);
    expect(find.textContaining('age '), findsNothing);
    expect(find.textContaining('WeatherFlow'), findsNothing);
    final rect = tester.getRect(bar);
    expect(rect.left, 0);
    expect(rect.right, 760);
    expect(rect.height, closeTo(footerHeight, 0.5));

    controller.health.markOk(
      'config',
      message: '1 layouts, 1 themes, 1 source files',
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('footer-config-error')), findsNothing);
    expect(find.byKey(const Key('alert-ticker')), findsOneWidget);
    expect(find.textContaining('Config files'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261224): local Config files health never turns stale on the
  // 15 minute sweep, while network sources still do. A config error is exposed
  // through configError for the footer bar.
  test('the Config files health entry does not go stale', () {
    final health = HealthRegistry();
    addTearDown(health.dispose);
    final config = health.ensure('config', 'Config files', monitorStale: false);
    health.markOk('config', message: '1 layouts');
    config.lastSuccess = DateTime.now()
        .toUtc()
        .subtract(const Duration(hours: 2));
    health.sweep(const Duration(minutes: 15));
    expect(config.state, HealthState.ok);
    expect(health.configError, isNull);
    final radar = health.ensure('radar', 'Radar');
    health.markOk('radar');
    radar.lastSuccess = DateTime.now()
        .toUtc()
        .subtract(const Duration(hours: 2));
    health.sweep(const Duration(minutes: 15));
    expect(radar.state, HealthState.stale);
    health.markError('config', 'Config file layouts/bad.json is wrong');
    expect(health.configError, isNotNull);
    expect(health.configError!.message, contains('layouts/bad.json'));
  });

  // FB Changed (20261224): a malformed config file makes the real config load
  // report an error with the file name, and the next good load clears it.
  test('a bad config file error names the file and clears after a fix', () async {
    final support = Directory.systemTemp.createTempSync('tempest_config_real');
    addTearDown(() async {
      await pumpEventQueue(times: 10);
      if (support.existsSync()) {
        support.deleteSync(recursive: true);
      }
    });
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.health.ensure('config', 'Config files', monitorStale: false);
    // FB Changed (20261224): the test themes folder is empty, so pass the
    // built-in minimal theme to saveTheme, which runs the real config load.
    final theme = ThemeSpec.fromJson(
      jsonDecode(File('config/themes/minimal.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    final bad = File('${support.path}/layouts/bad.json');
    await bad.writeAsString('{ not valid json');
    await controller.saveTheme(theme);
    expect(controller.health.configError, isNotNull);
    expect(
      controller.health.configError!.message,
      contains('layouts/bad.json'),
    );
    await bad.delete();
    await controller.saveTheme(theme);
    expect(controller.health.configError, isNull);
    final config = controller.health.items.firstWhere(
      (item) => item.id == 'config',
    );
    expect(config.state, HealthState.ok);
  });

  // FB Changed (20261222): after X closes the ticker on a narrow Pi sized
  // window, the normal footer keeps the stale data icon, the footer alert
  // button, the update link and the scroll bar button on screen without an
  // overflow.
  testWidgets('the narrow normal footer keeps status, alert and update controls', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_alert_narrow');
    _cleanUpTemp(support);
    final controller = _controller(support)
      ..alerts = _alerts()
      ..availableUpdate = _demoUpdate;
    controller.health.ensure('radar', 'Radar');
    controller.health.markStale('radar', 'No fresh data');
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('alert-ticker-close')));
    await tester.pump();
    expect(find.byKey(const Key('alert-ticker')), findsNothing);
    expect(find.textContaining('age '), findsOneWidget);
    final status = find.byKey(const Key('footer-data-status'));
    final show = find.byKey(const Key('footer-show-ticker'));
    final link = find.byKey(const Key('footer-update-link'));
    final toggle = find.byKey(const Key('footer-scrollbar-toggle'));
    expect(status, findsOneWidget);
    expect(show, findsOneWidget);
    expect(link, findsOneWidget);
    expect(toggle, findsOneWidget);
    expect(
      find.descendant(of: status, matching: find.byIcon(Icons.schedule)),
      findsOneWidget,
    );
    final statusRect = tester.getRect(status);
    final ageRect = tester.getRect(find.textContaining('age '));
    final showRect = tester.getRect(show);
    final linkRect = tester.getRect(link);
    final toggleRect = tester.getRect(toggle);
    expect(statusRect.left, greaterThanOrEqualTo(0));
    expect(statusRect.right, lessThanOrEqualTo(ageRect.left));
    expect(showRect.right, lessThanOrEqualTo(linkRect.left));
    expect(linkRect.right, lessThanOrEqualTo(toggleRect.left));
    expect(toggleRect.right, lessThanOrEqualTo(760));

    await tester.tap(show);
    await tester.pump();
    expect(find.byKey(const Key('alert-ticker')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): the Settings dialog has the switch, and the saved
  // choice survives a profile save and load. An old profile keeps it on.
  test('the alert ticker option saves and loads', () async {
    final support = Directory.systemTemp.createTempSync('tempest_alert_save');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    expect(controller.profile.showAlertTicker, isTrue);
    expect(
      Profile.fromJson(<String, dynamic>{'stationId': '134458'})
          .showAlertTicker,
      isTrue,
    );
    await controller.updateProfile(showAlertTicker: false);
    expect(controller.profile.showAlertTicker, isFalse);
    final file = File('${support.path}/profile.json');
    final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(saved['showAlertTicker'], isFalse);
    final loaded = await Profile.load(file);
    expect(loaded.showAlertTicker, isFalse);
  });

  testWidgets('the Settings dialog shows the alert ticker switch', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_alert_switch');
    addTearDown(() => support.deleteSync(recursive: true));
    for (final name in <String>[
      'layouts',
      'themes',
      'sources',
      'secrets',
      'logs',
    ]) {
      Directory('${support.path}/$name').createSync(recursive: true);
    }
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    await tester.pumpWidget(
      ProviderScope(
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
    final tileFinder = find.byKey(const Key('show-alert-ticker'));
    expect(tileFinder, findsOneWidget);
    expect(tester.widget<SwitchListTile>(tileFinder).value, isTrue);
    expect(find.text('Show alert ticker'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): a narrow footer keeps a fixed total count in view.
  // The full type counts move in the ticker text, so nothing is lost.
  // FB Changed (20261222): the badge shows the total count only and the type
  // counts no longer move in the ticker text.
  testWidgets('a narrow ticker keeps a fixed total count', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              height: 52,
              child: AlertTicker(alerts: _alerts(), hour12: false),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('3 alerts'), findsOneWidget);
    // FB Changed (20261222): the moving text no longer carries the type
    // summary, because the badge shows the total only. The old check is
    // kept, commented, for history.
    // expect(
    //   find.textContaining('3 alerts · 1 warning · 1 watch · 1 advisory'),
    //   findsOneWidget,
    // );
    expect(find.textContaining('3 alerts ·'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): each alert on the Alerts tile takes one line, with
  // the title and the source and issue time on the same row.
  testWidgets('each alert on the Alerts tile is one line', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_alert_tile');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support)
      ..alerts = _alerts()
      ..layout = const LayoutSpec(
        id: 'test-tile',
        name: 'Test tile',
        grid: GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
        pages: <PageSpec>[
          PageSpec(
            id: 'main',
            name: 'Main',
            tiles: <TileSpec>[
              TileSpec(
                id: 'alerts',
                type: 'alerts',
                title: 'Alerts',
                x: 0,
                y: 0,
                w: 12,
                h: 5,
              ),
            ],
          ),
        ],
      );
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);
    // FB Changed (20261222): the tile frame shows the title in upper case.
    // The old line is kept, commented, for history.
    // expect(find.text('Alerts'), findsOneWidget);
    expect(find.text('ALERTS'), findsOneWidget);
    final title = find.text('Winter Storm Watch');
    expect(title, findsOneWidget);
    expect(tester.widget<Text>(title).maxLines, 1);
    final meta = find.textContaining('NWS · issued');
    expect(meta, findsWidgets);
    // FB Changed (20261222): the source and issue time also stay on one line.
    expect(tester.widget<Text>(meta.first).maxLines, 1);
    final titleRect = tester.getRect(title);
    final metaRect = tester.getRect(meta.first);
    expect((titleRect.center.dy - metaRect.center.dy).abs(), lessThan(1.0));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): the all-alerts dialog shows the covered area, the
  // full warning text and the safety steps for each alert.
  testWidgets('the alert dialog shows area, full text and safety steps', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_alert_text');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support)..alerts = _alerts();
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('alert-ticker')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('alerts-dialog')), findsOneWidget);
    expect(find.text('Area: Blair County'), findsOneWidget);
    expect(find.text('Area: Central Pennsylvania'), findsOneWidget);
    expect(find.text('Area: Allegheny Front'), findsOneWidget);
    expect(
      find.text('Flooding in low-lying areas is expected.'),
      findsOneWidget,
    );
    expect(find.text('Heavy snow possible Wednesday night.'), findsOneWidget);
    expect(find.text('West winds 20 to 30 mph are expected.'), findsOneWidget);
    expect(find.text('What to do'), findsNWidgets(3));
    expect(find.text('Turn around, don\'t drown.'), findsOneWidget);
    expect(find.text('Monitor later forecasts.'), findsOneWidget);
    expect(find.text('Secure outdoor objects.'), findsOneWidget);
    expect(find.textContaining('ends '), findsOneWidget);
    // FB Changed (20261222): the meta line names the NWS office and each
    // alert has its own "Open official page" button.
    expect(find.textContaining('NWS State College PA'), findsNWidgets(2));
    expect(find.textContaining('NWS Pittsburgh PA'), findsOneWidget);
    expect(find.text('Open official page'), findsNWidgets(3));

    await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): pressing an alert on the Alerts tile opens its
  // details, with the covered area, full warning text and safety steps.
  testWidgets('pressing an Alerts tile row opens the alert details', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_alert_detail');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _controller(support)
      ..alerts = _alerts()
      ..layout = const LayoutSpec(
        id: 'test-detail',
        name: 'Test detail',
        grid: GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
        pages: <PageSpec>[
          PageSpec(
            id: 'main',
            name: 'Main',
            tiles: <TileSpec>[
              TileSpec(
                id: 'alerts',
                type: 'alerts',
                title: 'Alerts',
                x: 0,
                y: 0,
                w: 12,
                h: 5,
              ),
            ],
          ),
        ],
      );
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Winter Storm Watch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('alert-detail-dialog')), findsOneWidget);
    expect(find.text('Alert details'), findsOneWidget);
    expect(find.text('Area: Central Pennsylvania'), findsOneWidget);
    expect(find.text('Heavy snow possible Wednesday night.'), findsOneWidget);
    expect(find.text('What to do'), findsOneWidget);
    expect(find.text('Monitor later forecasts.'), findsOneWidget);
    // FB Changed (20261222): the dialog names the NWS office and has its own
    // button for the official page.
    expect(find.textContaining('NWS State College PA'), findsOneWidget);
    expect(find.text('Open official page'), findsOneWidget);

    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('alert-detail-dialog')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): real NWS alerts have a long county list and a
  // multi-line description. The dialog wraps that text at large text size
  // without an overflow or a clipped paragraph.
  testWidgets('the alert dialog fits long NWS text and large text', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final longArea = List<String>.generate(
      41,
      (index) => 'County $index, PA',
    ).join('; ');
    const longDescription =
        '* WHAT...Flooding caused by earlier heavy rain is expected.\n\n'
        '* WHERE...A portion of central Pennsylvania.\n\n'
        '* WHEN...Until 9:15 AM EST tomorrow.\n\n'
        '* IMPACTS...Minor flooding in low-lying and poor drainage areas.';
    final alert = WeatherAlert(
      id: 'long',
      title: 'Flood Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Flood Warning',
      sent: DateTime.utc(2026, 12, 22, 12),
      area: longArea,
      description: longDescription,
      instruction: 'Turn around, don\'t drown.',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
          child: Scaffold(
            body: AlertListDialog(
              alerts: <WeatherAlert>[alert],
              hour12: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Area: $longArea'), findsOneWidget);
    expect(find.text(longDescription), findsOneWidget);
    expect(find.text('Turn around, don\'t drown.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): large text gets a taller ticker line, so it is not
  // cut off by the old fixed 22 pixel height.
  testWidgets('large text gets a taller ticker line', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 600,
                height: 52,
                child: AlertTicker(alerts: _alerts(), hour12: false),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final marquee = tester.getSize(
      find.byKey(const Key('alert-ticker-marquee')),
    );
    expect(marquee.height, greaterThan(22));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261222): a station change clears the old station's alerts,
  // starts a new poll at once, and throws away an old reply that arrives late.
  test('a station change clears old alerts and drops an old reply', () async {
    final support = Directory.systemTemp.createTempSync('tempest_alert_station');
    // FB Changed (20261222): the cleanup below waits for the controller to
    // close its file work before it deletes the temp folder. The old direct
    // delete is kept, commented, for history.
    // addTearDown(() => support.deleteSync(recursive: true));
    for (final name in <String>[
      'layouts',
      'themes',
      'sources',
      'secrets',
      'logs',
    ]) {
      Directory('${support.path}/$name').createSync(recursive: true);
    }
    final oldStarted = Completer<void>();
    final oldReply = Completer<http.Response>();
    final newReply = Completer<http.Response>();
    final alertClient = AlertsClient(
      client: MockClient((request) async {
        if (request.url.host == 'api.weather.gov') {
          final point = request.url.queryParameters['point'] ?? '';
          if (point.startsWith('40.0000')) {
            if (!oldStarted.isCompleted) {
              oldStarted.complete();
            }
            return oldReply.future;
          }
          if (point.startsWith('41.0000')) {
            return newReply.future;
          }
        }
        return http.Response(
          jsonEncode(<String, dynamic>{'features': <dynamic>[]}),
          200,
        );
      }),
    );
    final weatherFlow = MockClient((request) async {
      if (request.url.path.endsWith('/stations')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'stations': <dynamic>[
              <String, dynamic>{
                'station_id': 222,
                'name': 'New Station',
                'latitude': 41.0,
                'longitude': -90.0,
              },
            ],
          }),
          200,
        );
      }
      return http.Response('{"error":"test"}', 500);
    });
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      weatherFlowClientFor: (_) =>
          WeatherFlowClient(token: 'test-token', client: weatherFlow),
      alertsClient: alertClient,
      updateClient: UpdateClient(
        httpClient: MockClient((request) async => http.Response('{}', 500)),
        currentVersion: '0.5.0',
        platformKey: 'windows-x64',
      ),
      updateCache: _MemoryUpdateCache(),
      now: () => DateTime.utc(2026, 12, 22, 12),
    );
    // FB Changed (20261222): close the controller, let in-flight file writes
    // finish, then remove the temp folder. A failed try waits and retries, so
    // a busy Windows file does not fail the test after its checks passed.
    addTearDown(() async {
      controller.dispose();
      await pumpEventQueue(times: 10);
      for (var attempt = 0; attempt < 10; attempt++) {
        try {
          if (support.existsSync()) {
            support.deleteSync(recursive: true);
          }
          return;
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
    });
    await controller.bootstrap();
    controller.token = 'test-token';
    controller.profile
      ..stationId = '111'
      ..stationName = 'Old Station'
      ..latitude = 40.0
      ..longitude = -89.0;
    controller.station = Station(
      id: 111,
      name: 'Old Station',
      latitude: 40.0,
      longitude: -89.0,
    );

    final oldPoll = controller.pollAlerts();
    await oldStarted.future.timeout(const Duration(seconds: 5));
    await controller.updateProfile(stationId: '222');
    expect(controller.profile.stationId, '222');
    expect(controller.alerts, isEmpty);

    newReply.complete(
      http.Response(
        jsonEncode(<String, dynamic>{
          'features': <dynamic>[
            <String, dynamic>{
              'properties': <String, dynamic>{
                'headline': 'New Watch',
                'event': 'Winter Storm Watch',
                'severity': 'Moderate',
                'sent': '2026-12-22T13:00:00Z',
              },
            },
          ],
        }),
        200,
      ),
    );
    await pumpEventQueue(times: 40);
    // FB Changed (20261222): the title now uses the official event name, so
    // the new alert shows "Winter Storm Watch". The old expectation is kept,
    // commented, for history.
    // expect(
    //   controller.alerts.map((alert) => alert.title).toList(),
    //   <String>['New Watch'],
    // );
    expect(
      controller.alerts.map((alert) => alert.title).toList(),
      <String>['Winter Storm Watch'],
    );

    oldReply.complete(
      http.Response(
        jsonEncode(<String, dynamic>{
          'features': <dynamic>[
            <String, dynamic>{
              'properties': <String, dynamic>{
                'headline': 'Old Warning',
                'event': 'Flood Warning',
                'severity': 'Severe',
                'sent': '2026-12-22T12:00:00Z',
              },
            },
          ],
        }),
        200,
      ),
    );
    await oldPoll.timeout(const Duration(seconds: 5));
    await pumpEventQueue(times: 20);
    // FB Changed (20261222): the title now uses the official event name, so
    // the new alert shows "Winter Storm Watch". The old expectation is kept,
    // commented, for history.
    // expect(
    //   controller.alerts.map((alert) => alert.title).toList(),
    //   <String>['New Watch'],
    // );
    expect(
      controller.alerts.map((alert) => alert.title).toList(),
      <String>['Winter Storm Watch'],
    );
  });

  // FB Changed (20261228): a press on a footer health item opens the Data
  // status dialog at that source, with its cause and last good data time. This
  // test is new.
  testWidgets('a footer health item opens the Data status dialog', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_data_status');
    _cleanUpTemp(support);
    final controller = _controller(support);
    controller.health.ensure('weatherflow', 'WeatherFlow');
    controller.health.ensure('radar', 'Radar');
    controller.health.markOk('weatherflow', message: 'Live');
    controller.health.markOk('radar', message: 'Live');
    controller.health.markError(
      'radar',
      'Radar fetch failed: Connection refused',
    );
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);

    final item = find.byKey(const Key('footer-health-radar'));
    expect(item, findsOneWidget);
    await tester.ensureVisible(item);
    await tester.pump();
    await tester.tap(item);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('data-status-dialog')), findsOneWidget);
    expect(find.text('Data status'), findsOneWidget);
    expect(find.byKey(const Key('data-status-item-radar')), findsOneWidget);
    expect(
      find.text('Radar fetch failed: Connection refused'),
      findsOneWidget,
    );
    expect(find.textContaining('Last good data:'), findsOneWidget);
    expect(find.textContaining('needs attention'), findsOneWidget);

    await tester.tap(find.byKey(const Key('data-status-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('data-status-dialog')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): the footer data status icon opens the dialog with
  // every error, off and waiting cause, and a waiting source with no message
  // gets a plain no data reason. This test is new.
  testWidgets('the status icon shows error and no data causes', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_data_icon');
    _cleanUpTemp(support);
    final controller = _controller(support);
    controller.health.ensure('weatherflow', 'WeatherFlow');
    controller.health.ensure('radar', 'Radar');
    controller.health.ensure('satellite', 'Satellite');
    controller.health.markError('weatherflow', 'No internet connection.');
    controller.health.markDisabled('radar', 'No feed for this region');
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);

    final status = find.byKey(const Key('footer-data-status'));
    expect(status, findsOneWidget);
    await tester.tap(status);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('data-status-dialog')), findsOneWidget);
    expect(find.text('No internet connection.'), findsOneWidget);
    expect(find.text('No feed for this region'), findsOneWidget);
    // FB Changed (20261228): more than one source can wait with no message, so
    // the plain waiting reason is checked on the Satellite row itself. The old
    // global counts are kept, commented, for history.
    // expect(find.text('Waiting for the first data.'), findsOneWidget);
    // expect(find.text('Waiting'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('data-status-item-satellite')),
        matching: find.text('Waiting for the first data.'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('data-status-item-satellite')),
        matching: find.text('Waiting'),
      ),
      findsOneWidget,
    );
    expect(find.text('Error'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);

    await tester.tap(find.byKey(const Key('data-status-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('data-status-dialog')), findsNothing);

    // A press on a footer source with no message shows the plain waiting
    // reason and opens at that source.
    final satellite = find.byKey(const Key('footer-health-satellite'));
    await tester.ensureVisible(satellite);
    await tester.pump();
    await tester.tap(satellite);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('data-status-dialog')), findsOneWidget);
    expect(
      find.byKey(const Key('data-status-item-satellite')),
      findsOneWidget,
    );
    // FB Changed (20261228): the tapped source comes first in the dialog, above
    // the error rows, so it is on screen without scrolling. These lines are
    // new.
    final selectedTop = tester
        .getTopLeft(find.byKey(const Key('data-status-item-satellite')))
        .dy;
    final weatherflowTop = tester
        .getTopLeft(find.byKey(const Key('data-status-item-weatherflow')))
        .dy;
    expect(selectedTop, lessThan(weatherflowTop));

    await tester.tap(find.byKey(const Key('data-status-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('data-status-dialog')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261228): the Data status row shows the live WebSocket phase,
  // attempt count, next retry time and last live time, and a live socket clears
  // the error. This test is new.
  testWidgets('the Data status row shows live WebSocket details', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_socket_row');
    _cleanUpTemp(support);
    final controller = _controller(support);
    controller.health.ensure('weatherflow', 'WeatherFlow');
    controller.health.markError(
      'weatherflow',
      'Live socket connect failed: Failed host lookup',
    );
    final nextRetry = DateTime.now().toUtc().add(const Duration(seconds: 12));
    final lastLive = DateTime.now().toUtc().subtract(const Duration(minutes: 2));
    controller.health.updateLiveSocket(
      'weatherflow',
      phase: LiveSocketPhase.reconnecting,
      attempt: 3,
      nextRetry: nextRetry,
      lastLive: lastLive,
    );
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('footer-data-status')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('data-status-dialog')), findsOneWidget);
    final socket = find.byKey(const Key('data-status-socket-weatherflow'));
    expect(socket, findsOneWidget);
    expect(
      find.descendant(
        of: socket,
        matching: find.text(
          'Live WebSocket: Reconnecting · Attempt 3 · '
          'Next retry: ${clock(nextRetry, seconds: true)}',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: socket,
        matching: find.textContaining(
          'Last live: ${clock(lastLive, seconds: true)}',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.text('Live socket connect failed: Failed host lookup'),
      findsOneWidget,
    );

    controller.health.updateLiveSocket(
      'weatherflow',
      phase: LiveSocketPhase.live,
      attempt: 0,
      nextRetry: null,
      lastLive: lastLive,
    );
    controller.health.markOk('weatherflow', message: 'Live');
    await tester.pump();
    expect(
      find.text('Live socket connect failed: Failed host lookup'),
      findsNothing,
    );
    expect(
      find.descendant(
        of: socket,
        matching: find.text(
          'Live WebSocket: Live · Attempt 0 · Next retry: none',
        ),
      ),
      findsOneWidget,
    );
    final row = find.byKey(const Key('data-status-item-weatherflow'));
    expect(
      find.descendant(of: row, matching: find.text('OK')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('data-status-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261230): the Data status dialog shows the exact local last
  // good time, Copy status copies the masked summary and log tail, Retry now
  // runs a source retry, Open Settings opens Settings for a token error, and
  // the live timer rebuilds it without errors. This test is new.
  testWidgets('Data status has Copy status and recovery actions', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_data_actions');
    _cleanUpTemp(support);
    final controller = _controller(support);
    controller.health.ensure('weatherflow', 'WeatherFlow');
    controller.health.ensure('radar', 'Radar');
    controller.health.markOk('weatherflow', message: 'Live');
    controller.health.markOk('radar', message: 'Live');
    controller.health.markError(
      'weatherflow',
      'Live socket connect failed: token=secret123',
    );
    controller.health.updateLiveSocket(
      'weatherflow',
      phase: LiveSocketPhase.reconnecting,
      attempt: 4,
      nextRetry: DateTime.now().toUtc().add(const Duration(seconds: 15)),
      lastLive: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
    );
    controller.health.markError(
      'radar',
      'Radar API key unauthorized (401) token=radar-secret',
    );
    final radarLastGood = controller.health.items
        .firstWhere((item) => item.id == 'radar')
        .lastSuccess!;
    AppLog.instance.attach(Directory('${support.path}/logs'));
    AppLog.instance.info('Test log tail line');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = Map<String, dynamic>.from(call.arguments as Map);
            copied = args['text'] as String?;
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });
    var settingsOpened = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: MaterialApp(
          home: SettingsScope(
            openSettings: () => settingsOpened = true,
            openLayoutEditor: () {},
            child: const DashboardScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('footer-data-status')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('data-status-dialog')), findsOneWidget);
    final radarRow = find.byKey(const Key('data-status-item-radar'));
    expect(
      find.descendant(
        of: radarRow,
        matching: find.text(
          'Last good at: ${clock(radarLastGood, seconds: true)}',
        ),
      ),
      findsOneWidget,
    );
    final wfRetry = find.byKey(const Key('data-status-retry-weatherflow'));
    expect(wfRetry, findsOneWidget);
    expect(
      find.descendant(of: wfRetry, matching: find.text('Reconnect')),
      findsOneWidget,
    );
    final radarRetry = find.byKey(const Key('data-status-retry-radar'));
    expect(radarRetry, findsOneWidget);
    expect(
      find.descendant(of: radarRetry, matching: find.text('Retry now')),
      findsOneWidget,
    );
    final radarSettings = find.byKey(const Key('data-status-settings-radar'));
    expect(radarSettings, findsOneWidget);
    expect(
      find.descendant(of: radarSettings, matching: find.text('Open Settings')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('data-status-copy')), findsOneWidget);

    await tester.tap(find.byKey(const Key('data-status-copy')));
    // The log tail read and the clipboard reply use real file and platform
    // work, so let the real event loop finish before the check.
    for (var i = 0; i < 30 && copied == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(copied, isNotNull);
    expect(copied, contains('Data status'));
    expect(copied, contains('Live WebSocket: Reconnecting'));
    expect(copied, contains('Last good: ${clock(radarLastGood, seconds: true)}'));
    expect(copied, contains('token=***'));
    expect(copied, isNot(contains('secret123')));
    expect(copied, isNot(contains('radar-secret')));
    expect(copied, contains('Log tail:'));
    expect(copied, contains('Test log tail line'));

    // The one second timer rebuilds the open dialog without an error.
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('data-status-dialog')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('data-status-retry-radar')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('data-status-dialog')), findsOneWidget);

    await tester.tap(find.byKey(const Key('data-status-settings-radar')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(settingsOpened, isTrue);
    expect(find.byKey(const Key('data-status-dialog')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261230): a retry that starts no poll closes its Data status
  // progress with a short result instead of staying in progress. This test is
  // new.
  test('Retry now closes when no active view starts a poll', () async {
    final support = Directory.systemTemp.createTempSync('tempest_retry_no_view');
    _cleanUpTemp(support);
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.health.ensure('radar', 'Radar');
    controller.health.markError('radar', 'Radar failed');
    await controller.retryHealthSource('radar');
    final row = controller.health.items.firstWhere(
      (item) => item.id == 'radar',
    );
    expect(row.retrying, isFalse);
    expect(HealthRegistry.dataStatusRetryText(row), isNull);
    expect(
      HealthRegistry.dataStatusLastRetryText(row),
      'Last retry: No active view to retry',
    );
  });

  // FB Changed (20261230): a live station or lightning retry with no socket
  // and no poll closes its Data status retry progress instead of staying on
  // Retry in progress.... This test is new.
  test('Retry closes when the live station or lightning has no socket or poll',
      () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_retry_station_idle',
    );
    _cleanUpTemp(support);
    final controller = _controller(support);
    addTearDown(controller.dispose);
    controller.health.ensure('weatherflow', 'WeatherFlow');
    controller.health.ensure('lightning', 'Station statistics');
    for (final id in <String>['weatherflow', 'lightning']) {
      controller.health.markError(id, 'Source failed');
      await controller.retryHealthSource(id);
      final row = controller.health.items.firstWhere((item) => item.id == id);
      expect(row.retrying, isFalse, reason: id);
      expect(HealthRegistry.dataStatusRetryText(row), isNull, reason: id);
      expect(
        HealthRegistry.dataStatusLastRetryText(row),
        'Last retry: No socket or poll to retry',
        reason: id,
      );
    }
  });

  // FB Changed (20261230): a retry for a saved account station row with no
  // active runtime, socket or poll closes its retry progress too. This test is
  // new.
  test('Retry closes for a station source row with no socket or poll',
      () async {
    final support = Directory.systemTemp.createTempSync(
      'tempest_retry_source_idle',
    );
    _cleanUpTemp(support);
    final controller = _controller(support);
    addTearDown(controller.dispose);
    const source = WeatherStationSource(
      id: 'wf-1',
      brand: 'weatherflow',
      model: 'tempest_home',
      label: 'Home',
    );
    controller.profile.stationSources.add(source);
    controller.health.ensure('weatherflow:wf-1', 'Home');
    controller.health.ensure('lightning:wf-1', 'Home statistics');
    for (final id in <String>['weatherflow:wf-1', 'lightning:wf-1']) {
      controller.health.markError(id, 'Source failed');
      await controller.retryHealthSource(id);
      final row = controller.health.items.firstWhere((item) => item.id == id);
      expect(row.retrying, isFalse, reason: id);
      expect(HealthRegistry.dataStatusRetryText(row), isNull, reason: id);
      expect(
        HealthRegistry.dataStatusLastRetryText(row),
        'Last retry: No socket or poll to retry',
        reason: id,
      );
    }
  });

  // FB Changed (20261230): the Data status Local radar alerts row shows the
  // next retry time, closes a retry that starts no local radar view, and shows
  // the retry result text. This test is new.
  testWidgets('Data status Local radar alerts row shows retry text', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync(
      'tempest_radar_retry_text',
    );
    _cleanUpTemp(support);
    final controller = _controller(support);
    controller.profile.showLocalRadarAlerts = true;
    controller.health.ensure('localRadarAlerts', 'Local radar alerts');
    final until = DateTime.now().toUtc().add(const Duration(minutes: 2));
    controller.health.markError(
      'localRadarAlerts',
      'Warning areas paused: Too many requests',
    );
    controller.health.notePause('localRadarAlerts', until);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appControllerProvider.overrideWith((ref) => controller),
        ],
        child: MaterialApp(
          home: SettingsScope(
            openSettings: () {},
            openLayoutEditor: () {},
            child: const DashboardScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('footer-data-status')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final row = find.byKey(const Key('data-status-item-localRadarAlerts'));
    expect(row, findsOneWidget);
    final retryButton = find.byKey(
      const Key('data-status-retry-localRadarAlerts'),
    );
    await tester.ensureVisible(retryButton);
    await tester.pump();
    expect(
      find.descendant(of: row, matching: find.text('Retry now')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: row,
        matching: find.text(
          'Next retry at: ${clock(until.toLocal(), seconds: true)}',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.textContaining('Last retry:')),
      findsNothing,
    );
    await tester.tap(retryButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.descendant(
        of: row,
        matching: find.text(
          'Last retry: Retry requested; no local radar view is active',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.textContaining('Next retry at:')),
      findsNothing,
    );
    expect(find.text('Retry requested.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('data-status-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261230): the Alerts tile, the footer ticker and the footer
  // alert list drop an alert at its end time on a 15 second clock, without a
  // new poll. This test is new.
  testWidgets('the Alerts tile and footer alerts drop at their end time', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_alert_end');
    _cleanUpTemp(support);
    final controller = _controller(support);
    final now = DateTime.now().toUtc();
    final shortAlert = WeatherAlert(
      id: 'short',
      title: 'Short Watch',
      severity: 'Moderate',
      source: 'NWS',
      event: 'Flood Watch',
      sent: now.subtract(const Duration(minutes: 10)),
      ends: now.add(const Duration(seconds: 2)),
    );
    final longAlert = WeatherAlert(
      id: 'long',
      title: 'Long Warning',
      severity: 'Severe',
      source: 'NWS',
      event: 'Flood Warning',
      sent: now.subtract(const Duration(minutes: 5)),
      ends: now.add(const Duration(seconds: 4)),
    );
    controller
      ..alerts = <WeatherAlert>[shortAlert, longAlert]
      ..layout = const LayoutSpec(
        id: 'test-end',
        name: 'Test end',
        grid: GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
        pages: <PageSpec>[
          PageSpec(
            id: 'main',
            name: 'Main',
            tiles: <TileSpec>[
              TileSpec(
                id: 'alerts',
                type: 'alerts',
                title: 'Alerts',
                x: 0,
                y: 0,
                w: 12,
                h: 5,
              ),
            ],
          ),
        ],
      );
    await _pumpDashboard(tester, controller);
    expect(tester.takeException(), isNull);
    expect(find.text('2 alerts'), findsOneWidget);
    expect(find.text('Short Watch'), findsWidgets);
    expect(find.text('Long Warning'), findsWidgets);

    // The footer list follows the same clock as the ticker and the tile.
    await tester.tap(find.byKey(const Key('alert-ticker')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('alerts-dialog')), findsOneWidget);
    expect(find.text('Active alerts (2)'), findsOneWidget);

    // Let the short watch pass its real end time, then fire the 15 second
    // clock. It drops from the list, the ticker badge and the tile. One
    // alert left turns the footer dialog into the single alert details
    // dialog, so the list header and the list close key go away.
    // FB Changed (20261230): check the single detail dialog after the drop.
    // The old list expectations are kept, commented, for history.
    // expect(find.text('Active alerts (1)'), findsOneWidget);
    // await tester.tap(find.byKey(const Key('alerts-dialog-close')));
    // expect(find.byKey(const Key('alerts-dialog')), findsNothing);
    // FB Changed (20261230): wait only until just past the short alert end
    // time, so the clock tick does not depend on a fixed sleep. The old fixed
    // delay is kept, commented, for history.
    // await tester.runAsync(
    //   () => Future<void>.delayed(const Duration(milliseconds: 2300)),
    // );
    final shortLeft =
        shortAlert.ends!.difference(DateTime.now().toUtc()) +
        const Duration(milliseconds: 150);
    if (shortLeft > Duration.zero) {
      await tester.runAsync(() => Future<void>.delayed(shortLeft));
    }
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(find.byKey(const Key('alerts-dialog')), findsNothing);
    expect(find.byKey(const Key('alert-detail-dialog')), findsOneWidget);
    expect(find.text('Short Watch'), findsNothing);
    expect(find.text('Long Warning'), findsWidgets);

    await tester.tap(find.byKey(const Key('alert-detail-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('alert-detail-dialog')), findsNothing);
    expect(find.text('1 alert'), findsOneWidget);
    expect(find.text('Short Watch'), findsNothing);

    // Let the long warning pass its end time too. On the next clock tick the
    // ticker goes away, the normal footer returns and the tile is empty.
    // FB Changed (20261230): wait only until just past the long alert end
    // time. The old fixed delay is kept, commented, for history.
    // await tester.runAsync(
    //   () => Future<void>.delayed(const Duration(milliseconds: 1900)),
    // );
    final longLeft =
        longAlert.ends!.difference(DateTime.now().toUtc()) +
        const Duration(milliseconds: 150);
    if (longLeft > Duration.zero) {
      await tester.runAsync(() => Future<void>.delayed(longLeft));
    }
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(find.byKey(const Key('alert-ticker')), findsNothing);
    expect(find.textContaining('age '), findsOneWidget);
    expect(find.text('Long Warning'), findsNothing);
    expect(find.text('No active alerts'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  // FB Changed (20261230): the shared alert clock rebuilds its child every 15
  // seconds and cancels its timer when it leaves the tree. This test is new.
  testWidgets('the alert clock rebuilds every 15 seconds', (
    WidgetTester tester,
  ) async {
    var builds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AlertLiveClock(
          builder: (_) {
            builds++;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pump();
    expect(builds, 1);
    await tester.pump(const Duration(seconds: 14));
    expect(builds, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(builds, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
