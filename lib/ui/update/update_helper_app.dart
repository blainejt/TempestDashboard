// Tempest Dashboard
// FB Changed (20261221): created this file. It is the Flutter window that runs
// while an update is applied. It replaces the old command and shell script
// helper. The window shows each step, reports an error in plain words with a
// Close button, and closes itself when the new app starts.

import 'dart:async';
// FB Changed (20261229): Try again writes the job file again with jsonEncode.
// This import is new.
import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
// FB Changed (20261225): the installer process now downloads and unpacks the
// new version before it installs it.
import 'package:http/http.dart' as http;
import 'package:window_manager/window_manager.dart';

import '../../core/app_info.dart';
// FB Changed (20261225): the installer process writes its steps to the app log.
import '../../core/log.dart';
import '../../data/update/update_applier.dart';
import '../../data/update/update_installer.dart';

/// FB Changed (20261221): runs one update job and reports each stage. Tests
/// pass their own runner so no real app files or processes are touched.
/// FB Changed (20261225): the runner also reports download progress as a
/// fraction from 0 to 1, so the installer window shows a real progress bar.
/// The old typedef is kept, commented, for history.
// typedef UpdateJobRunner = Future<void> Function(
//   String jobPath,
//   void Function(UpdateApplyStage stage) onStage,
// );
typedef UpdateJobRunner = Future<void> Function(
  String jobPath,
  void Function(UpdateApplyStage stage, {double? fraction}) onStage,
);

/// FB Changed (20261221): starts the app in updater mode for [jobPath]. The
/// window is small, centered and shows the update steps.
Future<void> runUpdateHelper(String jobPath) async {
  WidgetsFlutterBinding.ensureInitialized();
  // FB Changed (20261225): write the installer steps to the app log, so a
  // problem in the installer window can be read from the logs folder later.
  _attachHelperLog(jobPath);
  await _prepareHelperWindow();
  runApp(UpdateHelperApp(jobPath: jobPath));
  // FB Changed (20261225): show and focus the installer window again after the
  // first frame, so it stays in front when the dashboard window closes.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_showHelperWindow());
  });
}

// FB Changed (20261225): attaches the app log in the userdata logs folder for
// the installer process. The job file sits in userdata/updates, so the logs
// folder is next to the updates folder. A path or file error is ignored, so
// the installer still runs.
void _attachHelperLog(String jobPath) {
  try {
    final updatesDir = File(jobPath).parent;
    final userdataDir = updatesDir.parent;
    // FB Changed (20261225): create the logs folder first, so a fresh app
    // folder still gets the installer step lines. The old direct attach call
    // is kept, commented, for history.
    // AppLog.instance.attach(
    //   Directory('${userdataDir.path}${Platform.pathSeparator}logs'),
    // );
    final logsDir =
        Directory('${userdataDir.path}${Platform.pathSeparator}logs');
    if (!logsDir.existsSync()) {
      logsDir.createSync(recursive: true);
    }
    AppLog.instance.attach(logsDir);
  } catch (_) {
    // The installer runs without a log when the log cannot be attached.
  }
}

// FB Changed (20261225): brings the installer window to the front after the
// first frame. Errors are ignored; the update still runs in the window.
Future<void> _showHelperWindow() async {
  if (!Platform.isWindows && !Platform.isLinux) {
    return;
  }
  try {
    await windowManager.show();
    await windowManager.focus();
  } catch (_) {
    // The update still runs in the default window.
  }
}

// FB Changed (20261225): the ready marker writer moved to update_installer.dart,
// next to the marker path and the wait, so the marker protocol lives in one
// file. The old function is kept, commented, for history.
// Future<void> markInstallerReady(String jobPath) async {
//   try {
//     final jobFile = File(jobPath);
//     if (!await jobFile.exists()) {
//       return;
//     }
//     final marker = File(installerReadyMarkerPath(jobFile.parent.path));
//     await marker.writeAsString('ready', flush: true);
//   } catch (_) {
//     // The dashboard closes after its short wait even when the marker is
//     // missing.
//   }
// }

Future<void> _prepareHelperWindow() async {
  if (!Platform.isWindows && !Platform.isLinux) {
    return;
  }
  try {
    await windowManager.ensureInitialized();
    final options = WindowOptions(
      // FB Changed (20261225): a little more room and a clear installer title,
      // so the owner sees that a separate installer program does the work. The
      // old size and title are kept, commented, for history.
      // size: const Size(520, 310),
      // minimumSize: const Size(460, 270),
      // title: '$appName Updater',
      size: const Size(540, 340),
      minimumSize: const Size(480, 300),
      center: true,
      title: '$appName Installer',
      backgroundColor: const Color(0xFF050B12),
      fullScreen: false,
    );
    await windowManager.waitUntilReadyToShow(options);
    await windowManager.show();
    await windowManager.focus();
  } catch (_) {
    // The update still runs in the default window if the window setup fails.
  }
}

// FB Changed (20261225): the installer process now sits before the applier. It
// reads the job, downloads and checks the release file, unpacks it and then
// runs the file swap. Any failure writes the error note for the next start and
// shows the same message in the installer window. The old runner is kept,
// commented, for history.
/*
Future<void> _defaultRunJob(
  String jobPath,
  void Function(UpdateApplyStage stage) onStage,
) async {
  final job = await UpdateJob.read(jobPath);
  if (job == null) {
    throw const UpdateApplyException(
      'The update details could not be read. The old version is still in use.',
    );
  }
  await UpdateApplier(job: job, onStage: onStage).run();
}
*/
Future<void> _defaultRunJob(
  String jobPath,
  void Function(UpdateApplyStage stage, {double? fraction}) onStage, {
  // FB Changed (20261229): the default runner gets the cancel token, so the
  // installer Cancel button stops the download. This line is new.
  UpdateInstallCancelToken? cancel,
  // FB Changed (20261229): the installer remembers the job, so Try again can
  // write the job file again after a cancel. This line is new.
  void Function(UpdateJob job)? onJob,
}) async {
  final cancelToken = cancel ?? UpdateInstallCancelToken();
  UpdateJob? job;
  try {
    job = await UpdateJob.read(jobPath);
    if (job == null) {
      throw const UpdateApplyException(
        'The update details could not be read. The old version is still in use.',
      );
    }
    // FB Changed (20261229): hand the job to the installer before any cleanup,
    // so Try again can write the job file again. These lines are new.
    onJob?.call(job);
    var readyJob = job;
    // FB Changed (20261225): use the job flag for a job that carries the
    // download details. The old check is kept, commented, for history.
    // if (job.downloadUrl.isNotEmpty) {
    if (job.hasDownload) {
      // FB Changed (20261229): pass the cancel token to the downloader. The old
      // call is kept, commented, for history.
      // readyJob = await _downloadAndUnpackForJob(job, onStage);
      readyJob = await _downloadAndUnpackForJob(job, onStage, cancelToken);
    }
    // FB Changed (20261229): a cancel after the unpack stops before the app
    // files change. These lines are new.
    if (cancelToken.isCancelled) {
      throw const UpdateInstallCancelled();
    }
    // FB Changed (20261229): report the waiting step before the files can
    // change, so the Cancel button is hidden before the applier starts. These
    // lines are new.
    onStage(UpdateApplyStage.waiting);
    await UpdateApplier(
      job: readyJob,
      onStage: (stage) => onStage(stage),
    ).run();
  // FB Changed (20261229): a cancel keeps the old version and removes the
  // waiting job, so the next start is clean and the user can try again. These
  // lines are new.
  } on UpdateInstallCancelled {
    if (job != null) {
      // FB Changed (20261229): the cleanup now lives in update_installer.dart
      // with the other update cleanup code. The old line is kept, commented,
      // for history.
      // await _cleanupCancelledUpdate(job);
      await cleanupCancelledUpdate(job);
    }
    rethrow;
  } on UpdateApplyException catch (error) {
    if (job != null) {
      await writeUpdateErrorNote(job.errorFile, error.message);
    }
    rethrow;
  } catch (_) {
    const message =
        'The update could not be finished. The old version is still in use.';
    if (job != null) {
      await writeUpdateErrorNote(job.errorFile, message);
    }
    throw const UpdateApplyException(message);
  }
}

// FB Changed (20261225): downloads, checks, unpacks and prepares the new app in
// the installer process. Progress goes to the installer window. The returned
// job points at the unpacked app folder for the applier.
Future<UpdateJob> _downloadAndUnpackForJob(
  UpdateJob job,
  void Function(UpdateApplyStage stage, {double? fraction}) onStage,
  // FB Changed (20261229): the downloader uses the installer cancel token.
  // This line is new.
  UpdateInstallCancelToken cancel,
) async {
  final updatesDir = File(job.errorFile).parent.path;
  final downloadDir = Directory(_joinPath(updatesDir, 'download'));
  final waitingDir = Directory(job.waitingDir);
  final windows = job.platformKey == 'windows-x64';
  var lastPercent = -2;
  File? archive;
  try {
    onStage(UpdateApplyStage.downloading);
    archive = await downloadUpdateFile(
      downloadUrl: job.downloadUrl,
      sha256Hex: job.sha256,
      expectedSize: job.assetSize,
      assetName: job.assetName,
      currentVersion: appVersion,
      downloadDir: downloadDir,
      // FB Changed (20261229): use the token from the Cancel button. The old
      // line is kept, commented, for history.
      // cancel: UpdateInstallCancelToken(),
      cancel: cancel,
      onProgress: (progress) {
        switch (progress.stage) {
          case UpdateInstallStage.downloading:
            final fraction = progress.fraction;
            final percent =
                fraction == null ? -1 : (fraction * 100).floor();
            if (percent != lastPercent) {
              lastPercent = percent;
              onStage(UpdateApplyStage.downloading, fraction: fraction);
            }
            break;
          case UpdateInstallStage.checking:
            onStage(UpdateApplyStage.checking);
            break;
          case UpdateInstallStage.unpacking:
          case UpdateInstallStage.starting:
          case UpdateInstallStage.installing:
            break;
        }
      },
    );
    // FB Changed (20261229): a cancel during the security check stops before
    // unpacking. These lines are new.
    if (cancel.isCancelled) {
      throw const UpdateInstallCancelled();
    }
    onStage(UpdateApplyStage.unpacking);
    try {
      if (await waitingDir.exists()) {
        await waitingDir.delete(recursive: true);
      }
      await waitingDir.create(recursive: true);
    } on FileSystemException {
      throw const UpdateApplyException(
        'The update could not be unpacked. The old version is still in use.',
      );
    }
    try {
      await extractUpdateArchive(archive, waitingDir, job.platformKey);
    } on UpdateInstallException catch (error) {
      throw UpdateApplyException(error.message);
    } catch (_) {
      throw const UpdateApplyException(
        'The update could not be unpacked. The old version is still in use.',
      );
    }
    final root = await findUpdateRoot(waitingDir, job.platformKey);
    if (root == null) {
      throw const UpdateApplyException(
        'The update file does not contain the app. The old version is still '
        'in use.',
      );
    }
    if (!windows) {
      try {
        final exe = File(_joinPath(root.path, 'tempest_dashboard'));
        final result = await Process.run('chmod', <String>['755', exe.path]);
        if (result.exitCode != 0) {
          throw const UpdateApplyException(
            'The update could not be prepared. The old version is still in '
            'use.',
          );
        }
      } catch (error) {
        if (error is UpdateApplyException) {
          rethrow;
        }
        throw const UpdateApplyException(
          'The update could not be prepared. The old version is still in use.',
        );
      }
    }
    // FB Changed (20261229): a cancel during unpack stops before the app is
    // handed to the applier. These lines are new.
    if (cancel.isCancelled) {
      throw const UpdateInstallCancelled();
    }
    return job.withWaitingDir(root.path);
  // FB Changed (20261229): a user cancel is not an install error. It goes up
  // so the installer window can show the cancelled state. This catch is new.
  } on UpdateInstallCancelled {
    rethrow;
  } on UpdateInstallException catch (error) {
    throw UpdateApplyException(error.message);
  } on UpdateApplyException {
    rethrow;
  } on TimeoutException {
    throw const UpdateApplyException(
      'The download took too long. The old version is still in use.',
    );
  } on HandshakeException {
    throw const UpdateApplyException(
      'Could not make a secure connection to GitHub. The old version is still '
      'in use.',
    );
  } on SocketException {
    throw const UpdateApplyException(
      'No internet connection. The old version is still in use.',
    );
  } on http.ClientException {
    throw const UpdateApplyException(
      'No internet connection. The old version is still in use.',
    );
  } on FileSystemException {
    throw const UpdateApplyException(
      'The update file could not be saved. The old version is still in use.',
    );
  } catch (_) {
    throw const UpdateApplyException(
      'The update could not be installed. The old version is still in use.',
    );
  } finally {
    try {
      if (archive != null && await archive.exists()) {
        await archive.delete();
      }
      if (await downloadDir.exists()) {
        await downloadDir.delete(recursive: true);
      }
    } catch (_) {
      // The next app start removes the updates download folder too.
    }
  }
}

// FB Changed (20261229): cancelled update cleanup moved to
// cleanupCancelledUpdate in update_installer.dart, next to the other cleanup
// code. The old function is kept, commented, for history.
/*
Future<void> _cleanupCancelledUpdate(UpdateJob job) async {
  try {
    final updatesDir = File(job.errorFile).parent;
    final pending = File(_joinPath(updatesDir.path, 'pending_update.json'));
    if (await pending.exists()) {
      await pending.delete();
    }
    final errorFile = File(job.errorFile);
    if (await errorFile.exists()) {
      await errorFile.delete();
    }
    final started = File(updateStartedMarkerPath(updatesDir.path));
    if (await started.exists()) {
      await started.delete();
    }
  } catch (_) {
    // The next dashboard start removes the remaining update files.
  }
  try {
    final waitingDir = Directory(job.waitingDir);
    if (await waitingDir.exists()) {
      await waitingDir.delete(recursive: true);
    }
  } catch (_) {
    // The next dashboard start removes the waiting folder too.
  }
}
*/

String _joinPath(String a, String b) {
  if (a.endsWith(Platform.pathSeparator)) {
    return '$a$b';
  }
  return '$a${Platform.pathSeparator}$b';
}

/// FB Changed (20261221): the small updater app shown while the files are
/// copied and the new app starts.
class UpdateHelperApp extends StatelessWidget {
  const UpdateHelperApp({
    super.key,
    required this.jobPath,
    this.runJob,
    this.closeApp,
    // FB Changed (20261224): use the shared update timing constants, so the
    // cleanup wait and the helper window cannot drift apart. The old lines are
    // kept, commented, for history.
    // this.finishDelay = const Duration(milliseconds: 250),
    this.finishDelay = updateHelperFinishDelay,
    // FB Changed (20261224): the window now stays on screen for a short time
    // before it closes, so a fast update on Windows cannot close it before the
    // owner sees it.
    // this.minimumVisibleDuration = const Duration(seconds: 3),
    this.minimumVisibleDuration = updateHelperMinimumVisible,
    // FB Changed (20261229): tests can pass their own cancel token to check the
    // Cancel button. This line is new.
    this.cancelToken,
    // FB Changed (20261229): tests can pass their own reopen step to check the
    // restart after a failure or cancel. This line is new.
    this.reopenApp,
    // FB Changed (20261229): tests can pass a fake process launcher for the old
    // dashboard restart. This line is new.
    this.launchApp,
    // FB Changed (20261229): tests can pass a fake process check for the old
    // dashboard restart. This line is new.
    this.processAlive,
  });

  final String jobPath;
  final UpdateJobRunner? runJob;
  final void Function()? closeApp;
  final Duration finishDelay;
  // FB Changed (20261229): the token that the installer Cancel button sets.
  // This field is new.
  final UpdateInstallCancelToken? cancelToken;
  // FB Changed (20261229): tests can pass their own reopen step. This field is
  // new.
  final Future<bool> Function()? reopenApp;
  // FB Changed (20261229): tests can pass a fake process launcher. This field
  // is new.
  final Future<int?> Function(String executablePath, String appDir)? launchApp;
  // FB Changed (20261229): tests can pass a fake process check. This field is
  // new.
  final ProcessAliveCheck? processAlive;
  // FB Changed (20261224): the shortest time the updater window stays on
  // screen before it closes after a successful update.
  final Duration minimumVisibleDuration;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      // FB Changed (20261225): the window caption says Installer now. The old
      // title is kept, commented, for history.
      // title: '$appName Updater',
      title: '$appName Installer',
      theme: ThemeData.dark(useMaterial3: true),
      home: UpdateHelperScreen(
        jobPath: jobPath,
        runJob: runJob,
        closeApp: closeApp,
        finishDelay: finishDelay,
        // FB Changed (20261224): pass the shortest visible time to the screen.
        minimumVisibleDuration: minimumVisibleDuration,
        // FB Changed (20261229): pass the cancel token to the screen.
        cancelToken: cancelToken,
        // FB Changed (20261229): pass the reopen step to the screen.
        reopenApp: reopenApp,
        // FB Changed (20261229): pass the fake launcher to the screen.
        launchApp: launchApp,
        // FB Changed (20261229): pass the fake process check to the screen.
        processAlive: processAlive,
      ),
    );
  }
}

/// FB Changed (20261221): shows the current update step, a progress bar and an
/// error panel with a Close button when something goes wrong.
class UpdateHelperScreen extends StatefulWidget {
  const UpdateHelperScreen({
    super.key,
    required this.jobPath,
    this.runJob,
    this.closeApp,
    // FB Changed (20261224): use the shared update timing constants. The old
    // default lines are kept, commented, for history.
    // this.finishDelay = const Duration(milliseconds: 250),
    this.finishDelay = updateHelperFinishDelay,
    // FB Changed (20261224): the screen gets the shortest visible time too.
    // this.minimumVisibleDuration = const Duration(seconds: 3),
    this.minimumVisibleDuration = updateHelperMinimumVisible,
    // FB Changed (20261229): tests can pass their own cancel token to check the
    // Cancel button. This line is new.
    this.cancelToken,
    // FB Changed (20261229): tests can pass their own reopen step to check the
    // restart after a failure or cancel. This line is new.
    this.reopenApp,
    // FB Changed (20261229): tests can pass a fake process launcher for the old
    // dashboard restart. This line is new.
    this.launchApp,
    // FB Changed (20261229): tests can pass a fake process check for the old
    // dashboard restart. This line is new.
    this.processAlive,
  });

  final String jobPath;
  final UpdateJobRunner? runJob;
  final void Function()? closeApp;
  final Duration finishDelay;
  // FB Changed (20261229): the token that the installer Cancel button sets.
  // This field is new.
  final UpdateInstallCancelToken? cancelToken;
  // FB Changed (20261229): tests can pass their own reopen step. This field is
  // new.
  final Future<bool> Function()? reopenApp;
  // FB Changed (20261229): tests can pass a fake process launcher. This field
  // is new.
  final Future<int?> Function(String executablePath, String appDir)? launchApp;
  // FB Changed (20261229): tests can pass a fake process check. This field is
  // new.
  final ProcessAliveCheck? processAlive;
  // FB Changed (20261224): the shortest time the updater window stays on
  // screen before it closes after a successful update.
  final Duration minimumVisibleDuration;

  @override
  State<UpdateHelperScreen> createState() => _UpdateHelperScreenState();
}

// FB Changed (20261229): listen for the window close button, so it cancels a
// running download too. The old line is kept, commented, for history.
// class _UpdateHelperScreenState extends State<UpdateHelperScreen> {
class _UpdateHelperScreenState extends State<UpdateHelperScreen>
    with WindowListener {
  UpdateApplyStage? _stage;
  // FB Changed (20261225): the last step written to the app log, so the first
  // download step is logged even though the window shows it at once.
  UpdateApplyStage? _lastLoggedStage;
  String? _error;
  bool _running = false;
  // FB Changed (20261229): the cancel token for this run, the Cancel button
  // state and the cancelled panel state. These lines are new.
  late UpdateInstallCancelToken _cancelToken;
  bool _cancelRequested = false;
  bool _cancelled = false;
  // FB Changed (20261229): the last read job, so Try again can write its file
  // again after a cancel cleanup. This line is new.
  UpdateJob? _retryJob;
  // FB Changed (20261229): true while the old app is starting again, so two
  // close actions cannot start it twice. This line is new.
  bool _recovering = false;
  // FB Changed (20261229): true after Close could not start the old dashboard,
  // so the window shows a clear message with Try again and Exit. This line is
  // new.
  bool _recoveryFailed = false;
  // FB Changed (20261225): the download progress from 0 to 1, or null when the
  // step has no measurable progress.
  double? _fraction;
  // FB Changed (20261224): completes after the shortest time the updater
  // window must stay visible. The timer is cancelled if the window shows an
  // error or closes, so no timer is left behind.
  final Completer<void> _minimumVisible = Completer<void>();
  Timer? _minimumTimer;

  @override
  void initState() {
    super.initState();
    // FB Changed (20261229): use the test token when one is given. This line
    // is new.
    _cancelToken = widget.cancelToken ?? UpdateInstallCancelToken();
    // FB Changed (20261229): listen for the window close button, so it cancels
    // a running download. This line is new.
    _listenForWindowClose();
    // FB Changed (20261224): start the minimum visible timer as soon as the
    // screen is created, so this time covers the whole update.
    _minimumTimer = Timer(widget.minimumVisibleDuration, _stopMinimumWait);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // FB Changed (20261225): write the ready marker after the first frame and
      // then start the update job. The old lines are kept, commented, for
      // history.
      // unawaited(_run());
      // unawaited(_markReadyThenRun());
      _markReadyThenRun();
    });
  }

  // FB Changed (20261225): tells the dashboard that the installer window is on
  // screen and starts the update job at the same time, so a slow disk cannot
  // hold up the download. The old awaited orders are kept, commented, for
  // history.
  // Future<void> _markReadyThenRun() async {
  //   await markInstallerReady(widget.jobPath);
  //   await _run();
  // }
  // Future<void> _markReadyThenRun() async {
  //   final ready = markInstallerReady(widget.jobPath);
  //   await _run();
  //   await ready;
  // }
  void _markReadyThenRun() {
    unawaited(markInstallerReady(widget.jobPath));
    unawaited(_run());
  }

  @override
  void dispose() {
    // FB Changed (20261224): a closed window does not leave a timer behind.
    _stopMinimumWait();
    // FB Changed (20261229): a closed window stops a running download. These
    // lines are new.
    if (_running) {
      _cancelToken.cancel();
    }
    // FB Changed (20261229): stop listening for the window close button. These
    // lines are new.
    try {
      windowManager.removeListener(this);
    } catch (_) {
      // The window is already gone when the listener is not registered.
    }
    super.dispose();
  }

  // FB Changed (20261229): asks the window manager to report the window close
  // button, so it can cancel a download. Errors keep the Cancel button working.
  // This method is new.
  void _listenForWindowClose() {
    if (!Platform.isWindows && !Platform.isLinux) {
      return;
    }
    try {
      windowManager.addListener(this);
      unawaited(
        windowManager.setPreventClose(true).catchError((Object _) {}),
      );
    } catch (_) {
      // The Cancel button still stops the download.
    }
  }

  // FB Changed (20261229): closing the installer window with X cancels a
  // running download, like the Cancel button. Once the update cannot be
  // canceled, the window stays open until the update ends. This method is new.
  @override
  Future<void> onWindowClose() async {
    if (_running) {
      if (_canCancel) {
        if (!_cancelRequested) {
          _requestCancel();
        }
      }
      return;
    }
    // FB Changed (20261229): ignore X while the old app is starting again, so
    // the window cannot close in the middle of a start try. These lines are
    // new.
    if (_recovering) {
      return;
    }
    // FB Changed (20261229): after a cancel or error, start the old dashboard
    // again before the installer exits. The old lines are kept, commented, for
    // history.
    // try {
    //   await windowManager.setPreventClose(false);
    //   await windowManager.close();
    // } catch (_) {
    //   _close();
    // }
    // FB Changed (20261229): on the recovery panel, X exits like the Exit
    // button instead of trying to start the app again. The old condition is
    // kept, commented, for history.
    // if (_cancelled || _error != null) {
    // FB Changed (20261229): the shared recovery method now handles this close
    // path. The old lines are kept, commented, for history.
    // if (!_recoveryFailed && (_cancelled || _error != null)) {
    //   await _closeAfterRecovery();
    //   return;
    // }
    if (!_recoveryFailed && (_cancelled || _error != null)) {
      await _tryReopenOldApp();
      return;
    }
    try {
      await windowManager.setPreventClose(false);
      await windowManager.close();
    } catch (_) {
      _close();
    }
  }

  // FB Changed (20261224): ends the minimum visible wait and cancels its
  // timer. This runs on an error, on dispose and when the timer is done.
  void _stopMinimumWait() {
    _minimumTimer?.cancel();
    _minimumTimer = null;
    if (!_minimumVisible.isCompleted) {
      _minimumVisible.complete();
    }
  }

  Future<void> _run() async {
    if (_running) {
      return;
    }
    setState(() {
      _running = true;
      _error = null;
      // FB Changed (20261229): a new run starts with a fresh Cancel button and
      // no cancelled flag. These lines are new.
      _cancelRequested = false;
      _cancelled = false;
      // FB Changed (20261229): a new update try clears an old recovery message.
      // This line is new.
      _recoveryFailed = false;
      // FB Changed (20261225): the installer starts with the download step.
      // The old waiting stage line is kept, commented, for history.
      // _stage = UpdateApplyStage.waiting;
      _stage = UpdateApplyStage.downloading;
      // FB Changed (20261225): a new run logs its first step again.
      _lastLoggedStage = null;
      _fraction = null;
    });
    try {
      // FB Changed (20261229): the default runner gets the cancel token, so the
      // Cancel button stops the download. The old direct call is kept,
      // commented, for history.
      // final runner = widget.runJob ?? _defaultRunJob;
      // await runner(widget.jobPath, (stage, {double? fraction}) {
      //   if (!mounted) {
      //     return;
      //   }
      //   // FB Changed (20261225): record each new installer step in the app log.
      //   // The progress updates of one step do not add more log lines. The old
      //   // check against the shown stage is kept, commented, for history.
      //   // if (stage != _stage) {
      //   //   AppLog.instance.info('Installer step: ${stage.name}');
      //   // }
      //   if (stage != _lastLoggedStage) {
      //     _lastLoggedStage = stage;
      //     AppLog.instance.info('Installer step: ${stage.name}');
      //   }
      //   setState(() {
      //     _stage = stage;
      //     _fraction = fraction;
      //   });
      // });
      void handleStage(UpdateApplyStage stage, {double? fraction}) {
        if (!mounted) {
          return;
        }
        // FB Changed (20261225): record each new installer step in the app log.
        // The progress updates of one step do not add more log lines. The old
        // check against the shown stage is kept, commented, for history.
        // if (stage != _stage) {
        //   AppLog.instance.info('Installer step: ${stage.name}');
        // }
        if (stage != _lastLoggedStage) {
          _lastLoggedStage = stage;
          AppLog.instance.info('Installer step: ${stage.name}');
        }
        setState(() {
          _stage = stage;
          _fraction = fraction;
        });
      }

      final runner = widget.runJob;
      if (runner != null) {
        await runner(widget.jobPath, handleStage);
      } else {
        // FB Changed (20261229): on Try again, write the remembered job file
        // again before the default runner reads it. The old call is kept,
        // commented, for history.
        // await _defaultRunJob(widget.jobPath, handleStage, cancel: _cancelToken);
        await _restoreRetryJob();
        await _defaultRunJob(
          widget.jobPath,
          handleStage,
          cancel: _cancelToken,
          onJob: (job) => _retryJob = job,
        );
      }
      if (!mounted) {
        return;
      }
      // FB Changed (20261225): write the final step when the runner did not
      // report it, so the log always ends with the done step. The old lines
      // are kept, commented, for history.
      // setState(() {
      //   _running = false;
      //   _stage = UpdateApplyStage.done;
      // });
      if (_lastLoggedStage != UpdateApplyStage.done) {
        _lastLoggedStage = UpdateApplyStage.done;
        AppLog.instance.info(
          'Installer step: ${UpdateApplyStage.done.name}',
        );
      }
      setState(() {
        _running = false;
        _stage = UpdateApplyStage.done;
      });
      // FB Changed (20261224): hold the window open for the minimum time, so a
      // fast update on Windows still shows the updater window to the owner.
      await _minimumVisible.future;
      if (!mounted) {
        return;
      }
      await Future<void>.delayed(widget.finishDelay);
      if (!mounted) {
        return;
      }
      _close();
    // FB Changed (20261229): a user cancel shows the cancelled panel with a
    // Close button and no error text. These lines are new.
    } on UpdateInstallCancelled {
      if (!mounted) {
        return;
      }
      _stopMinimumWait();
      setState(() {
        _running = false;
        _error = null;
        _cancelled = true;
        _cancelRequested = false;
      });
    } on UpdateApplyException catch (error) {
      if (!mounted) {
        return;
      }
      // FB Changed (20261224): the error window stays open, so the minimum
      // visible wait is not needed and its timer is stopped.
      _stopMinimumWait();
      setState(() {
        _running = false;
        _error = error.message;
      });
      // FB Changed (20261229): start the old dashboard again and close the
      // installer, so a failed update does not leave the user with no app.
      // This call is new.
      // FB Changed (20261229): use the shared recovery method and keep the
      // error panel when the old app cannot start. The old line is kept,
      // commented, for history.
      // unawaited(_reopenAfterFailure());
      unawaited(_tryReopenOldApp(showRecoveryOnFailure: false));
    } catch (_) {
      if (!mounted) {
        return;
      }
      // FB Changed (20261224): the error window stays open, so the minimum
      // visible wait is not needed and its timer is stopped.
      _stopMinimumWait();
      setState(() {
        _running = false;
        _error =
            'The update could not be finished. The old version is still in use.';
      });
      // FB Changed (20261229): start the old dashboard again and close the
      // installer, so a failed update does not leave the user with no app.
      // This call is new.
      // FB Changed (20261229): use the shared recovery method and keep the
      // error panel when the old app cannot start. The old line is kept,
      // commented, for history.
      // unawaited(_reopenAfterFailure());
      unawaited(_tryReopenOldApp(showRecoveryOnFailure: false));
    }
  }

  // FB Changed (20261229): the old reopen helper is folded into
  // _tryReopenOldApp, so the recovery state and the old app launch live in one
  // method. The old method is kept, commented, for history.
  /*
  Future<bool> _reopenOldApp() async {
    final custom = widget.reopenApp;
    if (custom != null) {
      try {
        return await custom();
      } catch (_) {
        return false;
      }
    }
    return relaunchOldAppFromJobPath(
      widget.jobPath,
      launch: widget.launchApp,
      processAlive: widget.processAlive,
    );
  }
  */

  // FB Changed (20261229): the two old recovery methods are replaced by
  // _tryReopenOldApp, so the reopen state and close logic live in one place.
  // The old methods are kept, commented, for history.
  /*
  Future<void> _reopenAfterFailure() async {
    if (_recovering) {
      return;
    }
    setState(() {
      _recovering = true;
      _recoveryFailed = false;
    });
    final opened = await _reopenOldApp();
    if (mounted) {
      setState(() {
        _recovering = false;
      });
    }
    if (!mounted) {
      return;
    }
    if (!opened) {
      AppLog.instance.warn('Installer could not reopen $appName.');
      return;
    }
    AppLog.instance.info('Installer reopened $appName.');
    _close();
  }

  Future<void> _closeAfterRecovery() async {
    if (_recovering) {
      return;
    }
    setState(() {
      _recovering = true;
    });
    final opened = await _reopenOldApp();
    if (!mounted) {
      return;
    }
    if (opened) {
      setState(() {
        _recovering = false;
        _recoveryFailed = false;
      });
      AppLog.instance.info('Installer reopened $appName.');
      _close();
      return;
    }
    setState(() {
      _recovering = false;
      _recoveryFailed = true;
    });
    AppLog.instance.warn('Installer could not reopen $appName.');
  }
  */

  // FB Changed (20261229): tries to start the old dashboard again. One method
  // handles the automatic try after a failure, Close, window X, and Try again
  // on the recovery panel. When [showRecoveryOnFailure] is true and the old app
  // cannot start, the recovery panel stays with Try again and Exit. This method
  // is new.
  Future<void> _tryReopenOldApp({bool showRecoveryOnFailure = true}) async {
    if (_recovering) {
      return;
    }
    setState(() {
      _recovering = true;
    });
    // FB Changed (20261229): launch the old app directly in this method, with
    // the test hook first and the shared job path restart second. The old call
    // is kept, commented, for history.
    // final opened = await _reopenOldApp();
    var opened = false;
    final custom = widget.reopenApp;
    if (custom != null) {
      try {
        opened = await custom();
      } catch (_) {
        opened = false;
      }
    } else {
      opened = await relaunchOldAppFromJobPath(
        widget.jobPath,
        launch: widget.launchApp,
        processAlive: widget.processAlive,
      );
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _recovering = false;
      if (opened) {
        _recoveryFailed = false;
      } else if (showRecoveryOnFailure) {
        _recoveryFailed = true;
      }
    });
    if (opened) {
      AppLog.instance.info('Installer reopened $appName.');
      _close();
      return;
    }
    AppLog.instance.warn('Installer could not reopen $appName.');
  }

  // FB Changed (20261229): closes the installer after the user chooses Exit on
  // the recovery panel, even though the old app did not start. This method is
  // new.
  void _exitAfterRecoveryFailure() {
    AppLog.instance.info(
      'Installer exit chosen after $appName did not start.',
    );
    _close();
  }

  // FB Changed (20261229): stops a running download as soon as the user taps
  // Cancel. The token stops the network read at once. This method is new.
  void _requestCancel() {
    // FB Changed (20261229): ignore a stale tap after the install stages start.
    // The old line is kept, commented, for history.
    // if (_cancelRequested || _cancelToken.isCancelled) {
    if (_cancelRequested || _cancelToken.isCancelled || !_canCancel) {
      return;
    }
    _cancelToken.cancel();
    AppLog.instance.info('Installer cancel requested.');
    if (mounted) {
      setState(() {
        _cancelRequested = true;
      });
    }
  }

  // FB Changed (20261229): true while a cancel is safe: before the new files
  // are copied over the old app. This getter is new.
  bool get _canCancel {
    switch (_stage) {
      case null:
      case UpdateApplyStage.downloading:
      case UpdateApplyStage.checking:
      case UpdateApplyStage.unpacking:
        return true;
      case UpdateApplyStage.waiting:
      case UpdateApplyStage.backingUp:
      case UpdateApplyStage.copying:
      case UpdateApplyStage.starting:
      case UpdateApplyStage.done:
        return false;
    }
  }

  // FB Changed (20261229): writes the remembered job file again for Try again
  // after the cancel cleanup removed it. This method is new.
  Future<void> _restoreRetryJob() async {
    final job = _retryJob;
    if (job == null) {
      return;
    }
    final file = File(widget.jobPath);
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
        'schema': 'tempest.update_pending/2',
        ...job.toJson(),
        'startedUtc': DateTime.now().toUtc().toIso8601String(),
      }),
      flush: true,
    );
  }

  // FB Changed (20261229): starts the download again after a cancel without
  // closing the installer window. A fresh token lets the new try cancel again.
  // This method is new.
  void _retryDownload() {
    // FB Changed (20261229): ignore a new download while the old app is starting
    // again. The old line is kept, commented, for history.
    // if (_running) {
    if (_running || _recovering) {
      return;
    }
    _cancelToken = UpdateInstallCancelToken();
    unawaited(_run());
  }

  void _close() {
    final closer = widget.closeApp;
    if (closer != null) {
      closer();
      return;
    }
    try {
      exit(0);
    } catch (_) {
      // The window closes on its own if the app exit call fails.
    }
  }

  String _stageLabel(UpdateApplyStage? stage) {
    switch (stage) {
      case null:
        return 'Preparing the installer…';
      // FB Changed (20261225): the installer window shows the download, check
      // and unpack steps, and says Installing for the copy step. The old
      // preparing and copy labels are kept, commented, for history.
      // case null:
      //   return 'Preparing the update…';
      case UpdateApplyStage.downloading:
        final fraction = _fraction;
        if (fraction == null) {
          return 'Downloading the new version…';
        }
        return 'Downloading the new version… ${(fraction * 100).round()}%';
      case UpdateApplyStage.checking:
        // FB Changed (20261225): the window names the SHA-256 check now, so the
        // owner knows what the installer checks. The old line is kept,
        // commented, for history.
        // return 'Checking the update file…';
        return 'Checking the SHA-256 value…';
      case UpdateApplyStage.unpacking:
        return 'Unpacking the new version…';
      case UpdateApplyStage.waiting:
        return 'Waiting for Tempest Dashboard to close…';
      case UpdateApplyStage.backingUp:
        return 'Backing up the current version…';
      case UpdateApplyStage.copying:
        // return 'Copying the new version…';
        return 'Installing the new version…';
      case UpdateApplyStage.starting:
        return 'Starting Tempest Dashboard…';
      case UpdateApplyStage.done:
        return 'Update complete. Starting Tempest Dashboard…';
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    // FB Changed (20261229): the cancelled panel uses the warning icon too.
    // This line is new.
    final cancelled = _cancelled;
    // FB Changed (20261229): true when Close could not start the old app, so
    // the recovery panel is shown. This line is new.
    final recoveryFailed = _recoveryFailed;
    return Scaffold(
      backgroundColor: const Color(0xFF050B12),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  // FB Changed (20261229): show the warning icon for a cancelled
                  // update too. The old check is kept, commented, for history.
                  // error == null
                  //     ? Icons.system_update_alt_rounded
                  //     : Icons.warning_amber_rounded,
                  error == null && !cancelled
                      ? Icons.system_update_alt_rounded
                      : Icons.warning_amber_rounded,
                  color: const Color(0xFFFFB347),
                  size: 44,
                ),
                const SizedBox(height: 14),
                // FB Changed (20261225): the window says Installing, and a
                // short line tells the owner what the installer does. The old
                // title is kept, commented, for history.
                // 'Updating $appName',
                Text(
                  // FB Changed (20261229): the recovery panel names the start
                  // problem in the title too. The old line is kept, commented,
                  // for history.
                  // 'Installing $appName',
                  recoveryFailed
                      ? '$appName did not start'
                      : 'Installing $appName',
                  key: const Key('update-helper-title'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFE6F1FF),
                    fontSize: 21,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                // FB Changed (20261229): the recovery panel does not say it is
                // installing. The old widget is kept, commented, for history.
                // const Text(
                //   'The installer downloads, checks and copies the new version.',
                //   textAlign: TextAlign.center,
                //   style: TextStyle(
                //     color: Color(0xFF8AA4BD),
                //     fontSize: 11.5,
                //   ),
                // ),
                Text(
                  recoveryFailed
                      ? 'The old version could not open.'
                      : 'The installer downloads, checks and copies the new '
                          'version.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF8AA4BD),
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 12),
                // FB Changed (20261229): show the recovery panel first when
                // the old app did not start. The old line is kept, commented,
                // for history.
                // if (error != null) ...<Widget>[
                if (recoveryFailed) ...<Widget>[
                  const Text(
                    'Tempest Dashboard could not start again. Try again to open '
                    'the app, or choose Exit to close the installer.',
                    key: Key('update-helper-recovery-error'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFFFB347),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      OutlinedButton(
                        key: const Key('update-helper-exit'),
                        onPressed:
                            _recovering ? null : _exitAfterRecoveryFailure,
                        child: const Text('Exit'),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        key: const Key('update-helper-retry-open'),
                        // FB Changed (20261229): use the shared recovery method.
                        // The old line is kept, commented, for history.
                        // onPressed: _recovering ? null : _closeAfterRecovery,
                        onPressed: _recovering ? null : _tryReopenOldApp,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                // FB Changed (20261229): the error panel now follows the
                // recovery panel. The old line is kept, commented, for history.
                // ] else if (error != null) ...<Widget>[
                ] else if (error != null) ...<Widget>[
                  Text(
                    error,
                    key: const Key('update-helper-error'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFFFB347),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 20),
                  OutlinedButton(
                    key: const Key('update-helper-close'),
                    // FB Changed (20261229): open the old app again before the
                    // installer exits. The old line is kept, commented, for
                    // history.
                    // onPressed: _close,
                    // FB Changed (20261229): wait for an automatic reopen try
                    // before another try starts. The old line is kept,
                    // commented, for history.
                    // onPressed: _closeAfterRecovery,
                    // FB Changed (20261229): use the shared recovery method.
                    // The old line is kept, commented, for history.
                    // onPressed: _recovering ? null : _closeAfterRecovery,
                    onPressed: _recovering ? null : _tryReopenOldApp,
                    child: const Text('Close'),
                  ),
                // FB Changed (20261229): show a cancelled panel with a Close
                // button. The old else line is kept, commented, for history.
                // ] else ...<Widget>[
                ] else if (cancelled) ...<Widget>[
                  const Text(
                    'The update was cancelled. The old version is still in use.',
                    key: Key('update-helper-cancelled'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFFFB347),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 20),
                  // FB Changed (20261229): Close moves into a row with Try again.
                  // The old lines are kept, commented, for history.
                  // OutlinedButton(
                  //   key: const Key('update-helper-close'),
                  //   onPressed: _close,
                  //   child: const Text('Close'),
                  // ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      OutlinedButton(
                        key: const Key('update-helper-close'),
                        // FB Changed (20261229): open the old app again before
                        // the installer exits. The old line is kept, commented,
                        // for history.
                        // onPressed: _close,
                        // FB Changed (20261229): wait for a reopen try before
                        // another try starts. The old line is kept, commented,
                        // for history.
                        // onPressed: _closeAfterRecovery,
                        // FB Changed (20261229): use the shared recovery method.
                        // The old line is kept, commented, for history.
                        // onPressed: _recovering ? null : _closeAfterRecovery,
                        onPressed: _recovering ? null : _tryReopenOldApp,
                        child: const Text('Close'),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        key: const Key('update-helper-retry'),
                        // FB Changed (20261229): wait for a reopen try before a
                        // new download starts. The old line is kept, commented,
                        // for history.
                        // onPressed: _retryDownload,
                        onPressed: _recovering ? null : _retryDownload,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ] else ...<Widget>[
                  Text(
                    // FB Changed (20261229): show that the cancel is in progress
                    // at once. The old line is kept, commented, for history.
                    // _stageLabel(_stage),
                    _cancelRequested ? 'Cancelling…' : _stageLabel(_stage),
                    key: const Key('update-helper-status'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFE6F1FF),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 6,
                      // FB Changed (20261225): show the download fraction while
                      // the file downloads. The old line is kept, commented, for
                      // history.
                      // value: _stage == UpdateApplyStage.done ? 1 : null,
                      value: _stage == UpdateApplyStage.done ? 1 : _fraction,
                      backgroundColor: const Color(0xFF13263A),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFFFFB347),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Please keep this window open.',
                    style: TextStyle(color: Color(0xFF8AA4BD), fontSize: 12),
                  ),
                  // FB Changed (20261229): Cancel button while the download can
                  // still be stopped safely. These lines are new.
                  if (_running && _canCancel) ...<Widget>[
                    const SizedBox(height: 16),
                    OutlinedButton(
                      key: const Key('update-helper-cancel'),
                      onPressed: _cancelRequested ? null : _requestCancel,
                      child: Text(_cancelRequested ? 'Cancelling…' : 'Cancel'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
