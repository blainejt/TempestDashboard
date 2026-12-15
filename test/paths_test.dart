// Tempest Dashboard
// FB Changed (20261215): tests for the built-in layout refresh. An existing
// install gets the new default layout when its copy is a stock older built-in.
// A layout the owner edited stays as it is.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_console/core/paths.dart';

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
}
