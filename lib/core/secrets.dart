// Tempest Console
// FB Changed (20261212): created this file. It stores the WeatherFlow token
// and the OpenAQ key in plain files, restricts Linux permissions to the owner,
// and never logs the value.

import 'dart:io';

import 'log.dart';

class SecretStore {
  SecretStore();

  Future<String?> read(File file) async {
    try {
      if (!await file.exists()) {
        return null;
      }
      final value = (await file.readAsString()).trim();
      return value.isEmpty ? null : value;
    } on FileSystemException catch (error) {
      AppLog.instance.warn('Secret file read failed: ${error.message}');
      return null;
    }
  }

  Future<void> write(File file, String value) async {
    final parent = file.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    await file.writeAsString(value.trim(), flush: true);
    await _restrict(file, parent);
  }

  Future<void> clear(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on FileSystemException catch (error) {
      AppLog.instance.warn('Secret file delete failed: ${error.message}');
    }
  }

  /// Windows relies on the user profile ACL. Android uses app-private
  /// storage. On Linux and the Pi the file is narrowed to the owner.
  Future<void> _restrict(File file, Directory parent) async {
    if (Platform.isWindows || Platform.isAndroid) {
      return;
    }
    try {
      await Process.run('chmod', <String>['700', parent.path]);
      await Process.run('chmod', <String>['600', file.path]);
    } on ProcessException catch (error) {
      AppLog.instance.warn('chmod failed: ${error.message}');
    }
  }
}
