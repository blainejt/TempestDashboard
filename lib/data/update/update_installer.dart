// Tempest Dashboard
// FB Changed (20261218): created this file. It downloads a release file,
// checks its SHA-256 value, unpacks it and starts the update helper on
// Windows and Linux. On Android it hands the checked APK to the system
// installer. Every failure comes back as a short message; nothing here throws
// to the caller.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../core/app_info.dart';
import '../../core/paths.dart';
// FB Changed (20261221): the helper runs the Flutter updater window from the
// new version, not a script. The job environment name lives in this file.
import 'update_applier.dart';
import 'update_client.dart';

/// FB Changed (20261218): how long one download waits for GitHub to answer or
/// for the next piece of the file.
const Duration updateDownloadTimeout = Duration(seconds: 30);

// FB Changed (20261228): a short connection loss or a slow gap resumes the
// update file with a byte range request instead of starting over. These lines
// are new.
const int updateDownloadMaxAttempts = 5;
const Duration updateDownloadRetryDelay = Duration(milliseconds: 250);
// FB Changed (20261229): the longest wait to release an unused server answer
// before a retry. It is new.
const Duration updateDiscardResponseTimeout = Duration(seconds: 3);

/// FB Changed (20261218): the largest update file the app will download. The
/// release files are much smaller; this stops a bad answer from filling the
/// disk.
const int updateMaxDownloadBytes = 1024 * 1024 * 1024;

/// FB Changed (20261218): the largest unpacked update the app will write.
const int updateMaxUnpackedBytes = 1024 * 1024 * 1024;

/// FB Changed (20261218): the most files an update archive may hold.
const int updateMaxArchiveFiles = 5000;

// FB Changed (20261225): the installer writes this marker next to the job file
// after its window shows the first frame. The dashboard waits for the marker
// before it closes, so the owner sees the installer window before the
// dashboard window goes away.
const String installerReadyMarkerName = 'installer_ready.txt';

// FB Changed (20261225): how long the dashboard waits for the installer window
// and how often it checks for the ready marker. After the wait the dashboard
// closes even when the marker did not arrive, so the update can go on.
const Duration installerReadyTimeout = Duration(seconds: 10);
const Duration installerReadyPollInterval = Duration(milliseconds: 100);

// FB Changed (20261225): the ready marker path inside the updates folder.
String installerReadyMarkerPath(String updatesDir) {
  return _join(updatesDir, installerReadyMarkerName);
}

// FB Changed (20261225): writes the ready marker next to the job file after the
// installer window shows its first frame. The dashboard waits for this marker
// before it closes. A missing job file (for example in a widget test) or a
// write error is ignored, so the installer never stops because of the marker.
Future<void> markInstallerReady(String jobPath) async {
  try {
    final jobFile = File(jobPath);
    if (!await jobFile.exists()) {
      return;
    }
    final marker = File(installerReadyMarkerPath(jobFile.parent.path));
    await marker.writeAsString('ready', flush: true);
  } catch (_) {
    // The dashboard closes after its short wait even when the marker is
    // missing.
  }
}

// FB Changed (20261225): waits until the installer writes its ready marker or
// the short timeout passes. Any check error counts as done, so the dashboard
// never stays open because of the marker.
Future<void> waitForInstallerReady(
  File readyFile, {
  Duration timeout = installerReadyTimeout,
  Duration pollInterval = installerReadyPollInterval,
}) async {
  final stopwatch = Stopwatch()..start();
  try {
    while (true) {
      if (await readyFile.exists()) {
        return;
      }
      if (stopwatch.elapsed >= timeout) {
        return;
      }
      await Future<void>.delayed(pollInterval);
    }
  } catch (_) {
    // The dashboard closes after the wait even when the marker check fails.
  }
}

/// FB Changed (20261224): how long finishPendingUpdate waits for the updater
/// helper to exit. After a good start this covers the full start check, the
/// minimum window time and the finish delay, so the backup is never removed
/// while the helper can still put it back. A failed update waits a short time
/// only, because the backup was already restored before the helper shows the
/// error window.
Duration updateHelperExitTimeout({required bool finished}) {
  if (!finished) {
    return const Duration(seconds: 5);
  }
  return updateStartupTimeout +
      updateStartupSettle +
      updateHelperMinimumVisible +
      updateHelperFinishDelay +
      const Duration(seconds: 5);
}

/// FB Changed (20261218): the steps of an update install, used for the short
/// text in the update dialog.
enum UpdateInstallStage { downloading, checking, unpacking, starting, installing }

/// FB Changed (20261218): one progress report from the installer. [received]
/// and [total] are bytes for the download step; [fraction] is 0..1 when the
/// total is known.
class UpdateInstallProgress {
  const UpdateInstallProgress(this.stage, {this.received, this.total});

  final UpdateInstallStage stage;
  final int? received;
  final int? total;

  double? get fraction {
    final t = total;
    final r = received;
    if (t == null || r == null || t <= 0) {
      return null;
    }
    final value = r / t;
    if (value < 0) {
      return 0;
    }
    if (value > 1) {
      return 1;
    }
    return value;
  }
}

/// FB Changed (20261218): the result of one install try. [ok] means the
/// update was prepared and the helper or Android installer started.
/// [restarting] means the app is closing so the helper can swap the files.
/// [cancelled] means the user stopped the download.
class UpdateInstallOutcome {
  const UpdateInstallOutcome.ok({this.restarting = false, this.message})
      : error = null,
        cancelled = false;

  const UpdateInstallOutcome.failed(this.error)
      : restarting = false,
        message = null,
        cancelled = false;

  const UpdateInstallOutcome.cancelled()
      : error = null,
        restarting = false,
        message = null,
        cancelled = true;

  final String? error;
  final bool restarting;
  final String? message;
  final bool cancelled;

  bool get ok => error == null && !cancelled;
}

/// FB Changed (20261218): a small flag the dialog sets when the user presses
/// Cancel. The download loop checks it between pieces of the file.
/// FB Changed (20261229): the flag also runs listeners at once, so a slow or
/// stalled network read stops without waiting for the next piece of the file.
class UpdateInstallCancelToken {
  bool _cancelled = false;
  // FB Changed (20261229): listeners that run once when cancel is called.
  final List<void Function()> _listeners = <void Function()>[];

  bool get isCancelled => _cancelled;

  // FB Changed (20261229): adds a listener. A token that is already cancelled
  // runs it at once. This method is new.
  void addListener(void Function() listener) {
    if (_cancelled) {
      try {
        listener();
      } catch (_) {
        // A listener error must not stop the cancel.
      }
      return;
    }
    _listeners.add(listener);
  }

  // FB Changed (20261229): removes a listener when its operation ends. This
  // method is new.
  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }

  void cancel() {
    // FB Changed (20261229): tell the active network reads at once. The old
    // line is kept, commented, for history.
    // _cancelled = true;
    if (_cancelled) {
      return;
    }
    _cancelled = true;
    final listeners = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in listeners) {
      try {
        listener();
      } catch (_) {
        // A listener error must not stop the cancel.
      }
    }
  }
}

class _UpdateInstallException implements Exception {
  const _UpdateInstallException(this.message);

  final String message;
}

// FB Changed (20261225): public install error with a plain message, so the
// separate installer process can show the same text in its window and in the
// error note for the next start.
class UpdateInstallException implements Exception {
  const UpdateInstallException(this.message);

  final String message;

  @override
  String toString() => message;
}

// FB Changed (20261229): public cancel signal, so the installer window can
// stop the download without an error and clean up. It is new.
class UpdateInstallCancelled implements Exception {
  const UpdateInstallCancelled();
}

// FB Changed (20261229): the old private cancel type now uses the public type,
// so the installer window can catch a cancel too. The old line is kept,
// commented, for history.
// class _UpdateCancelled implements Exception {
class _UpdateCancelled implements UpdateInstallCancelled {
  const _UpdateCancelled();
}

/// FB Changed (20261218): downloads, checks, unpacks and starts an update.
/// The real app uses the default dependencies. Tests pass a fake HTTP client,
/// a fake helper launcher and a fake exit so nothing real starts or closes.
class UpdateInstallService {
  UpdateInstallService({
    http.Client? httpClient,
    this.currentVersion = appVersion,
    this.platformKey,
    this.appDir,
    // FB Changed (20261221): the helper is now the new app started with the
    // update job file, not a script. The old line is kept, commented, for
    // history.
    // Future<void> Function(String scriptPath, bool windows)? launchHelper,
    Future<void> Function(String helperPath, String jobPath)? launchHelper,
    void Function(int code)? exitApp,
    Future<String?> Function(String path)? androidInstall,
  })  : // FB Changed (20261218): the public parameter names stay usable from
        // tests in other libraries; the fields are private.
        // ignore: prefer_initializing_formals
        _httpClient = httpClient,
        _launchHelper = launchHelper ?? _defaultLaunchHelper,
        _exitApp = exitApp ?? _defaultExitApp,
        // ignore: prefer_initializing_formals
        _androidInstall = androidInstall;

  final http.Client? _httpClient;
  final String currentVersion;
  final String? platformKey;
  final Directory? appDir;
  // FB Changed (20261221): the helper launcher now gets the helper app path
  // and the update job file path. The old line is kept, commented, for
  // history.
  // final Future<void> Function(String scriptPath, bool windows) _launchHelper;
  final Future<void> Function(String helperPath, String jobPath) _launchHelper;
  final void Function(int code) _exitApp;
  final Future<String?> Function(String path)? _androidInstall;

  /// FB Changed (20261218): runs the whole install for [update]. It never
  /// throws: every problem comes back as an [UpdateInstallOutcome].
  Future<UpdateInstallOutcome> install(
    UpdateInfo update, {
    required AppPaths paths,
    required UpdateInstallCancelToken cancel,
    required void Function(UpdateInstallProgress progress) onProgress,
  }) async {
    try {
      if (!isNewerVersion(update.version, current: currentVersion)) {
        return const UpdateInstallOutcome.failed(
          'This update is not newer than the app.',
        );
      }
      final key = platformKey ?? currentUpdatePlatformKey();
      if (key == 'android') {
        return await _installAndroid(
          update,
          paths: paths,
          cancel: cancel,
          onProgress: onProgress,
        );
      }
      if (key == 'windows-x64' || key == 'linux-x64' || key == 'linux-arm64') {
        return await _installDesktop(
          update,
          key,
          paths: paths,
          cancel: cancel,
          onProgress: onProgress,
        );
      }
      return const UpdateInstallOutcome.failed(
        'Updates cannot be installed on this platform. Open the release page '
        'to download it.',
      );
    } on _UpdateCancelled {
      return const UpdateInstallOutcome.cancelled();
    } on _UpdateInstallException catch (error) {
      return UpdateInstallOutcome.failed(error.message);
    // FB Changed (20261225): the shared download function throws the public
    // install error. Show its plain message in the dialog too.
    } on UpdateInstallException catch (error) {
      return UpdateInstallOutcome.failed(error.message);
    } on TimeoutException {
      return const UpdateInstallOutcome.failed('The download took too long.');
    } on HandshakeException {
      return const UpdateInstallOutcome.failed(
        'Could not make a secure connection to GitHub.',
      );
    } on SocketException {
      return const UpdateInstallOutcome.failed('No internet connection.');
    } on http.ClientException {
      return const UpdateInstallOutcome.failed('No internet connection.');
    } on FileSystemException {
      return const UpdateInstallOutcome.failed(
        'The update file could not be saved.',
      );
    } on PlatformException {
      return const UpdateInstallOutcome.failed(
        'The Android installer did not open.',
      );
    } catch (_) {
      return const UpdateInstallOutcome.failed(
        'The update could not be installed.',
      );
    }
  }

  /// FB Changed (20261218): removes the waiting and backup folders after a
  /// finished update, or returns the helper's error note when the version did
  /// not change. It never throws.
  Future<String?> finishPendingUpdate({
    required Directory supportDir,
    required Directory cacheDir,
  }) async {
    final updatesDir = Directory(_join(supportDir.path, 'updates'));
    final pendingFile = File(_join(updatesDir.path, 'pending_update.json'));
    final errorFile = File(_join(updatesDir.path, 'update_error.txt'));
    // FB Changed (20261224): the new app writes this marker after its first
    // frame. Cleanup removes it with the other update helper files. The old
    // line is kept, commented, for history.
    // final startedFile = File(_join(updatesDir.path, updateStartedMarkerName));
    final startedFile = File(updateStartedMarkerPath(updatesDir.path));
    // FB Changed (20261225): remove the installer ready marker too, so an old
    // marker cannot make a later dashboard close before its installer window
    // shows.
    final readyFile = File(installerReadyMarkerPath(updatesDir.path));
    final waitingDir = Directory(_join(updatesDir.path, 'waiting'));
    final backupDir = Directory(_join(updatesDir.path, 'backup'));
    final downloadDir = Directory(
      _join(_join(cacheDir.path, 'updates'), 'download'),
    );
    try {
      if (!await pendingFile.exists()) {
        final note = await _readNote(errorFile);
        // FB Changed (20261229): the stale files and folders now use one shared
        // cleanup helper with the normal finish path. The old lines are kept,
        // commented, for history.
        // await _deleteIfExists(errorFile);
        // // FB Changed (20261224): remove a stale start marker too.
        // await _deleteIfExists(startedFile);
        // // FB Changed (20261225): remove a stale installer ready marker too.
        // await _deleteIfExists(readyFile);
        // // FB Changed (20261229): a cancelled installer removes its pending job
        // // before it closes, so this early path also removes the stale installer
        // // copy and working folders. These lines are new.
        // await _deleteDirIfExistsWhenReady(
        //   Directory(_join(updatesDir.path, 'installer')),
        // );
        // await _deleteDirIfExistsWhenReady(
        //   Directory(_join(updatesDir.path, 'download')),
        // );
        // await _deleteDirIfExistsWhenReady(waitingDir);
        // await _deleteDirIfExists(backupDir);
        // await _deleteDirIfExists(downloadDir);
        await _cleanupUpdateLeftovers(
          updatesDir: updatesDir,
          waitingDir: waitingDir,
          backupDir: backupDir,
          downloadDir: downloadDir,
          pendingFile: pendingFile,
          errorFile: errorFile,
          startedFile: startedFile,
          readyFile: readyFile,
          deletePending: false,
        );
        return note;
      }
      String? pendingVersion;
      try {
        final decoded = jsonDecode(await pendingFile.readAsString());
        if (decoded is Map<String, dynamic> && decoded['version'] is String) {
          pendingVersion = decoded['version'] as String;
        }
      } catch (_) {
        pendingVersion = null;
      }
      String? message;
      // FB Changed (20261218): an app that is at the pending version or newer
      // has finished the update. Only an older app version is a failed swap.
      final finished = pendingVersion != null &&
          (pendingVersion == currentVersion ||
              isNewerVersion(currentVersion, current: pendingVersion));
      if (!finished) {
        final note = await _readNote(errorFile);
        message = note ??
            'The last update did not finish. The old version is still in use.';
      }
      // FB Changed (20261221): the helper window exits while the new app
      // starts, so the waiting folder can stay locked for a moment. Wait for
      // the helper process first, then retry the delete. The old call is
      // kept, commented, for history.
      // await _deleteDirIfExists(waitingDir);
      final helperPid = int.tryParse(
        Platform.environment[updateHelperPidEnv] ?? '',
      );
      if (helperPid != null && helperPid > 0) {
        // FB Changed (20261224): wait longer for the updater window after a
        // good start, because it now checks the new app for a short time before
        // it closes. The backup is removed only after that check ends. The old
        // call is kept, commented, for history.
        // await waitForProcessExit(helperPid);
        // FB Changed (20261224): use the full helper lifetime timeout from
        // updateHelperExitTimeout. The old timeout is kept, commented, for
        // history.
        // timeout: Duration(seconds: finished ? 15 : 5),
        await waitForProcessExit(
          helperPid,
          timeout: updateHelperExitTimeout(finished: finished),
        );
      }
      // FB Changed (20261229): the folders and marker files now use the shared
      // cleanup helper, so this path and the early no-pending path stay the
      // same. The old lines are kept, commented, for history.
      // await _deleteDirIfExistsWhenReady(waitingDir);
      // await _deleteDirIfExists(backupDir);
      // // FB Changed (20261225): the separate installer copy and the installer
      // // download folder are removed after the installer process exits too.
      // // Retry when the folder is still locked, like the waiting folder.
      // await _deleteDirIfExistsWhenReady(
      //   Directory(_join(updatesDir.path, 'installer')),
      // );
      // await _deleteDirIfExistsWhenReady(
      //   Directory(_join(updatesDir.path, 'download')),
      // );
      // await _deleteIfExists(pendingFile);
      // await _deleteIfExists(errorFile);
      // // FB Changed (20261224): remove the new app start marker with the other
      // // helper files.
      // await _deleteIfExists(startedFile);
      // // FB Changed (20261225): remove the installer ready marker with the other
      // // helper files.
      // await _deleteIfExists(readyFile);
      // await _deleteDirIfExists(downloadDir);
      await _cleanupUpdateLeftovers(
        updatesDir: updatesDir,
        waitingDir: waitingDir,
        backupDir: backupDir,
        downloadDir: downloadDir,
        pendingFile: pendingFile,
        errorFile: errorFile,
        startedFile: startedFile,
        readyFile: readyFile,
      );
      return message;
    } catch (_) {
      return null;
    }
  }

  // FB Changed (20261225): the desktop update no longer downloads in the
  // dashboard. The dashboard copies its app folder to the updates folder,
  // writes the job with the release file details and starts a separate
  // installer process from that copy. The installer window downloads, checks
  // and unpacks the new version, then swaps the files after the dashboard
  // closes. The old method is kept, commented, for history.
  /*
  Future<UpdateInstallOutcome> _installDesktop(
    UpdateInfo update,
    String key, {
    required AppPaths paths,
    required UpdateInstallCancelToken cancel,
    required void Function(UpdateInstallProgress progress) onProgress,
  }) async {
    final targetAppDir = appDir ?? File(Platform.resolvedExecutable).parent;
    if (!await _isWritable(targetAppDir)) {
      throw const _UpdateInstallException(
        'The app folder cannot be changed. Open the release page to download '
        'the new version.',
      );
    }
    final downloadDir = Directory(
      _join(_join(paths.cacheDir.path, 'updates'), 'download'),
    );
    final updatesDir = Directory(_join(paths.supportDir.path, 'updates'));
    final waitingDir = Directory(_join(updatesDir.path, 'waiting'));
    final backupDir = Directory(_join(updatesDir.path, 'backup'));
    final windows = key == 'windows-x64';
    // FB Changed (20261221): no script file is written now. The new version
    // shows a Flutter updater window instead. The old lines are kept,
    // commented, for history.
    // final scriptFile = File(
    //   _join(updatesDir.path, windows ? 'apply_update.cmd' : 'apply_update.sh'),
    // );
    final pendingFile = File(_join(updatesDir.path, 'pending_update.json'));
    final errorFile = File(_join(updatesDir.path, 'update_error.txt'));
    // FB Changed (20261224): an old start marker is removed before a new
    // update starts, so it cannot count as a good start.
    final startedFile = File(updateStartedMarkerPath(updatesDir.path));

    final downloaded = await _downloadAndVerify(
      update,
      downloadDir,
      cancel: cancel,
      onProgress: onProgress,
    );
    try {
      // FB Changed (20261218): Cancel works after the download too. The flag
      // is checked before unpacking, before the helper files are written and
      // before the helper starts, so a late Cancel never restarts the app.
      if (cancel.isCancelled) {
        throw const _UpdateCancelled();
      }
      onProgress(const UpdateInstallProgress(UpdateInstallStage.unpacking));
      await _deleteDirIfExists(waitingDir);
      await waitingDir.create(recursive: true);
      await extractUpdateArchive(downloaded, waitingDir, key);
      final root = await findUpdateRoot(waitingDir, key);
      if (root == null) {
        throw const _UpdateInstallException(
          'The update file does not contain the app.',
        );
      }
      if (cancel.isCancelled) {
        throw const _UpdateCancelled();
      }
      if (!windows) {
        await _makeExecutable(File(_join(root.path, 'tempest_dashboard')));
      }
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }
      // FB Changed (20261224): remove any old start marker before the helper
      // starts.
      await _deleteIfExists(startedFile);
      // FB Changed (20261221): the old script build and write lines are kept,
      // commented, for history. The helper is the new app in the waiting
      // folder. It reads the job file and runs the Flutter update window.
      // final script = windows
      //     ? buildWindowsUpdateScript(
      //         appDir: targetAppDir.path,
      //         newDir: root.path,
      //         backupDir: backupDir.path,
      //         errorFile: errorFile.path,
      //         pid: pid,
      //       )
      //     : buildLinuxUpdateScript(
      //         appDir: targetAppDir.path,
      //         newDir: root.path,
      //         backupDir: backupDir.path,
      //         errorFile: errorFile.path,
      //         pid: pid,
      //       );
      // await scriptFile.writeAsString(script, flush: true);
      // if (!windows) {
      //   await _makeExecutable(scriptFile);
      // }
      final helperPath = _join(
        root.path,
        windows ? 'tempest_dashboard.exe' : 'tempest_dashboard',
      );
      // FB Changed (20261221): the job waits on the unpacked app folder
      // (root.path), not the waiting parent folder. The helper copies the
      // files inside root into the app folder. The old map lines are kept,
      // commented, for history.
      // await pendingFile.writeAsString(
      //   const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
      //     'schema': 'tempest.update_pending/1',
      //     'version': update.version,
      //     'waiting': waitingDir.path,
      //     'backup': backupDir.path,
      //     'appDir': targetAppDir.path,
      //     'pid': pid,
      //     'errorFile': errorFile.path,
      //     'executable':
      //         windows ? 'tempest_dashboard.exe' : 'tempest_dashboard',
      //     'startedUtc': DateTime.now().toUtc().toIso8601String(),
      //   }),
      //   flush: true,
      // );
      final job = UpdateJob(
        version: update.version,
        waitingDir: root.path,
        backupDir: backupDir.path,
        appDir: targetAppDir.path,
        errorFile: errorFile.path,
        executable: windows ? 'tempest_dashboard.exe' : 'tempest_dashboard',
        pid: pid,
      );
      await pendingFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
          'schema': 'tempest.update_pending/1',
          // FB Changed (20261221): the job fields come from UpdateJob.toJson()
          // so the writer and reader share one schema. The old script entry
          // and field lines are kept, commented, for history.
          // 'version': update.version,
          // 'waiting': waitingDir.path,
          // 'backup': backupDir.path,
          // 'appDir': targetAppDir.path,
          // 'script': scriptFile.path,
          // 'pid': pid,
          // 'errorFile': errorFile.path,
          // 'executable':
          //     windows ? 'tempest_dashboard.exe' : 'tempest_dashboard',
          ...job.toJson(),
          'startedUtc': DateTime.now().toUtc().toIso8601String(),
        }),
        flush: true,
      );
      if (cancel.isCancelled) {
        throw const _UpdateCancelled();
      }
      onProgress(const UpdateInstallProgress(UpdateInstallStage.starting));
      try {
        // FB Changed (20261221): start the new app with the job file path.
        // The old script launch line is kept, commented, for history.
        // await _launchHelper(scriptFile.path, windows);
        await _launchHelper(helperPath, pendingFile.path);
      } catch (_) {
        await _deleteIfExists(pendingFile);
        throw const _UpdateInstallException('The update could not start.');
      }
      _exitApp(0);
      return const UpdateInstallOutcome.ok(restarting: true);
    } on _UpdateCancelled {
      // FB Changed (20261218): a late Cancel removes the helper files, so the
      // next start does not try to finish an update the user stopped.
      await _deleteIfExists(pendingFile);
      // FB Changed (20261224): remove the start marker with the other helper
      // files on a late Cancel.
      await _deleteIfExists(startedFile);
      await _deleteDirIfExists(waitingDir);
      rethrow;
    } finally {
      await _deleteIfExists(downloaded);
    }
  }

  */
  // FB Changed (20261225): prepares the separate installer copy, writes the
  // job with the download details and starts the installer window. The
  // dashboard closes after the installer starts; the installer finishes the
  // update and puts the old files back on any failure.
  Future<UpdateInstallOutcome> _installDesktop(
    UpdateInfo update,
    String key, {
    required AppPaths paths,
    required UpdateInstallCancelToken cancel,
    required void Function(UpdateInstallProgress progress) onProgress,
  }) async {
    final targetAppDir = appDir ?? File(Platform.resolvedExecutable).parent;
    final asset = update.asset;
    final expected = asset.sha256;
    if (expected == null ||
        !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(expected)) {
      throw const _UpdateInstallException(
        'The update file could not be checked. Open the release page to '
        'download it.',
      );
    }
    final uri = Uri.tryParse(asset.downloadUrl);
    if (uri == null || !uri.isScheme('https')) {
      throw const _UpdateInstallException('The update address is not valid.');
    }
    if (asset.size <= 0) {
      throw const _UpdateInstallException(
        'The update file could not be checked. Open the release page to '
        'download it.',
      );
    }
    if (cancel.isCancelled) {
      throw const _UpdateCancelled();
    }
    if (!await _isWritable(targetAppDir)) {
      throw const _UpdateInstallException(
        'The app folder cannot be changed. Open the release page to download '
        'the new version.',
      );
    }
    final updatesDir = Directory(_join(paths.supportDir.path, 'updates'));
    final installerDir = Directory(_join(updatesDir.path, 'installer'));
    final waitingDir = Directory(_join(updatesDir.path, 'waiting'));
    final backupDir = Directory(_join(updatesDir.path, 'backup'));
    final windows = key == 'windows-x64';
    final pendingFile = File(_join(updatesDir.path, 'pending_update.json'));
    final errorFile = File(_join(updatesDir.path, 'update_error.txt'));
    final startedFile = File(updateStartedMarkerPath(updatesDir.path));
    // FB Changed (20261225): the installer writes this marker after its window
    // shows its first frame. The dashboard deletes an old marker before the
    // launch and waits for the new one before it closes.
    final readyFile = File(installerReadyMarkerPath(updatesDir.path));
    try {
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }
      onProgress(const UpdateInstallProgress(UpdateInstallStage.installing));
      await _copyAppForInstaller(targetAppDir, installerDir);
      final exeName = windows ? 'tempest_dashboard.exe' : 'tempest_dashboard';
      final helperPath = _join(installerDir.path, exeName);
      if (!await File(helperPath).exists()) {
        throw const _UpdateInstallException(
          'The installer could not be prepared. The old version is still in '
          'use.',
        );
      }
      if (!windows) {
        await _makeExecutable(File(helperPath));
      }
      if (cancel.isCancelled) {
        throw const _UpdateCancelled();
      }
      await _deleteIfExists(startedFile);
      // FB Changed (20261225): an old ready marker is removed before the
      // installer starts, so it cannot end the ready wait too early.
      await _deleteIfExists(readyFile);
      final job = UpdateJob(
        version: update.version,
        waitingDir: waitingDir.path,
        backupDir: backupDir.path,
        appDir: targetAppDir.path,
        errorFile: errorFile.path,
        executable: exeName,
        pid: pid,
        downloadUrl: asset.downloadUrl,
        sha256: expected,
        assetSize: asset.size,
        assetName: asset.name,
        platformKey: key,
      );
      await pendingFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
          'schema': 'tempest.update_pending/2',
          ...job.toJson(),
          'startedUtc': DateTime.now().toUtc().toIso8601String(),
        }),
        flush: true,
      );
      if (cancel.isCancelled) {
        throw const _UpdateCancelled();
      }
      onProgress(const UpdateInstallProgress(UpdateInstallStage.starting));
      try {
        await _launchHelper(helperPath, pendingFile.path);
      } catch (_) {
        await _deleteIfExists(pendingFile);
        throw const _UpdateInstallException('The update could not start.');
      }
      // FB Changed (20261225): wait a short time for the installer window to
      // show before the dashboard closes. The old close line is kept,
      // commented, for history.
      // _exitApp(0);
      await waitForInstallerReady(readyFile);
      _exitApp(0);
      return const UpdateInstallOutcome.ok(
        restarting: true,
        message: 'The installer window will finish the update.',
      );
    } on _UpdateCancelled {
      // FB Changed (20261225): a Cancel before the installer starts removes the
      // job, the start marker, the waiting folder and the installer copy.
      await _deleteIfExists(pendingFile);
      await _deleteIfExists(startedFile);
      // FB Changed (20261225): remove the ready marker on a late Cancel too.
      await _deleteIfExists(readyFile);
      await _deleteDirIfExists(waitingDir);
      await _deleteDirIfExists(installerDir);
      rethrow;
    }
  }

  // FB Changed (20261225): copies the app folder into the installer folder,
  // without the userdata folder, so the running dashboard can start this copy
  // as the separate installer process while it closes.
  Future<void> _copyAppForInstaller(
    Directory appDir,
    Directory installerDir,
  ) async {
    await _deleteDirIfExists(installerDir);
    await installerDir.create(recursive: true);
    await for (final entity in appDir.list(followLinks: false)) {
      final name = _pathBaseName(entity.path);
      if (name.isEmpty ||
          name.toLowerCase() == portableDataFolderName.toLowerCase()) {
        continue;
      }
      if (entity is Link) {
        continue;
      }
      if (entity is Directory) {
        await _copyInstallerDir(
          entity,
          Directory(_join(installerDir.path, name)),
        );
      } else if (entity is File) {
        await entity.copy(_join(installerDir.path, name));
      }
    }
  }

  Future<void> _copyInstallerDir(Directory source, Directory target) async {
    await target.create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      final name = _pathBaseName(entity.path);
      if (name.isEmpty || entity is Link) {
        continue;
      }
      if (entity is Directory) {
        await _copyInstallerDir(
          entity,
          Directory(_join(target.path, name)),
        );
      } else if (entity is File) {
        await entity.copy(_join(target.path, name));
      }
    }
  }

  Future<UpdateInstallOutcome> _installAndroid(
    UpdateInfo update, {
    required AppPaths paths,
    required UpdateInstallCancelToken cancel,
    required void Function(UpdateInstallProgress progress) onProgress,
  }) async {
    final downloadDir = Directory(
      _join(_join(paths.cacheDir.path, 'updates'), 'download'),
    );
    final downloaded = await _downloadAndVerify(
      update,
      downloadDir,
      cancel: cancel,
      onProgress: onProgress,
    );
    // FB Changed (20261218): a Cancel after the check does not open the
    // Android installer.
    if (cancel.isCancelled) {
      await _deleteIfExists(downloaded);
      return const UpdateInstallOutcome.cancelled();
    }
    onProgress(const UpdateInstallProgress(UpdateInstallStage.installing));
    final installer = _androidInstall ?? _defaultAndroidInstall;
    final result = await installer(downloaded.path);
    if (result == 'opened') {
      return const UpdateInstallOutcome.ok(
        message: 'Tap Install on the next screen.',
      );
    }
    if (result == 'permission') {
      return const UpdateInstallOutcome.failed(
        // FB Changed (20261220): the dialog button is Try again after this
        // error. The old text is kept, commented, for history.
        // 'Allow installs for Tempest Dashboard, then tap Install update again.',
        'Allow installs for Tempest Dashboard, then tap Try again.',
      );
    }
    return const UpdateInstallOutcome.failed(
      'The Android installer did not open.',
    );
  }

  // FB Changed (20261225): the old download code moved into the top-level
  // downloadUpdateFile function, so the installer process and the Android
  // install share it. The old method is kept, commented, for history.
  /*
  Future<File> _downloadAndVerify(
    UpdateInfo update,
    Directory downloadDir, {
    required UpdateInstallCancelToken cancel,
    required void Function(UpdateInstallProgress progress) onProgress,
  }) async {
    final asset = update.asset;
    final expected = asset.sha256;
    if (expected == null) {
      throw const _UpdateInstallException(
        'The update file could not be checked. Open the release page to '
        'download it.',
      );
    }
    final uri = Uri.tryParse(asset.downloadUrl);
    if (uri == null || !uri.isScheme('https')) {
      throw const _UpdateInstallException('The update address is not valid.');
    }
    if (!await downloadDir.exists()) {
      await downloadDir.create(recursive: true);
    }
    final file = File(_join(downloadDir.path, _safeFileName(asset.name)));
    await _deleteIfExists(file);
    final client = _httpClient ?? http.Client();
    final ownClient = _httpClient == null;
    IOSink? sink;
    try {
      final request = http.Request('GET', uri);
      request.headers['User-Agent'] = 'TempestDashboard/$currentVersion';
      request.headers['Accept'] = 'application/octet-stream';
      final response = await client.send(request).timeout(updateDownloadTimeout);
      if (response.statusCode != 200) {
        throw _UpdateInstallException(
          'GitHub answered with code ${response.statusCode}.',
        );
      }
      final total =
          response.contentLength ?? (asset.size > 0 ? asset.size : null);
      if (asset.size > 0 &&
          response.contentLength != null &&
          response.contentLength != asset.size) {
        throw const _UpdateInstallException(
          'The update file size does not match.',
        );
      }
      if (total != null && total > updateMaxDownloadBytes) {
        throw const _UpdateInstallException('The update file is too large.');
      }
      sink = file.openWrite();
      var received = 0;
      onProgress(
        UpdateInstallProgress(
          UpdateInstallStage.downloading,
          received: 0,
          total: total,
        ),
      );
      await for (final chunk in response.stream.timeout(updateDownloadTimeout)) {
        if (cancel.isCancelled) {
          throw const _UpdateCancelled();
        }
        received += chunk.length;
        if (received > updateMaxDownloadBytes ||
            (asset.size > 0 && received > asset.size)) {
          throw const _UpdateInstallException('The update file is too large.');
        }
        sink.add(chunk);
        onProgress(
          UpdateInstallProgress(
            UpdateInstallStage.downloading,
            received: received,
            total: total,
          ),
        );
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (cancel.isCancelled) {
        throw const _UpdateCancelled();
      }
      if (asset.size > 0 && received != asset.size) {
        throw const _UpdateInstallException('The update file is not complete.');
      }
      onProgress(const UpdateInstallProgress(UpdateInstallStage.checking));
      final actual = await sha256.bind(file.openRead()).first;
      if (actual.toString().toLowerCase() != expected.toLowerCase()) {
        throw const _UpdateInstallException(
          'The update file did not pass the security check.',
        );
      }
      return file;
    } catch (_) {
      try {
        await sink?.close();
      } catch (_) {
        // The partial file is removed below.
      }
      await _deleteIfExists(file);
      rethrow;
    } finally {
      if (ownClient) {
        try {
          client.close();
        } catch (_) {
          // Closing a client that is already closed is not an app error.
        }
      }
    }
  }
  */
  // FB Changed (20261225): Android install uses the shared download function.
  Future<File> _downloadAndVerify(
    UpdateInfo update,
    Directory downloadDir, {
    required UpdateInstallCancelToken cancel,
    required void Function(UpdateInstallProgress progress) onProgress,
  }) async {
    final asset = update.asset;
    final expected = asset.sha256;
    if (expected == null) {
      throw const UpdateInstallException(
        'The update file could not be checked. Open the release page to '
        'download it.',
      );
    }
    return downloadUpdateFile(
      downloadUrl: asset.downloadUrl,
      sha256Hex: expected,
      expectedSize: asset.size,
      assetName: asset.name,
      currentVersion: currentVersion,
      downloadDir: downloadDir,
      cancel: cancel,
      onProgress: onProgress,
      httpClient: _httpClient,
    );
  }
}

// FB Changed (20261225): downloads, checks and verifies one release file. The
// installer process runs this in its own window; Android install uses it too.
// A wrong size, wrong SHA-256 or too large file removes the file and throws an
// UpdateInstallException with a plain message.
// FB Changed (20261228): the old single try download is kept, commented, for
// history. The new version resumes a partial file with a byte range request,
// retries a short connection loss, and asks for no content encoding so the
// byte size always matches the release file.
/*
Future<File> downloadUpdateFile({
  required String downloadUrl,
  required String sha256Hex,
  required int expectedSize,
  required String assetName,
  required String currentVersion,
  required Directory downloadDir,
  required UpdateInstallCancelToken cancel,
  required void Function(UpdateInstallProgress progress) onProgress,
  http.Client? httpClient,
}) async {
  final uri = Uri.tryParse(downloadUrl);
  if (uri == null || !uri.isScheme('https')) {
    throw const UpdateInstallException('The update address is not valid.');
  }
  if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(sha256Hex)) {
    throw const UpdateInstallException(
      'The update file could not be checked. Open the release page to '
      'download it.',
    );
  }
  if (!await downloadDir.exists()) {
    await downloadDir.create(recursive: true);
  }
  final file = File(_join(downloadDir.path, _safeFileName(assetName)));
  await _deleteIfExists(file);
  final client = httpClient ?? http.Client();
  final ownClient = httpClient == null;
  IOSink? sink;
  try {
    final request = http.Request('GET', uri);
    request.headers['User-Agent'] = 'TempestDashboard/$currentVersion';
    request.headers['Accept'] = 'application/octet-stream';
    final response = await client.send(request).timeout(updateDownloadTimeout);
    if (response.statusCode != 200) {
      throw UpdateInstallException(
        'GitHub answered with code ${response.statusCode}.',
      );
    }
    final total =
        response.contentLength ?? (expectedSize > 0 ? expectedSize : null);
    if (expectedSize > 0 &&
        response.contentLength != null &&
        response.contentLength != expectedSize) {
      throw const UpdateInstallException(
        'The update file size does not match.',
      );
    }
    if (total != null && total > updateMaxDownloadBytes) {
      throw const UpdateInstallException('The update file is too large.');
    }
    sink = file.openWrite();
    var received = 0;
    onProgress(
      UpdateInstallProgress(
        UpdateInstallStage.downloading,
        received: 0,
        total: total,
      ),
    );
    await for (final chunk in response.stream.timeout(updateDownloadTimeout)) {
      if (cancel.isCancelled) {
        throw const _UpdateCancelled();
      }
      received += chunk.length;
      if (received > updateMaxDownloadBytes ||
          (expectedSize > 0 && received > expectedSize)) {
        throw const UpdateInstallException('The update file is too large.');
      }
      sink.add(chunk);
      onProgress(
        UpdateInstallProgress(
          UpdateInstallStage.downloading,
          received: received,
          total: total,
        ),
      );
    }
    await sink.flush();
    await sink.close();
    sink = null;
    if (cancel.isCancelled) {
      throw const _UpdateCancelled();
    }
    if (expectedSize > 0 && received != expectedSize) {
      throw const UpdateInstallException('The update file is not complete.');
    }
    onProgress(const UpdateInstallProgress(UpdateInstallStage.checking));
    final actual = await sha256.bind(file.openRead()).first;
    if (actual.toString().toLowerCase() != sha256Hex.toLowerCase()) {
      throw const UpdateInstallException(
        'The update file did not pass the security check.',
      );
    }
    return file;
  } catch (_) {
    try {
      await sink?.close();
    } catch (_) {
      // The partial file is removed below.
    }
    await _deleteIfExists(file);
    rethrow;
  } finally {
    if (ownClient) {
      try {
        client.close();
      } catch (_) {
        // Closing a client that is already closed is not an app error.
      }
    }
  }
}
*/
// FB Changed (20261228): resumes and retries the shared download. The old
// function above is kept, commented, for history.
Future<File> downloadUpdateFile({
  required String downloadUrl,
  required String sha256Hex,
  required int expectedSize,
  required String assetName,
  required String currentVersion,
  required Directory downloadDir,
  required UpdateInstallCancelToken cancel,
  required void Function(UpdateInstallProgress progress) onProgress,
  http.Client? httpClient,
}) async {
  final uri = Uri.tryParse(downloadUrl);
  if (uri == null || !uri.isScheme('https')) {
    throw const UpdateInstallException('The update address is not valid.');
  }
  if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(sha256Hex)) {
    throw const UpdateInstallException(
      'The update file could not be checked. Open the release page to '
      'download it.',
    );
  }
  if (!await downloadDir.exists()) {
    await downloadDir.create(recursive: true);
  }
  final file = File(_join(downloadDir.path, _safeFileName(assetName)));
  await _deleteIfExists(file);
  var lastRetryMessage = 'The update could not be downloaded.';
  for (var attempt = 1; attempt <= updateDownloadMaxAttempts; attempt++) {
    if (cancel.isCancelled) {
      await _deleteIfExists(file);
      throw const _UpdateCancelled();
    }
    final client = httpClient ?? http.Client();
    final ownClient = httpClient == null;
    IOSink? sink;
    try {
      var resumeFrom = 0;
      if (await file.exists()) {
        resumeFrom = await file.length();
        if (expectedSize > 0 && resumeFrom > expectedSize) {
          await _deleteIfExists(file);
          resumeFrom = 0;
        }
      }
      final request = http.Request('GET', uri);
      request.headers['User-Agent'] = 'TempestDashboard/$currentVersion';
      request.headers['Accept'] = 'application/octet-stream';
      // FB Changed (20261228): ask for the raw bytes, so a proxy cannot
      // compress the APK and change the byte count.
      request.headers['Accept-Encoding'] = 'identity';
      if (resumeFrom > 0) {
        request.headers['Range'] = 'bytes=$resumeFrom-';
      }
      // FB Changed (20261229): wait for the answer with cancel support, so a
      // slow connect or a stalled server stops at once. The old line is kept,
      // commented, for history.
      // final response = await client.send(request).timeout(updateDownloadTimeout);
      final response = await _sendUpdateRequest(
        client,
        request,
        cancel,
        onCancelClose: () {
          if (ownClient) {
            try {
              client.close();
            } catch (_) {
              // Closing an already closed client is safe to ignore.
            }
          }
        },
      );
      var append = false;
      var received = resumeFrom;
      int? total;
      if (response.statusCode == 206 && resumeFrom > 0) {
        final rangeStart = _updateContentRangeStart(
          response.headers['content-range'],
        );
        final rangeLength = response.contentLength;
        // FB Changed (20261228): a legal shorter 206 range is kept, and the
        // next try asks for the bytes after it. The old exact-size check is
        // kept, commented, for history.
        // if (rangeStart != resumeFrom ||
        //     (expectedSize > 0 &&
        //         rangeLength != null &&
        //         resumeFrom + rangeLength != expectedSize)) {
        if (rangeStart != resumeFrom ||
            (expectedSize > 0 &&
                rangeLength != null &&
                resumeFrom + rangeLength > expectedSize)) {
          await _discardUpdateResponse(response);
          await _deleteIfExists(file);
          throw const _UpdateDownloadRetry('The update download restarted.');
        }
        append = true;
        total = expectedSize > 0
            ? expectedSize
            : (rangeLength == null ? null : resumeFrom + rangeLength);
      } else if (response.statusCode == 200) {
        // FB Changed (20261228): a server that ignores the Range header sends
        // the full file again. The partial file is replaced from byte 0.
        resumeFrom = 0;
        received = 0;
        total =
            response.contentLength ?? (expectedSize > 0 ? expectedSize : null);
        if (expectedSize > 0 &&
            response.contentLength != null &&
            response.contentLength != expectedSize) {
          await _discardUpdateResponse(response);
          throw const UpdateInstallException(
            'The update file size does not match.',
          );
        }
      } else if (response.statusCode == 416 && resumeFrom > 0) {
        await _discardUpdateResponse(response);
        await _deleteIfExists(file);
        throw const _UpdateDownloadRetry('The update download restarted.');
      } else {
        final status = response.statusCode;
        await _discardUpdateResponse(response);
        if (status >= 500 && attempt < updateDownloadMaxAttempts) {
          throw _UpdateDownloadRetry('GitHub answered with code $status.');
        }
        throw UpdateInstallException('GitHub answered with code $status.');
      }
      if (total != null && total > updateMaxDownloadBytes) {
        await _discardUpdateResponse(response);
        throw const UpdateInstallException('The update file is too large.');
      }
      sink = file.openWrite(mode: append ? FileMode.append : FileMode.write);
      onProgress(
        UpdateInstallProgress(
          UpdateInstallStage.downloading,
          received: received,
          total: total,
        ),
      );
      // FB Changed (20261229): read the body with cancel support, so a stalled
      // or slow connection stops at once. The old loop is kept, commented, for
      // history.
      /*
      await for (final chunk in response.stream.timeout(updateDownloadTimeout)) {
        if (cancel.isCancelled) {
          throw const _UpdateCancelled();
        }
        received += chunk.length;
        if (received > updateMaxDownloadBytes ||
            (expectedSize > 0 && received > expectedSize)) {
          throw const UpdateInstallException('The update file is too large.');
        }
        sink.add(chunk);
        onProgress(
          UpdateInstallProgress(
            UpdateInstallStage.downloading,
            received: received,
            total: total,
          ),
        );
      }
      */
      await _readUpdateResponse(
        response: response,
        sink: sink,
        startReceived: received,
        expectedSize: expectedSize,
        cancel: cancel,
        onProgress: (value) {
          received = value;
          onProgress(
            UpdateInstallProgress(
              UpdateInstallStage.downloading,
              received: received,
              total: total,
            ),
          );
        },
      );
      await sink.flush();
      await sink.close();
      sink = null;
      if (cancel.isCancelled) {
        throw const _UpdateCancelled();
      }
      if (expectedSize > 0 && received != expectedSize) {
        if (attempt < updateDownloadMaxAttempts) {
          throw const _UpdateDownloadRetry('The update file is not complete.');
        }
        throw const UpdateInstallException('The update file is not complete.');
      }
      onProgress(const UpdateInstallProgress(UpdateInstallStage.checking));
      final actual = await sha256.bind(file.openRead()).first;
      // FB Changed (20261229): a cancel during the security check stops before
      // the file is used. These lines are new.
      if (cancel.isCancelled) {
        throw const _UpdateCancelled();
      }
      if (actual.toString().toLowerCase() != sha256Hex.toLowerCase()) {
        throw const UpdateInstallException(
          'The update file did not pass the security check.',
        );
      }
      return file;
    } on _UpdateCancelled {
      await _closeUpdateSink(sink);
      await _deleteIfExists(file);
      rethrow;
    } on _UpdateDownloadRetry catch (error) {
      await _closeUpdateSink(sink);
      sink = null;
      lastRetryMessage = error.message;
      if (attempt >= updateDownloadMaxAttempts) {
        await _deleteIfExists(file);
        throw UpdateInstallException(lastRetryMessage);
      }
    } on UpdateInstallException {
      await _closeUpdateSink(sink);
      await _deleteIfExists(file);
      rethrow;
    } catch (error) {
      await _closeUpdateSink(sink);
      sink = null;
      // FB Changed (20261229): a socket error caused by Cancel counts as a
      // cancel, not a connection failure. These lines are new.
      if (cancel.isCancelled) {
        await _deleteIfExists(file);
        throw const _UpdateCancelled();
      }
      if (!_isRetryableUpdateError(error) ||
          attempt >= updateDownloadMaxAttempts) {
        await _deleteIfExists(file);
        if (error is TimeoutException ||
            error is HandshakeException ||
            error is SocketException ||
            error is http.ClientException ||
            error is FileSystemException ||
            error is HttpException) {
          rethrow;
        }
        throw UpdateInstallException(_updateDownloadErrorText(error));
      }
      lastRetryMessage = _updateDownloadErrorText(error);
    } finally {
      if (ownClient) {
        try {
          client.close();
        } catch (_) {
          // Closing a client that is already closed is not an app error.
        }
      }
    }
    if (attempt < updateDownloadMaxAttempts) {
      await Future<void>.delayed(updateDownloadRetryDelay);
    }
  }
  await _deleteIfExists(file);
  throw UpdateInstallException(lastRetryMessage);
}

// FB Changed (20261228): a retry marker for the download loop. It is new.
class _UpdateDownloadRetry implements Exception {
  const _UpdateDownloadRetry(this.message);

  final String message;
}

// FB Changed (20261228): the first byte of a 206 Content-Range header, or null
// when the header is missing or malformed. It is new.
int? _updateContentRangeStart(String? header) {
  if (header == null) {
    return null;
  }
  final match = RegExp(r'^bytes\s+(\d+)-').firstMatch(header.trim());
  if (match == null) {
    return null;
  }
  return int.tryParse(match.group(1)!);
}

// FB Changed (20261228): closes a download sink without hiding the first error.
// It is new.
Future<void> _closeUpdateSink(IOSink? sink) async {
  if (sink == null) {
    return;
  }
  try {
    await sink.flush();
  } catch (_) {
    // The partial file stays for the next resume try.
  }
  try {
    await sink.close();
  } catch (_) {
    // The partial file stays for the next resume try.
  }
}

// FB Changed (20261228): drains a response that will not be used, so its
// connection returns to the client. It is new.
Future<void> _discardUpdateResponse(http.StreamedResponse response) async {
  try {
    // FB Changed (20261229): do not let an unused answer hold the download.
    // The old lines are kept, commented, for history.
    // await response.stream.drain<void>();
    // await response.stream.drain<void>().timeout(const Duration(seconds: 3));
    await response.stream.drain<void>().timeout(updateDiscardResponseTimeout);
  } catch (_) {
    // The response is already failed, so there is nothing more to release.
  }
}

// FB Changed (20261229): waits for the server answer and stops at once when the
// user cancels, even when the connect or the server is slow. It is new.
Future<http.StreamedResponse> _sendUpdateRequest(
  http.Client client,
  http.BaseRequest request,
  UpdateInstallCancelToken cancel, {
  required void Function() onCancelClose,
}) async {
  if (cancel.isCancelled) {
    throw const _UpdateCancelled();
  }
  final aborted = Completer<void>();
  void onCancel() {
    if (!aborted.isCompleted) {
      aborted.complete();
    }
    onCancelClose();
  }

  cancel.addListener(onCancel);
  try {
    final send = client.send(request).timeout(updateDownloadTimeout);
    return await Future.any<http.StreamedResponse>(
      <Future<http.StreamedResponse>>[
        send,
        aborted.future.then<http.StreamedResponse>(
          (_) => throw const _UpdateCancelled(),
        ),
      ],
    );
  } finally {
    cancel.removeListener(onCancel);
  }
}

// FB Changed (20261229): reads the response body and stops at once when the
// user cancels, even when no more data arrives. It is new.
Future<void> _readUpdateResponse({
  required http.StreamedResponse response,
  required IOSink sink,
  required int startReceived,
  required int expectedSize,
  required UpdateInstallCancelToken cancel,
  required void Function(int received) onProgress,
}) async {
  if (cancel.isCancelled) {
    throw const _UpdateCancelled();
  }
  final done = Completer<void>();
  StreamSubscription<List<int>>? subscription;
  var received = startReceived;

  void finishWithError(Object error, StackTrace stack) {
    if (!done.isCompleted) {
      done.completeError(error, stack);
    }
  }

  void onCancel() {
    finishWithError(const _UpdateCancelled(), StackTrace.current);
    final active = subscription;
    if (active != null) {
      unawaited(active.cancel().then<void>((_) {}, onError: (Object _) {}));
    }
  }

  cancel.addListener(onCancel);
  subscription = response.stream.timeout(updateDownloadTimeout).listen(
    (chunk) {
      if (done.isCompleted) {
        return;
      }
      if (cancel.isCancelled) {
        onCancel();
        return;
      }
      received += chunk.length;
      if (received > updateMaxDownloadBytes ||
          (expectedSize > 0 && received > expectedSize)) {
        finishWithError(
          const UpdateInstallException('The update file is too large.'),
          StackTrace.current,
        );
        return;
      }
      sink.add(chunk);
      onProgress(received);
    },
    onError: (Object error, StackTrace stack) {
      finishWithError(error, stack);
    },
    onDone: () {
      if (!done.isCompleted) {
        done.complete();
      }
    },
    cancelOnError: false,
  );
  try {
    await done.future;
  } finally {
    cancel.removeListener(onCancel);
    final active = subscription;
    // FB Changed (20261229): the subscription is set before this block, so no
    // null check is needed. The old lines are kept, commented, for history.
    // if (active != null) {
    //   unawaited(active.cancel().then<void>((_) {}, onError: (Object _) {}));
    // }
    unawaited(active.cancel().then<void>((_) {}, onError: (Object _) {}));
  }
}

// FB Changed (20261228): true for a connection error that can succeed on a
// new try. A wrong address or a bad file is never retried. It is new.
bool _isRetryableUpdateError(Object error) {
  // FB Changed (20261228): a disk write error is not a network loss, so it is
  // not retried. This check is new.
  if (error is FileSystemException) {
    return false;
  }
  return error is TimeoutException ||
      error is HandshakeException ||
      error is SocketException ||
      error is HttpException ||
      error is http.ClientException ||
      error is IOException;
}

// FB Changed (20261228): the short message for a failed download try. It is
// new.
String _updateDownloadErrorText(Object error) {
  if (error is TimeoutException) {
    return 'The download took too long.';
  }
  if (error is HandshakeException) {
    return 'Could not make a secure connection to GitHub.';
  }
  if (error is SocketException ||
      error is http.ClientException ||
      error is HttpException) {
    return 'No internet connection.';
  }
  if (error is FileSystemException) {
    return 'The update file could not be saved.';
  }
  return 'The update could not be downloaded.';
}

// FB Changed (20261221): the helper is the new app in the waiting folder. It
// starts with TEMPEST_UPDATE_JOB set to the job file path, so the new copy
// opens the Flutter updater window and finishes the update. The old script
// launcher is kept, commented, for history.
/*
Future<void> _defaultLaunchHelper(String scriptPath, bool windows) async {
  if (windows) {
    await Process.start(
      'cmd.exe',
      <String>['/c', scriptPath],
      mode: ProcessStartMode.detached,
    );
  } else {
    await Process.start(
      '/bin/sh',
      <String>[scriptPath],
      mode: ProcessStartMode.detached,
    );
  }
}
*/
Future<void> _defaultLaunchHelper(String helperPath, String jobPath) async {
  try {
    await Process.start(
      helperPath,
      const <String>[],
      workingDirectory: File(helperPath).parent.path,
      environment: <String, String>{updateHelperJobEnv: jobPath},
      mode: ProcessStartMode.detached,
    );
  } catch (error) {
    throw _UpdateInstallException('The update helper could not start.');
  }
}

void _defaultExitApp(int code) {
  exit(code);
}

Future<String?> _defaultAndroidInstall(String path) {
  return const MethodChannel('tempest_dashboard/updater')
      .invokeMethod<String>('installApk', <String, dynamic>{'path': path});
}

/// FB Changed (20261218): unpacks [archiveFile] into [targetDir]. Entry names
/// that try to leave the folder, symbolic links and oversized archives are
/// rejected, so a bad update file cannot write outside the waiting folder.
Future<void> extractUpdateArchive(
  File archiveFile,
  Directory targetDir,
  String platformKey,
) async {
  final bytes = await archiveFile.readAsBytes();
  Archive archive;
  if (platformKey == 'windows-x64') {
    archive = ZipDecoder().decodeBytes(bytes, verify: true);
  } else {
    final tarBytes = GZipDecoder().decodeBytes(bytes);
    archive = TarDecoder().decodeBytes(tarBytes);
  }
  var total = 0;
  var count = 0;
  for (final entry in archive.files) {
    if (entry.isSymbolicLink) {
      throw const _UpdateInstallException(
        'The update file has an unexpected layout.',
      );
    }
    if (!entry.isFile) {
      continue;
    }
    count++;
    if (count > updateMaxArchiveFiles) {
      throw const _UpdateInstallException('The update file has too many files.');
    }
    total += entry.size;
    if (total > updateMaxUnpackedBytes) {
      throw const _UpdateInstallException('The update file is too large.');
    }
    final segments = _safeArchiveSegments(entry.name);
    if (segments == null) {
      throw const _UpdateInstallException(
        'The update file has an unexpected layout.',
      );
    }
    final target = File(
      _join(targetDir.path, segments.join(Platform.pathSeparator)),
    );
    await target.parent.create(recursive: true);
    final content = entry.content;
    if (content is! List<int>) {
      throw const _UpdateInstallException('The update file could not be read.');
    }
    await target.writeAsBytes(content);
  }
}

/// FB Changed (20261218): finds the app folder inside the unpacked update.
/// The release archives hold one top-level folder. A plain folder is also
/// accepted. The folder must hold the app file, the data folder and the
/// platform library folder or DLL.
Future<Directory?> findUpdateRoot(
  Directory waitingDir,
  String platformKey,
) async {
  var candidate = waitingDir;
  try {
    final entries = await waitingDir.list(followLinks: false).toList();
    if (entries.length == 1 && entries.first is Directory) {
      candidate = entries.first as Directory;
    }
  } catch (_) {
    return null;
  }
  final windows = platformKey == 'windows-x64';
  final exe = windows ? 'tempest_dashboard.exe' : 'tempest_dashboard';
  if (!await File(_join(candidate.path, exe)).exists()) {
    return null;
  }
  if (!await Directory(_join(candidate.path, 'data')).exists()) {
    return null;
  }
  if (windows) {
    if (!await File(_join(candidate.path, 'flutter_windows.dll')).exists()) {
      return null;
    }
  } else if (!await Directory(_join(candidate.path, 'lib')).exists()) {
    return null;
  }
  return candidate;
}

// FB Changed (20261221): the old script builders are retired. No update
// script is generated or run now; the new app's Flutter helper handles
// updates. The old code is kept, commented, for history.
/*
/// FB Changed (20261218): the Windows helper script. It waits for the app
/// process to end, backs up the old app folder, copies the new files over it,
/// starts the new app and puts the backup back if the copy fails.
String buildWindowsUpdateScript({
  required String appDir,
  required String newDir,
  required String backupDir,
  required String errorFile,
  required int pid,
  // FB Changed (20261220): the excluded folder name comes from paths.dart, so
  // the layout and the update helper cannot drift apart.
  String dataFolderName = portableDataFolderName,
}) {
  // FB Changed (20261220): the backup excludes the saved userdata folder, and
  // the restore leaves it alone. An update copies only the app files and
  // never overwrites or removes the owner's profile, layouts or secrets.
  // The old backup and restore lines are kept, commented, for history.
  // robocopy "%APP_DIR%" "%BACKUP_DIR%" /MIR /COPY:DAT /R:2 /W:1 /NFL /NDL /NJH /NJS /NP >nul
  // robocopy "%BACKUP_DIR%" "%APP_DIR%" /MIR /COPY:DAT /R:2 /W:1 /NFL /NDL /NJH /NJS /NP >nul
  return '''@echo off
setlocal
set "APP_DIR=${_cmdValue(appDir)}"
set "NEW_DIR=${_cmdValue(newDir)}"
set "BACKUP_DIR=${_cmdValue(backupDir)}"
set "ERROR_FILE=${_cmdValue(errorFile)}"
set "PID=$pid"
:wait
tasklist /FI "PID eq %PID%" 2>nul | find /I "%PID%" >nul
if not errorlevel 1 (
  ping -n 2 127.0.0.1 >nul
  goto wait
)
if exist "%BACKUP_DIR%" rmdir /S /Q "%BACKUP_DIR%"
robocopy "%APP_DIR%" "%BACKUP_DIR%" /MIR /XD "%APP_DIR%\\$dataFolderName" /COPY:DAT /R:2 /W:1 /NFL /NDL /NJH /NJS /NP >nul
if errorlevel 8 goto fail_backup
robocopy "%NEW_DIR%" "%APP_DIR%" /E /COPY:DAT /R:2 /W:1 /NFL /NDL /NJH /NJS /NP >nul
if errorlevel 8 goto fail_restore
start "" "%APP_DIR%\\tempest_dashboard.exe"
exit /b 0
:fail_restore
robocopy "%BACKUP_DIR%" "%APP_DIR%" /MIR /XD "%APP_DIR%\\$dataFolderName" /COPY:DAT /R:2 /W:1 /NFL /NDL /NJH /NJS /NP >nul
> "%ERROR_FILE%" echo The update could not be copied. The old version was kept.
exit /b 1
:fail_backup
> "%ERROR_FILE%" echo The update could not be copied. The old version was kept.
exit /b 1
''';
}
*/

/*
/// FB Changed (20261218): the Linux and Raspberry Pi helper script. It waits
/// for the app process to end, backs up the old app folder, copies the new
/// files over it, starts the new app and puts the backup back if the copy
/// fails.
String buildLinuxUpdateScript({
  required String appDir,
  required String newDir,
  required String backupDir,
  required String errorFile,
  required int pid,
  // FB Changed (20261220): the kept folder name comes from paths.dart, so the
  // layout and the update helper cannot drift apart.
  String dataFolderName = portableDataFolderName,
}) {
  final app = _shQuote(appDir);
  final next = _shQuote(newDir);
  final backup = _shQuote(backupDir);
  final error = _shQuote(errorFile);
  // FB Changed (20261220): the backup leaves out the saved userdata folder,
  // and a failed copy leaves it alone too. An update copies only the app
  // files and keeps the owner's profile, layouts and secrets. The old backup
  // and cleanup lines are kept, commented, for history.
  // if ! cp -a "$APP_DIR"/. "$BACKUP_DIR"/; then
  //   printf '%s\\n' 'The update could not be copied. The old version was kept.' > "$ERROR_FILE"
  //   exit 1
  // fi
  // find "$APP_DIR" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null
  return '''#!/bin/sh
APP_DIR=$app
NEW_DIR=$next
BACKUP_DIR=$backup
ERROR_FILE=$error
PID=$pid
while kill -0 "\$PID" 2>/dev/null; do
  sleep 1
done
rm -rf "\$BACKUP_DIR"
mkdir -p "\$BACKUP_DIR"
backup_ok=1
for item in "\$APP_DIR"/* "\$APP_DIR"/.[!.]* "\$APP_DIR"/..?*; do
  [ -e "\$item" ] || [ -L "\$item" ] || continue
  [ "\$item" = "\$APP_DIR/$dataFolderName" ] && continue
  cp -a "\$item" "\$BACKUP_DIR"/ || backup_ok=0
done
if [ "\$backup_ok" -ne 1 ]; then
  printf '%s\\n' 'The update could not be copied. The old version was kept.' > "\$ERROR_FILE"
  exit 1
fi
if ! cp -a "\$NEW_DIR"/. "\$APP_DIR"/; then
  find "\$APP_DIR" -mindepth 1 -maxdepth 1 ! -name $dataFolderName -exec rm -rf {} + 2>/dev/null
  cp -a "\$BACKUP_DIR"/. "\$APP_DIR"/ 2>/dev/null
  printf '%s\\n' 'The update could not be copied. The old version was kept.' > "\$ERROR_FILE"
  exit 1
fi
chmod +x "\$APP_DIR/tempest_dashboard" 2>/dev/null
cd "\$APP_DIR" || true
nohup "\$APP_DIR/tempest_dashboard" >/dev/null 2>&1 &
exit 0
''';
}
*/
*/

Future<bool> _isWritable(Directory dir) async {
  try {
    if (!await dir.exists()) {
      return false;
    }
    final probe = File(_join(dir.path, '.tempest_update_probe_$pid'));
    await probe.writeAsString('ok', flush: true);
    await probe.delete();
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> _makeExecutable(File file) async {
  if (Platform.isWindows) {
    return;
  }
  final result = await Process.run('chmod', <String>['755', file.path]);
  if (result.exitCode != 0) {
    throw const _UpdateInstallException(
      'The update file could not be prepared.',
    );
  }
}

Future<String?> _readNote(File file) async {
  try {
    if (!await file.exists()) {
      return null;
    }
    final text = (await file.readAsString()).trim();
    return text.isEmpty ? null : text;
  } catch (_) {
    return null;
  }
}

Future<void> _deleteIfExists(File file) async {
  try {
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {
    // A leftover file is cleaned up on the next try.
  }
}

Future<void> _deleteDirIfExists(Directory dir) async {
  try {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  } catch (_) {
    // A leftover folder is cleaned up on the next try.
  }
}

// FB Changed (20261221): retries the waiting folder delete after an update, so
// a helper window that is still closing cannot leave the update files behind.
Future<void> _deleteDirIfExistsWhenReady(Directory dir) async {
  for (var attempt = 0; attempt < 12; attempt++) {
    await _deleteDirIfExists(dir);
    try {
      if (!await dir.exists()) {
        return;
      }
    } catch (_) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
}

// FB Changed (20261229): removes the pending job, error note, start marker and
// waiting folder after the user cancels an update. It keeps the old app files
// and writes no error note, so the next start is clean and the user can try
// again. It uses the shared delete helpers, which handle their errors. This
// function moved here from update_helper_app.dart so all update cleanup lives
// together. This function is new here.
Future<void> cleanupCancelledUpdate(UpdateJob job) async {
  final updatesDir = File(job.errorFile).parent;
  await _deleteIfExists(File(_join(updatesDir.path, 'pending_update.json')));
  await _deleteIfExists(File(job.errorFile));
  await _deleteIfExists(File(updateStartedMarkerPath(updatesDir.path)));
  await _deleteDirIfExists(Directory(job.waitingDir));
}

// FB Changed (20261229): removes the helper folders and marker files left by
// an update. The early no-pending path and the normal finish path both use
// this one cleanup, so the two paths cannot drift apart. This function is new.
Future<void> _cleanupUpdateLeftovers({
  required Directory updatesDir,
  required Directory waitingDir,
  required Directory backupDir,
  required Directory downloadDir,
  required File pendingFile,
  required File errorFile,
  required File startedFile,
  required File readyFile,
  bool deletePending = true,
}) async {
  await _deleteDirIfExistsWhenReady(waitingDir);
  await _deleteDirIfExists(backupDir);
  await _deleteDirIfExistsWhenReady(
    Directory(_join(updatesDir.path, 'installer')),
  );
  await _deleteDirIfExistsWhenReady(
    Directory(_join(updatesDir.path, 'download')),
  );
  if (deletePending) {
    await _deleteIfExists(pendingFile);
  }
  await _deleteIfExists(errorFile);
  await _deleteIfExists(startedFile);
  await _deleteIfExists(readyFile);
  await _deleteDirIfExists(downloadDir);
}

String _join(String a, String b) {
  if (a.endsWith(Platform.pathSeparator)) {
    return '$a$b';
  }
  return '$a${Platform.pathSeparator}$b';
}

// FB Changed (20261225): the last path part, used when the installer copy of
// the app folder is made and the userdata folder is skipped.
String _pathBaseName(String path) {
  final parts = path
      .replaceAll('\\', '/')
      .split('/')
      .where((part) => part.isNotEmpty)
      .toList();
  return parts.isEmpty ? '' : parts.last;
}

String _safeFileName(String name) {
  final base = name.split('/').last.split('\\').last;
  if (base.isEmpty ||
      base == '.' ||
      base == '..' ||
      !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(base)) {
    return 'update.bin';
  }
  return base;
}

List<String>? _safeArchiveSegments(String name) {
  final clean = name.replaceAll('\\', '/');
  if (clean.startsWith('/') || clean.contains(':')) {
    return null;
  }
  final parts = clean.split('/');
  final out = <String>[];
  for (final part in parts) {
    if (part.isEmpty || part == '.') {
      continue;
    }
    if (part == '..') {
      return null;
    }
    out.add(part);
  }
  if (out.isEmpty) {
    return null;
  }
  return out;
}

// FB Changed (20261221): these two helpers belonged to the retired script
// builders. The old lines are kept, commented, for history.
// String _cmdValue(String value) => value.replaceAll('%', '%%');
//
// String _shQuote(String value) => "'${value.replaceAll("'", "'\\''")}'";
