// Tempest Console
// FB Changed (20261212): created this file. It resolves the writable config
// and cache folders on Windows, Linux and Android, and copies the bundled
// built-in layouts, themes and source files to disk on first run.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class AppPaths {
  AppPaths({required this.supportDir, required this.cacheDir});

  final Directory supportDir;
  final Directory cacheDir;

  Directory get layoutsDir => Directory('${supportDir.path}/layouts');
  Directory get themesDir => Directory('${supportDir.path}/themes');
  Directory get sourcesDir => Directory('${supportDir.path}/sources');
  Directory get secretsDir => Directory('${supportDir.path}/secrets');
  Directory get logsDir => Directory('${supportDir.path}/logs');

  File get tokenFile => File('${secretsDir.path}/weatherflow.token');
  File get openAqKeyFile => File('${secretsDir.path}/openaq.key');
  File get planFile => File('${supportDir.path}/README.txt');

  static Future<AppPaths> init() async {
    final support = await getApplicationSupportDirectory();
    final cache = await getApplicationCacheDirectory();
    final root = Directory('${support.path}/tempest_console');
    final cacheRoot = Directory('${cache.path}/tempest_console');
    final paths = AppPaths(supportDir: root, cacheDir: cacheRoot);
    for (final dir in <Directory>[
      root,
      cacheRoot,
      paths.layoutsDir,
      paths.themesDir,
      paths.sourcesDir,
      paths.secretsDir,
      paths.logsDir,
    ]) {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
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
String _fnv1a64(List<int> bytes) {
  var hash = BigInt.parse('cbf29ce484222325', radix: 16);
  final prime = BigInt.parse('100000001b3', radix: 16);
  final mask = BigInt.parse('ffffffffffffffff', radix: 16);
  for (final byte in bytes) {
    hash = ((hash ^ BigInt.from(byte & 0xff)) * prime) & mask;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}
