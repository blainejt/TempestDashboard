// Tempest Dashboard
// FB Changed (20261221): tests for the reporting feature. They cover the
// Raspberry Pi platform check, masking, report text, the GitHub link, saved
// error files with their size and count limits, the log tail reader, the
// report window buttons and errors, and the report block at the top of
// Settings with the saved error notice.

import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
// FB Changed (20261228): the Android OS version tests mock the device channel.
// The old comment said the services import was new; it was already present.
// The old comment line is kept, commented, for history.
// This import line is new.
// FB Changed (20261228): this services import was already in the file. This
// import line stays and is used by the new tests.
import 'package:flutter/services.dart';
// FB Changed (20261228): the Android report tests set the target platform with
// debugDefaultTargetPlatformOverride. This import line is new.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261228): import the app version label so the report check
// follows the running version and does not need edits on a release bump.
import 'package:tempest_dashboard/core/app_info.dart';
import 'package:tempest_dashboard/core/log.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/core/report.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/state/providers.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/report/report_dialog.dart';
import 'package:tempest_dashboard/ui/settings/settings_screen.dart';
import 'package:tempest_dashboard/ui/theme/theme_spec.dart';

// FB Changed (20261221): the sample facts used by the tests. They name a
// Raspberry Pi so the model line is checked too.
const ReportFacts _facts = ReportFacts(
  appLine: 'Tempest Dashboard v0.0.10 Alpha (build 10)',
  releaseDate: '2026-12-21',
  commit: 'abc123',
  platform: 'Raspberry Pi',
  raspberryPiModel: 'Raspberry Pi 5 Model B Rev 1.0',
  osVersion: 'Linux 6.6',
  screen: '800 x 480',
);

const ReportFacts _linuxFacts = ReportFacts(
  appLine: 'Tempest Dashboard v0.0.10 Alpha (build 10)',
  releaseDate: '2026-12-21',
  commit: 'abc123',
  platform: 'Linux PC',
  osVersion: 'Linux 6.6',
  screen: '1280 x 800',
);

const String _secretToken = 'tok-secret-123';
const String _secretKey = 'aq-secret-456';
const String _station = '134458';
const String _home = r'C:\Users\Alice';

// FB Changed (20261221): opens a standalone report window in a test app.
Future<void> _showReport(
  WidgetTester tester, {
  ReportFacts facts = _facts,
  SavedErrorReport? saved,
  List<String> secrets = const <String>[_secretToken, _secretKey],
  String stationId = _station,
  String? homeDir = _home,
  Future<bool> Function(Uri uri)? openUrl,
  Future<void> Function(String text)? copyText,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ReportDialog(
          facts: facts,
          saved: saved,
          secrets: secrets,
          stationId: stationId,
          homeDir: homeDir,
          openUrl: openUrl,
          copyText: copyText,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _previewText(WidgetTester tester) {
  return tester
      .widget<Text>(find.byKey(const Key('report-preview')))
      .data!;
}

AppController _settingsController(Directory support) {
  for (final name in <String>[
    'layouts',
    'themes',
    'sources',
    'secrets',
    'logs',
    'reports',
  ]) {
    Directory('${support.path}/$name').createSync(recursive: true);
  }
  final controller = AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
  );
  controller.layout = const LayoutSpec(
    id: 'test',
    name: 'Test',
    grid: GridSpec(columns: 12, rowHeight: 82, gap: 8, padding: 12),
    pages: <PageSpec>[
      PageSpec(id: 'main', name: 'Main', tiles: <TileSpec>[]),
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
  TestWidgetsFlutterBinding.ensureInitialized();

  // FB Changed (20261228): on Android the report asks the device channel for
  // the release version and API level. These tests are new.
  test('the Android report reads the release version from the device channel', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(reportDeviceChannel, (call) async {
          if (call.method != 'osVersion') {
            return null;
          }
          return 'Android 15 (API 35)';
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(reportDeviceChannel, null);
    });
    final version = await readAndroidOsVersion(android: true);
    expect(version, 'Android 15 (API 35)');
    expect(await readAndroidOsVersion(android: false), isNull);
    // FB Changed (20261228): a bare Android name has no version number and
    // must become unknown. These lines are new.
    expect(reportOsVersionLabel('Android', 'Android'), 'unknown');
    expect(reportOsVersionLabel('Android', ''), 'unknown');
    expect(
      reportOsVersionLabel('Android', 'Android 15 (API 35)'),
      'Android 15 (API 35)',
    );
    final facts = ReportFacts.capture(
      operatingSystem: 'android',
      osVersion: version,
      screen: '800 x 1280',
    );
    expect(facts.platform, 'Android');
    expect(facts.osVersion, 'Android 15 (API 35)');
    final body = buildReportBody(
      kind: ReportKind.bug,
      details: 'Update failed',
      facts: facts,
    );
    expect(body, contains('- Platform: Android'));
    expect(body, contains('- OS: Android 15 (API 35)'));
  });

  test('a failing Android version channel returns null safely', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(reportDeviceChannel, (call) async {
          throw PlatformException(
            code: 'os_version_failed',
            message: 'Android version could not be read.',
          );
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(reportDeviceChannel, null);
    });
    expect(await readAndroidOsVersion(android: true), isNull);
  });

  // FB Changed (20261221): the platform check must say Raspberry Pi only when
  // the Linux board model names a Raspberry Pi. Any other board is Linux PC.
  test('the Raspberry Pi platform check reads the board model safely', () {
    expect(
      raspberryPiModelFrom('Raspberry Pi 5 Model B Rev 1.0\u0000'),
      'Raspberry Pi 5 Model B Rev 1.0',
    );
    expect(raspberryPiModelFrom('Some other ARM board'), isNull);
    expect(raspberryPiModelFrom(''), isNull);
    expect(
      reportPlatformLabel('linux', piModel: 'Raspberry Pi 4 Model B Rev 1.5'),
      'Raspberry Pi',
    );
    expect(reportPlatformLabel('linux'), 'Linux PC');
    expect(
      reportPlatformLabel('linux', piModel: 'Some other ARM board'),
      'Linux PC',
    );
    expect(reportPlatformLabel('windows'), 'Windows');
    expect(reportPlatformLabel('android'), 'Android');

    final temp = Directory.systemTemp.createTempSync('tempest_pi_model');
    addTearDown(() => temp.deleteSync(recursive: true));
    final modelFile = File('${temp.path}/model');
    modelFile.writeAsStringSync('Raspberry Pi 4 Model B Rev 1.5\u0000');
    expect(readRaspberryPiModel(file: modelFile), 'Raspberry Pi 4 Model B Rev 1.5');
    expect(readRaspberryPiModel(file: File('${temp.path}/missing')), isNull);
    final otherFile = File('${temp.path}/other');
    otherFile.writeAsStringSync('Some other board\u0000');
    expect(readRaspberryPiModel(file: otherFile), isNull);

    final piFacts = ReportFacts.capture(
      operatingSystem: 'linux',
      piModel: 'Raspberry Pi 5 Model B Rev 1.0',
      osVersion: 'Linux 6.6',
      screen: '800 x 480',
    );
    expect(piFacts.platform, 'Raspberry Pi');
    expect(piFacts.raspberryPiModel, 'Raspberry Pi 5 Model B Rev 1.0');
    // FB Changed (20261222): the app version is 0.5.0 Beta with build 11 now.
    // The old lines are kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.0.10 Alpha'));
    // expect(piFacts.appLine, contains('build 10'));
    // FB Changed (20261222): the app version is 0.5.1 Beta with build 12 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.5.0 Beta'));
    // FB Changed (20261222): the app version is 0.6.0 Beta with build 13 now. The old lines are kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.5.1 Beta'));
    // FB Changed (20261222): the app version is 0.6.1 Beta with build 14 now. The old lines are kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.6.0 Beta'));
    // FB Changed (20261223): the app version is 0.6.2 Beta with build 15 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.6.1 Beta'));
    // FB Changed (20261223): the app version is 0.6.3 Beta with build 16 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.6.2 Beta'));
    // FB Changed (20261224): the app version is 0.6.4 Beta with build 17 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.6.3 Beta'));
    // FB Changed (20261224): the app version is 0.6.5 Beta with build 18 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.6.4 Beta'));
    // FB Changed (20261224): the app version is 0.6.6 Beta with build 19 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.6.5 Beta'));
    // FB Changed (20261224): the app version is 0.6.7 Beta with build 20 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.6.6 Beta'));
    // FB Changed (20261225): the app version is 0.7.2 Beta with build 23 now. The old lines are kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.6.7 Beta'));
    // FB Changed (20261225): the app version is 0.7.3 Beta with build 24 now. The old lines are kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.7.2 Beta'));
    // FB Changed (20261225): the app version is 0.7.4 Beta with build 25 now. The old lines are kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.7.3 Beta'));
    // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.7.4 Beta'));
    // FB Changed (20261227): the app version is 0.8.1 now, so the report line shows v0.8.1 Beta. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.8.0 Beta'));
    // FB Changed (20261227): the app version is 0.8.2 now, so the report line shows v0.8.2 Beta. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.8.1 Beta'));
    // FB Changed (20261228): use the app version label with its release stage
    // instead of a fixed version, so a release bump does not need an edit
    // here. The old fixed line is kept, commented, for history.
    // expect(piFacts.appLine, contains('v0.8.2 Beta'));
    expect(piFacts.appLine, contains(appVersionWithStage));
    // expect(piFacts.appLine, contains('build 11'));
    // FB Changed (20261222): the build number is 13 now. The old line is kept,
    // commented, for history.
    // expect(piFacts.appLine, contains('build 12'));
    // expect(piFacts.appLine, contains('build 13'));
    // FB Changed (20261223): the build number is 15 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('build 14'));
    // FB Changed (20261223): the build number is 16 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('build 15'));
    // FB Changed (20261224): the build number is 17 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('build 16'));
    // FB Changed (20261224): the build number is 18 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('build 17'));
    // FB Changed (20261224): the build number is 19 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('build 18'));
    // FB Changed (20261224): the build number is 20 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('build 19'));
    // expect(piFacts.appLine, contains('build 20'));
    // FB Changed (20261225): the build number is 24 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('build 23'));
    // FB Changed (20261225): the build number is 25 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('build 24'));
    // FB Changed (20261226): the build number is 26 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('build 25'));
    // FB Changed (20261227): the build number is 27 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('build 26'));
    // FB Changed (20261227): the build number is 28 now. The old line is kept, commented, for history.
    // expect(piFacts.appLine, contains('build 27'));
    // FB Changed (20261228): use appBuild instead of a fixed build number, so
    // a release bump does not need an edit here. The old line is kept,
    // commented, for history.
    // expect(piFacts.appLine, contains('build 28'));
    expect(piFacts.appLine, contains('build $appBuild'));

    final pcFacts = ReportFacts.capture(
      operatingSystem: 'linux',
      piModel: '',
      osVersion: 'Linux 6.6',
      screen: '1280 x 800',
    );
    expect(pcFacts.platform, 'Linux PC');
    expect(pcFacts.raspberryPiModel, isNull);
    expect(reportScreenLabel(1280, 800), '1280 x 800');
    expect(reportScreenLabel(null, 800), 'unknown');
  });

  // FB Changed (20261221): tokens, keys, link secrets, Bearer values, home
  // paths and a station number must never show in masked text.
  test('masking hides secrets, link values, Bearer, home paths and station', () {
    const raw =
        'Boom tok-secret-123 and aq-secret-456 at C:\\Users\\Alice\\AppData '
        'station 134458\n'
        'https://example.test/x?token=tok-secret-123&key=plainkey&apikey=$_secretKey&api_key=hidden&station=1\n'
        'Authorization: Bearer abc.def.ghi\n'
        'path C:/Users/Alice/data and time 2026-12-21 15:30\n'
        'escaped C:\\\\Users\\\\Alice\\\\data\n'
        'encoded C%3A%5CUsers%5CAlice%5Cdata';
    final masked = maskReportText(
      raw,
      secrets: const <String>[_secretToken, _secretKey],
      stationId: _station,
      homeDir: _home,
    );
    expect(masked, isNot(contains(_secretToken)));
    expect(masked, isNot(contains(_secretKey)));
    expect(masked, isNot(contains('plainkey')));
    expect(masked, isNot(contains('hidden')));
    expect(masked, isNot(contains('Alice')));
    expect(masked, isNot(contains('abc.def.ghi')));
    expect(masked, isNot(contains('134458')));
    expect(masked, contains('token=***'));
    expect(masked, contains('key=***'));
    expect(masked, contains('apikey=***'));
    expect(masked, contains('api_key=***'));
    expect(masked, contains('Bearer ***'));
    expect(masked, contains('station=1'));
    expect(masked, contains('2026-12-21 15:30'));
    expect(masked, contains('station ***'));
    expect(masked, contains(r'~\AppData'));
    expect(masked, contains('~/data'));
  });

  // FB Changed (20261221): the report body holds only the type, the user
  // details and the safe facts. It is masked and the Pi model line appears
  // only for a Raspberry Pi.
  test('the report body holds the details and safe facts only', () {
    final body = buildReportBody(
      kind: ReportKind.bug,
      details: 'Boom at C:\\Users\\Alice\\file with $_secretToken',
      facts: _facts,
      secrets: const <String>[_secretToken, _secretKey],
      stationId: _station,
      homeDir: _home,
    );
    expect(body, contains('## Type\nBug'));
    expect(body, contains('## Details'));
    expect(body, contains('Boom at ~\\file with ***'));
    expect(body, contains('- App: Tempest Dashboard v0.0.10 Alpha (build 10)'));
    expect(body, contains('- Release date: 2026-12-21'));
    expect(body, contains('- Commit: abc123'));
    expect(body, contains('- Platform: Raspberry Pi'));
    expect(body, contains('- Raspberry Pi model: Raspberry Pi 5 Model B Rev 1.0'));
    expect(body, contains('- OS: Linux 6.6'));
    expect(body, contains('- Screen: 800 x 480'));
    expect(body, isNot(contains(_secretToken)));
    expect(body, isNot(contains('Alice')));

    final linuxBody = buildReportBody(
      kind: ReportKind.feature,
      details: '',
      facts: _linuxFacts,
    );
    expect(linuxBody, contains('## Type\nNew feature'));
    expect(linuxBody, contains('(No details added.)'));
    expect(linuxBody, contains('- Platform: Linux PC'));
    expect(linuxBody, isNot(contains('Raspberry Pi model')));
  });

  // FB Changed (20261221): the GitHub link uses one fixed https address with
  // encoded title and body values and no labels. A too-long link falls back
  // to the issue page with only the title.
  test('the GitHub link is fixed, encoded and falls back when too long', () {
    const title = 'Bug: "quote" & token=abc';
    const body = 'Line one\nLine two & #hash';
    final link = buildGithubIssueLink(title: title, body: body);
    expect(link.tooLong, isFalse);
    expect(link.uri.scheme, 'https');
    expect(link.uri.host, 'github.com');
    expect(link.uri.path, '/blainejt/TempestDashboard/issues/new');
    expect(link.uri.queryParameters['title'], title);
    expect(link.uri.queryParameters['body'], body);
    expect(link.uri.queryParameters.containsKey('labels'), isFalse);
    expect(link.uri.queryParameters.keys.toSet(), <String>{'title', 'body'});

    // FB Changed (20261221): a title alone that is too long falls back to the
    // plain fixed issue page with no query values.
    final bigTitle = buildGithubIssueLink(title: 'T' * 8000, body: 'x');
    expect(bigTitle.tooLong, isTrue);
    expect(bigTitle.uri.toString(), githubIssueBaseUrl);
    expect(bigTitle.uri.queryParameters.containsKey('title'), isFalse);

    final longLink = buildGithubIssueLink(
      title: 'Too long',
      body: 'x' * 9000,
    );
    expect(longLink.tooLong, isTrue);
    expect(longLink.uri.scheme, 'https');
    expect(longLink.uri.host, 'github.com');
    expect(longLink.uri.path, '/blainejt/TempestDashboard/issues/new');
    expect(longLink.uri.queryParameters['title'], 'Too long');
    expect(longLink.uri.queryParameters.containsKey('body'), isFalse);
    expect(longLink.uri.toString().length, lessThanOrEqualTo(maxIssueUrlLength));
  });

  // FB Changed (20261221): a saved error file is masked, bounded, listed
  // newest first and holds the starter error details for the report window.
  test('ReportStore saves a masked, bounded local error report', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_reports');
    addTearDown(() => temp.deleteSync(recursive: true));
    final store = ReportStore(reportsDir: Directory('${temp.path}/reports'));
    final logs = <String>[
      for (var i = 0; i < 80; i++)
        'log $i token=$_secretToken ${'x' * 160}',
    ];
    final saved = await store.saveError(
      title: 'Crash at C:\\Users\\Alice\\app',
      errorText: 'Boom $_secretToken at C:\\Users\\Alice\\file station $_station',
      stackTrace: 'stack line C:\\Users\\Alice\\file',
      facts: _facts,
      logLines: logs,
      secrets: const <String>[_secretToken, _secretKey],
      stationId: _station,
      homeDir: _home,
      now: DateTime.utc(2026, 12, 21, 15, 30),
    );
    expect(saved, isNotNull);
    final files = store.reportsDir
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.json'))
        .toList();
    expect(files.length, 1);
    final rawBytes = files.first.readAsBytesSync();
    expect(rawBytes.length, lessThanOrEqualTo(maxReportBytes));
    final text = utf8.decode(rawBytes);
    expect(text, isNot(contains(_secretToken)));
    expect(text, isNot(contains('Alice')));
    expect(text, isNot(contains(_station)));
    expect(text, contains('token=***'));
    expect(text, contains('station ***'));

    final loaded = await store.list();
    expect(loaded.length, 1);
    expect(loaded.first.id, saved!.id);
    expect(loaded.first.savedAtUtc, DateTime.utc(2026, 12, 21, 15, 30));
    expect(loaded.first.title, r'Crash at ~\app');
    expect(loaded.first.errorText, isNot(contains(_secretToken)));
    expect(loaded.first.stackTrace, isNot(contains('Alice')));
    expect(loaded.first.facts.platform, 'Raspberry Pi');
    expect(loaded.first.facts.raspberryPiModel, contains('Raspberry Pi 5'));
    expect(loaded.first.logLines.length, lessThanOrEqualTo(maxReportLogLines));
    expect(
      utf8.encode(loaded.first.logLines.join('\n')).length,
      lessThanOrEqualTo(maxReportLogBytes),
    );
    expect(loaded.first.logLines.last, contains('log 79'));
    expect(loaded.first.logLines.first, isNot(contains('log 0 ')));
    final starter = loaded.first.starterDetails();
    expect(starter, contains('Error:'));
    expect(starter, contains('Stack trace:'));
    expect(starter, contains('Recent log lines:'));
    expect(store.listSync().length, 1);
  });

  // FB Changed (20261221): a huge error and stack are cut down so one saved
  // report file never passes 32 KB, and a damaged file is skipped.
  test('ReportStore caps a huge report and skips a damaged file', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_report_cap');
    addTearDown(() => temp.deleteSync(recursive: true));
    final store = ReportStore(reportsDir: Directory('${temp.path}/reports'));
    final saved = await store.saveError(
      title: 'Huge error',
      errorText: 'E' * 70000,
      stackTrace: 'S' * 70000,
      facts: _facts,
      logLines: <String>[for (var i = 0; i < 50; i++) 'L$i ${'x' * 500}'],
      now: DateTime.utc(2026, 12, 21, 15, 31),
    );
    expect(saved, isNotNull);
    final file = File('${store.reportsDir.path}/${saved!.id}.json');
    expect(file.existsSync(), isTrue);
    expect(file.readAsBytesSync().length, lessThanOrEqualTo(maxReportBytes));
    final raw = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    expect(raw['schema'], errorReportSchema);
    expect((raw['error'] as String).isNotEmpty, isTrue);
    File('${store.reportsDir.path}/error-bad.json').writeAsStringSync('{bad');
    File('${store.reportsDir.path}/error-schema.json').writeAsStringSync(
      jsonEncode(<String, dynamic>{'schema': 'other'}),
    );
    final loaded = await store.list();
    expect(loaded.length, 1);
    expect(loaded.first.id, saved.id);
    // FB Changed (20261221): a damaged file is skipped, not treated as a
    // folder read failure.
    expect(store.listSync().length, 1);
    expect(store.lastError, isNull);
  });

  // FB Changed (20261221): only 20 saved reports are kept and the oldest are
  // deleted. Delete empty bound removes only report files.
  test('ReportStore keeps 20 reports and deletes the oldest', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_report_prune');
    addTearDown(() => temp.deleteSync(recursive: true));
    final store = ReportStore(reportsDir: Directory('${temp.path}/reports'));
    final base = DateTime.utc(2026, 12, 21, 12);
    for (var i = 0; i < 23; i++) {
      final saved = await store.saveError(
        title: 'Report $i',
        errorText: 'Error $i',
        stackTrace: '',
        facts: _linuxFacts,
        now: base.add(Duration(seconds: i)),
      );
      expect(saved, isNotNull);
    }
    final files = store.reportsDir
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.json'))
        .toList();
    expect(files.length, maxSavedReports);
    final reports = store.listSync();
    expect(reports.length, maxSavedReports);
    expect(reports.first.title, 'Report 22');
    expect(reports.last.title, 'Report 3');
    final keepFile = File('${store.reportsDir.path}/keep.txt')
      ..writeAsStringSync('not a report');
    final removed = await store.deleteAll();
    expect(removed, maxSavedReports);
    expect(store.listSync(), isEmpty);
    expect(keepFile.existsSync(), isTrue);
  });

  // FB Changed (20261221): the app-wide writer only works after attach and
  // masks the saved token file value and the station number from the profile.
  test('AppReports captures an error only after attach', () async {
    AppReports.instance.detach();
    expect(AppReports.instance.isAttached, isFalse);
    expect(
      await AppReports.instance.captureError('Before folders'),
      isNull,
    );

    final temp = Directory.systemTemp.createTempSync('tempest_app_reports');
    addTearDown(() => temp.deleteSync(recursive: true));
    for (final name in <String>[
      'layouts',
      'themes',
      'sources',
      'secrets',
      'logs',
      'reports',
    ]) {
      Directory('${temp.path}/$name').createSync(recursive: true);
    }
    final paths = AppPaths(supportDir: temp, cacheDir: temp);
    File('${paths.supportDir.path}/profile.json').writeAsStringSync(
      jsonEncode(<String, dynamic>{'stationId': _station}),
    );
    File(paths.tokenFile.path).writeAsStringSync(_secretToken);
    AppLog.instance.attach(paths.logsDir);
    AppReports.instance.attach(paths);
    addTearDown(AppReports.instance.detach);
    // FB Changed (20261228): prove that an automatic error report asks the
    // Android device channel and stores the version number. These lines are new.
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(reportDeviceChannel, (call) async {
          return call.method == 'osVersion' ? 'Android 15 (API 35)' : null;
        });
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(reportDeviceChannel, null);
    });
    final saved = await AppReports.instance.captureError(
      'Flutter error',
      error: StateError('Boom at $_secretToken station $_station'),
      stack: StackTrace.current,
      screen: '800 x 480',
    );
    expect(saved, isNotNull);
    expect(saved!.errorText, isNot(contains(_secretToken)));
    expect(saved.errorText, isNot(contains(_station)));
    expect(saved.facts.screen, '800 x 480');
    // FB Changed (20261228): the saved automatic report keeps the Android
    // release version and API level. This line is new.
    expect(saved.facts.osVersion, 'Android 15 (API 35)');
    final reports = ReportStore(reportsDir: paths.reportsDir).listSync();
    expect(reports.length, 1);
    // FB Changed (20261228): the file on disk also keeps the Android version.
    // This line is new.
    expect(reports.first.facts.osVersion, 'Android 15 (API 35)');
  });

  // FB Changed (20261230): AppReports saves the masked Data status summary with
  // the report and keeps it in the saved report text and JSON. This test is
  // new.
  test('AppReports saves the masked Data status summary with the report', () async {
    AppReports.instance.detach();
    final temp = Directory.systemTemp.createTempSync('tempest_status_report');
    addTearDown(() => temp.deleteSync(recursive: true));
    for (final name in <String>[
      'layouts',
      'themes',
      'sources',
      'secrets',
      'logs',
      'reports',
    ]) {
      Directory('${temp.path}/$name').createSync(recursive: true);
    }
    final paths = AppPaths(supportDir: temp, cacheDir: temp);
    File(paths.tokenFile.path).writeAsStringSync(_secretToken);
    AppLog.instance.attach(paths.logsDir);
    AppReports.instance.attach(paths);
    AppReports.instance.setDataStatusSummary(
      () => 'Data status\nRadar: Error\n  Cause: token=$_secretToken',
    );
    addTearDown(AppReports.instance.detach);
    final saved = await AppReports.instance.captureError(
      'Flutter error',
      error: StateError('Boom'),
    );
    expect(saved, isNotNull);
    expect(saved!.dataStatus, contains('Data status'));
    expect(saved.dataStatus, contains('Radar: Error'));
    expect(saved.dataStatus, isNot(contains(_secretToken)));
    expect(saved.dataStatus, contains('token=***'));
    expect(saved.starterDetails(), contains('Data status:'));
    expect(saved.toJson()['dataStatus'], saved.dataStatus);
    final readBack = SavedErrorReport.fromJson(
      Map<String, dynamic>.from(saved.toJson()),
      id: saved.id,
    );
    expect(readBack?.dataStatus, saved.dataStatus);
  });

  // FB Changed (20261230): a huge escaped error with a Data status summary
  // still shrinks below the byte limit instead of stopping when the summary
  // already fits its share. This test is new.
  test('ReportStore fits a huge escaped error with a Data status summary',
      () async {
    final temp = Directory.systemTemp.createTempSync(
      'tempest_status_report_cap',
    );
    addTearDown(() => temp.deleteSync(recursive: true));
    final store = ReportStore(reportsDir: Directory('${temp.path}/reports'));
    final saved = await store.saveError(
      title: 'Huge status error',
      errorText: '\x01' * 10000,
      stackTrace: '',
      facts: _facts,
      logLines: const <String>[],
      dataStatus: 'D' * 4000,
      now: DateTime.utc(2026, 12, 30, 15, 32),
    );
    expect(saved, isNotNull);
    final file = File('${store.reportsDir.path}/${saved!.id}.json');
    expect(file.existsSync(), isTrue);
    expect(file.readAsBytesSync().length, lessThanOrEqualTo(maxReportBytes));
    expect(saved.errorText, isNotEmpty);
    expect(saved.dataStatus, isNotEmpty);
  });

  // FB Changed (20261221): the log tail reader returns at most 50 lines or
  // 8 KB, keeps the newest lines, masks secrets and handles a missing log.
  test('AppLog.recentLines returns a masked, bounded tail', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_log_tail');
    addTearDown(() => temp.deleteSync(recursive: true));
    final logsDir = Directory('${temp.path}/logs')
      ..createSync(recursive: true);
    final logFile = File('${logsDir.path}/tempest_dashboard.log');
    final lines = <String>[
      for (var i = 0; i < 80; i++)
        '2026-12-21T15:00:00Z [INFO] line $i token=$_secretToken ${'z' * 150}',
    ];
    logFile.writeAsStringSync('${lines.join('\n')}\n');
    AppLog.instance.attach(logsDir);
    final recent = await AppLog.instance.recentLines(
      maxLines: maxReportLogLines,
      maxBytes: maxReportLogBytes,
    );
    expect(recent.length, lessThanOrEqualTo(maxReportLogLines));
    expect(recent, isNotEmpty);
    expect(
      utf8.encode(recent.join('\n')).length,
      lessThanOrEqualTo(maxReportLogBytes),
    );
    expect(recent.last, contains('line 79'));
    expect(recent.last, isNot(contains(_secretToken)));
    expect(recent.last, contains('token=***'));
    expect(recent.any((line) => line.contains('line 0 ')), isFalse);

    AppLog.instance.attach(Directory('${temp.path}/no_such_logs'));
    expect(await AppLog.instance.recentLines(), isEmpty);
  });

  // FB Changed (20261221): the report window previews the exact masked text,
  // copies it and opens one fixed GitHub link with the title and body.
  testWidgets('report window previews, copies and opens the GitHub link', (
    WidgetTester tester,
  ) async {
    Uri? opened;
    String? copied;
    await _showReport(
      tester,
      openUrl: (Uri uri) async {
        opened = uri;
        return true;
      },
      copyText: (String text) async {
        copied = text;
      },
    );
    expect(find.text('Report a problem or idea'), findsOneWidget);
    expect(find.textContaining('The issue is public.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('report-title')),
      'Bug token $_secretToken',
    );
    await tester.enterText(
      find.byKey(const Key('report-details')),
      'Boom at C:\\Users\\Alice\\file station $_station token=$_secretToken',
    );
    await tester.pump();
    final preview = _previewText(tester);
    expect(preview, contains('Title: Bug token ***'));
    expect(preview, contains('## Type\nBug'));
    expect(preview, contains('Boom at ~\\file station *** token=***'));
    expect(preview, contains('- Platform: Raspberry Pi'));
    expect(preview, contains('- Raspberry Pi model: Raspberry Pi 5 Model B Rev 1.0'));
    expect(preview, contains('- Release date: 2026-12-21'));
    expect(preview, isNot(contains(_secretToken)));
    expect(preview, isNot(contains('Alice')));
    expect(preview, isNot(contains(_station)));

    await tester.tap(find.byKey(const Key('report-copy')));
    await tester.pumpAndSettle();
    expect(copied, preview);
    expect(find.text('Report copied to the clipboard.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('report-open-github')));
    await tester.pumpAndSettle();
    expect(opened, isNotNull);
    expect(opened!.scheme, 'https');
    expect(opened!.host, 'github.com');
    expect(opened!.path, '/blainejt/TempestDashboard/issues/new');
    expect(opened!.queryParameters['title'], 'Bug token ***');
    expect(
      opened!.queryParameters.keys.toSet(),
      <String>{'title', 'body'},
    );
    expect(
      preview,
      buildReportPreview(
        title: opened!.queryParameters['title']!,
        body: opened!.queryParameters['body']!,
      ),
    );
    expect(find.textContaining('The browser did not open.'), findsNothing);
  });

  // FB Changed (20261221): the type choice changes the report type and the
  // fallback title when the short title is empty.
  testWidgets('report window changes type and uses a fallback title', (
    WidgetTester tester,
  ) async {
    await _showReport(tester, openUrl: (_) async => true);
    expect(_previewText(tester), contains('Title: Bug report'));
    await tester.tap(find.byKey(const Key('report-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New feature').last);
    await tester.pumpAndSettle();
    final preview = _previewText(tester);
    expect(preview, contains('Title: New feature idea'));
    expect(preview, contains('## Type\nNew feature'));
  });

  // FB Changed (20261221): a browser failure shows a clear line, tells the
  // user to press Copy report and keeps the window open.
  testWidgets('report window shows a clear line when the browser fails', (
    WidgetTester tester,
  ) async {
    await _showReport(
      tester,
      openUrl: (_) async => throw StateError('no browser'),
    );
    await tester.enterText(find.byKey(const Key('report-title')), 'Bug');
    await tester.pump();
    await tester.tap(find.byKey(const Key('report-open-github')));
    await tester.pumpAndSettle();
    expect(find.byType(ReportDialog), findsOneWidget);
    final message = tester.widget<Text>(find.byKey(const Key('report-message')));
    expect(message.data, contains('The browser did not open.'));
    expect(message.data, contains('Press Copy report'));
  });

  // FB Changed (20261221): a false result from the browser opener is handled
  // the same safe way.
  testWidgets('report window handles a false browser result', (
    WidgetTester tester,
  ) async {
    await _showReport(tester, openUrl: (_) async => false);
    await tester.tap(find.byKey(const Key('report-open-github')));
    await tester.pumpAndSettle();
    expect(find.byType(ReportDialog), findsOneWidget);
    final message = tester.widget<Text>(find.byKey(const Key('report-message')));
    expect(message.data, contains('The browser did not open.'));
    expect(message.data, contains('Press Copy report'));
  });

  // FB Changed (20261221): a too-long web link opens the issue page with the
  // title only, copies the report and tells the user to paste it.
  testWidgets('report window copies the report when the link is too long', (
    WidgetTester tester,
  ) async {
    Uri? opened;
    String? copied;
    await _showReport(
      tester,
      openUrl: (Uri uri) async {
        opened = uri;
        return true;
      },
      copyText: (String text) async {
        copied = text;
      },
    );
    await tester.enterText(find.byKey(const Key('report-title')), 'Too long');
    await tester.enterText(find.byKey(const Key('report-details')), 'x' * 9000);
    await tester.pump();
    final preview = _previewText(tester);
    await tester.tap(find.byKey(const Key('report-open-github')));
    await tester.pumpAndSettle();
    expect(opened, isNotNull);
    expect(opened!.path, '/blainejt/TempestDashboard/issues/new');
    expect(opened!.queryParameters['title'], 'Too long');
    expect(opened!.queryParameters.containsKey('body'), isFalse);
    expect(copied, preview);
    final message = tester.widget<Text>(find.byKey(const Key('report-message')));
    expect(message.data, contains('The web link was too long.'));
    expect(message.data, contains('Paste it into the issue body.'));
  });

  // FB Changed (20261221): when even the title alone is too long, the message
  // must not say the title was filled in. The page opens plain and the report
  // is copied for a paste.
  testWidgets('report window handles a too-long title fallback correctly', (
    WidgetTester tester,
  ) async {
    Uri? opened;
    String? copied;
    await _showReport(
      tester,
      openUrl: (Uri uri) async {
        opened = uri;
        return true;
      },
      copyText: (String text) async {
        copied = text;
      },
    );
    await tester.enterText(find.byKey(const Key('report-title')), 'T' * 8000);
    await tester.enterText(find.byKey(const Key('report-details')), 'Details');
    await tester.pump();
    final preview = _previewText(tester);
    await tester.tap(find.byKey(const Key('report-open-github')));
    await tester.pumpAndSettle();
    expect(opened, isNotNull);
    expect(opened.toString(), githubIssueBaseUrl);
    expect(opened!.queryParameters.containsKey('title'), isFalse);
    expect(opened!.queryParameters.containsKey('body'), isFalse);
    expect(copied, preview);
    final message = tester.widget<Text>(find.byKey(const Key('report-message')));
    expect(message.data, contains('GitHub opened the new issue page'));
    expect(message.data, contains('Paste it into the issue body.'));
    expect(message.data, isNot(contains('title filled in')));
  });

  // FB Changed (20261221): the report window fits the 760 x 400 Raspberry Pi
  // touchscreen window without an overflow. The actions stay reachable.
  testWidgets('report window fits a 760 x 400 Pi window', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _showReport(tester);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('report-preview')), findsOneWidget);
    expect(find.byKey(const Key('report-open-github')), findsOneWidget);
    expect(find.byKey(const Key('report-copy')), findsOneWidget);
    expect(find.byKey(const Key('report-close')), findsOneWidget);
  });

  // FB Changed (20261221): opening a saved error fills the type as Bug, a
  // starter title, the error text and the recent log lines. The user can edit
  // all of it before the report is sent.
  testWidgets('saved error fills the report window and stays editable', (
    WidgetTester tester,
  ) async {
    final saved = SavedErrorReport(
      id: 'error-20261221-153000-000',
      savedAtUtc: DateTime.utc(2026, 12, 21, 15, 30),
      title: 'Saved crash',
      errorText: 'Boom $_secretToken at C:\\Users\\Alice\\file',
      stackTrace: '#0 main (package:tempest_dashboard/main.dart:1)',
      logLines: const <String>[
        '2026-12-21T15:29:00Z [ERROR] line token=***',
        '2026-12-21T15:30:00Z [INFO] last line',
      ],
      facts: _facts,
    );
    Uri? opened;
    await _showReport(
      tester,
      saved: saved,
      openUrl: (Uri uri) async {
        opened = uri;
        return true;
      },
    );
    expect(find.textContaining('Saved error from'), findsOneWidget);
    final titleField = tester.widget<TextField>(
      find.byKey(const Key('report-title')),
    );
    expect(titleField.controller!.text, 'Saved crash');
    final detailsField = tester.widget<TextField>(
      find.byKey(const Key('report-details')),
    );
    expect(detailsField.controller!.text, contains('Error:'));
    expect(detailsField.controller!.text, contains('Stack trace:'));
    expect(detailsField.controller!.text, contains('Recent log lines:'));
    expect(detailsField.controller!.text, contains('last line'));
    expect(_previewText(tester), contains('## Type\nBug'));
    expect(_previewText(tester), contains('last line'));
    expect(_previewText(tester), contains('Raspberry Pi model'));
    expect(_previewText(tester), isNot(contains(_secretToken)));
    expect(_previewText(tester), isNot(contains('Alice')));

    await tester.enterText(
      find.byKey(const Key('report-details')),
      'Edited details only',
    );
    await tester.pump();
    expect(_previewText(tester), contains('Edited details only'));
    expect(_previewText(tester), isNot(contains('Recent log lines:')));
    await tester.tap(find.byKey(const Key('report-open-github')));
    await tester.pumpAndSettle();
    expect(opened, isNotNull);
    expect(opened!.queryParameters['body'], contains('Edited details only'));
  });

  // FB Changed (20261221): the report block sits first in Settings, above
  // station and keys, and the button opens the report window.
  testWidgets('the report block sits at the top of Settings', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_report_top');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _settingsController(support);
    await _openSettings(tester, controller);
    expect(tester.takeException(), isNull);
    expect(find.text('REPORT A PROBLEM OR IDEA'), findsOneWidget);
    // FB Changed (20261226): the Station and credentials section is now Weather stations. The old line is kept, commented, for history.
    // expect(find.text('STATION AND CREDENTIALS'), findsOneWidget);
    expect(find.text('WEATHER STATIONS'), findsOneWidget);
    final reportTop = tester.getTopLeft(find.text('REPORT A PROBLEM OR IDEA')).dy;
    final stationTop =
        // FB Changed (20261226): the section is Weather stations now. The old line is kept, commented, for history.
        // tester.getTopLeft(find.text('STATION AND CREDENTIALS')).dy;
        tester.getTopLeft(find.text('WEATHER STATIONS')).dy;
    expect(reportTop, lessThan(stationTop));
    final button = find.byKey(const Key('report-button'));
    expect(button, findsOneWidget);
    expect(
      tester.getRect(button).bottom,
      lessThanOrEqualTo(tester.getBottomLeft(find.byType(Dialog)).dy),
    );
    // FB Changed (20261228): the Settings report window asks the Android
    // device channel and shows the version number in its preview. These lines
    // are new.
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(reportDeviceChannel, (call) async {
          return call.method == 'osVersion' ? 'Android 15 (API 35)' : null;
        });
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(reportDeviceChannel, null);
    });
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(ReportDialog), findsOneWidget);
    expect(find.byKey(const Key('report-preview')), findsOneWidget);
    expect(_previewText(tester), contains('- OS: Android 15 (API 35)'));
    await tester.tap(find.byKey(const Key('report-close')));
    await tester.pumpAndSettle();
    expect(find.byType(ReportDialog), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // FB Changed (20261221): a saved error shows its notice at the top of
  // Settings. Open report fills the window and Delete removes only local
  // report files after a clear question.
  testWidgets('Settings shows, opens and deletes a saved error report', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_report_notice');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = _settingsController(support);
    final store = ReportStore(reportsDir: controller.paths.reportsDir);
    final saved = await tester.runAsync(
      () => store.saveError(
        title: 'Saved crash',
        errorText: 'Boom token=abc',
        stackTrace: '#0 main',
        facts: _facts,
        logLines: const <String>['2026-12-21T15:30:00Z [ERROR] boom'],
        now: DateTime.utc(2026, 12, 21, 15, 30),
      ),
    );
    expect(saved, isNotNull);
    expect(store.listSync().length, 1);

    await _openSettings(tester, controller);
    final notice = tester.widget<Text>(
      find.byKey(const Key('saved-report-notice')),
    );
    expect(notice.data, startsWith('1 saved error report from '));
    final reportTop = tester.getTopLeft(find.text('REPORT A PROBLEM OR IDEA')).dy;
    final noticeTop = tester.getTopLeft(find.byKey(const Key('saved-report-notice'))).dy;
    expect(reportTop, lessThan(noticeTop));
    final stationTop =
        // FB Changed (20261226): the section is Weather stations now. The old line is kept, commented, for history.
        // tester.getTopLeft(find.text('STATION AND CREDENTIALS')).dy;
        tester.getTopLeft(find.text('WEATHER STATIONS')).dy;
    expect(noticeTop, lessThan(stationTop));

    await tester.tap(find.byKey(const Key('open-saved-report')));
    await tester.pumpAndSettle();
    expect(find.byType(ReportDialog), findsOneWidget);
    final titleField = tester.widget<TextField>(
      find.byKey(const Key('report-title')),
    );
    expect(titleField.controller!.text, 'Saved crash');
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('report-details')))
          .controller!
          .text,
      contains('Boom token=***'),
    );
    await tester.tap(find.byKey(const Key('report-close')));
    await tester.pumpAndSettle();
    expect(find.byType(ReportDialog), findsNothing);

    await tester.tap(find.byKey(const Key('delete-saved-reports')));
    await tester.pumpAndSettle();
    expect(find.text('Delete saved error reports?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('saved-report-notice')), findsNothing);
    expect(store.listSync(), isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
