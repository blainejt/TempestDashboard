// Tempest Console
// FB Changed (20261212): created this file. It resolves the writable config
// and cache folders on Windows, Linux and Android, and copies the bundled
// built-in layouts, themes and source files to disk on first run.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

// FB Changed (20261220): the one-time copy from the old shared folder uses
// the app log and protects copied secret files.
import 'log.dart';
import 'secrets.dart';
// FB Changed (20261226): station secret file names check the account and field
// ids before building a path.
import 'weather_station_source.dart';

/// FB Changed (20261220): the folder inside the app folder that holds the
/// saved files for one Windows or Linux install. Each copy of the app keeps
/// its own data here, not in a shared folder under AppData.
const String portableDataFolderName = 'userdata';

/// FB Changed (20261220): marker file written in an old shared data folder
/// after its files are copied into the new userdata folder. A later copy of
/// the app sees the marker and does not copy the old data again.
const String legacyMigrationMarkerName = '.migrated_to_userdata';

/// FB Changed (20261220): marker file inside userdata while a copy from the
/// old shared data folder is in progress or incomplete. The next start resumes
/// the copy, so a failed copy can try again.
const String legacyMigrationPendingName = '.migrating_from_legacy';

/// FB Changed (20261220): folder inside userdata that keeps copies of files
/// that had a name clash during the one-time migration, so nothing is lost.
const String legacyImportFolderName = 'legacy_import';

class AppPaths {
  AppPaths({required this.supportDir, required this.cacheDir});

  final Directory supportDir;
  final Directory cacheDir;

  Directory get layoutsDir => Directory('${supportDir.path}/layouts');
  Directory get themesDir => Directory('${supportDir.path}/themes');
  Directory get sourcesDir => Directory('${supportDir.path}/sources');
  Directory get secretsDir => Directory('${supportDir.path}/secrets');
  Directory get logsDir => Directory('${supportDir.path}/logs');
  // FB Changed (20261221): saved local error reports live in userdata/reports.
  Directory get reportsDir => Directory('${supportDir.path}/reports');

  File get tokenFile => File('${secretsDir.path}/weatherflow.token');
  File get openAqKeyFile => File('${secretsDir.path}/openaq.key');
  File get planFile => File('${supportDir.path}/README.txt');

  // FB Changed (20261226): the secret file for one field of one weather station
  // account, for example secrets/station_wf-1_token.key. Both ids must pass
  // their strict pattern, so a bad id cannot escape the secrets folder. The old
  // single token file stays for the legacy path and migration.
  File stationSecretFile(String sourceId, String fieldId) {
    if (!isValidStationSourceId(sourceId)) {
      throw const FormatException('Invalid weather station account id.');
    }
    if (!isValidCredentialFieldId(fieldId)) {
      throw const FormatException('Invalid weather station credential field.');
    }
    return File('${secretsDir.path}/station_${sourceId}_$fieldId.key');
  }

  // FB Changed (20261220): desktop installs keep every saved file inside the
  // app folder now. The old lines are kept, commented, for history. They read
  // and wrote one shared folder under the user AppData folder, so every copy
  // of the app on the PC saw the same profile, token and OpenAQ key.
  // static Future<AppPaths> init() async {
  //   final support = await getApplicationSupportDirectory();
  //   final cache = await getApplicationCacheDirectory();
  static Future<AppPaths> init() async {
    // FB Changed (20261220): after the portable folders are ready, the old
    // shared folder is copied into userdata once, so current installs keep
    // their settings, layouts and keys. The old return line is kept,
    // commented, for history.
    // if (Platform.isWindows || Platform.isLinux) {
    //   return initPortable(File(Platform.resolvedExecutable).parent);
    // }
    if (Platform.isWindows || Platform.isLinux) {
      final paths = await initPortable(File(Platform.resolvedExecutable).parent);
      await migrateOldGlobalData(paths);
      return paths;
    }
    // Android has no single app folder the user can see. It keeps the private
    // app folder from path_provider, which is per app and not shared with
    // another install.
    final support = await getApplicationSupportDirectory();
    final cache = await getApplicationCacheDirectory();
    // FB Changed (20261215): the app data folder is tempest_dashboard now. The
    // old root lines are kept, commented, for history.
    // final root = Directory('${support.path}/tempest_console');
    // final cacheRoot = Directory('${cache.path}/tempest_console');
    final root = Directory('${support.path}/tempest_dashboard');
    final cacheRoot = Directory('${cache.path}/tempest_dashboard');
    // FB Changed (20261215): move the saved settings and layouts from the old
    // app data folder once, so the owner keeps them after the rename.
    await migrateLegacyDir(
      Directory('${support.path}/tempest_console'),
      root,
    );
    // FB Changed (20261215): the old cache folder only holds downloads. Move
    // it when the system allows it; a failed move loses nothing that matters.
    try {
      final oldCache = Directory('${cache.path}/tempest_console');
      if (!await cacheRoot.exists() && await oldCache.exists()) {
        await oldCache.rename(cacheRoot.path);
      }
    } on FileSystemException {
      // The cache can be downloaded again, so this is not an error.
    }
    // FB Changed (20261220): the folder creation moved into _prepareFolders,
    // so Android and the portable installs share it. The old lines are kept,
    // commented, for history.
    // final paths = AppPaths(supportDir: root, cacheDir: cacheRoot);
    // for (final dir in <Directory>[
    //   root,
    //   cacheRoot,
    //   paths.layoutsDir,
    //   paths.themesDir,
    //   paths.sourcesDir,
    //   paths.secretsDir,
    //   paths.logsDir,
    // ]) {
    //   if (!await dir.exists()) {
    //     await dir.create(recursive: true);
    //   }
    // }
    // return paths;
    return _prepareFolders(root, cacheRoot);
  }

  /// FB Changed (20261220): prepares the saved data for one Windows or Linux
  /// install. Everything sits inside [appFolder]/userdata: the profile,
  /// layouts, themes, sources, secrets, logs and the cache. The app reads no
  /// global folder on these systems, so two copies of the app in two folders
  /// never share data. Throws a FileSystemException with a clear message when
  /// the app folder cannot be written.
  static Future<AppPaths> initPortable(Directory appFolder) async {
    final root = Directory(
      '${appFolder.path}${Platform.pathSeparator}$portableDataFolderName',
    );
    final cacheRoot = Directory('${root.path}${Platform.pathSeparator}cache');
    return _prepareFolders(root, cacheRoot);
  }

  static Future<AppPaths> _prepareFolders(
    Directory root,
    Directory cacheRoot,
  ) async {
    final paths = AppPaths(supportDir: root, cacheDir: cacheRoot);
    try {
      for (final dir in <Directory>[
        root,
        cacheRoot,
        paths.layoutsDir,
        paths.themesDir,
        paths.sourcesDir,
        paths.secretsDir,
        paths.logsDir,
        // FB Changed (20261221): create the reports folder at start too.
        paths.reportsDir,
      ]) {
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
      }
    } on FileSystemException catch (error) {
      throw FileSystemException(
        'The app folder is not writable. Move the app to a folder where you '
        'can save files.',
        error.path ?? root.path,
      );
    }
    return paths;
  }

  /// Copy built-in config files next to the user files once. Existing files
  /// are never overwritten, so a user edit survives an upgrade.
  /// FB Changed (20261215): one exception now applies to the built-in layout
  /// files. The default layout has a new tile order, and an existing install
  /// kept its first-run copy forever. A stock copy of an older built-in
  /// layout is replaced by the new bundled copy. A file the owner edited does
  /// not match an old built-in fingerprint, so it still stays as it is.
  Future<void> seedBuiltins(AssetBundle bundle) async {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle);
    for (final key in manifest.listAssets()) {
      if (!key.startsWith('config/')) {
        continue;
      }
      final relative = key.substring('config/'.length);
      final target = File('${supportDir.path}/$relative');
      // FB Changed (20261215): the old skip is kept, commented, for history.
      // if (await target.exists()) {
      //   continue;
      // }
      if (await target.exists()) {
        final oldHashes = _oldBuiltinLayouts[relative];
        if (oldHashes == null) {
          continue;
        }
        final List<int> oldBytes;
        try {
          oldBytes = await target.readAsBytes();
        } on FileSystemException {
          continue;
        }
        // A built-in layout is a few kilobytes. A much larger file is not a
        // stock copy, so skip it without hashing all of it.
        if (oldBytes.length > 65536 ||
            !oldHashes.contains(_fnv1a64(oldBytes))) {
          continue;
        }
      }
      final parent = target.parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }
      final data = await bundle.load(key);
      await target.writeAsBytes(data.buffer.asUint8List(), flush: true);
    }
  }
}

// FB Changed (20261215): FNV-1a 64-bit fingerprints of earlier shipped
// built-in layouts, keyed by the path below the config folder. When a later
// release changes a built-in layout again, add the fingerprint of the file it
// replaces here, so existing installs get the new copy too.
const Map<String, Set<String>> _oldBuiltinLayouts = <String, Set<String>>{
  'layouts/default.json': <String>{
    // Original seed with the Now and UV tiles.
    '6047c9b0d7faead0',
    // Split sun and moon tiles, clock and air tiles.
    '439d36bb8c9c09c1',
    // Layout before the new Main page tile order and the local radar tile.
    '5b63c6ead5af211e',
  },
  'layouts/minimal.json': <String>{
    // Original seed before the tile update times.
    'c892661e724e228e',
  },
};

/// FB Changed (20261215): FNV-1a 64-bit hash as 16 hex digits. It only tells a
/// stock built-in copy from a file the owner edited. It keeps no secrets.
// FB Changed (20261221): the same layout can be saved with CRLF or LF line
// ends, because Windows Git checks files out with CRLF while Linux uses LF.
// The hash now skips the CR of a CRLF pair, so the fingerprints match on every
// platform. The old loop is kept, commented, for history.
// String _fnv1a64(List<int> bytes) {
//   var hash = BigInt.parse('cbf29ce484222325', radix: 16);
//   final prime = BigInt.parse('100000001b3', radix: 16);
//   final mask = BigInt.parse('ffffffffffffffff', radix: 16);
//   for (final byte in bytes) {
//     hash = ((hash ^ BigInt.from(byte & 0xff)) * prime) & mask;
//   }
//   return hash.toRadixString(16).padLeft(16, '0');
// }
String _fnv1a64(List<int> bytes) {
  var hash = BigInt.parse('cbf29ce484222325', radix: 16);
  final prime = BigInt.parse('100000001b3', radix: 16);
  final mask = BigInt.parse('ffffffffffffffff', radix: 16);
  for (var i = 0; i < bytes.length; i++) {
    final byte = bytes[i];
    // FB Changed (20261221): skip the CR in a CRLF pair.
    if (byte == 0x0d &&
        i + 1 < bytes.length &&
        bytes[i + 1] == 0x0a) {
      continue;
    }
    hash = ((hash ^ BigInt.from(byte & 0xff)) * prime) & mask;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

// FB Changed (20261215): created this function. It moves the old app data
// folder to its new name when the new folder is not there yet. It first tries
// a rename, which keeps every file and is safe on the same disk. If the rename
// fails, it copies the files and leaves the old folder in place, so saved
// settings and layouts are never lost. A failed copy removes only the partial
// new folder; the old folder is not touched. An empty new folder left by an
// earlier failed copy is removed, so the move can run again.
// This works when both folders share one support folder, as on Windows. A new
// Android app id gets its own private folder, so old Android data stays in
// the old app and the new app cannot read it.
// The optional [renameDir] is for tests: it lets a test force the copy path.
Future<void> migrateLegacyDir(
  Directory oldDir,
  Directory newDir, {
  Future<void> Function(Directory oldDir, Directory newDir)? renameDir,
}) async {
  try {
    if (!await oldDir.exists()) {
      return;
    }
    if (await newDir.exists()) {
      // A folder with files is real new data, so it stays and the old folder
      // stays beside it. An empty folder can be removed for a new try.
      if (!await newDir.list().isEmpty) {
        return;
      }
      await newDir.delete(recursive: true);
    }
  } on FileSystemException {
    return;
  }
  try {
    if (renameDir == null) {
      await oldDir.rename(newDir.path);
    } else {
      await renameDir(oldDir, newDir);
    }
    return;
  } on FileSystemException {
    // The rename failed, for example because a file is open. Copy instead.
  }
  try {
    await _copyTree(oldDir, newDir);
  } on FileSystemException {
    try {
      if (await newDir.exists()) {
        await newDir.delete(recursive: true);
      }
    } on FileSystemException {
      // The old folder is still complete, so no saved data is lost.
    }
  }
}

Future<void> _copyTree(Directory from, Directory to) async {
  await to.create(recursive: true);
  final prefix = from.path.endsWith(Platform.pathSeparator)
      ? from.path
      : '${from.path}${Platform.pathSeparator}';
  await for (final entity in from.list(recursive: true, followLinks: false)) {
    if (!entity.path.startsWith(prefix)) {
      continue;
    }
    final relative = entity.path.substring(prefix.length);
    final target = '${to.path}${Platform.pathSeparator}$relative';
    if (entity is Directory) {
      await Directory(target).create(recursive: true);
    } else if (entity is File) {
      await entity.copy(target);
    }
  }
}

/// FB Changed (20261220): finds the old shared data folder for this user and
/// copies its files into userdata once. Windows and Linux used one shared
/// folder per user before, so every copy of the app saw the same profile and
/// keys. path_provider only names the old folder here; the app reads data only
/// from that old folder during this one-time copy. Any error is logged and
/// does not stop the start.
Future<void> migrateOldGlobalData(AppPaths paths) async {
  try {
    final support = await getApplicationSupportDirectory();
    // FB Changed (20261220): the candidate names moved into a helper, so a
    // test can check them. The old lines are kept, commented, for history.
    // final sep = Platform.pathSeparator;
    // await migrateGlobalData(paths, <Directory>[
    //   Directory('${support.path}${sep}tempest_dashboard'),
    //   Directory('${support.path}${sep}tempest_console'),
    // ]);
    await migrateGlobalData(paths, oldGlobalDataCandidates(support));
  } catch (error) {
    AppLog.instance.warn('Old data check skipped: $error');
  }
}

/// FB Changed (20261220): names the old shared support folders in newest-first
/// order. The app used tempest_dashboard before this change and
/// tempest_console before the rename. Public so a test can check the names.
List<Directory> oldGlobalDataCandidates(Directory support) {
  final sep = Platform.pathSeparator;
  return <Directory>[
    Directory('${support.path}${sep}tempest_dashboard'),
    Directory('${support.path}${sep}tempest_console'),
  ];
}

/// FB Changed (20261220): copies the files from the first old folder that has
/// data into [paths].supportDir. Existing files in userdata are never
/// overwritten. A new install with its own saved profile or keys is left
/// alone. On success a marker is written in the old folder, so another copy
/// of the app in another folder does not copy the same old data again. The old
/// files are kept, so nothing is lost. Returns true when files were copied.
/// [oldDirs] is in newest-first order. Public so tests can use temp folders.
Future<bool> migrateGlobalData(
  AppPaths paths,
  Iterable<Directory> oldDirs,
) async {
  final sep = Platform.pathSeparator;
  final pending = File(
    '${paths.supportDir.path}$sep$legacyMigrationPendingName',
  );
  try {
    String? pendingSource;
    try {
      if (await pending.exists()) {
        pendingSource = (await pending.readAsString()).trim();
      }
    } on FileSystemException catch (error) {
      AppLog.instance.warn('Old data resume check failed: ${error.message}');
    }
    Directory? source;
    if (pendingSource != null && pendingSource.isNotEmpty) {
      source = Directory(pendingSource);
    } else {
      source = await _pickOldDataSource(oldDirs);
    }
    if (source == null || !await source.exists()) {
      if (await pending.exists()) {
        await pending.delete();
      }
      return false;
    }
    final marker = File('${source.path}$sep$legacyMigrationMarkerName');
    if (await marker.exists()) {
      if (await pending.exists()) {
        await pending.delete();
      }
      return false;
    }
    // A fresh folder without saved data takes the old files. A folder that
    // already has its own profile or keys belongs to another install, so the
    // old data stays where it is.
    if ((pendingSource == null || pendingSource.isEmpty) &&
        await _hasOwnSavedData(paths)) {
      return false;
    }
    if (!await pending.exists()) {
      await pending.writeAsString(source.path, flush: true);
    }
    var failed = false;
    var copied = 0;
    final prefix = source.path.endsWith(sep)
        ? source.path
        : '${source.path}$sep';
    final secrets = SecretStore();
    // FB Changed (20261220): removed the unneeded braces from this path
    // string. The old line is kept, commented, for history.
    // final importRoot = '${paths.supportDir.path}${sep}$legacyImportFolderName';
    final importRoot = '${paths.supportDir.path}$sep$legacyImportFolderName';
    await for (final entity
        in source.list(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.startsWith(prefix)) {
        continue;
      }
      final relative = entity.path.substring(prefix.length);
      if (relative == legacyMigrationMarkerName ||
          relative == legacyMigrationPendingName) {
        continue;
      }
      final target = File('${paths.supportDir.path}$sep$relative');
      try {
        // FB Changed (20261220): a name clash is never dropped. The old lines
        // that skipped every existing target are kept, commented, for history.
        // if (await target.exists()) {
        //   continue;
        // }
        if (await target.exists()) {
          if (await _sameBytes(entity, target)) {
            continue;
          }
          // FB Changed (20261220): files the app loads from the config folders
          // take the old copy, and the existing copy is saved under
          // legacy_import/existing so nothing is lost. Other files keep the
          // new copy, and the old copy is saved under legacy_import.
          if (_isOldConfigFile(relative)) {
            final keep = File('$importRoot${sep}existing$sep$relative');
            await keep.parent.create(recursive: true);
            await target.copy(keep.path);
          } else {
            final backup = File('$importRoot$sep$relative');
            await backup.parent.create(recursive: true);
            await entity.copy(backup.path);
            copied++;
            continue;
          }
        }
        await target.parent.create(recursive: true);
        await entity.copy(target.path);
        copied++;
        // FB Changed (20261220): a copied secret is restricted at once, so a
        // later copy failure never leaves a token with wider rights.
        if (relative.startsWith('secrets$sep') ||
            relative.startsWith('secrets/')) {
          await secrets.restrictCopied(target);
        }
      } on FileSystemException catch (error) {
        failed = true;
        AppLog.instance.warn(
          'Old data file copy failed for $relative: ${error.message}',
        );
      } catch (error) {
        failed = true;
        AppLog.instance.warn('Old data file copy failed for $relative: $error');
      }
    }
    if (failed) {
      return false;
    }
    // FB Changed (20261220): each token or key is restricted as it is copied
    // now. The old lines are kept, commented, for history.
    // final secrets = SecretStore();
    // await secrets.restrictCopied(paths.tokenFile);
    // await secrets.restrictCopied(paths.openAqKeyFile);
    try {
      if (await pending.exists()) {
        await pending.delete();
      }
    } on FileSystemException catch (error) {
      AppLog.instance.warn(
        'Old data pending file cleanup failed: ${error.message}',
      );
    }
    try {
      await marker.writeAsString(
        '${paths.supportDir.path}$sep${DateTime.now().toUtc().toIso8601String()}',
        flush: true,
      );
    } on FileSystemException catch (error) {
      AppLog.instance.warn('Old data marker write failed: ${error.message}');
    }
    if (copied > 0) {
      AppLog.instance.info('Saved data copied from old folder: ${source.path}');
    }
    return copied > 0;
  } catch (error) {
    AppLog.instance.warn('Old data copy skipped: $error');
    return false;
  }
}

/// FB Changed (20261220): the newest old data folder that holds at least one
/// file. The old shared folder had the data directly, so a folder with no
/// files has nothing to copy.
Future<Directory?> _pickOldDataSource(Iterable<Directory> oldDirs) async {
  for (final dir in oldDirs) {
    try {
      if (!await dir.exists()) {
        continue;
      }
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          return dir;
        }
      }
    } on FileSystemException catch (error) {
      AppLog.instance.warn('Old data folder check failed: ${error.message}');
    }
  }
  return null;
}

/// FB Changed (20261220): true when two files hold the same bytes. A read
/// error goes to the caller, which keeps the migration pending for a retry.
Future<bool> _sameBytes(File first, File second) async {
  final a = await first.readAsBytes();
  final b = await second.readAsBytes();
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

/// FB Changed (20261220): true for the files the app loads as layouts, themes,
/// sources or the saved ISS orbit record. On a name clash the old copy wins, so
/// an edited old file keeps working after the one-time migration.
bool _isOldConfigFile(String relative) {
  final path = relative.replaceAll('\\', '/');
  return path.startsWith('layouts/') ||
      path.startsWith('themes/') ||
      path.startsWith('sources/') ||
      path == 'iss_tle.txt';
}

/// FB Changed (20261220): true when userdata already holds its own profile,
/// WeatherFlow token or OpenAQ key. That means the owner already used this
/// install, so old shared data must not be copied over it.
Future<bool> _hasOwnSavedData(AppPaths paths) async {
  final sep = Platform.pathSeparator;
  if (await File('${paths.supportDir.path}${sep}profile.json').exists()) {
    return true;
  }
  if (await paths.tokenFile.exists()) {
    return true;
  }
  return paths.openAqKeyFile.exists();
}
