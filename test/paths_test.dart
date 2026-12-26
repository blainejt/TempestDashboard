// Tempest Dashboard
// FB Changed (20261215): tests for the built-in layout refresh. An existing
// install gets the new default layout when its copy is a stock older built-in.
// A layout the owner edited stays as it is.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/paths.dart';
import 'package:tempest_dashboard/core/paths.dart';
// FB Changed (20261220): the portable path test saves a secret in each app
// folder and checks the Windows SID reader.
import 'package:tempest_dashboard/core/secrets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('seedBuiltins replaces an old stock layout with the new copy', (
    WidgetTester tester,
  ) async {
    final fixtures = <String, String>{
      'layouts/default.json': 'test/fixtures/old_default_layout.json',
      'layouts/minimal.json': 'test/fixtures/old_minimal_layout.json',
    };
    for (final item in fixtures.entries) {
      final support = Directory.systemTemp.createTempSync('tempest_seed');
      addTearDown(() => support.deleteSync(recursive: true));
      final target = File('${support.path}/${item.key}');
      target.parent.createSync(recursive: true);
      target.writeAsBytesSync(File(item.value).readAsBytesSync());
      final paths = AppPaths(supportDir: support, cacheDir: support);
      await tester.runAsync(() => paths.seedBuiltins(rootBundle));
      expect(
        target.readAsBytesSync(),
        File('config/${item.key}').readAsBytesSync(),
        reason: item.key,
      );
    }
  });

  // FB Changed (20261221): the same stock layout can use CRLF line ends on
  // Windows or LF line ends on Linux. This test writes a CRLF copy on every
  // platform, so the CRLF match is checked on Linux too.
  testWidgets('seedBuiltins replaces an old stock layout saved with CRLF', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_seed_crlf');
    addTearDown(() => support.deleteSync(recursive: true));
    final target = File('${support.path}/layouts/default.json');
    target.parent.createSync(recursive: true);
    final lfText = File(
      'test/fixtures/old_default_layout.json',
    ).readAsStringSync().replaceAll('\r\n', '\n');
    final crlfBytes = utf8.encode(lfText.replaceAll('\n', '\r\n'));
    target.writeAsBytesSync(crlfBytes);
    final paths = AppPaths(supportDir: support, cacheDir: support);
    await tester.runAsync(() => paths.seedBuiltins(rootBundle));
    expect(
      target.readAsBytesSync(),
      File('config/layouts/default.json').readAsBytesSync(),
    );
  });

  testWidgets('seedBuiltins keeps a layout the owner edited', (
    WidgetTester tester,
  ) async {
    final support = Directory.systemTemp.createTempSync('tempest_seed');
    addTearDown(() => support.deleteSync(recursive: true));
    final target = File('${support.path}/layouts/default.json');
    target.parent.createSync(recursive: true);
    final old = File(
      'test/fixtures/old_default_layout.json',
    ).readAsStringSync();
    final edited = old.replaceFirst('"name": "Console"', '"name": "My layout"');
    expect(edited, isNot(old));
    final editedBytes = utf8.encode(edited);
    target.writeAsBytesSync(editedBytes);
    final paths = AppPaths(supportDir: support, cacheDir: support);
    await tester.runAsync(() => paths.seedBuiltins(rootBundle));
    expect(target.readAsBytesSync(), editedBytes);
  });

  // FB Changed (20261215): the app data folder moved from tempest_console to
  // tempest_dashboard. Saved settings and layouts must arrive in the new
  // folder, and the old folder must be gone after a move.
  test('migrateLegacyDir moves saved settings and layouts', () async {
    final base = Directory.systemTemp.createTempSync('tempest_move');
    addTearDown(() => base.deleteSync(recursive: true));
    final oldDir = Directory('${base.path}/tempest_console');
    Directory('${oldDir.path}/layouts').createSync(recursive: true);
    File('${oldDir.path}/profile.json').writeAsStringSync('{"stationId":"1"}');
    File(
      '${oldDir.path}/layouts/custom.json',
    ).writeAsStringSync('{"id":"custom"}');
    final newDir = Directory('${base.path}/tempest_dashboard');
    await migrateLegacyDir(oldDir, newDir);
    expect(oldDir.existsSync(), isFalse);
    expect(newDir.existsSync(), isTrue);
    expect(
      File('${newDir.path}/profile.json').readAsStringSync(),
      '{"stationId":"1"}',
    );
    expect(
      File('${newDir.path}/layouts/custom.json').readAsStringSync(),
      '{"id":"custom"}',
    );
  });

  // FB Changed (20261215): an existing new folder is never overwritten, and
  // the old folder stays in place when the new one is already there.
  test('migrateLegacyDir keeps an existing new folder', () async {
    final base = Directory.systemTemp.createTempSync('tempest_move');
    addTearDown(() => base.deleteSync(recursive: true));
    final oldDir = Directory('${base.path}/tempest_console');
    final newDir = Directory('${base.path}/tempest_dashboard');
    oldDir.createSync(recursive: true);
    newDir.createSync(recursive: true);
    File('${oldDir.path}/profile.json').writeAsStringSync('old');
    File('${newDir.path}/profile.json').writeAsStringSync('new');
    await migrateLegacyDir(oldDir, newDir);
    expect(File('${newDir.path}/profile.json').readAsStringSync(), 'new');
    expect(oldDir.existsSync(), isTrue);
    expect(File('${oldDir.path}/profile.json').readAsStringSync(), 'old');
  });

  // FB Changed (20261215): when a rename fails, the files are copied to the
  // new folder and the old folder stays in place as a safe copy.
  test('migrateLegacyDir copies the files when a rename fails', () async {
    final base = Directory.systemTemp.createTempSync('tempest_move');
    addTearDown(() => base.deleteSync(recursive: true));
    final oldDir = Directory('${base.path}/tempest_console');
    Directory('${oldDir.path}/layouts').createSync(recursive: true);
    File('${oldDir.path}/profile.json').writeAsStringSync('{"stationId":"1"}');
    File(
      '${oldDir.path}/layouts/custom.json',
    ).writeAsStringSync('{"id":"custom"}');
    final newDir = Directory('${base.path}/tempest_dashboard');
    await migrateLegacyDir(
      oldDir,
      newDir,
      renameDir: (Directory oldDir, Directory newDir) async {
        throw FileSystemException('The file is open', oldDir.path);
      },
    );
    expect(oldDir.existsSync(), isTrue);
    expect(newDir.existsSync(), isTrue);
    expect(
      File('${newDir.path}/profile.json').readAsStringSync(),
      '{"stationId":"1"}',
    );
    expect(
      File('${newDir.path}/layouts/custom.json').readAsStringSync(),
      '{"id":"custom"}',
    );
    expect(
      File('${oldDir.path}/profile.json').readAsStringSync(),
      '{"stationId":"1"}',
    );
  });

  // FB Changed (20261215): an empty new folder left by an earlier failed copy
  // is removed, so the saved files still move to the new name.
  test('migrateLegacyDir retries past an empty new folder', () async {
    final base = Directory.systemTemp.createTempSync('tempest_move');
    addTearDown(() => base.deleteSync(recursive: true));
    final oldDir = Directory('${base.path}/tempest_console');
    final newDir = Directory('${base.path}/tempest_dashboard');
    oldDir.createSync(recursive: true);
    newDir.createSync(recursive: true);
    File('${oldDir.path}/profile.json').writeAsStringSync('saved');
    await migrateLegacyDir(oldDir, newDir);
    expect(oldDir.existsSync(), isFalse);
    expect(File('${newDir.path}/profile.json').readAsStringSync(), 'saved');
  });

  // FB Changed (20261220): one Windows or Linux install keeps everything in
  // its own userdata folder, inside the folder the app is run from. Two app
  // folders never see each other's profile or secrets, and no AppData folder
  // is used.
  test('portable paths keep every saved file inside the app folder', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_portable');
    addTearDown(() => temp.deleteSync(recursive: true));
    final first = Directory('${temp.path}${Platform.pathSeparator}first app')
      ..createSync();
    final second =
        Directory('${temp.path}${Platform.pathSeparator}second app')
          ..createSync();
    final a = await AppPaths.initPortable(first);
    final b = await AppPaths.initPortable(second);
    final sep = Platform.pathSeparator;
    expect(a.supportDir.path, '${first.path}$sep$portableDataFolderName');
    expect(a.cacheDir.path, '${a.supportDir.path}${sep}cache');
    for (final dir in <Directory>[
      a.supportDir,
      a.cacheDir,
      a.layoutsDir,
      a.themesDir,
      a.sourcesDir,
      a.secretsDir,
      a.logsDir,
      // FB Changed (20261221): the reports folder for saved error reports is
      // created inside userdata too.
      a.reportsDir,
    ]) {
      expect(dir.existsSync(), isTrue, reason: dir.path);
      expect(dir.path, startsWith('${first.path}$sep'));
    }
    expect(a.tokenFile.path, startsWith('${first.path}$sep'));
    expect(a.openAqKeyFile.path, startsWith('${first.path}$sep'));
    expect(a.planFile.path, startsWith('${first.path}$sep'));
    expect(b.supportDir.path, '${second.path}$sep$portableDataFolderName');
    expect(b.supportDir.path, isNot(a.supportDir.path));

    // A token saved for the first app folder is invisible to the second.
    await SecretStore().write(a.tokenFile, 'token-a');
    expect(await SecretStore().read(a.tokenFile), 'token-a');
    expect(b.tokenFile.existsSync(), isFalse);
    expect(await SecretStore().read(b.tokenFile), isNull);
    expect(File('${a.supportDir.path}${sep}profile.json').existsSync(), isFalse);
    expect(File('${b.supportDir.path}${sep}profile.json').existsSync(), isFalse);
  });

  test('the whoami CSV text gives the user SID', () {
    expect(
      windowsSidFromWhoamiOutput('"PC\\user","S-1-5-21-1-2-3-1001"\r\n'),
      'S-1-5-21-1-2-3-1001',
    );
    expect(windowsSidFromWhoamiOutput('no sid here'), isNull);
  });

  // FB Changed (20261220): the old shared data folder is copied into the new
  // userdata folder once, so an upgrade keeps its layouts, station and keys.
  test('old shared data is copied once into userdata', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_migrate_one');
    addTearDown(() => temp.deleteSync(recursive: true));
    final oldDir = Directory('${temp.path}/old');
    File('${oldDir.path}/profile.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('{"stationId":"134458"}');
    File('${oldDir.path}/layouts/custom.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('{"id":"custom"}');
    File('${oldDir.path}/secrets/weatherflow.token')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('old-token');
    final firstApp = Directory('${temp.path}/first app')..createSync();
    final first = await AppPaths.initPortable(firstApp);
    final copied = await migrateGlobalData(first, <Directory>[oldDir]);
    expect(copied, isTrue);
    expect(
      File('${first.supportDir.path}/profile.json').readAsStringSync(),
      contains('134458'),
    );
    expect(File('${first.layoutsDir.path}/custom.json').existsSync(), isTrue);
    expect(await SecretStore().read(first.tokenFile), 'old-token');
    // The old folder keeps its files and gets the marker.
    expect(
      File('${oldDir.path}/profile.json').readAsStringSync(),
      contains('134458'),
    );
    expect(
      File('${oldDir.path}/$legacyMigrationMarkerName').existsSync(),
      isTrue,
    );
    expect(
      File(
        '${first.supportDir.path}/$legacyMigrationPendingName',
      ).existsSync(),
      isFalse,
    );

    // A second copy of the app in another folder does not copy old data.
    final secondApp = Directory('${temp.path}/second app')..createSync();
    final second = await AppPaths.initPortable(secondApp);
    expect(await migrateGlobalData(second, <Directory>[oldDir]), isFalse);
    expect(second.tokenFile.existsSync(), isFalse);
    expect(
      File('${second.supportDir.path}/profile.json').existsSync(),
      isFalse,
    );
  });

  test('migration keeps files already saved in userdata', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_migrate_keep');
    addTearDown(() => temp.deleteSync(recursive: true));
    final oldDir = Directory('${temp.path}/old');
    File('${oldDir.path}/profile.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('{"stationId":"old"}');
    File('${oldDir.path}/secrets/weatherflow.token')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('old-token');
    final app = Directory('${temp.path}/app')..createSync();
    final paths = await AppPaths.initPortable(app);
    File('${paths.supportDir.path}/profile.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('{"stationId":"new"}');
    expect(await migrateGlobalData(paths, <Directory>[oldDir]), isFalse);
    expect(
      File('${paths.supportDir.path}/profile.json').readAsStringSync(),
      contains('new'),
    );
    expect(paths.tokenFile.existsSync(), isFalse);
    expect(
      File('${oldDir.path}/$legacyMigrationMarkerName').existsSync(),
      isFalse,
    );
  });

  // FB Changed (20261220): when userdata already has seeded config files, the
  // old file wins and the existing copy is saved under legacy_import, so
  // neither copy is lost.
  test('migration keeps both copies when a config file name clashes', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_migrate_clash');
    addTearDown(() => temp.deleteSync(recursive: true));
    final oldDir = Directory('${temp.path}/old');
    File('${oldDir.path}/themes/custom.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('old-theme');
    File('${oldDir.path}/logs/tempest_dashboard.log')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('old-log');
    final app = Directory('${temp.path}/app')..createSync();
    final paths = await AppPaths.initPortable(app);
    File('${paths.themesDir.path}/custom.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('new-theme');
    File('${paths.logsDir.path}/tempest_dashboard.log')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('new-log');
    expect(await migrateGlobalData(paths, <Directory>[oldDir]), isTrue);
    expect(
      File('${paths.themesDir.path}/custom.json').readAsStringSync(),
      'old-theme',
    );
    expect(
      File(
        '${paths.supportDir.path}/$legacyImportFolderName/existing/themes/'
        'custom.json',
      ).readAsStringSync(),
      'new-theme',
    );
    expect(
      File('${paths.logsDir.path}/tempest_dashboard.log').readAsStringSync(),
      'new-log',
    );
    expect(
      File(
        '${paths.supportDir.path}/$legacyImportFolderName/logs/'
        'tempest_dashboard.log',
      ).readAsStringSync(),
      'old-log',
    );
    expect(
      File('${oldDir.path}/$legacyMigrationMarkerName').existsSync(),
      isTrue,
    );
  });

  // FB Changed (20261220): a copy that stopped partway resumes from the
  // pending marker. It keeps the new profile and saves the old one aside.
  test('migration resumes after a partial copy', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_migrate_resume');
    addTearDown(() => temp.deleteSync(recursive: true));
    final oldDir = Directory('${temp.path}/old');
    File('${oldDir.path}/profile.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('old-profile');
    File('${oldDir.path}/layouts/extra.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('old-layout');
    final app = Directory('${temp.path}/app')..createSync();
    final paths = await AppPaths.initPortable(app);
    File('${paths.supportDir.path}/profile.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('new-profile');
    // FB Changed (20261220): a single write needs no cascade. The old lines
    // are kept, commented, for history.
    // File('${paths.supportDir.path}/$legacyMigrationPendingName')
    //   ..writeAsStringSync(oldDir.path);
    File(
      '${paths.supportDir.path}/$legacyMigrationPendingName',
    ).writeAsStringSync(oldDir.path);
    expect(await migrateGlobalData(paths, <Directory>[oldDir]), isTrue);
    expect(
      File('${paths.supportDir.path}/profile.json').readAsStringSync(),
      'new-profile',
    );
    expect(
      File(
        '${paths.supportDir.path}/$legacyImportFolderName/profile.json',
      ).readAsStringSync(),
      'old-profile',
    );
    expect(
      File('${paths.layoutsDir.path}/extra.json').readAsStringSync(),
      'old-layout',
    );
    expect(
      File(
        '${paths.supportDir.path}/$legacyMigrationPendingName',
      ).existsSync(),
      isFalse,
    );
    expect(
      File('${oldDir.path}/$legacyMigrationMarkerName').existsSync(),
      isTrue,
    );
  });

  // FB Changed (20261226): station account secret files stay inside the secrets
  // folder, and bad ids are refused before a path is built.
  test('station secret files stay in the secrets folder', () {
    final temp = Directory.systemTemp.createTempSync('tempest_secret');
    addTearDown(() => temp.deleteSync(recursive: true));
    final paths = AppPaths(supportDir: temp, cacheDir: temp);
    final file = paths.stationSecretFile('wf-1', 'token');
    expect(file.path.endsWith('/secrets/station_wf-1_token.key'), isTrue);
    expect(
      () => paths.stationSecretFile('../x', 'token'),
      throwsFormatException,
    );
    expect(
      () => paths.stationSecretFile('wf-1', '../token'),
      throwsFormatException,
    );
  });

  test('old global data candidates use the old shared folder names', () {
    final candidates = oldGlobalDataCandidates(
      Directory('/tmp/tempest_support'),
    );
    expect(candidates.length, 2);
    expect(candidates[0].path, endsWith('tempest_dashboard'));
    expect(candidates[1].path, endsWith('tempest_console'));
  });
}
