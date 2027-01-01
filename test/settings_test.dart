// Tempest Console
// FB Changed (20261213): added tests for the new time formats, profile fields
// and the layout editor's save format.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

// FB Changed (20261214): the controller test needs the asset bundle.
// FB Changed (20261221): the Settings scroll bar test needs Material widgets
// and the app controller provider. The old imports stay below, unchanged.
// FB Changed (20261231): the Window size submenu platform test switches the
// target platform, then resets it. This import line is new.
import 'package:flutter/foundation.dart';
// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// FB Changed (20261221): ProviderScope supplies the app controller to the
// Settings dialog in the new widget test.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261222): the location tests use a mock WeatherFlow client, a
// mock update client and a memory update cache. No real network is used.
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempest_dashboard/data/sources/alerts.dart';
import 'package:tempest_dashboard/data/update/update_cache.dart';
import 'package:tempest_dashboard/data/update/update_client.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_client.dart';
// FB Changed (20261214): the rain setting must reach the saved profile.
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/paths.dart';
import 'package:tempest_dashboard/core/paths.dart';
// import 'package:tempest_console/core/profile.dart';
import 'package:tempest_dashboard/core/profile.dart';
// FB Changed (20261226): the profile schema tests use the new saved location
// and weather station account records.
import 'package:tempest_dashboard/core/saved_location.dart';
import 'package:tempest_dashboard/core/weather_station_source.dart';
// import 'package:tempest_console/core/time_format.dart';
import 'package:tempest_dashboard/core/time_format.dart';
// FB Changed (20261230): the Pi window controls test calls the window mode
// helper. This import line is new.
import 'package:tempest_dashboard/core/window_mode.dart';
// FB Changed (20261221): the size list test also checks the time help text.
import 'package:tempest_dashboard/ui/help/help_topics.dart';
// FB Changed (20261214): the pressure unit and the tile unit options.
// import 'package:tempest_console/core/units.dart';
import 'package:tempest_dashboard/core/units.dart';
// FB Changed (20261214): the retired Now tile test checks the validator.
// import 'package:tempest_console/core/validate.dart';
import 'package:tempest_dashboard/core/validate.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// import 'package:tempest_console/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// FB Changed (20261221): the widget test opens the Settings dialog and checks
// the shared scroll bar helper.
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/scroll_area.dart';
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';

void main() {
  test('clock follows the 24 or 12 hour choice', () {
    final time = DateTime(2026, 12, 13, 13, 5);
    expect(clock(time), '13:05');
    expect(clock(time, hour12: true), '1:05 PM');
    expect(clock(DateTime(2026, 12, 13, 0, 7), hour12: true), '12:07 AM');
    expect(clock(DateTime(2026, 12, 13, 12, 0), hour12: true), '12:00 PM');
  });

  test('date styles match the settings labels', () {
    final time = DateTime(2026, 12, 13);
    expect(dateLabel(time, 'iso'), '2026-12-13');
    expect(dateLabel(time, 'monthDay'), 'Dec 13, 2026');
    expect(dateLabel(time, 'dayMonth'), '13 Dec 2026');
    expect(dateLabel(time, 'weekday'), 'Sun 13 Dec');
  });

  test('an old profile keeps safe defaults for the new fields', () {
    final profile = Profile.fromJson(<String, dynamic>{
      'stationId': '134458',
      'units': <String, dynamic>{'temperature': 'fahrenheit'},
    });
    expect(profile.hour12, isFalse);
    expect(profile.dateStyle, 'weekday');
    expect(profile.loopMs, 900);
    expect(profile.radarSource, isEmpty);
    // FB Changed (20261214): an old profile shows measured rain, not nearcast.
    expect(profile.showNearcastRain, isFalse);
    // FB Changed (20261221): an old profile shows the title clock at the
    // normal 16 px size. An unknown size key falls back to normal too.
    expect(profile.titleClockSize, 'normal');
    expect(
      Profile.fromJson(<String, dynamic>{
        'stationId': '134458',
        'titleClockSize': 'huge',
      }).titleClockSize,
      'normal',
    );
    // FB Changed (20261221): the new smaller size keys load from profile.json.
    expect(
      Profile.fromJson(<String, dynamic>{
        'stationId': '134458',
        'titleClockSize': 'tiny',
      }).titleClockSize,
      'tiny',
    );
  });

  // FB Changed (20261221): the Title clock size labels match the shared font
  // size helper, and an unknown key gives the normal 16 px size.
  test('the Title clock size choice sets the shared font size', () {
    // FB Changed (20261221): the list now starts at 8 px and keeps 16 px as
    // the default. The old key list is kept, commented, for history.
    // expect(titleClockSizeLabels.keys.toList(), <String>[
    //   'normal',
    //   'large',
    //   'extraLarge',
    // ]);
    expect(titleClockSizeLabels.keys.toList(), <String>[
      'tiny',
      'small',
      'compact',
      'medium',
      'normal',
      'large',
      'extraLarge',
    ]);
    expect(titleClockFontSize('tiny'), 8);
    expect(titleClockFontSize('small'), 10);
    expect(titleClockFontSize('compact'), 12);
    expect(titleClockFontSize('medium'), 14);
    expect(titleClockFontSize('normal'), 16);
    expect(titleClockFontSize('large'), 20);
    expect(titleClockFontSize('extraLarge'), 24);
    expect(titleClockFontSize('unknown'), 16);
    // FB Changed (20261221): the label text must show the same px size that
    // the helper returns, so the list and the sizes cannot drift apart.
    for (final entry in titleClockSizeLabels.entries) {
      final px = titleClockFontSize(entry.key).toInt();
      expect(entry.value.contains('$px px'), isTrue, reason: entry.value);
    }
    // FB Changed (20261221): the time help text must name every size label,
    // so the list and the help text can not drift apart.
    final timeHelp = helpTopics['time']?.body ?? '';
    for (final label in titleClockSizeLabels.values) {
      expect(timeHelp.contains(label), isTrue, reason: label);
    }
  });

  test('new profile fields survive a JSON round trip', () {
    final profile = Profile()
      ..hour12 = true
      ..dateStyle = 'iso'
      // FB Changed (20261221): the title clock size choice survives the round
      // trip too.
      ..titleClockSize = 'extraLarge'
      ..loopMs = 1400
      ..radarSource = 'noaa_ktlx_loop'
      ..satelliteSource = 'gibs_goes_east'
      // FB Changed (20261214): the rain source choice survives the round trip.
      ..showNearcastRain = true;
    final copy = Profile.fromJson(
      jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>,
    );
    expect(copy.hour12, isTrue);
    expect(copy.dateStyle, 'iso');
    // FB Changed (20261221): the title clock size survives the round trip.
    expect(copy.titleClockSize, 'extraLarge');
    expect(copy.loopMs, 1400);
    expect(copy.radarSource, 'noaa_ktlx_loop');
    expect(copy.satelliteSource, 'gibs_goes_east');
    // FB Changed (20261214): the rain source choice survives the round trip.
    expect(copy.showNearcastRain, isTrue);
  });

  // FB Changed (20261226): an old profile file keeps its fields and reports
  // schema 1, so the one-time migration can run. A new profile saves schema 2
  // with its station accounts and saved locations.
  test('an old profile keeps its fields and reports schema 1', () {
    final old = Profile.fromJson(<String, dynamic>{
      'schema': 'tempest.profile/1',
      'stationId': '134458',
      'latitude': 40.0,
      'longitude': -89.0,
    });
    expect(old.schema, 'tempest.profile/1');
    expect(old.stationId, '134458');
    expect(old.stationSources, isEmpty);
    expect(old.savedLocations, isEmpty);
    final missing = Profile.fromJson(<String, dynamic>{
      'stationId': '134458',
    });
    expect(missing.schema, 'tempest.profile/1');
  });

  test('a new profile saves schema 2 and its sources and locations', () {
    final profile = Profile()
      ..stationSources = <WeatherStationSource>[
        const WeatherStationSource(
          id: 'wf-1',
          brand: 'weatherflow',
          model: 'tempest_home',
          label: 'Home',
        ),
      ]
      ..savedLocations = <SavedLocation>[
        const SavedLocation(
          id: 'loc-1',
          name: 'Cabin',
          latitude: 35.68,
          longitude: -97.5,
        ),
      ];
    expect(profile.schema, 'tempest.profile/2');
    final json = profile.toJson();
    expect(json['schema'], 'tempest.profile/2');
    final copy = Profile.fromJson(
      jsonDecode(jsonEncode(json)) as Map<String, dynamic>,
    );
    expect(copy.schema, 'tempest.profile/2');
    expect(copy.stationSources.length, 1);
    expect(copy.stationSources.first.id, 'wf-1');
    expect(copy.stationSources.first.model, 'tempest_home');
    expect(copy.savedLocations.length, 1);
    expect(copy.savedLocations.first.name, 'Cabin');
  });

  test('bad and duplicate profile sources and locations are dropped', () {
    final copy = Profile.fromJson(<String, dynamic>{
      'schema': 'tempest.profile/2',
      'stationSources': <dynamic>[
        <String, dynamic>{
          'id': 'wf-1',
          'brand': 'weatherflow',
          'model': 'tempest_home',
          'label': 'Home',
        },
        <String, dynamic>{
          'id': 'wf-1',
          'brand': 'weatherflow',
          'model': 'tempest_home',
          'label': 'Duplicate',
        },
        <String, dynamic>{'id': '../bad', 'brand': 'x', 'model': 'y', 'label': 'z'},
      ],
      'savedLocations': <dynamic>[
        <String, dynamic>{
          'id': 'loc-1',
          'name': 'Home',
          'latitude': 40,
          'longitude': -89,
        },
        <String, dynamic>{
          'id': 'loc-2',
          'name': 'home',
          'latitude': 41,
          'longitude': -88,
        },
        <String, dynamic>{
          'id': 'loc-3',
          'name': 'Bad',
          'latitude': 999,
          'longitude': 0,
        },
      ],
    });
    expect(copy.stationSources.length, 1);
    expect(copy.stationSources.first.label, 'Home');
    expect(copy.savedLocations.length, 1);
    expect(copy.savedLocations.first.id, 'loc-1');
  });

  // FB Changed (20261214): the settings save calls updateProfile with the rain
  // switch. This test proves the choice reaches the saved file, so the user's
  // default can change and stay changed.
  test('the rain source choice is saved by the controller', () async {
    final support = Directory.systemTemp.createTempSync('tempest_rain_source');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    expect(controller.profile.showNearcastRain, isFalse);
    await controller.updateProfile(showNearcastRain: true);
    expect(controller.profile.showNearcastRain, isTrue);
    final file = File('${support.path}/profile.json');
    expect(await file.exists(), isTrue);
    final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(saved['showNearcastRain'], isTrue);
  });

  // FB Changed (20261220): the Start full screen choice is saved by the
  // controller and loads again. An old profile without the key starts in a
  // normal window.
  test('the saved Start full screen setting is kept', () async {
    final support = Directory.systemTemp.createTempSync('tempest_full_screen');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final old = Profile.fromJson(<String, dynamic>{
      'stationId': '134458',
    });
    expect(old.fullScreen, isFalse);
    expect(controller.profile.fullScreen, isFalse);
    await controller.updateProfile(fullScreen: true);
    expect(controller.profile.fullScreen, isTrue);
    final file = File('${support.path}/profile.json');
    expect(await file.exists(), isTrue);
    final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(saved['fullScreen'], isTrue);
    final loaded = await Profile.load(file);
    expect(loaded.fullScreen, isTrue);
  });

  // FB Changed (20261230): the desktop window is kept resizable and maximizable,
  // so the Raspberry Pi window manager shows the maximize control and edge
  // resize handles. This test is new.
  test('the desktop window stays resizable and maximizable', () async {
    const channel = MethodChannel('window_manager');
    final calls = <String, Object?>{};
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls[call.method] = call.arguments;
      return true;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });
    // FB Changed (20261231): WindowMode uses defaultTargetPlatform now, so this
    // test acts as a desktop host and resets the platform after. These lines
    // are new.
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await WindowMode.ensureWindowControls();
    expect((calls['setResizable'] as Map)['isResizable'], isTrue);
    expect((calls['setMaximizable'] as Map)['isMaximizable'], isTrue);
    // FB Changed (20261231): the Window size submenu calls minimize and the
    // separate maximize and restore calls. These lines are new.
    expect(await WindowMode.minimize(), isTrue);
    expect(calls.containsKey('minimize'), isTrue);
    expect(await WindowMode.setMaximized(true), isTrue);
    expect(calls.containsKey('maximize'), isTrue);
    expect(await WindowMode.setMaximized(false), isTrue);
    expect(calls.containsKey('unmaximize'), isTrue);
  });

  // FB Changed (20261231): the Window size submenu shows on Linux and the
  // Raspberry Pi, and not on Windows where the caption has the controls.
  // Android has one mode, so it shows no submenu. This test is new.
  test('the Window size submenu shows only on Linux desktop', () {
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(WindowMode.showsWindowSizeMenu, isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(WindowMode.showsWindowSizeMenu, isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(WindowMode.showsWindowSizeMenu, isTrue);
  });

  // FB Changed (20261231): the saved desktop window size and maximized state
  // load from an old profile with safe defaults, survive a JSON round trip and
  // save through the controller. Bad values are ignored. This test is new.
  test('the saved window size and maximized state are kept', () async {
    final old = Profile.fromJson(<String, dynamic>{'stationId': '134458'});
    expect(old.windowWidth, isNull);
    expect(old.windowHeight, isNull);
    expect(old.windowMaximized, isFalse);
    final profile = Profile()
      ..windowWidth = 1024
      ..windowHeight = 700
      ..windowMaximized = true;
    final copy = Profile.fromJson(
      jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>,
    );
    expect(copy.windowWidth, 1024);
    expect(copy.windowHeight, 700);
    expect(copy.windowMaximized, isTrue);
    final bad = Profile.fromJson(<String, dynamic>{
      'windowWidth': 'wide',
      'windowHeight': -4,
      'windowMaximized': 'yes',
    });
    expect(bad.windowWidth, isNull);
    expect(bad.windowHeight, isNull);
    expect(bad.windowMaximized, isFalse);
    final tooBig = Profile.fromJson(<String, dynamic>{
      'windowWidth': 20000,
      'windowHeight': 100,
    });
    expect(tooBig.windowWidth, isNull);
    expect(tooBig.windowHeight, isNull);
    final support = Directory.systemTemp.createTempSync('tempest_window_state');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    await controller.updateProfile(
      windowWidth: 1100,
      windowHeight: 720,
      windowMaximized: true,
    );
    expect(controller.profile.windowWidth, 1100);
    expect(controller.profile.windowHeight, 720);
    expect(controller.profile.windowMaximized, isTrue);
    final file = File('${support.path}/profile.json');
    final saved =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(saved['windowWidth'], 1100);
    expect(saved['windowHeight'], 720);
    expect(saved['windowMaximized'], isTrue);
    final loaded = await Profile.load(file);
    expect(loaded.windowWidth, 1100);
    expect(loaded.windowHeight, 720);
    expect(loaded.windowMaximized, isTrue);
    await controller.updateProfile(
      windowWidth: 50000,
      windowHeight: 720,
      windowMaximized: false,
    );
    expect(controller.profile.windowWidth, 1100);
    expect(controller.profile.windowHeight, 720);
    expect(controller.profile.windowMaximized, isFalse);
  });

  // FB Changed (20261231): the start size uses the saved normal window size,
  // clamps it to the platform minimum, and falls back to the default size for
  // missing or bad values. This test is new.
  test('the saved window size is clamped to the minimum', () {
    const defaultSize = Size(760, 400);
    const minimumSize = Size(720, 360);
    expect(
      WindowMode.startWindowSize(
        defaultSize: defaultSize,
        minimumSize: minimumSize,
      ),
      defaultSize,
    );
    expect(
      WindowMode.startWindowSize(
        defaultSize: defaultSize,
        minimumSize: minimumSize,
        savedWidth: 1024,
        savedHeight: 700,
      ),
      const Size(1024, 700),
    );
    expect(
      WindowMode.startWindowSize(
        defaultSize: defaultSize,
        minimumSize: minimumSize,
        savedWidth: 400,
        savedHeight: 300,
      ),
      minimumSize,
    );
    expect(
      WindowMode.startWindowSize(
        defaultSize: defaultSize,
        minimumSize: minimumSize,
        savedWidth: 0,
        savedHeight: 700,
      ),
      defaultSize,
    );
  });

  // FB Changed (20261231): the window state helper reads the current size,
  // holds the close for the final save, restores a saved maximized normal
  // window after show, and leaves a full screen start alone. This test is new.
  test('the desktop window state uses the saved size and maximized state',
      () async {
    const channel = MethodChannel('window_manager');
    final calls = <String, Object?>{};
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls[call.method] = call.arguments;
      if (call.method == 'getBounds') {
        return <String, dynamic>{
          'x': 0.0,
          'y': 0.0,
          'width': 1024.0,
          'height': 700.0,
        };
      }
      return true;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(await WindowMode.windowSize(), const Size(1024, 700));
    await WindowMode.restoreMaximizedAtStart(
      fullScreen: true,
      maximized: true,
    );
    expect(calls.containsKey('maximize'), isFalse);
    await WindowMode.restoreMaximizedAtStart(
      fullScreen: false,
      maximized: false,
    );
    expect(calls.containsKey('maximize'), isFalse);
    await WindowMode.restoreMaximizedAtStart(
      fullScreen: false,
      maximized: true,
    );
    expect(calls.containsKey('maximize'), isTrue);
    await WindowMode.holdCloseForWindowStateSave();
    expect((calls['setPreventClose'] as Map)['isPreventClose'], isTrue);
    expect(await WindowMode.destroyWindow(), isTrue);
    expect(calls.containsKey('destroy'), isTrue);
  });

  // FB Changed (20261231): a failed window size read returns null instead of
  // throwing. This test is new.
  test('a failed window size read returns null', () async {
    const channel = MethodChannel('window_manager');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'failed');
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(await WindowMode.windowSize(), isNull);
  });

  // FB Changed (20261220): the scroll bar choice is saved by the controller
  // and loads again. An old profile uses the dynamic bar.
  test('the saved scroll bar setting is kept', () async {
    final support = Directory.systemTemp.createTempSync('tempest_scrollbar');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    final old = Profile.fromJson(<String, dynamic>{
      'stationId': '134458',
    });
    expect(old.alwaysShowScrollbar, isFalse);
    expect(controller.profile.alwaysShowScrollbar, isFalse);
    await controller.updateProfile(alwaysShowScrollbar: true);
    expect(controller.profile.alwaysShowScrollbar, isTrue);
    final file = File('${support.path}/profile.json');
    final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(saved['alwaysShowScrollbar'], isTrue);
    final loaded = await Profile.load(file);
    expect(loaded.alwaysShowScrollbar, isTrue);
  });

  // FB Changed (20261221): the Title clock size choice is saved by the
  // controller and loads again. An unknown key is ignored.
  test('the saved Title clock size setting is kept', () async {
    final support = Directory.systemTemp.createTempSync('tempest_title_size');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    expect(controller.profile.titleClockSize, 'normal');
    await controller.updateProfile(titleClockSize: 'large');
    expect(controller.profile.titleClockSize, 'large');
    final file = File('${support.path}/profile.json');
    expect(await file.exists(), isTrue);
    final saved =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(saved['titleClockSize'], 'large');
    final loaded = await Profile.load(file);
    expect(loaded.titleClockSize, 'large');
    await controller.updateProfile(titleClockSize: 'huge');
    expect(controller.profile.titleClockSize, 'large');
  });

  test('an empty page has zero height', () {
    const grid = GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12);
    const page = PageSpec(id: 'blank', name: 'Blank', tiles: <TileSpec>[]);
    expect(pagePixelHeight(page, grid), 0);
  });

  // FB Changed (20261214): an old layout may still name the retired UV tile.
  // The loader drops it, so the sun tile is the only UV view.
  test('a retired UV tile is dropped when an old layout loads', () {
    final raw = jsonDecode(
      File('config/layouts/default.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final pages = raw['pages'] as List<dynamic>;
    final first = pages.first as Map<String, dynamic>;
    final tiles = first['tiles'] as List<dynamic>;
    tiles.add(<String, dynamic>{
      'id': 'old_uv',
      'type': 'uv',
      'title': 'UV',
      'x': 0,
      'y': 20,
      'w': 2,
      'h': 2,
      'options': <String, dynamic>{},
    });
    final layout = LayoutSpec.fromJson(raw);
    expect(layout.pages.first.tiles.any((tile) => tile.type == 'uv'), isFalse);
  });

  // FB Changed (20261214): an old layout may still name the retired Now tile.
  // The loader drops it, so the separate temperature and wind tiles remain.
  test('a retired Now tile is dropped when an old layout loads', () {
    final raw = jsonDecode(
      File('config/layouts/default.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final pages = raw['pages'] as List<dynamic>;
    final first = pages.first as Map<String, dynamic>;
    final tiles = first['tiles'] as List<dynamic>;
    tiles.add(<String, dynamic>{
      'id': 'old_now',
      'type': 'current',
      'title': 'Now',
      'x': 0,
      'y': 20,
      'w': 2,
      'h': 2,
      'options': <String, dynamic>{},
    });
    expect(validateLayout(raw), isEmpty);
    final layout = LayoutSpec.fromJson(raw);
    expect(
      layout.pages.first.tiles.any((tile) => tile.type == 'current'),
      isFalse,
    );
  });

  // FB Changed (20261214): the pressure unit is a profile field now.
  test('the pressure unit survives a JSON round trip', () {
    final profile = Profile()
      ..units = const Units(pressureUnit: PressureUnit.mmhg);
    final copy = Profile.fromJson(
      jsonDecode(jsonEncode(profile.toJson())) as Map<String, dynamic>,
    );
    expect(copy.units.pressureUnit, PressureUnit.mmhg);
    // An old profile has no pressure key and keeps millibar.
    final old = Profile.fromJson(<String, dynamic>{
      'units': <String, dynamic>{'temperature': 'celsius'},
    });
    expect(old.units.pressureUnit, PressureUnit.mbar);
  });

  // FB Changed (20261214): a tile can pick its own unit, so two tiles can show
  // the same weather in different units.
  test('a tile unit option overrides the profile default', () async {
    final support = Directory.systemTemp.createTempSync('tempest_tile_units');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    const tile = TileSpec(
      id: 'warm',
      type: 'temperature',
      title: 'Warm',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
      options: <String, dynamic>{
        'tempUnit': 'c',
        'windUnit': 'kph',
        'rainUnit': 'mm',
        'pressureUnit': 'inhg',
      },
    );
    final units = controller.unitsFor(tile);
    expect(units.temp, TempUnit.celsius);
    expect(units.wind, WindUnit.kph);
    expect(units.rain, RainUnit.mm);
    expect(units.pressureUnit, PressureUnit.inhg);
    // An empty option keeps the profile value.
    const plain = TileSpec(
      id: 'plain',
      type: 'temperature',
      title: 'Plain',
      x: 0,
      y: 0,
      w: 1,
      h: 1,
    );
    expect(controller.unitsFor(plain).temp, controller.profile.units.temp);
  });

  test('a layout survives the editor save and load', () {
    final raw = jsonDecode(
      File('config/layouts/default.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final layout = LayoutSpec.fromJson(raw);
    final copy = LayoutSpec.fromJson(layout.toJson());
    expect(copy.id, layout.id);
    expect(copy.pages.length, layout.pages.length);
    expect(copy.pages.first.tiles.length, layout.pages.first.tiles.length);
    final pressure = copy.pages.first.tiles.firstWhere(
      (tile) => tile.type == 'pressure',
    );
    expect(pressure.optionString('style', 'line'), 'line');
  });

  // FB Changed (20261221): the Settings dialog must keep the wide, always
  // visible scroll bar for touch screens. The old ScrollArea call followed
  // only the saved choice, so the bar could vanish in Settings when it was off.
  testWidgets('the settings dialog keeps a wide visible scroll bar', (
    WidgetTester tester,
  ) async {
    // FB Changed (20261221): the same narrow 440 x 760 window as the other
    // Settings header tests catches a row that overflows when the scroll bar
    // takes its strip beside the content.
    tester.view.physicalSize = const Size(440, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_settings_bar');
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
    // FB Changed (20261221): ProviderScope disposes the controller when the
    // test removes the tree, so the test must not dispose it a second time.
    // addTearDown(controller.dispose);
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
    // FB Changed (20261221): the narrow test layout must not overflow now.
    // The old diagnostic lines are kept, commented, for history.
    // final caught = tester.takeException();
    // expect(
    //   caught,
    //   isNull,
    //   reason: caught is FlutterError ? caught.toStringDeep() : '$caught',
    // );
    expect(tester.takeException(), isNull);
    final barFinder = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(Scrollbar),
    );
    expect(barFinder, findsOneWidget);
    final bar = tester.widget<Scrollbar>(barFinder);
    expect(bar.thumbVisibility, isTrue);
    expect(bar.trackVisibility, isTrue);
    expect(bar.thickness, appScrollbarThickness);
    expect(bar.interactive, isTrue);
    // FB Changed (20261221): unmount the tree, so ProviderScope disposes the
    // controller before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261221): pick a value in the new Title clock size choice,
  // press Save and close, and check that the controller keeps the choice.
  testWidgets('the Title clock size choice saves from Settings', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_title_pick');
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
    final normal = find.text('Normal (16 px)');
    await tester.ensureVisible(normal);
    await tester.pumpAndSettle();
    expect(normal, findsOneWidget);
    await tester.tap(normal);
    await tester.pumpAndSettle();
    // FB Changed (20261221): pick the smallest size, so a small value goes
    // through the Settings dialog and the save. The old pick is kept,
    // commented, for history.
    // await tester.tap(find.text('Large (20 px)').last);
    // await tester.pumpAndSettle();
    // expect(find.text('Large (20 px)'), findsOneWidget);
    await tester.tap(find.text('Tiny (8 px)').last);
    await tester.pumpAndSettle();
    expect(find.text('Tiny (8 px)'), findsOneWidget);
    // FB Changed (20261221): the save writes the profile file, so let real
    // async work run in short steps until the dialog closes. This is the same
    // pattern as the Settings header save test.
    await tester.tap(find.text('Save and close'));
    await tester.pump();
    for (
      var i = 0;
      i < 80 && find.text('Save and close').evaluate().isNotEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    // FB Changed (20261221): the saved choice is now the small size. The old
    // expect line is kept, commented, for history.
    // expect(controller.profile.titleClockSize, 'large');
    expect(controller.profile.titleClockSize, 'tiny');
    expect(find.text('Save and close'), findsNothing);
    // FB Changed (20261221): unmount the tree, so ProviderScope disposes the
    // controller before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261222): the Location fields are saved in profile.json and
  // load again. Bad values are rejected and both empty clears the point.
  test('the location setting is saved and checked', () async {
    final support = Directory.systemTemp.createTempSync('tempest_location');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    await controller.updateLocation(latitude: 40.7128, longitude: -74.006);
    expect(controller.profile.latitude, 40.7128);
    expect(controller.profile.longitude, -74.006);
    final file = File('${support.path}/profile.json');
    expect(await file.exists(), isTrue);
    final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(saved['latitude'], 40.7128);
    expect(saved['longitude'], -74.006);
    final loaded = await Profile.load(file);
    expect(loaded.latitude, 40.7128);
    expect(loaded.longitude, -74.006);
    // A value out of range or one empty field is rejected before it is saved.
    await expectLater(
      controller.updateLocation(latitude: 91, longitude: 0),
      throwsFormatException,
    );
    await expectLater(
      controller.updateLocation(latitude: 10),
      throwsFormatException,
    );
    expect(controller.profile.latitude, 40.7128);
    expect(controller.profile.longitude, -74.006);
    // Both empty clears the saved point.
    await controller.updateLocation();
    expect(controller.profile.latitude, isNull);
    expect(controller.profile.longitude, isNull);
    final cleared =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(cleared['latitude'], isNull);
    expect(cleared['longitude'], isNull);
  });

  // FB Changed (20261222): the station lookup fills the location only when it
  // is empty. A station change moves an auto-filled point, but a typed point
  // stays where the owner put it.
  test('the station fills the location only when it is empty', () async {
    final support = Directory.systemTemp.createTempSync('tempest_location_fill');
    addTearDown(() => support.deleteSync(recursive: true));
    final weatherFlow = MockClient((request) async {
      if (request.url.path.endsWith('/stations')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'stations': <dynamic>[
              <String, dynamic>{
                'station_id': 111,
                'name': 'One',
                'latitude': 40.0,
                'longitude': -89.0,
              },
              <String, dynamic>{
                'station_id': 222,
                'name': 'Two',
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
    );
    addTearDown(() async {
      controller.dispose();
      await pumpEventQueue(times: 10);
    });
    controller.token = 'test-token';
    await controller.updateProfile(stationId: '111');
    expect(controller.profile.latitude, 40.0);
    expect(controller.profile.longitude, -89.0);
    // The saved point came from station 111, so a new station moves it.
    await controller.updateProfile(stationId: '222');
    expect(controller.profile.latitude, 41.0);
    expect(controller.profile.longitude, -90.0);
    // A point typed by the owner stays when the station changes.
    await controller.updateLocation(latitude: 12.5, longitude: -45.25);
    await controller.updateProfile(stationId: '111');
    expect(controller.profile.latitude, 12.5);
    expect(controller.profile.longitude, -45.25);
  });

  // FB Changed (20261222): the station setup banner is hidden when a location
  // is saved without a station. Clearing the location brings the banner back.
  test('a saved location hides the station setup banner', () async {
    final support = Directory.systemTemp.createTempSync('tempest_location_banner');
    for (final name in <String>[
      'layouts',
      'themes',
      'sources',
      'secrets',
      'logs',
    ]) {
      Directory('${support.path}/$name').createSync(recursive: true);
    }
    final profile = Profile()
      ..latitude = 40.0
      ..longitude = -75.0;
    await profile.save(File('${support.path}/profile.json'));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      updateClient: UpdateClient(
        httpClient: MockClient((request) async => http.Response('{}', 500)),
        currentVersion: '0.5.1',
        platformKey: 'windows-x64',
      ),
      updateCache: _MemoryUpdateCache(),
      now: () => DateTime.utc(2026, 12, 22, 12),
    );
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
    expect(controller.setupMessage, isNull);
    await controller.updateLocation();
    // FB Changed (20261226): the setup banner now points to weather station
    // accounts and tile locations. The old expectation is kept, commented,
    // for history.
    // expect(
    //   controller.setupMessage,
    //   'Add your station number and WeatherFlow token, or your latitude and '
    //   'longitude, in Settings.',
    // );
    expect(
      controller.setupMessage,
      'Add a weather station in Settings, or set a location on each tile.',
    );
    await controller.updateLocation(latitude: 10, longitude: 20);
    expect(controller.setupMessage, isNull);
  });

  // FB Changed (20261222): type a latitude and longitude in Settings, get a
  // plain message for a bad value, then save the good value.
  testWidgets('the Location fields save from Settings', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(440, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final support = Directory.systemTemp.createTempSync('tempest_location_pick');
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
    final latField = find.byKey(const Key('settings-latitude'));
    final lonField = find.byKey(const Key('settings-longitude'));
    await tester.ensureVisible(latField);
    await tester.pumpAndSettle();
    // A latitude outside the range shows a plain message and does not save.
    await tester.enterText(latField, '95');
    await tester.enterText(lonField, '-75.25');
    await tester.tap(find.text('Save and close'));
    await tester.pump();
    expect(
      find.text('Latitude must be a number from -90 to 90.'),
      findsOneWidget,
    );
    expect(controller.profile.latitude, isNull);
    expect(find.text('Save and close'), findsOneWidget);
    // Fix the latitude and save.
    await tester.enterText(latField, '40.5');
    await tester.pump();
    await tester.tap(find.text('Save and close'));
    await tester.pump();
    for (
      var i = 0;
      i < 80 && find.text('Save and close').evaluate().isNotEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(controller.profile.latitude, 40.5);
    expect(controller.profile.longitude, -75.25);
    expect(find.text('Save and close'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261222): a location change clears the old point's alerts,
  // starts a new poll at once, and throws away an old reply that arrives late.
  test('a location change clears old alerts and drops an old reply', () async {
    final support =
        Directory.systemTemp.createTempSync('tempest_location_alerts');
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
    final newStarted = Completer<void>();
    final oldReply = Completer<http.Response>();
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
          if (point.startsWith('35.0000')) {
            if (!newStarted.isCompleted) {
              newStarted.complete();
            }
            return http.Response(
              jsonEncode(<String, dynamic>{'features': <dynamic>[]}),
              200,
            );
          }
        }
        return http.Response(
          jsonEncode(<String, dynamic>{'features': <dynamic>[]}),
          200,
        );
      }),
    );
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
      alertsClient: alertClient,
      updateClient: UpdateClient(
        httpClient: MockClient((request) async => http.Response('{}', 500)),
        currentVersion: '0.5.1',
        platformKey: 'windows-x64',
      ),
      updateCache: _MemoryUpdateCache(),
      now: () => DateTime.utc(2026, 12, 22, 12),
    );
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
    await controller.updateLocation(latitude: 40.0, longitude: -75.0);
    await oldStarted.future.timeout(const Duration(seconds: 5));
    await controller.updateLocation(latitude: 35.0, longitude: -90.0);
    await newStarted.future.timeout(const Duration(seconds: 5));
    await pumpEventQueue(times: 40);
    expect(controller.alerts, isEmpty);
    // The old point's reply arrives late and must not show for the new point.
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
    await pumpEventQueue(times: 40);
    expect(controller.alerts, isEmpty);
  });
}

// FB Changed (20261222): the banner test needs no update cache file.
class _MemoryUpdateCache extends UpdateCache {
  _MemoryUpdateCache() : super(File('tempest_settings_memory_cache.json'));

  UpdateSnapshot? saved;

  @override
  Future<UpdateSnapshot?> read() async => saved;

  @override
  Future<void> write(UpdateSnapshot snapshot) async {
    saved = snapshot;
  }
}
