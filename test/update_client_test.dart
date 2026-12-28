// Tempest Dashboard
// FB Changed (20261217): added tests for the update check. They cover the
// release tag and version compare, the plain text release notes, picking the
// right file for each platform, every failure of the GitHub call, the saved
// cache file and the controller: one check a day, the saved dot after a
// restart, and a failed check that keeps a known update.
// FB Changed (20261220): the automatic check now repeats every 12 hours.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// FB Changed (20261217): the package name is tempest_dashboard now.
import 'package:tempest_dashboard/core/app_info.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/update/update_cache.dart';
import 'package:tempest_dashboard/data/update/update_client.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// FB Changed (20261228): import the shared next patch helper, so the demo
// update stays newer than the app after a release bump.
import 'version_test_support.dart';

const String _hex =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

// FB Changed (20261228): the demo update for the failure tests uses the next
// patch version after the running app, so a release bump does not need edits.
final String _nextVersion = nextPatchVersion();

Map<String, dynamic> _assetJson(
  String name, {
  String? digest = 'sha256:$_hex',
  String baseUrl =
      'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.2-alpha/',
}) {
  return <String, dynamic>{
    'name': name,
    'browser_download_url': '$baseUrl$name',
    'size': 12345,
    'digest': digest,
  };
}

Map<String, dynamic> _releaseMap({
  String tag = 'v0.0.2-alpha',
  String body = "## What's new\n\n* **Update check** added.\n* Faster radar.",
  bool draft = false,
  bool prerelease = false,
  List<Map<String, dynamic>>? assets,
  String htmlUrl =
      'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.2-alpha',
}) {
  final version = versionFromTag(tag) ?? '0.0.2';
  return <String, dynamic>{
    'tag_name': tag,
    'name': 'Tempest Dashboard $version Alpha',
    'body': body,
    'html_url': htmlUrl,
    'draft': draft,
    'prerelease': prerelease,
    'assets': assets ??
        <Map<String, dynamic>>[
          _assetJson('tempest-dashboard-$version-windows-x64.zip'),
          _assetJson('tempest-dashboard-$version-linux-x64.tar.gz'),
          _assetJson('tempest-dashboard-$version-linux-arm64.tar.gz'),
          _assetJson('tempest-dashboard-$version-android.apk'),
        ],
  };
}

String _releaseJson({
  String tag = 'v0.0.2-alpha',
  String body = "## What's new\n\n* **Update check** added.\n* Faster radar.",
  bool draft = false,
  bool prerelease = false,
  List<Map<String, dynamic>>? assets,
  String htmlUrl =
      'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.2-alpha',
}) {
  return jsonEncode(
    _releaseMap(
      tag: tag,
      body: body,
      draft: draft,
      prerelease: prerelease,
      assets: assets,
      htmlUrl: htmlUrl,
    ),
  );
}

http.Response _ok(String body) {
  return http.Response.bytes(utf8.encode(body), 200);
}

AppController _controller(
  Directory support,
  http.Client client, {
  DateTime Function()? now,
  String currentVersion = appVersion,
}) {
  return AppController(
    paths: AppPaths(supportDir: support, cacheDir: support),
    bundle: rootBundle,
    updateClient: UpdateClient(
      httpClient: client,
      currentVersion: currentVersion,
      platformKey: 'windows-x64',
    ),
    updateCache: UpdateCache(
      File('${support.path}/updates/update_check.json'),
      currentVersion: currentVersion,
    ),
    now: now ?? () => DateTime.utc(2026, 12, 17, 12),
  );
}

void main() {
  test('a release tag gives its version without the suffix', () {
    expect(versionFromTag('v0.0.2-alpha'), '0.0.2');
    expect(versionFromTag('v0.0.2'), '0.0.2');
    expect(versionFromTag('V1.2.3-beta'), '1.2.3');
    expect(versionFromTag('0.1.0'), '0.1.0');
    expect(versionFromTag(' v0.0.10-rc1 '), '0.0.10');
    expect(versionFromTag('release'), isNull);
    expect(versionFromTag('v0.x.2'), isNull);
    expect(versionFromTag(''), isNull);
    expect(versionFromTag('v'), isNull);
    expect(versionFromTag('v0.0.2+build'), isNull);
  });

  test('the version label adds the release stage', () {
    expect(versionLabelFor('0.0.2'), 'v0.0.2 Alpha');
    expect(versionLabelFor('0.5.0'), 'v0.5.0 Beta');
    expect(versionLabelFor('1.0.0'), 'v1.0.0');
  });

  test('the latest release gives the file for each platform', () {
    final body = _releaseJson();
    final cases = <String, String>{
      'windows-x64': 'tempest-dashboard-0.0.2-windows-x64.zip',
      'linux-x64': 'tempest-dashboard-0.0.2-linux-x64.tar.gz',
      'linux-arm64': 'tempest-dashboard-0.0.2-linux-arm64.tar.gz',
      'android': 'tempest-dashboard-0.0.2-android.apk',
    };
    for (final entry in cases.entries) {
      final result = parseLatestRelease(
        body,
        platformKey: entry.key,
        current: '0.0.1',
      );
      expect(result.ok, isTrue, reason: entry.key);
      expect(result.error, isNull, reason: entry.key);
      final update = result.update;
      expect(update, isNotNull, reason: entry.key);
      expect(update!.tag, 'v0.0.2-alpha');
      expect(update.version, '0.0.2');
      expect(update.versionLabel, 'v0.0.2 Alpha');
      expect(update.notes, "What's new\n\n• Update check added.\n• Faster radar.");
      expect(
        update.releasePageUrl,
        'https://github.com/blainejt/TempestDashboard/releases/tag/v0.0.2-alpha',
      );
      expect(update.asset.name, entry.value);
      expect(update.asset.size, 12345);
      expect(update.asset.sha256, _hex);
      expect(update.asset.downloadUrl.startsWith('https://'), isTrue);
      expect(update.asset.downloadUrl.endsWith(entry.value), isTrue);
    }
  });

  test('no update is offered for an older, equal or missing release', () {
    final body = _releaseJson();
    // Same version and a newer current version are not updates.
    expect(
      parseLatestRelease(body, platformKey: 'windows-x64', current: '0.0.2')
          .update,
      isNull,
    );
    expect(
      parseLatestRelease(body, platformKey: 'windows-x64', current: '0.0.3')
          .update,
      isNull,
    );
    // An older release tag is not an update.
    final older = parseLatestRelease(
      _releaseJson(tag: 'v0.0.1-alpha'),
      platformKey: 'windows-x64',
      current: '0.0.1',
    );
    expect(older.ok, isTrue);
    expect(older.update, isNull);
    // Drafts and pre-releases are never offered.
    final draft = parseLatestRelease(
      _releaseJson(draft: true),
      platformKey: 'windows-x64',
      current: '0.0.1',
    );
    expect(draft.ok, isTrue);
    expect(draft.update, isNull);
    final pre = parseLatestRelease(
      _releaseJson(prerelease: true),
      platformKey: 'windows-x64',
      current: '0.0.1',
    );
    expect(pre.ok, isTrue);
    expect(pre.update, isNull);
    // A release with no file for this platform is not offered.
    final androidOnly = parseLatestRelease(
      _releaseJson(
        assets: <Map<String, dynamic>>[
          _assetJson('tempest-dashboard-0.0.2-android.apk'),
        ],
      ),
      platformKey: 'windows-x64',
      current: '0.0.1',
    );
    expect(androidOnly.ok, isTrue);
    expect(androidOnly.update, isNull);
    // An unknown platform has no file.
    final unknown = parseLatestRelease(
      body,
      platformKey: 'macos-arm64',
      current: '0.0.1',
    );
    expect(unknown.ok, isTrue);
    expect(unknown.update, isNull);
  });

  test('a broken GitHub answer gives a short error', () {
    for (final body in <String>['not json', '[]', '{}', '{"tag_name": 5}']) {
      final result = parseLatestRelease(
        body,
        platformKey: 'windows-x64',
        current: '0.0.1',
      );
      expect(result.ok, isFalse, reason: body);
      expect(result.update, isNull, reason: body);
      expect(result.error, isNotNull, reason: body);
    }
    final badTag = parseLatestRelease(
      _releaseJson(tag: 'v0.x.2'),
      platformKey: 'windows-x64',
      current: '0.0.1',
    );
    expect(badTag.ok, isFalse);
    expect(badTag.error, 'The release version could not be read.');
  });

  test('a bad or missing digest leaves the SHA-256 value empty', () {
    final noDigest = parseLatestRelease(
      _releaseJson(
        assets: <Map<String, dynamic>>[
          _assetJson('tempest-dashboard-0.0.2-windows-x64.zip', digest: null),
        ],
      ),
      platformKey: 'windows-x64',
      current: '0.0.1',
    );
    expect(noDigest.update!.asset.sha256, isNull);
    final badDigest = parseLatestRelease(
      _releaseJson(
        assets: <Map<String, dynamic>>[
          _assetJson('tempest-dashboard-0.0.2-windows-x64.zip',
              digest: 'md5:1234'),
        ],
      ),
      platformKey: 'windows-x64',
      current: '0.0.1',
    );
    expect(badDigest.update!.asset.sha256, isNull);
    final upperDigest = parseLatestRelease(
      _releaseJson(
        assets: <Map<String, dynamic>>[
          _assetJson(
            'tempest-dashboard-0.0.2-windows-x64.zip',
            digest: 'SHA256:${_hex.toUpperCase()}',
          ),
        ],
      ),
      platformKey: 'windows-x64',
      current: '0.0.1',
    );
    expect(upperDigest.update!.asset.sha256, _hex);
  });

  test('a page link that is not https falls back to the release page', () {
    final result = parseLatestRelease(
      _releaseJson(htmlUrl: 'http://example.com/release'),
      platformKey: 'windows-x64',
      current: '0.0.1',
    );
    expect(result.update!.releasePageUrl, updateReleasesPageUrl);
  });

  test('release notes turn into plain text', () {
    expect(cleanReleaseNotes(null), '');
    expect(cleanReleaseNotes(''), '');
    expect(
      cleanReleaseNotes(
        '## What\'s Changed\r\n\r\n'
        '* **New** update check\n'
        '- Fixed `radar` tile\n'
        'See [the guide](https://example.com/guide).\n\n\n\nThanks!',
      ),
      'What\'s Changed\n\n'
      '• New update check\n'
      '• Fixed radar tile\n'
      'See the guide (https://example.com/guide).\n\n'
      'Thanks!',
    );
    final long = 'a' * (updateNotesMaxLength + 50);
    final cut = cleanReleaseNotes(long);
    expect(cut.length, updateNotesMaxLength + 1);
    expect(cut.endsWith('…'), isTrue);
  });

  test('the saved update info and snapshot survive a JSON trip', () {
    final result = parseLatestRelease(
      _releaseJson(),
      platformKey: 'windows-x64',
      current: '0.0.1',
    );
    final update = result.update!;
    final copy = UpdateInfo.fromJson(
      jsonDecode(jsonEncode(update.toJson())) as Map<String, dynamic>,
    );
    expect(copy, isNotNull);
    expect(copy!.version, update.version);
    expect(copy.notes, update.notes);
    expect(copy.releasePageUrl, update.releasePageUrl);
    expect(copy.asset.name, update.asset.name);
    expect(copy.asset.sha256, update.asset.sha256);

    // A bad saved update counts as missing.
    expect(UpdateInfo.fromJson(<String, dynamic>{'version': '0.0.2'}), isNull);
    expect(
      UpdateInfo.fromJson(
        <String, dynamic>{
          'tag': 'v0.0.2-alpha',
          'version': '0.0.2',
          'notes': '',
          'releasePageUrl': 'http://example.com',
          'asset': update.asset.toJson(),
        },
      ),
      isNull,
    );
    expect(
      UpdateAsset.fromJson(<String, dynamic>{
        'name': 'tempest-dashboard-0.0.2-windows-x64.zip',
        'downloadUrl': 'http://example.com/file.zip',
        'size': 1,
      }),
      isNull,
    );

    final time = DateTime.utc(2026, 12, 17, 12);
    final snapshot = UpdateSnapshot(
      lastCheckUtc: time,
      available: update,
      error: null,
    );
    // FB Changed (20261217): the app version is 0.0.2 now, so this test models
    // an app at 0.0.1 that saves the 0.0.2 demo update. The old lines are kept,
    // commented, for history.
    // final saved = UpdateSnapshot.fromJson(
    //   jsonDecode(jsonEncode(snapshot.toJson())) as Map<String, dynamic>,
    // );
    final saved = UpdateSnapshot.fromJson(
      jsonDecode(jsonEncode(snapshot.toJson())) as Map<String, dynamic>,
      current: '0.0.1',
    );
    expect(saved, isNotNull);
    expect(saved!.lastCheckUtc, time);
    expect(saved.available!.version, '0.0.2');
    expect(saved.error, isNull);

    // The same saved update is dropped once the app is that version.
    final afterUpdate = UpdateSnapshot.fromJson(
      snapshot.toJson(),
      current: '0.0.2',
    );
    expect(afterUpdate, isNotNull);
    expect(afterUpdate!.available, isNull);
    expect(afterUpdate.lastCheckUtc, time);

    // An empty map is no saved answer.
    expect(UpdateSnapshot.fromJson(<String, dynamic>{}), isNull);
  });

  test('the cache file stores, reads and survives broken files', () async {
    final support = Directory.systemTemp.createTempSync('tempest_update_cache');
    addTearDown(() => support.deleteSync(recursive: true));
    final file = File('${support.path}/updates/update_check.json');
    // FB Changed (20261217): the app version is 0.0.2 now, so the cache in
    // this test uses current version 0.0.1 to keep the demo 0.0.2 update.
    // The old line is kept, commented, for history.
    // final cache = UpdateCache(file);
    final cache = UpdateCache(file, currentVersion: '0.0.1');
    expect(await cache.read(), isNull);

    final update = parseLatestRelease(
      _releaseJson(),
      platformKey: 'windows-x64',
      current: '0.0.1',
    ).update;
    final time = DateTime.utc(2026, 12, 17, 12);
    await cache.write(
      UpdateSnapshot(
        lastCheckUtc: time,
        available: update,
        error: null,
      ),
    );
    expect(await file.exists(), isTrue);
    final saved = await cache.read();
    expect(saved, isNotNull);
    expect(saved!.lastCheckUtc, time);
    expect(saved.available!.version, '0.0.2');

    // A later app version drops the old update but keeps the check time.
    final newerApp = UpdateCache(file, currentVersion: '0.0.2');
    final afterUpdate = await newerApp.read();
    expect(afterUpdate!.available, isNull);
    expect(afterUpdate.lastCheckUtc, time);

    // Broken content counts as no saved answer.
    await file.writeAsString('not json');
    expect(await cache.read(), isNull);
    await file.writeAsString('[]');
    expect(await cache.read(), isNull);
  });

  test('the GitHub call sends the right headers and reads the answer', () async {
    Uri? seenUri;
    Map<String, String>? seenHeaders;
    final client = MockClient((request) async {
      seenUri = request.url;
      seenHeaders = request.headers;
      return _ok(_releaseJson());
    });
    final updateClient = UpdateClient(
      httpClient: client,
      currentVersion: '0.0.1',
      platformKey: 'windows-x64',
    );
    addTearDown(updateClient.close);
    final result = await updateClient.check();
    expect(seenUri.toString(), updateReleasesApiUrl);
    expect(seenHeaders!['Accept'], 'application/vnd.github+json');
    expect(seenHeaders!['X-GitHub-Api-Version'], '2022-11-28');
    expect(seenHeaders!['User-Agent'], 'TempestDashboard/0.0.1');
    expect(result.ok, isTrue);
    expect(result.update!.version, '0.0.2');
  });

  test('each GitHub failure gives a short message and never throws', () async {
    Future<UpdateCheckResult> answerWith(
      Future<http.Response> Function(http.Request request) handler,
    ) async {
      final updateClient = UpdateClient(
        httpClient: MockClient(handler),
        currentVersion: '0.0.1',
        platformKey: 'windows-x64',
      );
      try {
        return await updateClient.check();
      } finally {
        updateClient.close();
      }
    }

    final notFound = await answerWith(
      (request) async => http.Response('{}', 404),
    );
    expect(notFound.ok, isFalse);
    expect(notFound.error, 'Release information was not found.');

    final forbidden = await answerWith(
      (request) async => http.Response('{}', 403),
    );
    expect(forbidden.error, 'GitHub asked the app to wait before the next check.');

    final tooMany = await answerWith(
      (request) async => http.Response('{}', 429),
    );
    expect(tooMany.error, 'GitHub asked the app to wait before the next check.');

    final server = await answerWith(
      (request) async => http.Response('{}', 500),
    );
    expect(server.error, 'GitHub answered with code 500.');

    final offline = await answerWith(
      (request) async => throw const SocketException('offline'),
    );
    expect(offline.error, 'No internet connection.');

    final timeout = await answerWith(
      (request) async => throw TimeoutException('slow'),
    );
    expect(timeout.error, 'GitHub did not answer in time.');

    final odd = await answerWith(
      (request) async => _ok('not json'),
    );
    expect(odd.error, 'GitHub sent an unexpected answer.');

    final other = await answerWith(
      (request) async => throw StateError('odd'),
    );
    expect(other.error, 'The update check failed.');
  });

  // FB Changed (20261220): the automatic check now runs at launch and from
  // the 12 hour timer. The old test names are kept, commented, for history.
  // FB Changed (20261220): the automatic check now runs at most once in 12
  // hours, and the app repeats it every 12 hours while it stays open.
  // test('the automatic check runs at most once a day; the button always runs',
  // test('the automatic check runs at most once in 12 hours; the button always runs',
  test('the automatic check always runs at launch and the button always runs',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_update_auto');
    addTearDown(() => support.deleteSync(recursive: true));
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return _ok(_releaseJson());
    });
    var now = DateTime.utc(2026, 12, 17, 12);
    // FB Changed (20261217): the app version is 0.0.2 now, so these controller
    // tests pass current version 0.0.1 to keep the demo 0.0.2 release an
    // update. The old line is kept, commented, for history.
    // final controller = _controller(support, client, now: () => now);
    final controller = _controller(
      support,
      client,
      currentVersion: '0.0.1',
      now: () => now,
    );
    addTearDown(controller.dispose);

    await controller.autoCheckForUpdates();
    expect(calls, 1);
    expect(controller.availableUpdate?.version, '0.0.2');
    expect(controller.availableUpdate?.versionLabel, 'v0.0.2 Alpha');
    expect(controller.updateError, isNull);
    expect(controller.updateLastCheckedUtc, now);
    expect(controller.updateChecking, isFalse);

    // FB Changed (20261220): the automatic check now always asks GitHub when
    // it runs; the launch check and the 12 hour timer call it. The old guarded
    // steps are kept, commented, for history.
    // // 23 hours later the check is skipped.
    // now = now.add(const Duration(hours: 23));
    // await controller.autoCheckForUpdates();
    // expect(calls, 1);
    //
    // // A day and an hour later it runs again.
    // now = now.add(const Duration(hours: 2));
    // await controller.autoCheckForUpdates();
    // expect(calls, 2);
    //
    // // 11 hours later the check is skipped.
    // now = now.add(const Duration(hours: 11));
    // await controller.autoCheckForUpdates();
    // expect(calls, 1);
    //
    // // 12 hours after the last check it runs again.
    // now = now.add(const Duration(hours: 1));
    // await controller.autoCheckForUpdates();
    // expect(calls, 2);
    // A restart five minutes after a check still asks GitHub at launch.
    now = now.add(const Duration(minutes: 5));
    await controller.autoCheckForUpdates();
    expect(calls, 2);

    // The Settings button always asks GitHub.
    await controller.checkForUpdatesNow();
    expect(calls, 3);
    expect(controller.availableUpdate?.version, '0.0.2');
  });

  test('the saved answer restores the dot after a restart', () async {
    final support = Directory.systemTemp.createTempSync('tempest_update_saved');
    addTearDown(() => support.deleteSync(recursive: true));
    final start = DateTime.utc(2026, 12, 17, 12);
    // FB Changed (20261217): the app version is 0.0.2 now, so current version
    // 0.0.1 keeps the demo 0.0.2 release an update. The old lines are kept,
    // commented, for history.
    // final first = _controller(
    //   support,
    //   MockClient((request) async => _ok(_releaseJson())),
    //   now: () => start,
    // );
    final first = _controller(
      support,
      MockClient((request) async => _ok(_releaseJson())),
      currentVersion: '0.0.1',
      now: () => start,
    );
    addTearDown(first.dispose);
    await first.autoCheckForUpdates();
    expect(first.availableUpdate, isNotNull);

    var secondCalls = 0;
    // FB Changed (20261217): the app version is 0.0.2 now, so current version
    // 0.0.1 keeps the demo 0.0.2 release an update. The old lines are kept,
    // commented, for history.
    // final second = _controller(
    //   support,
    //   MockClient((request) async {
    //     secondCalls++;
    //     return _ok(_releaseJson());
    //   }),
    //   now: () => start.add(const Duration(hours: 1)),
    // );
    final second = _controller(
      support,
      MockClient((request) async {
        secondCalls++;
        return _ok(_releaseJson());
      }),
      currentVersion: '0.0.1',
      now: () => start.add(const Duration(hours: 1)),
    );
    addTearDown(second.dispose);
    var notified = 0;
    second.addListener(() => notified++);
    // FB Changed (20261220): the launch check now always asks GitHub, even
    // when the saved check is only an hour old. The old lines are kept,
    // commented, for history.
    // await second.startUpdateCheck();
    // expect(second.availableUpdate?.version, '0.0.2');
    // expect(second.updateLastCheckedUtc, start);
    // expect(second.updateError, isNull);
    // expect(notified, greaterThan(0));
    // expect(secondCalls, 0);
    //
    // // Still inside the same day, so the check does not ask GitHub again.
    // await second.autoCheckForUpdates();
    // expect(secondCalls, 0);
    // expect(second.availableUpdate?.version, '0.0.2');
    await second.startUpdateCheck();
    expect(second.availableUpdate?.version, '0.0.2');
    expect(second.updateLastCheckedUtc, start.add(const Duration(hours: 1)));
    expect(second.updateError, isNull);
    expect(notified, greaterThan(0));
    expect(secondCalls, 1);

    // A day and an hour after the saved check, the start check asks GitHub.
    var thirdCalls = 0;
    // FB Changed (20261217): the app version is 0.0.2 now, so current version
    // 0.0.1 keeps the demo 0.0.2 release an update. The old lines are kept,
    // commented, for history.
    // final third = _controller(
    //   support,
    //   MockClient((request) async {
    //     thirdCalls++;
    //     return _ok(_releaseJson());
    //   }),
    //   now: () => start.add(const Duration(hours: 25)),
    // );
    final third = _controller(
      support,
      MockClient((request) async {
        thirdCalls++;
        return _ok(_releaseJson());
      }),
      currentVersion: '0.0.1',
      now: () => start.add(const Duration(hours: 25)),
    );
    addTearDown(third.dispose);
    await third.startUpdateCheck();
    expect(thirdCalls, 1);
    expect(third.availableUpdate?.version, '0.0.2');
    expect(third.updateLastCheckedUtc, start.add(const Duration(hours: 25)));
  });

  test('a failed check keeps a known update and shows the error', () async {
    final support = Directory.systemTemp.createTempSync('tempest_update_fail');
    addTearDown(() => support.deleteSync(recursive: true));
    var fail = false;
    final client = MockClient((request) async {
      if (fail) {
        return http.Response('{}', 500);
      }
      // FB Changed (20261217): the app version is 0.0.2 now, so this test's
      // demo release is 0.0.3 to stay newer than the app. The old line is
      // kept, commented, for history.
      // FB Changed (20261217): the app version is 0.0.3 now, so this test's
      // demo release is 0.0.4 to stay newer than the app. The old line is
      // kept, commented, for history.
      // return _ok(_releaseJson());
      // return _ok(_releaseJson(tag: 'v0.0.3-alpha'));
      // FB Changed (20261220): the app version is 0.0.5 now, so this test's
      // demo release is 0.0.6 to stay newer than the app. The old lines are
      // kept, commented, for history.
      // FB Changed (20261221): the app version is 0.0.6 now, so this test's
      // demo release is 0.0.7 to stay newer than the app. The old lines are
      // kept, commented, for history.
      // FB Changed (20261221): the app version is 0.0.7 now, so this test's
      // demo release is 0.0.8 to stay newer than the app. The old lines are
      // kept, commented, for history.
      // FB Changed (20261218): the app version is 0.0.4 now, so this test's
      // demo release is 0.0.5 to stay newer than the app. The old line is
      // kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.0.4-alpha'));
      // return _ok(_releaseJson(tag: 'v0.0.5-alpha'));
      // return _ok(_releaseJson(tag: 'v0.0.6-alpha'));
      // return _ok(_releaseJson(tag: 'v0.0.7-alpha'));
      // FB Changed (20261221): the app version is 0.0.8 now, so this test's
      // demo release is 0.0.9 to stay newer than the app. The old line is
      // kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.0.8-alpha'));
      // FB Changed (20261221): the app version is 0.0.9 now, so this test's
      // demo release is 0.0.10 to stay newer than the app. The old line is
      // kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.0.9-alpha'));
      // FB Changed (20261221): the app version is 0.0.10 now, so this test's
      // demo release is 0.0.11 to stay newer than the app. The old line is
      // kept, commented, for history.
      // FB Changed (20261222): the app version is 0.5.0 now, so this test's
      // demo release is 0.5.1 Beta to stay newer than the app. The old line is
      // kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.0.11-alpha'));
      // FB Changed (20261222): the app version is 0.5.1 now, so the demo release is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.5.1-beta'));
      // FB Changed (20261222): the app version is 0.6.0 now, so the demo release is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.5.2-beta'));
      // FB Changed (20261222): the app version is 0.6.1 now, so the demo release is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.6.1-beta'));
      // FB Changed (20261223): the app version is 0.6.2 now, so the demo release is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.6.2-beta'));
      // FB Changed (20261223): the app version is 0.6.3 now, so the demo release is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.6.3-beta'));
      // FB Changed (20261224): the app version is 0.6.4 now, so the demo release is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.6.4-beta'));
      // FB Changed (20261224): the app version is 0.6.5 now, so the demo release is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.6.5-beta'));
      // FB Changed (20261224): the app version is 0.6.6 now, so the demo release is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.6.6-beta'));
      // FB Changed (20261224): the app version is 0.6.7 now, so the demo release is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.6.7-beta'));
      // FB Changed (20261225): the app version is 0.7.2 now, so the demo release is 0.7.3 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.6.8-beta'));
      // FB Changed (20261225): the app version is 0.7.3 now, so the demo release is 0.7.4 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.7.3-beta'));
      // FB Changed (20261225): the app version is 0.7.4 now, so the demo update is 0.7.5 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.7.4-beta'));
      // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.7.5-beta'));
      // FB Changed (20261227): the app version is 0.8.1 now, so the demo update is 0.8.2 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.8.1-beta'));
      // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
      // return _ok(_releaseJson(tag: 'v0.8.2-beta'));
      // FB Changed (20261228): use the shared next patch helper for the demo
      // release tag instead of a fixed tag. The old line is kept, commented,
      // for history.
      // return _ok(_releaseJson(tag: 'v0.8.3-beta'));
      return _ok(_releaseJson(tag: 'v$_nextVersion-beta'));
    });
    // FB Changed (20261217): the app version is 0.0.2 now, so current version
    // 0.0.1 keeps the 0.0.3 demo release an update. The old line is kept,
    // commented, for history.
    // FB Changed (20261217): the app version is 0.0.3 now, so current version
    // 0.0.1 keeps the 0.0.4 demo release an update.
    // final controller = _controller(support, client);
    final controller = _controller(support, client, currentVersion: '0.0.1');
    addTearDown(controller.dispose);
    await controller.autoCheckForUpdates();
    // FB Changed (20261217): the demo release in this test is 0.0.3 now. The
    // old line is kept, commented, for history.
    // FB Changed (20261217): the demo release in this test is 0.0.4 now. The
    // old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.2');
    // expect(controller.availableUpdate?.version, '0.0.3');
    // FB Changed (20261220): the demo release in this test is 0.0.6 now. The
    // old line is kept, commented, for history.
    // FB Changed (20261221): the demo release in this test is 0.0.7 now. The
    // old line is kept, commented, for history.
    // FB Changed (20261221): the demo release in this test is 0.0.8 now. The
    // old line is kept, commented, for history.
    // FB Changed (20261218): the demo release in this test is 0.0.5 now. The
    // old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.4');
    // expect(controller.availableUpdate?.version, '0.0.5');
    // expect(controller.availableUpdate?.version, '0.0.6');
    // expect(controller.availableUpdate?.version, '0.0.7');
    // FB Changed (20261221): the demo release in this test is 0.0.9 now. The
    // old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.8');
    // FB Changed (20261221): the demo release in this test is 0.0.10 now. The
    // old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.9');
    // FB Changed (20261221): the demo release in this test is 0.0.11 now. The
    // old line is kept, commented, for history.
    // FB Changed (20261222): the demo release in this test is 0.5.1 now. The
    // old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.11');
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo release is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.5.1');
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo release is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.5.2');
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo release is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.1');
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo release is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.2');
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo release is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.3');
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo release is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.4');
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo release is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.5');
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo release is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.6');
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo release is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.7');
    // FB Changed (20261225): the demo release is 0.7.3 now. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.8');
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

    fail = true;
    await controller.checkForUpdatesNow();
    // FB Changed (20261217): the demo release in this test is 0.0.3 now. The
    // old line is kept, commented, for history.
    // FB Changed (20261217): the demo release in this test is 0.0.4 now. The
    // old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.2');
    // expect(controller.availableUpdate?.version, '0.0.3');
    // FB Changed (20261220): the demo release in this test is 0.0.6 now. The
    // old line is kept, commented, for history.
    // FB Changed (20261221): the demo release in this test is 0.0.7 now. The
    // old line is kept, commented, for history.
    // FB Changed (20261221): the demo release in this test is 0.0.8 now. The
    // old line is kept, commented, for history.
    // FB Changed (20261218): the demo release in this test is 0.0.5 now. The
    // old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.4');
    // expect(controller.availableUpdate?.version, '0.0.5');
    // expect(controller.availableUpdate?.version, '0.0.6');
    // expect(controller.availableUpdate?.version, '0.0.7');
    // FB Changed (20261221): the demo release in this test is 0.0.9 now. The
    // old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.8');
    // FB Changed (20261221): the demo release in this test is 0.0.10 now. The
    // old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.9');
    // FB Changed (20261221): the demo release in this test is 0.0.11 now. The
    // old line is kept, commented, for history.
    // FB Changed (20261222): the demo release in this test is 0.5.1 now. The
    // old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.0.11');
    // FB Changed (20261222): the app version is 0.5.1 now, so the demo release is 0.5.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.5.1');
    // FB Changed (20261222): the app version is 0.6.0 now, so the demo release is 0.6.1 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.5.2');
    // FB Changed (20261222): the app version is 0.6.1 now, so the demo release is 0.6.2 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.1');
    // FB Changed (20261223): the app version is 0.6.2 now, so the demo release is 0.6.3 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.2');
    // FB Changed (20261223): the app version is 0.6.3 now, so the demo release is 0.6.4 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.3');
    // FB Changed (20261224): the app version is 0.6.4 now, so the demo release is 0.6.5 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.4');
    // FB Changed (20261224): the app version is 0.6.5 now, so the demo release is 0.6.6 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.5');
    // FB Changed (20261224): the app version is 0.6.6 now, so the demo release is 0.6.7 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.6');
    // FB Changed (20261224): the app version is 0.6.7 now, so the demo release is 0.6.8 to stay newer than the app. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.7');
    // FB Changed (20261225): the demo release is 0.7.3 now. The old line is kept, commented, for history.
    // expect(controller.availableUpdate?.version, '0.6.8');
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
    expect(controller.updateError, 'GitHub answered with code 500.');
  });

  test('a failed first check stores the error; a good check clears it',
      () async {
    final support = Directory.systemTemp.createTempSync('tempest_update_err');
    addTearDown(() => support.deleteSync(recursive: true));
    var answer = 404;
    final client = MockClient((request) async {
      if (answer == 200) {
        return _ok(_releaseJson(tag: 'v0.0.1-alpha'));
      }
      return http.Response('{}', answer);
    });
    // FB Changed (20261217): the app version is 0.0.2 now, so current version
    // 0.0.1 keeps the demo 0.0.2 release an update. The old line is kept,
    // commented, for history.
    // final controller = _controller(support, client);
    final controller = _controller(support, client, currentVersion: '0.0.1');
    addTearDown(controller.dispose);

    await controller.autoCheckForUpdates();
    expect(controller.availableUpdate, isNull);
    expect(controller.updateError, 'Release information was not found.');
    final saved = await UpdateCache(
      File('${support.path}/updates/update_check.json'),
    ).read();
    expect(saved!.error, 'Release information was not found.');
    expect(saved.available, isNull);

    answer = 200;
    await controller.checkForUpdatesNow();
    expect(controller.updateError, isNull);
    expect(controller.availableUpdate, isNull);
  });

  test('a second check does not start while the first is running', () async {
    final support = Directory.systemTemp.createTempSync('tempest_update_busy');
    addTearDown(() => support.deleteSync(recursive: true));
    final completer = Completer<http.Response>();
    var calls = 0;
    final client = MockClient((request) {
      calls++;
      return completer.future;
    });
    // FB Changed (20261217): the app version is 0.0.2 now, so current version
    // 0.0.1 keeps the demo 0.0.2 release an update. The old line is kept,
    // commented, for history.
    // final controller = _controller(support, client);
    final controller = _controller(support, client, currentVersion: '0.0.1');
    addTearDown(controller.dispose);

    final first = controller.checkForUpdatesNow();
    await Future<void>.delayed(Duration.zero);
    expect(controller.updateChecking, isTrue);
    expect(calls, 1);

    // A second press while the first check runs does nothing.
    await controller.checkForUpdatesNow();
    expect(calls, 1);

    completer.complete(_ok(_releaseJson()));
    await first;
    expect(controller.updateChecking, isFalse);
    expect(controller.availableUpdate?.version, '0.0.2');
  });

  test('a check that ends after the app closes does not throw', () async {
    final support = Directory.systemTemp.createTempSync('tempest_update_gone');
    addTearDown(() => support.deleteSync(recursive: true));
    final completer = Completer<http.Response>();
    // FB Changed (20261217): the app version is 0.0.2 now, so current version
    // 0.0.1 keeps the demo 0.0.2 release an update. The old lines are kept,
    // commented, for history.
    // final controller = _controller(
    //   support,
    //   MockClient((request) => completer.future),
    // );
    final controller = _controller(
      support,
      MockClient((request) => completer.future),
      currentVersion: '0.0.1',
    );
    final pending = controller.checkForUpdatesNow();
    await Future<void>.delayed(Duration.zero);
    // The app closes while GitHub has not answered yet.
    controller.dispose();
    completer.complete(_ok(_releaseJson()));
    await expectLater(pending, completes);
  });

  test('the running platform maps to a known release file ending', () {
    final key = currentUpdatePlatformKey();
    if (Platform.isWindows) {
      expect(key, 'windows-x64');
    } else if (Platform.isAndroid) {
      expect(key, 'android');
    } else if (Platform.isLinux) {
      expect(updateAssetSuffixes.containsKey(key), isTrue);
    }
    expect(updateAssetSuffixes.length, 4);
  });
}
