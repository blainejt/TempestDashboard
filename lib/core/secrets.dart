// Tempest Console
// FB Changed (20261212): created this file. It stores the WeatherFlow token
// and the OpenAQ key in plain files, restricts Linux permissions to the owner,
// and never logs the value.

import 'dart:io';
// FB Changed (20261226): temporary debug import, kept commented for history.
// import 'package:flutter/foundation.dart';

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
    // FB Changed (20261226): temporary debug lines, kept commented for history.
    // debugPrint('DBG secret: file written');
    await _restrict(file, parent);
    // debugPrint('DBG secret: restricted');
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

  /// FB Changed (20261220): restricts a secret file copied from an older data
  /// folder, so a migrated token or key gets the same protection as a new one.
  /// A missing file is ignored; a failure is logged and keeps the file.
  Future<void> restrictCopied(File file) async {
    try {
      if (await file.exists()) {
        await _restrict(file, file.parent);
      }
    } catch (error) {
      AppLog.instance.warn('Migrated secret protection failed: $error');
    }
  }

  /// FB Changed (20261220): Windows no longer uses the private AppData folder,
  /// because the token files now sit in the app folder. The secrets folder
  /// and each secret file are limited to the current user, SYSTEM and the
  /// administrators on Windows too. Android keeps app-private storage. On
  /// Linux and the Pi the file is narrowed to the owner. The old comment and
  /// the old check are kept, commented, for history.
  // Windows relies on the user profile ACL. Android uses app-private
  // storage. On Linux and the Pi the file is narrowed to the owner.
  // Future<void> _restrict(File file, Directory parent) async {
  //   if (Platform.isWindows || Platform.isAndroid) {
  //     return;
  //   }
  Future<void> _restrict(File file, Directory parent) async {
    if (Platform.isAndroid) {
      return;
    }
    if (Platform.isWindows) {
      await _restrictWindows(parent, file);
      return;
    }
    try {
      await Process.run('chmod', <String>['700', parent.path]);
      await Process.run('chmod', <String>['600', file.path]);
    } on ProcessException catch (error) {
      AppLog.instance.warn('chmod failed: ${error.message}');
    }
  }

  /// FB Changed (20261220): limits the secrets folder and the secret file to
  /// the current user, SYSTEM and the administrators. The Windows tools are
  /// called by their full path in System32, because a Git or MSYS shell may
  /// put a Unix whoami earlier in PATH. A failure is logged and the saved file
  /// stays in place.
  static String? _cachedSid;

  Future<void> _restrictWindows(Directory parent, File file) async {
    try {
      final systemRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
      final sep = Platform.pathSeparator;
      final icacls = '$systemRoot${sep}System32${sep}icacls.exe';
      var sid = _cachedSid;
      if (sid == null) {
        final who = await Process.run(
          '$systemRoot${sep}System32${sep}whoami.exe',
          const <String>['/user', '/fo', 'csv', '/nh'],
        );
        if (who.exitCode != 0) {
          AppLog.instance.warn(
            'Secret folder protection skipped: whoami exit ${who.exitCode}',
          );
          return;
        }
        sid = windowsSidFromWhoamiOutput('${who.stdout}');
        if (sid == null) {
          AppLog.instance.warn('Secret folder protection skipped: no user SID');
          return;
        }
        _cachedSid = sid;
      }
      // FB Changed (20261220): /reset drops explicit rights for other
      // accounts first, then /inheritance:r drops the inherited rights. The
      // three grants are then the only rights left. The folder gets
      // inheritable rights for new files; the file gets its own list, so an
      // older file with wider rights is narrowed too.
      await _applyAcl(icacls, parent.path, sid, '(OI)(CI)F', 'folder');
      await _applyAcl(icacls, file.path, sid, 'F', 'file');
    } on ProcessException catch (error) {
      AppLog.instance.warn('Secret protection failed: ${error.message}');
    }
  }

  /// FB Changed (20261220): sets one folder or file to the three accounts
  /// only: SYSTEM, the administrators and the current user. A failure is
  /// logged and the app keeps the saved file.
  Future<void> _applyAcl(
    String icacls,
    String path,
    String sid,
    String rights,
    String label,
  ) async {
    final reset = await Process.run(icacls, <String>[path, '/reset']);
    if (reset.exitCode != 0) {
      AppLog.instance.warn(
        'Secret $label reset failed: icacls exit ${reset.exitCode}',
      );
    }
    final result = await Process.run(icacls, <String>[
      path,
      '/inheritance:r',
      '/grant:r',
      '*S-1-5-18:$rights',
      '/grant:r',
      '*S-1-5-32-544:$rights',
      '/grant:r',
      '*$sid:$rights',
    ]);
    if (result.exitCode != 0) {
      AppLog.instance.warn(
        'Secret $label protection failed: icacls exit ${result.exitCode}',
      );
    }
  }
}

/// FB Changed (20261220): reads the user SID from the CSV output of
/// `whoami /user /fo csv /nh`, for example "PC\\name","S-1-5-21-...".
/// Returns null when no SID is in the text.
String? windowsSidFromWhoamiOutput(String output) {
  final match = RegExp(r'"(S-1-[0-9-]+)"').firstMatch(output);
  return match?.group(1);
}
