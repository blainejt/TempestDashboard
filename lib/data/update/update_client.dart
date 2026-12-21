// Tempest Dashboard
// FB Changed (20261217): created this file. It asks GitHub for the latest
// published release of the app, compares that version with the running app
// and picks the right download file for this platform. A network, server or
// format problem comes back as a short error message; nothing here throws to
// the caller. Release notes are turned into plain text for the update dialog.

import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../core/app_info.dart';

/// FB Changed (20261217): the official GitHub address that returns the latest
/// published full release. GitHub skips drafts and pre-releases here. No
/// login is needed for a public repository.
const String updateReleasesApiUrl =
    'https://api.github.com/repos/blainejt/TempestDashboard/releases/latest';

/// FB Changed (20261217): the human release page, used when the release
/// answer carries no usable page link.
const String updateReleasesPageUrl =
    'https://github.com/blainejt/TempestDashboard/releases/latest';

/// FB Changed (20261217): the app asks GitHub no more than once in this time
/// unless the user presses Check for updates.
/// FB Changed (20261220): this is now the delay between automatic checks. The
/// app checks at launch and then every 12 hours while it stays open, so a
/// Raspberry Pi left on gets new releases without a restart. The old 24 hour
/// line is kept, commented, for history.
// const Duration updateCheckInterval = Duration(hours: 24);
const Duration updateCheckInterval = Duration(hours: 12);

/// FB Changed (20261217): how long one check waits for GitHub.
const Duration updateRequestTimeout = Duration(seconds: 10);

/// FB Changed (20261217): the longest release text shown in the dialog. A
/// longer text is cut and ends with an ellipsis.
const int updateNotesMaxLength = 4000;

/// FB Changed (20261217): the end of the release file name for each platform.
/// The app picks its file by these endings from the release answer.
const Map<String, String> updateAssetSuffixes = <String, String>{
  'windows-x64': '-windows-x64.zip',
  'linux-x64': '-linux-x64.tar.gz',
  'linux-arm64': '-linux-arm64.tar.gz',
  'android': '-android.apk',
};

/// FB Changed (20261217): one file of a release: its name, download address,
/// size in bytes and, when GitHub gives it, the SHA-256 value of the file.
class UpdateAsset {
  const UpdateAsset({
    required this.name,
    required this.downloadUrl,
    required this.size,
    this.sha256,
  });

  final String name;
  final String downloadUrl;
  final int size;
  final String? sha256;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'downloadUrl': downloadUrl,
        'size': size,
        'sha256': sha256,
      };

  /// FB Changed (20261217): reads an asset saved by [toJson]. A broken entry
  /// counts as missing, so a damaged cache file never makes a bad update.
  static UpdateAsset? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      return null;
    }
    final name = json['name'];
    final url = json['downloadUrl'];
    final size = json['size'];
    final hash = json['sha256'];
    if (name is! String ||
        name.isEmpty ||
        url is! String ||
        !url.startsWith('https://') ||
        size is! int ||
        size < 0) {
      return null;
    }
    final sha256 = hash is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)
        ? hash
        : null;
    return UpdateAsset(
      name: name,
      downloadUrl: url,
      size: size,
      sha256: sha256,
    );
  }
}

/// FB Changed (20261217): a newer release found for this platform: its tag,
/// version, plain text notes, release page link and the file to download.
class UpdateInfo {
  const UpdateInfo({
    required this.tag,
    required this.version,
    required this.notes,
    required this.releasePageUrl,
    required this.asset,
  });

  final String tag;
  final String version;
  final String notes;
  final String releasePageUrl;
  final UpdateAsset asset;

  /// FB Changed (20261217): the version with its stage, for example
  /// "v0.0.2 Alpha" or "v1.0.0".
  String get versionLabel => versionLabelFor(version);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'tag': tag,
        'version': version,
        'notes': notes,
        'releasePageUrl': releasePageUrl,
        'asset': asset.toJson(),
      };

  /// FB Changed (20261217): reads an update saved by [toJson]. A broken entry
  /// counts as missing.
  static UpdateInfo? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      return null;
    }
    final tag = json['tag'];
    final version = json['version'];
    final notes = json['notes'];
    final page = json['releasePageUrl'];
    final asset = UpdateAsset.fromJson(json['asset']);
    if (tag is! String ||
        version is! String ||
        notes is! String ||
        page is! String ||
        !page.startsWith('https://') ||
        asset == null) {
      return null;
    }
    if (versionFromTag(version) != version) {
      return null;
    }
    return UpdateInfo(
      tag: tag,
      version: version,
      notes: notes,
      releasePageUrl: page,
      asset: asset,
    );
  }
}

/// FB Changed (20261217): the last saved answer of the update check, kept in
/// a small cache file. The last check time stops the app from asking GitHub
/// more than once a day; the found update keeps the orange dot on after a
/// restart; the error is the last failure in plain words.
/// FB Changed (20261220): the saved time now marks the last check for the
/// Settings line. Checks run at launch and every 12 hours after that.
class UpdateSnapshot {
  const UpdateSnapshot({this.lastCheckUtc, this.available, this.error});

  final DateTime? lastCheckUtc;
  final UpdateInfo? available;
  final String? error;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'lastCheckUtc': lastCheckUtc?.toUtc().toIso8601String(),
        'available': available?.toJson(),
        'error': error,
      };

  /// FB Changed (20261217): reads a saved snapshot. An update that is no
  /// longer newer than [current] is dropped, so an updated app keeps no old
  /// dot. A file with no usable field counts as missing.
  static UpdateSnapshot? fromJson(
    Map<String, dynamic> json, {
    String current = appVersion,
  }) {
    final rawTime = json['lastCheckUtc'];
    final time = rawTime is String ? DateTime.tryParse(rawTime) : null;
    UpdateInfo? available;
    final rawAvailable = json['available'];
    if (rawAvailable is Map<String, dynamic>) {
      available = UpdateInfo.fromJson(rawAvailable);
      if (available != null &&
          !isNewerVersion(available.version, current: current)) {
        available = null;
      }
    }
    final rawError = json['error'];
    final error =
        rawError is String && rawError.trim().isNotEmpty ? rawError : null;
    if (time == null && available == null && error == null) {
      return null;
    }
    return UpdateSnapshot(
      lastCheckUtc: time,
      available: available,
      error: error,
    );
  }
}

/// FB Changed (20261217): the outcome of one check. Either [error] is null
/// and [update] holds the newer release (or null when the app is current),
/// or [error] holds a short message for the Settings status line.
class UpdateCheckResult {
  const UpdateCheckResult.found(this.update) : error = null;

  const UpdateCheckResult.failure(this.error) : update = null;

  final UpdateInfo? update;
  final String? error;

  bool get ok => error == null;
}

/// FB Changed (20261217): reads the version out of a release tag. A leading
/// "v" and a suffix after a hyphen are dropped, so "v0.0.2-alpha" gives
/// "0.0.2". A tag that is not a dotted number gives null, so a bad tag never
/// looks like a newer version.
String? versionFromTag(String tag) {
  var value = tag.trim();
  if (value.startsWith('v') || value.startsWith('V')) {
    value = value.substring(1);
  }
  final dash = value.indexOf('-');
  if (dash >= 0) {
    value = value.substring(0, dash);
  }
  value = value.trim();
  if (!RegExp(r'^\d+(\.\d+){0,3}$').hasMatch(value)) {
    return null;
  }
  return value;
}

/// FB Changed (20261217): the version with a leading "v" and its release
/// stage, for example "v0.0.2 Alpha" or "v1.0.0".
String versionLabelFor(String version) {
  final stage = versionStage(version);
  return stage.isEmpty ? 'v$version' : 'v$version $stage';
}

/// FB Changed (20261217): the key of the running platform, used to pick the
/// release file. Windows and Android have one file each. Linux uses the arm64
/// file on a 64-bit Raspberry Pi and the x64 file on a Linux PC. An unknown
/// platform gives an empty key, so no update is offered.
String currentUpdatePlatformKey() {
  try {
    if (Platform.isWindows) {
      return 'windows-x64';
    }
    if (Platform.isAndroid) {
      return 'android';
    }
    if (Platform.isLinux) {
      // FB Changed (20261217): the ABI name is "linux_arm64" on a 64-bit Pi
      // and "linux_x64" on a Linux PC. Other Linux CPU types get the x64
      // file, which simply fails to start on them, so they are not offered.
      final abi = Abi.current().toString();
      if (abi == 'linux_arm64') {
        return 'linux-arm64';
      }
      if (abi == 'linux_x64') {
        return 'linux-x64';
      }
    }
  } catch (_) {
    // An unknown platform gets no file below.
  }
  return '';
}

/// FB Changed (20261217): turns GitHub release notes (Markdown) into simple
/// plain text for the dialog: no heading marks, real bullet dots, no bold
/// marks, links shown as "text (address)". Very long notes are cut at
/// [updateNotesMaxLength] and end with an ellipsis.
String cleanReleaseNotes(String? raw) {
  if (raw == null) {
    return '';
  }
  final lines = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  final out = <String>[];
  for (var line in lines) {
    line = line.trimRight();
    final heading = RegExp(r'^\s{0,3}#{1,6}\s+').firstMatch(line);
    if (heading != null) {
      line = line.substring(heading.end).replaceFirst(RegExp(r'\s+#+\s*$'), '');
    }
    // FB Changed (20261217): replaceFirstMapped keeps the indentation of the
    // old line; replaceFirst does not fill in a group reference.
    line = line.replaceFirstMapped(
      RegExp(r'^(\s*)[*+-]\s+'),
      (match) => '${match.group(1)}• ',
    );
    line = line.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\((https?://[^)\s]+)\)'),
      (match) => '${match.group(1)} (${match.group(2)})',
    );
    line = line.replaceAll(RegExp(r'\*\*|__|`'), '');
    out.add(line);
  }
  var text = out.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  if (text.length > updateNotesMaxLength) {
    text = '${text.substring(0, updateNotesMaxLength).trimRight()}…';
  }
  return text;
}

/// FB Changed (20261217): picks the release file for [platformKey] from the
/// release files. A file must start with "tempest-dashboard-" and end with
/// the platform ending, for example "-windows-x64.zip".
UpdateAsset? pickUpdateAsset(List<UpdateAsset> assets, String platformKey) {
  final suffix = updateAssetSuffixes[platformKey];
  if (suffix == null) {
    return null;
  }
  for (final asset in assets) {
    if (asset.name.startsWith('tempest-dashboard-') &&
        asset.name.endsWith(suffix)) {
      return asset;
    }
  }
  return null;
}

/// FB Changed (20261217): reads the answer of GitHub's latest release call.
/// A draft or pre-release release, an older or equal version, or a release
/// with no file for [platformKey] counts as "no update" (a good result with
/// no update). A broken answer or a bad tag gives a failure with a short
/// message.
UpdateCheckResult parseLatestRelease(
  String body, {
  required String platformKey,
  String current = appVersion,
}) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return const UpdateCheckResult.failure('GitHub sent an unexpected answer.');
    }
    if (decoded['draft'] == true || decoded['prerelease'] == true) {
      // FB Changed (20261217): a draft or a pre-release is never offered.
      return const UpdateCheckResult.found(null);
    }
    final tag = decoded['tag_name'];
    if (tag is! String) {
      return const UpdateCheckResult.failure('GitHub sent an unexpected answer.');
    }
    final version = versionFromTag(tag);
    if (version == null) {
      return const UpdateCheckResult.failure(
        'The release version could not be read.',
      );
    }
    if (!isNewerVersion(version, current: current)) {
      return const UpdateCheckResult.found(null);
    }
    final rawAssets = decoded['assets'];
    final assets = <UpdateAsset>[];
    if (rawAssets is List) {
      for (final item in rawAssets) {
        final asset = _assetFromApi(item);
        if (asset != null) {
          assets.add(asset);
        }
      }
    }
    final asset = pickUpdateAsset(assets, platformKey);
    if (asset == null) {
      // FB Changed (20261217): a newer release with no file for this platform
      // is not offered, so the app never sends the user to a missing file.
      return const UpdateCheckResult.found(null);
    }
    final rawPage = decoded['html_url'];
    final page = rawPage is String && rawPage.startsWith('https://')
        ? rawPage
        : updateReleasesPageUrl;
    final rawBody = decoded['body'];
    return UpdateCheckResult.found(
      UpdateInfo(
        tag: tag,
        version: version,
        notes: cleanReleaseNotes(rawBody is String ? rawBody : null),
        releasePageUrl: page,
        asset: asset,
      ),
    );
  } on FormatException {
    return const UpdateCheckResult.failure('GitHub sent an unexpected answer.');
  } catch (_) {
    return const UpdateCheckResult.failure('GitHub sent an unexpected answer.');
  }
}

// FB Changed (20261217): reads one asset from the GitHub answer. The SHA-256
// value comes from GitHub's "digest" field: the text "sha256:" then 64 hex
// digits. A missing or odd digest leaves the value null.
UpdateAsset? _assetFromApi(Object? json) {
  if (json is! Map<String, dynamic>) {
    return null;
  }
  final name = json['name'];
  final url = json['browser_download_url'];
  final size = json['size'];
  if (name is! String ||
      name.isEmpty ||
      url is! String ||
      !url.startsWith('https://') ||
      size is! int ||
      size < 0) {
    return null;
  }
  String? sha256;
  final digest = json['digest'];
  if (digest is String && digest.toLowerCase().startsWith('sha256:')) {
    final hex = digest.substring('sha256:'.length).trim().toLowerCase();
    if (RegExp(r'^[0-9a-f]{64}$').hasMatch(hex)) {
      sha256 = hex;
    }
  }
  return UpdateAsset(name: name, downloadUrl: url, size: size, sha256: sha256);
}

/// FB Changed (20261217): asks GitHub for the latest release. It never throws:
/// every problem comes back as an [UpdateCheckResult] with a short error.
class UpdateClient {
  UpdateClient({
    http.Client? httpClient,
    String? currentVersion,
    this.platformKey,
  })  : _http = httpClient,
        _currentVersion = currentVersion ?? appVersion;

  // FB Changed (20261217): the HTTP client is made on the first check, so a
  // controller that never checks opens no connection pool.
  http.Client? _http;
  final String _currentVersion;

  /// FB Changed (20261217): the platform key used to pick the release file.
  /// Null means the running platform; tests pass a fixed key.
  final String? platformKey;

  Future<UpdateCheckResult> check() async {
    try {
      final client = _http ??= http.Client();
      final response = await client
          .get(
            Uri.parse(updateReleasesApiUrl),
            headers: <String, String>{
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
              'User-Agent': 'TempestDashboard/$_currentVersion',
            },
          )
          .timeout(updateRequestTimeout);
      final code = response.statusCode;
      if (code == 200) {
        final text = utf8.decode(response.bodyBytes, allowMalformed: true);
        return parseLatestRelease(
          text,
          platformKey: platformKey ?? currentUpdatePlatformKey(),
          current: _currentVersion,
        );
      }
      if (code == 404) {
        return const UpdateCheckResult.failure(
          'Release information was not found.',
        );
      }
      if (code == 403 || code == 429) {
        return const UpdateCheckResult.failure(
          'GitHub asked the app to wait before the next check.',
        );
      }
      return UpdateCheckResult.failure('GitHub answered with code $code.');
    } on TimeoutException {
      return const UpdateCheckResult.failure('GitHub did not answer in time.');
    } on HandshakeException {
      return const UpdateCheckResult.failure(
        'Could not make a secure connection to GitHub.',
      );
    } on SocketException {
      return const UpdateCheckResult.failure('No internet connection.');
    } on http.ClientException {
      return const UpdateCheckResult.failure('No internet connection.');
    } catch (_) {
      return const UpdateCheckResult.failure('The update check failed.');
    }
  }

  /// FB Changed (20261217): closes the HTTP client, when one was made. Called
  /// when the app controller is disposed.
  void close() {
    final client = _http;
    _http = null;
    if (client == null) {
      return;
    }
    try {
      client.close();
    } catch (_) {
      // Closing a client that is already closed is not an app error.
    }
  }
}
