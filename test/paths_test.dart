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
}
