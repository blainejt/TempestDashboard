// Tempest Dashboard
// FB Changed (20261217): created this file. It stores the last update check
// answer in a small JSON file in the cache folder, so the app asks GitHub at
// most once a day and the orange dot stays after a restart. No secret is
// stored here, and a missing or broken file counts as no saved answer.

import 'dart:convert';
import 'dart:io';

import '../../core/app_info.dart';
import 'update_client.dart';

class UpdateCache {
  // FB Changed (20261217): [currentVersion] is the version this app has. A
  // saved update that is not newer than it is dropped on read. The real app
  // leaves it at appVersion; tests can pass another version.
  UpdateCache(this.file, {String? currentVersion})
      : _currentVersion = currentVersion ?? appVersion;

  final File file;
  final String _currentVersion;

  /// FB Changed (20261217): the schema name written with every saved answer.
  static const String schema = 'tempest.update_check/1';

  /// FB Changed (20261217): reads the saved answer. A missing file, a file
  /// that cannot be read and a file with broken JSON all give null, so the
  /// app simply runs a new check.
  Future<UpdateSnapshot?> read() async {
    try {
      if (!await file.exists()) {
        return null;
      }
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return UpdateSnapshot.fromJson(decoded, current: _currentVersion);
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// FB Changed (20261217): writes the answer, creating the updates folder
  /// when needed. A cache that cannot be written does not stop the app or the
  /// check; the next start simply checks again.
  Future<void> write(UpdateSnapshot snapshot) async {
    try {
      final parent = file.parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }
      final data = const JsonEncoder.withIndent('  ').convert(
        <String, dynamic>{
          'schema': schema,
          ...snapshot.toJson(),
        },
      );
      await file.writeAsString(data, flush: true);
    } on FileSystemException {
      // The update check still works; only the saved answer is lost.
    }
  }
}
