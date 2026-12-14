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
  Future<void> seedBuiltins(AssetBundle bundle) async {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle);
    for (final key in manifest.listAssets()) {
      if (!key.startsWith('config/')) {
        continue;
      }
      final relative = key.substring('config/'.length);
      final target = File('${supportDir.path}/$relative');
      if (await target.exists()) {
        continue;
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
