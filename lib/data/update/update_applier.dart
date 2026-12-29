// Tempest Dashboard
// FB Changed (20261221): created this file. It replaces the batch and shell
// update scripts. The new version of the app starts in helper mode and uses
// this code to wait for the old app to close, back up the app files, copy the
// new files and start the new app. The saved userdata folder is never changed.
// Every error comes back as a short, plain message.
// FB Changed (20261224): the helper now waits for the new app to write its
// started marker after its first frame and stay up for a short check. If the
// new version starts but stops before that, the helper stops it, puts the
// backup back and writes an error note for the next start.

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

// FB Changed (20261224): the started marker holds appVersion so the helper can
// check that the marker came from the new version.
import '../../core/app_info.dart';
import '../../core/paths.dart';

/// FB Changed (20261221): the environment variable that tells a copy of the
/// app to start as the update helper. Its value is the path of the update job
/// file (pending_update.json).
const String updateHelperJobEnv = 'TEMPEST_UPDATE_JOB';

/// FB Changed (20261221): the environment variable that hands the helper
/// window's own process id to the new app. The new app waits for that process
/// to exit before it removes the waiting folder.
const String updateHelperPidEnv = 'TEMPEST_UPDATE_HELPER_PID';

/// FB Changed (20261224): the file name where the new app writes its version
/// after the first frame. The updater reads this marker to know that the new
/// version runs, and restores the backup when the marker does not arrive.
const String updateStartedMarkerName = 'update_started.txt';

/// FB Changed (20261224): the longest time the helper waits for the new app
/// started marker, and the short live check after the marker. The cleanup wait
/// in update_installer.dart is built from these values and the window times.
const Duration updateStartupTimeout = Duration(seconds: 30);
const Duration updateStartupSettle = Duration(seconds: 3);
const Duration updateHelperMinimumVisible = Duration(seconds: 3);
const Duration updateHelperFinishDelay = Duration(milliseconds: 250);

/// FB Changed (20261221): the steps shown in the update helper window.
/// FB Changed (20261225): the installer window also shows the download, check
/// and unpack steps before the file swap. The old enum line is kept, commented,
/// for history.
// enum UpdateApplyStage { waiting, backingUp, copying, starting, done }
enum UpdateApplyStage {
  downloading,
  checking,
  unpacking,
  waiting,
  backingUp,
  copying,
  starting,
  done,
}

/// FB Changed (20261221): a plain error message for the update helper window
/// and for the next app start.
class UpdateApplyException implements Exception {
  const UpdateApplyException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// FB Changed (20261221): the update job read from pending_update.json. It
/// holds the old app process id, the waiting folder with the new files, the
/// backup folder, the app folder and the executable name.
class UpdateJob {
  // FB Changed (20261225): the job also carries the download details for the
  // separate installer process. The old constructor is kept, commented, for
  // history.
  // const UpdateJob({
  //   required this.version,
  //   required this.waitingDir,
  //   required this.backupDir,
  //   required this.appDir,
  //   required this.errorFile,
  //   required this.executable,
  //   required this.pid,
  // });
  const UpdateJob({
    required this.version,
    required this.waitingDir,
    required this.backupDir,
    required this.appDir,
    required this.errorFile,
    required this.executable,
    required this.pid,
    // FB Changed (20261225): the installer process downloads, checks and
    // unpacks this file before it copies the new version in place.
    this.downloadUrl = '',
    this.sha256 = '',
    this.assetSize = 0,
    this.assetName = '',
    this.platformKey = '',
  });

  final String version;
  final String waitingDir;
  final String backupDir;
  final String appDir;
  final String errorFile;
  final String executable;
  final int pid;
  // FB Changed (20261225): the release file the installer downloads. An empty
  // downloadUrl keeps the old install-only job that is already unpacked.
  final String downloadUrl;
  final String sha256;
  final int assetSize;
  final String assetName;
  final String platformKey;

  // FB Changed (20261225): true when the job asks the installer to download the
  // release file first.
  bool get hasDownload =>
      downloadUrl.isNotEmpty ||
      sha256.isNotEmpty ||
      assetSize > 0 ||
      assetName.isNotEmpty ||
      platformKey.isNotEmpty;

  // FB Changed (20261225): returns a copy of the job with the unpacked app
  // folder as the waiting folder, which is where the applier copies from.
  UpdateJob withWaitingDir(String path) {
    return UpdateJob(
      version: version,
      waitingDir: path,
      backupDir: backupDir,
      appDir: appDir,
      errorFile: errorFile,
      executable: executable,
      pid: pid,
      downloadUrl: downloadUrl,
      sha256: sha256,
      assetSize: assetSize,
      assetName: assetName,
      platformKey: platformKey,
    );
  }

  /// FB Changed (20261221): writes the job fields for pending_update.json.
  /// The writer and the reader share this list, so they cannot drift apart.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'version': version,
      'waiting': waitingDir,
      'backup': backupDir,
      'appDir': appDir,
      'pid': pid,
      'errorFile': errorFile,
      'executable': executable,
      // FB Changed (20261225): write the download details for the installer
      // process.
      'downloadUrl': downloadUrl,
      'sha256': sha256,
      'assetSize': assetSize,
      'assetName': assetName,
      'platformKey': platformKey,
    };
  }

  // FB Changed (20261225): checks the download details. A job without download
  // details is an old install-only job and stays valid. A job with download
  // details must have a secure https address, a 64 hex digit SHA-256 value, a
  // positive size within the download limit, a plain file name and a known
  // platform key, so a damaged or crafted job cannot download another file or
  // write outside the download folder.
  bool hasValidDownload() {
    if (!hasDownload) {
      return true;
    }
    if (downloadUrl.isEmpty ||
        sha256.isEmpty ||
        assetSize <= 0 ||
        assetName.isEmpty ||
        platformKey.isEmpty) {
      return false;
    }
    if (assetSize > 1024 * 1024 * 1024) {
      return false;
    }
    if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(sha256)) {
      return false;
    }
    if (platformKey != 'windows-x64' &&
        platformKey != 'linux-x64' &&
        platformKey != 'linux-arm64') {
      return false;
    }
    if (assetName == '.' ||
        assetName == '..' ||
        assetName.contains('/') ||
        assetName.contains('\\')) {
      return false;
    }
    final uri = Uri.tryParse(downloadUrl);
    if (uri == null || !uri.isScheme('https')) {
      return false;
    }
    return true;
  }

  /// FB Changed (20261221): checks that the folder layout is the one the
  /// installer writes. The waiting folder must sit under
  /// appDir/userdata/updates/waiting, and the backup and error file must sit
  /// directly in appDir/userdata/updates. This stops a damaged or crafted job
  /// from changing another folder.
  bool hasValidLayout() {
    if (version.trim().isEmpty || pid <= 0) {
      return false;
    }
    if (!_isSafeExecutableName(executable)) {
      return false;
    }
    final paths = <String>[appDir, waitingDir, backupDir, errorFile];
    for (final path in paths) {
      if (path.trim().isEmpty || !File(path).isAbsolute) {
        return false;
      }
    }
    final sep = Platform.pathSeparator;
    final updates = _normalizeForCompare(
      '$appDir$sep$portableDataFolderName${sep}updates',
    );
    final waitingRoot = '$updates/waiting';
    final waiting = _normalizeForCompare(waitingDir);
    final backup = _normalizeForCompare(backupDir);
    final error = _normalizeForCompare(errorFile);
    if (error != '$updates/update_error.txt') {
      return false;
    }
    if (backup != '$updates/backup') {
      return false;
    }
    return waiting == waitingRoot || waiting.startsWith('$waitingRoot/');
  }

  /// FB Changed (20261221): reads a job from saved JSON. A missing or broken
  /// field gives null, so a damaged job never changes the app folder.
  static UpdateJob? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      return null;
    }
    final version = json['version'];
    final waiting = json['waiting'];
    final backup = json['backup'];
    final appDir = json['appDir'];
    final errorFile = json['errorFile'];
    final executable = json['executable'];
    final pid = json['pid'];
    // FB Changed (20261225): read the optional download details. An old job
    // without these keys keeps empty values.
    final downloadUrl =
        json['downloadUrl'] is String ? (json['downloadUrl'] as String).trim() : '';
    final sha256 =
        json['sha256'] is String ? (json['sha256'] as String).trim() : '';
    final assetSize = json['assetSize'] is int ? json['assetSize'] as int : 0;
    final assetName =
        json['assetName'] is String ? (json['assetName'] as String).trim() : '';
    final platformKey = json['platformKey'] is String
        ? (json['platformKey'] as String).trim()
        : '';
    if (version is! String ||
        version.trim().isEmpty ||
        waiting is! String ||
        waiting.trim().isEmpty ||
        backup is! String ||
        backup.trim().isEmpty ||
        appDir is! String ||
        appDir.trim().isEmpty ||
        errorFile is! String ||
        errorFile.trim().isEmpty ||
        executable is! String ||
        executable.trim().isEmpty ||
        pid is! int ||
        pid <= 0) {
      return null;
    }
    final job = UpdateJob(
      version: version.trim(),
      waitingDir: waiting,
      backupDir: backup,
      appDir: appDir,
      errorFile: errorFile,
      executable: executable,
      pid: pid,
      // FB Changed (20261225): pass the optional download details on.
      downloadUrl: downloadUrl,
      sha256: sha256,
      assetSize: assetSize,
      assetName: assetName,
      platformKey: platformKey,
    );
    // FB Changed (20261221): a job with a broken folder layout is rejected.
    // The old return line is kept, commented, for history.
    // return UpdateJob(...);
    // FB Changed (20261225): bad download details are rejected too.
    return job.hasValidLayout() && job.hasValidDownload() ? job : null;
  }

  /// FB Changed (20261221): reads the job file. Any read or format problem
  /// gives null; nothing here throws to the caller.
  static Future<UpdateJob?> read(String path) async {
    try {
      final decoded = jsonDecode(await File(path).readAsString());
      return UpdateJob.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }
}

/// FB Changed (20261221): checks whether a process is still running. Tests
/// pass their own check so no real app process is needed.
typedef ProcessAliveCheck = Future<bool> Function(int pid);

/// FB Changed (20261224): the launcher now returns the new app process id so
/// the helper can check that the process stays alive. The old typedef is
/// kept, commented, for history.
// /// FB Changed (20261221): starts the new app after its files are in place.
// typedef UpdateAppLauncher = Future<void> Function(
//   String executablePath,
//   String appDir,
// );
/// FB Changed (20261224): starts the new app and returns its process id, or
/// null when the platform gives no id.
typedef UpdateAppLauncher = Future<int?> Function(
  String executablePath,
  String appDir,
);

/// FB Changed (20261224): stops a new app that did not finish its start, so
/// the backup can be put back without locked files.
typedef ProcessKill = Future<bool> Function(int pid);

typedef _OpenProcessNative = IntPtr Function(Uint32, Int32, Uint32);
typedef _OpenProcessDart = int Function(int, int, int);
typedef _CloseHandleNative = Int32 Function(IntPtr);
typedef _CloseHandleDart = int Function(int);

/// FB Changed (20261221): tiny wrapper around the Windows kernel32 calls used
/// to check whether the old app process is still alive. No console window is
/// opened for this check.
class _Win32ProcessApi {
  _Win32ProcessApi._(this._openProcess, this._closeHandle);

  final _OpenProcessDart _openProcess;
  final _CloseHandleDart _closeHandle;

  static bool _tried = false;
  static _Win32ProcessApi? _instance;

  static _Win32ProcessApi? get instance {
    if (_tried) {
      return _instance;
    }
    _tried = true;
    try {
      final kernel32 = DynamicLibrary.open('kernel32.dll');
      final openProcess = kernel32.lookupFunction<_OpenProcessNative,
          _OpenProcessDart>('OpenProcess');
      final closeHandle = kernel32.lookupFunction<_CloseHandleNative,
          _CloseHandleDart>('CloseHandle');
      _instance = _Win32ProcessApi._(openProcess, closeHandle);
    } catch (_) {
      _instance = null;
    }
    return _instance;
  }

  bool exists(int pid) {
    try {
      final handle = _openProcess(0x1000, 0, pid);
      if (handle == 0) {
        return false;
      }
      _closeHandle(handle);
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// FB Changed (20261221): true while [pid] is still running. Windows uses
/// OpenProcess. Linux reads /proc. Any other platform or an error counts as
/// not running, so the update can continue.
Future<bool> defaultProcessAlive(int pid) async {
  if (pid <= 0) {
    return false;
  }
  try {
    if (Platform.isWindows) {
      final api = _Win32ProcessApi.instance;
      return api != null && api.exists(pid);
    }
    if (Platform.isLinux) {
      return await Directory('/proc/$pid').exists();
    }
  } catch (_) {
    return false;
  }
  return false;
}

/// FB Changed (20261221): makes the environment for the new app. It removes
/// TEMPEST_UPDATE_JOB so the new app starts as the dashboard and not as an
/// update helper again. It adds the helper process id so the new app can
/// wait for the updater window to close before it removes the waiting folder.
Map<String, String> newAppEnvironment({
  required Map<String, String> parent,
  required int helperPid,
}) {
  final environment = <String, String>{};
  parent.forEach((key, value) {
    if (key.toUpperCase() == updateHelperJobEnv.toUpperCase()) {
      return;
    }
    environment[key] = value;
  });
  environment[updateHelperPidEnv] = '$helperPid';
  return environment;
}

/// FB Changed (20261229): makes the environment for the old dashboard when the
/// installer opens it again after a failed or cancelled update. It removes
/// TEMPEST_UPDATE_JOB and TEMPEST_UPDATE_HELPER_PID, so the app starts as the
/// normal dashboard and not as an installer again. This function is new.
Map<String, String> reopenedAppEnvironment(Map<String, String> parent) {
  final environment = <String, String>{};
  parent.forEach((key, value) {
    final upper = key.toUpperCase();
    if (upper == updateHelperJobEnv.toUpperCase() ||
        upper == updateHelperPidEnv.toUpperCase()) {
      return;
    }
    environment[key] = value;
  });
  return environment;
}

// FB Changed (20261229): the longest wait for the old dashboard to close before
// the installer starts it again. It is new.
const Duration relaunchWaitForOldApp = Duration(seconds: 10);

// FB Changed (20261229): after the installer starts the old dashboard, it
// checks that the process stays up for a short time, so an executable that
// stops at once counts as a failed start. These lines are new.
const Duration relaunchAliveSettle = Duration(milliseconds: 500);
const Duration relaunchAlivePoll = Duration(milliseconds: 100);

// FB Changed (20261229): starts the old dashboard again with a clean
// environment. This function is new.
Future<int?> _defaultRelaunchApp(String executablePath, String appDir) async {
  final process = await Process.start(
    executablePath,
    const <String>[],
    workingDirectory: appDir,
    environment: reopenedAppEnvironment(Platform.environment),
    includeParentEnvironment: false,
    mode: ProcessStartMode.detached,
  );
  return process.pid;
}

// FB Changed (20261229): checks that the old app file exists, starts it and
// checks that the new process stays up for a short time. Both relaunch helpers
// use this one path. This function is new.
Future<bool> _startOldApp(
  String executablePath,
  String appDir,
  Future<int?> Function(String executablePath, String appDir)? launch, {
  // FB Changed (20261229): the process check and the short live check after
  // the start are passed through for tests. These lines are new.
  ProcessAliveCheck? processAlive,
  Duration settleTime = relaunchAliveSettle,
  Duration pollInterval = relaunchAlivePoll,
}) async {
  if (!await File(executablePath).exists()) {
    return false;
  }
  final starter = launch ?? _defaultRelaunchApp;
  final started = await starter(executablePath, appDir);
  // FB Changed (20261229): a start that gives no process id or stops at once is
  // a failed start. The old line is kept, commented, for history.
  // return started != null;
  if (started == null || started <= 0) {
    return false;
  }
  return _waitForOldAppToStayAlive(
    started,
    processAlive: processAlive,
    settleTime: settleTime,
    pollInterval: pollInterval,
  );
}

// FB Changed (20261229): checks that the old dashboard process is still up
// after a short settle time. A process that exits at once makes the start fail,
// so the installer does not close and leave no app running. This function is
// new.
Future<bool> _waitForOldAppToStayAlive(
  int appPid, {
  ProcessAliveCheck? processAlive,
  Duration settleTime = relaunchAliveSettle,
  Duration pollInterval = relaunchAlivePoll,
}) async {
  if (appPid <= 0) {
    return false;
  }
  final check = processAlive ?? defaultProcessAlive;
  try {
    if (!await check(appPid)) {
      return false;
    }
    var remaining = settleTime;
    while (remaining > Duration.zero) {
      final step = pollInterval > Duration.zero && pollInterval < remaining
          ? pollInterval
          : remaining;
      await Future<void>.delayed(step);
      remaining -= step;
      if (!await check(appPid)) {
        return false;
      }
    }
    return true;
  } catch (_) {
    return false;
  }
}

/// FB Changed (20261229): starts the old dashboard from [job] after a failed or
/// cancelled update. It waits for the old dashboard process to close first, so
/// a fast failure cannot start two dashboards. Returns true when the old app is
/// running (started or still open). It never throws. This function is new.
Future<bool> relaunchOldApp(
  UpdateJob job, {
  Future<int?> Function(String executablePath, String appDir)? launch,
  // FB Changed (20261229): tests can pass their own process check and wait time.
  // These lines are new.
  ProcessAliveCheck? processAlive,
  Duration waitForExitTimeout = relaunchWaitForOldApp,
  // FB Changed (20261229): tests can set the short live check after the old
  // dashboard starts. These lines are new.
  Duration settleTime = relaunchAliveSettle,
  Duration pollInterval = relaunchAlivePoll,
}) async {
  try {
    final executablePath = _join(job.appDir, job.executable);
    // FB Changed (20261229): wait for the old dashboard to exit before the new
    // copy starts. If it still runs after the wait, it is already open. These
    // lines are new.
    final exited = await waitForProcessExit(
      job.pid,
      timeout: waitForExitTimeout,
      processAlive: processAlive,
    );
    if (!exited) {
      return true;
    }
    // FB Changed (20261229): use the shared start helper. The old lines are
    // kept, commented, for history.
    // if (!await File(executablePath).exists()) {
    //   return false;
    // }
    // final starter = launch ?? _defaultRelaunchApp;
    // final started = await starter(executablePath, job.appDir);
    // return started != null;
    // FB Changed (20261229): pass the process check and the settle times to the
    // shared start helper. The old line is kept, commented, for history.
    // return await _startOldApp(executablePath, job.appDir, launch);
    return await _startOldApp(
      executablePath,
      job.appDir,
      launch,
      processAlive: processAlive,
      settleTime: settleTime,
      pollInterval: pollInterval,
    );
  } catch (_) {
    return false;
  }
}

/// FB Changed (20261229): reads [jobPath] to start the old dashboard again.
/// When the job cannot be read, it uses the fixed folder layout
/// appDir/userdata/updates/pending_update.json to find the old app. Returns
/// true when the old app is running. It never throws. This function is new.
Future<bool> relaunchOldAppFromJobPath(
  String jobPath, {
  Future<int?> Function(String executablePath, String appDir)? launch,
  // FB Changed (20261229): tests can pass their own process check. This line
  // is new.
  ProcessAliveCheck? processAlive,
  // FB Changed (20261229): tests can set the short live check after the old
  // dashboard starts. These lines are new.
  Duration settleTime = relaunchAliveSettle,
  Duration pollInterval = relaunchAlivePoll,
}) async {
  try {
    final job = await UpdateJob.read(jobPath);
    if (job != null) {
      // FB Changed (20261229): await the old app launch inside this try block,
      // so its errors stay handled here. The old lines are kept, commented, for
      // history.
      // return relaunchOldApp(job, launch: launch);
      return await relaunchOldApp(
        job,
        launch: launch,
        processAlive: processAlive,
        settleTime: settleTime,
        pollInterval: pollInterval,
      );
    }
    final file = File(jobPath);
    if (!file.isAbsolute) {
      return false;
    }
    final appDir = file.parent.parent.parent.path;
    final executable =
        Platform.isWindows ? 'tempest_dashboard.exe' : 'tempest_dashboard';
    final executablePath = _join(appDir, executable);
    // FB Changed (20261229): use the shared start helper. The old lines are
    // kept, commented, for history.
    // if (!await File(executablePath).exists()) {
    //   return false;
    // }
    // final starter = launch ?? _defaultRelaunchApp;
    // final started = await starter(executablePath, appDir);
    // return started != null;
    // FB Changed (20261229): pass the process check and the settle times to the
    // shared start helper. The old line is kept, commented, for history.
    // return await _startOldApp(executablePath, appDir, launch);
    return await _startOldApp(
      executablePath,
      appDir,
      launch,
      processAlive: processAlive,
      settleTime: settleTime,
      pollInterval: pollInterval,
    );
  } catch (_) {
    return false;
  }
}

// FB Changed (20261224): the launcher returns the new app process id for the
// start check. The old signature is kept, commented, for history.
// Future<void> _defaultLaunchApp(String executablePath, String appDir) async {
Future<int?> _defaultLaunchApp(String executablePath, String appDir) async {
  // FB Changed (20261221): the new app gets a clean environment without the
  // helper job variable. The old call is kept, commented, for history.
  // await Process.start(
  //   executablePath,
  //   const <String>[],
  //   workingDirectory: appDir,
  //   mode: ProcessStartMode.detached,
  // );
  // FB Changed (20261224): keep the started process so its id can be returned
  // to the start check. The old call is kept, commented, for history.
  // await Process.start(
  final process = await Process.start(
    executablePath,
    const <String>[],
    workingDirectory: appDir,
    environment: newAppEnvironment(
      parent: Platform.environment,
      helperPid: pid,
    ),
    includeParentEnvironment: false,
    mode: ProcessStartMode.detached,
  );
  // FB Changed (20261224): return the new app process id.
  return process.pid;
}

// FB Changed (20261224): stops a new app process when the start check fails.
// A kill error returns false and the caller still tries to restore the backup.
Future<bool> _defaultKillProcess(int targetPid) async {
  if (targetPid <= 0) {
    return false;
  }
  try {
    // FB Changed (20261224): Process.killPid returns bool, not a Future. The
    // old line is kept, commented, for history.
    // return await Process.killPid(targetPid);
    // FB Changed (20261224): on Linux use SIGKILL, so a hung new app cannot
    // keep its files locked and stop the rollback. Windows keeps the plain
    // call. The old line is kept, commented, for history.
    // return Process.killPid(targetPid);
    if (Platform.isWindows) {
      return Process.killPid(targetPid);
    }
    return Process.killPid(targetPid, ProcessSignal.sigkill);
  } catch (_) {
    return false;
  }
}

/// FB Changed (20261224): writes the started marker after the new app shows its
/// first frame. The marker holds appVersion, so the updater can check that it
/// came from the new version. A write error is ignored; the updater timeout
/// then puts the old version back.
Future<void> markUpdateStarted(Directory supportDir) async {
  try {
    final updatesDir = Directory(_join(supportDir.path, 'updates'));
    final pending = File(_join(updatesDir.path, 'pending_update.json'));
    if (!await pending.exists()) {
      return;
    }
    // FB Changed (20261224): use the shared marker path function. The old
    // line is kept, commented, for history.
    // final marker = File(_join(updatesDir.path, updateStartedMarkerName));
    final marker = File(updateStartedMarkerPath(updatesDir.path));
    await marker.writeAsString(appVersion, flush: true);
  } catch (_) {
    // The updater timeout restores the old version when no marker arrives.
  }
}

/// FB Changed (20261224): the started marker path inside the updates folder.
/// The helper, the app and the cleanup all use this function, so they cannot
/// point at different files.
String updateStartedMarkerPath(String updatesDir) {
  return _join(updatesDir, updateStartedMarkerName);
}

/// FB Changed (20261221): waits until [targetPid] exits or [timeout] passes.
/// Returns true when the process is gone. Any check error counts as gone.
Future<bool> waitForProcessExit(
  int targetPid, {
  Duration timeout = const Duration(seconds: 5),
  Duration pollInterval = const Duration(milliseconds: 100),
  ProcessAliveCheck? processAlive,
}) async {
  if (targetPid <= 0) {
    return true;
  }
  final check = processAlive ?? defaultProcessAlive;
  final stopwatch = Stopwatch()..start();
  try {
    while (await check(targetPid)) {
      if (stopwatch.elapsed >= timeout) {
        return false;
      }
      await Future<void>.delayed(pollInterval);
    }
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> _defaultMakeExecutable(String path) async {
  if (!Platform.isLinux) {
    return;
  }
  final result = await Process.run('chmod', <String>['755', path]);
  if (result.exitCode != 0) {
    throw const UpdateApplyException(
      'The new version could not be prepared. The old version is still in use.',
    );
  }
}

/// FB Changed (20261221): applies one update job without any script. The steps
/// are: wait for the old app to exit, back up the app files without userdata,
/// copy the new files from the waiting folder without userdata, and start the
/// new app. If a copy or start fails, the backup is put back and an error note
/// is left for the next start.
/// FB Changed (20261224): the helper also waits for the new app's started
/// marker after its first frame and a short live check. If the new version
/// stops or does not confirm its start, the helper stops it, puts the backup
/// back and leaves an error note for the next start.
class UpdateApplier {
  UpdateApplier({
    required this.job,
    this.onStage,
    ProcessAliveCheck? processAlive,
    UpdateAppLauncher? launchApp,
    Future<void> Function(String path)? makeExecutable,
    // FB Changed (20261224): the helper now checks the new app start and can
    // stop a failed new app before it puts the backup back. These settings
    // control that check; tests pass short times.
    ProcessKill? killProcess,
    // FB Changed (20261224): use the shared start check constants. The old
    // default lines are kept, commented, for history.
    // this.startupTimeout = const Duration(seconds: 30),
    // this.startupSettle = const Duration(seconds: 3),
    this.startupTimeout = updateStartupTimeout,
    this.startupSettle = updateStartupSettle,
    this.pollInterval = const Duration(milliseconds: 250),
    this.waitTimeout = const Duration(minutes: 5),
  })  : _processAlive = processAlive ?? defaultProcessAlive,
        _launchApp = launchApp ?? _defaultLaunchApp,
        // FB Changed (20261224): add the kill hook for rollback. The old
        // initializer line is kept, commented, for history.
        // _makeExecutable = makeExecutable ?? _defaultMakeExecutable;
        _makeExecutable = makeExecutable ?? _defaultMakeExecutable,
        _killProcess = killProcess ?? _defaultKillProcess;

  final UpdateJob job;
  final void Function(UpdateApplyStage stage)? onStage;
  final ProcessAliveCheck _processAlive;
  final UpdateAppLauncher _launchApp;
  final Future<void> Function(String path) _makeExecutable;
  // FB Changed (20261224): stop hook and start check times for rollback.
  final ProcessKill _killProcess;
  final Duration startupTimeout;
  final Duration startupSettle;
  final Duration pollInterval;
  final Duration waitTimeout;

  Future<void> run() async {
    final appDir = Directory(job.appDir);
    final waitingDir = Directory(job.waitingDir);
    final backupDir = Directory(job.backupDir);
    var stage = UpdateApplyStage.waiting;
    var backupStarted = false;
    var backupReady = false;
    var copyStarted = false;
    // FB Changed (20261224): track the new app process so the helper can stop
    // it and restore the backup when the new version does not start correctly.
    int? newAppPid;
    var appLaunchAttempted = false;

    void report(UpdateApplyStage next) {
      stage = next;
      onStage?.call(next);
    }

    // FB Changed (20261221): the job must use the expected folder layout
    // before any file is changed or an error note is written. The old place
    // inside the try block is kept, commented, for history.
    // if (!job.hasValidLayout()) {
    //   throw const UpdateApplyException(
    //     'The update folders are not valid. The old version is still in use.',
    //   );
    // }
    if (!job.hasValidLayout()) {
      throw const UpdateApplyException(
        'The update folders are not valid. The old version is still in use.',
      );
    }
    try {
      if (!await appDir.exists() || !await waitingDir.exists()) {
        throw const UpdateApplyException(
          'The update files were not found. The old version is still in use.',
        );
      }
      if (!await File(_join(waitingDir.path, job.executable)).exists()) {
        throw const UpdateApplyException(
          'The update file does not contain the app. The old version is still in use.',
        );
      }
      if (_samePath(appDir.path, waitingDir.path) ||
          _samePath(appDir.path, backupDir.path)) {
        throw const UpdateApplyException(
          'The update folders are not valid. The old version is still in use.',
        );
      }
      report(UpdateApplyStage.waiting);
      final stopwatch = Stopwatch()..start();
      while (await _processAlive(job.pid)) {
        if (stopwatch.elapsed > waitTimeout) {
          throw const UpdateApplyException(
            'Tempest Dashboard did not close. Close it and try again.',
          );
        }
        await Future<void>.delayed(pollInterval);
      }
      report(UpdateApplyStage.backingUp);
      backupStarted = true;
      await _deleteDirectoryIfExists(backupDir);
      await backupDir.create(recursive: true);
      await _copyContents(
        appDir,
        backupDir,
        skipUserDataAtTop: true,
      );
      backupReady = true;
      report(UpdateApplyStage.copying);
      copyStarted = true;
      await _copyContents(
        waitingDir,
        appDir,
        skipUserDataAtTop: true,
      );
      if (Platform.isLinux) {
        await _makeExecutable(_join(appDir.path, job.executable));
      }
      // FB Changed (20261224): remove an old start marker, start the new app
      // and wait for its started marker and a short live check. If that fails,
      // the catch below stops the new app and puts the backup back. The old
      // launch and done lines are kept, commented, for history.
      // report(UpdateApplyStage.starting);
      // await _launchApp(_join(appDir.path, job.executable), appDir.path);
      // report(UpdateApplyStage.done);
      await _deleteStartMarker();
      report(UpdateApplyStage.starting);
      appLaunchAttempted = true;
      newAppPid =
          await _launchApp(_join(appDir.path, job.executable), appDir.path);
      await _waitForNewAppStart(newAppPid);
      report(UpdateApplyStage.done);
    } on UpdateApplyException catch (error) {
      // FB Changed (20261224): stop a new app that is still running before the
      // backup is put back.
      if (appLaunchAttempted) {
        await _stopNewAppSafely(newAppPid);
        // FB Changed (20261224): remove a start marker left by a failed start,
        // so an older app version cannot leave a stale file behind.
        await _deleteStartMarker();
      }
      if (copyStarted && backupReady) {
        await _restoreBackupSafely(backupDir, appDir);
      }
      await _writeErrorNote(error.message);
      rethrow;
    } catch (_) {
      final message = stage == UpdateApplyStage.starting
          ? 'The update could not start. The old version was kept.'
          : copyStarted
              ? 'The update could not be copied. The old version was kept.'
              : backupStarted
                  ? 'The update could not be backed up. The old version is still in use.'
                  : 'The update could not be finished. The old version is still in use.';
      // FB Changed (20261224): stop a new app that is still running before the
      // backup is put back.
      if (appLaunchAttempted) {
        await _stopNewAppSafely(newAppPid);
        // FB Changed (20261224): remove a start marker left by a failed start,
        // so an older app version cannot leave a stale file behind.
        await _deleteStartMarker();
      }
      if (copyStarted && backupReady) {
        await _restoreBackupSafely(backupDir, appDir);
      }
      await _writeErrorNote(message);
      throw UpdateApplyException(message);
    }
  }

  // FB Changed (20261224): the marker path sits next to the error note in the
  // updates folder and uses the shared path function. The old line is kept,
  // commented, for history.
  String _startedMarkerPath() {
    // return _join(File(job.errorFile).parent.path, updateStartedMarkerName);
    return updateStartedMarkerPath(File(job.errorFile).parent.path);
  }

  // FB Changed (20261224): removes an old started marker before the new app is
  // launched, so only this start can confirm the update.
  Future<void> _deleteStartMarker() async {
    try {
      final marker = File(_startedMarkerPath());
      if (await marker.exists()) {
        await marker.delete();
      }
    } catch (_) {
      // A marker that cannot be removed is overwritten by the new app.
    }
  }

  // FB Changed (20261224): true when the marker holds the pending version.
  Future<bool> _markerHasVersion(File marker) async {
    try {
      if (!await marker.exists()) {
        return false;
      }
      return (await marker.readAsString()).trim() == job.version;
    } catch (_) {
      return false;
    }
  }

  // FB Changed (20261224): a process check error counts as alive, so a short
  // system error does not restore a healthy new version. A real stop still
  // shows as not alive and the timeout also catches a missing marker.
  Future<bool> _safeProcessAlive(int targetPid) async {
    try {
      return await _processAlive(targetPid);
    } catch (_) {
      return true;
    }
  }

  // FB Changed (20261224): waits for the new app to write the started marker
  // and stay alive for startupSettle. If the new app stops or the marker does
  // not arrive in startupTimeout, the caller stops the app and restores the
  // backup. A null pid from the launcher skips the process checks.
  Future<void> _waitForNewAppStart(int? newPid) async {
    final marker = File(_startedMarkerPath());
    final stopwatch = Stopwatch()..start();
    var markerSeen = false;
    while (true) {
      if (!markerSeen && await _markerHasVersion(marker)) {
        markerSeen = true;
        stopwatch.reset();
      }
      if (newPid != null && newPid > 0) {
        var alive = await _safeProcessAlive(newPid);
        if (!alive) {
          // A second check after one poll stops a short check error from
          // putting back a healthy version.
          await Future<void>.delayed(pollInterval);
          alive = await _safeProcessAlive(newPid);
        }
        if (!alive) {
          if (markerSeen) {
            throw const UpdateApplyException(
              'The new version stopped soon after it started. The old version was kept.',
            );
          }
          throw const UpdateApplyException(
            'The new version did not start. The old version was kept.',
          );
        }
      }
      if (markerSeen) {
        if (stopwatch.elapsed >= startupSettle) {
          return;
        }
      } else if (stopwatch.elapsed >= startupTimeout) {
        throw const UpdateApplyException(
          'The new version did not start. The old version was kept.',
        );
      }
      await Future<void>.delayed(pollInterval);
    }
  }

  // FB Changed (20261224): stops a new app that did not finish its start and
  // waits a short time for the process to end, so the restore can replace its
  // files. Errors are ignored; the restore below still runs.
  Future<void> _stopNewAppSafely(int? newPid) async {
    if (newPid == null || newPid <= 0) {
      return;
    }
    try {
      if (!await _safeProcessAlive(newPid)) {
        return;
      }
      await _killProcess(newPid);
      final stopwatch = Stopwatch()..start();
      while (await _safeProcessAlive(newPid)) {
        if (stopwatch.elapsed >= const Duration(seconds: 5)) {
          break;
        }
        await Future<void>.delayed(pollInterval);
      }
    } catch (_) {
      // The restore below still tries to put the old files back.
    }
  }

  Future<void> _restoreBackupSafely(
    Directory backupDir,
    Directory appDir,
  ) async {
    try {
      if (!await backupDir.exists()) {
        return;
      }
      await _deleteAppContentsExceptUserData(appDir);
      await _copyContents(
        backupDir,
        appDir,
        skipUserDataAtTop: false,
      );
      if (Platform.isLinux) {
        try {
          await _makeExecutable(_join(appDir.path, job.executable));
        } catch (_) {
          // The old executable keeps its own permission bits in most cases.
        }
      }
    } catch (_) {
      // The error note from the original failure is still written by run().
    }
  }

  Future<void> _writeErrorNote(String message) async {
    try {
      final file = File(job.errorFile);
      await file.parent.create(recursive: true);
      await file.writeAsString(message, flush: true);
    } catch (_) {
      // A note that cannot be saved must not hide the update error.
    }
  }
}

bool _samePath(String a, String b) {
  final left = Directory(a).absolute.path.replaceAll('\\', '/');
  final right = Directory(b).absolute.path.replaceAll('\\', '/');
  if (Platform.isWindows) {
    return left.toLowerCase() == right.toLowerCase();
  }
  return left == right;
}

// FB Changed (20261221): makes a path comparable across separators, dot
// segments and Windows letter case. It is used only for the job layout check.
String _normalizeForCompare(String path) {
  var text = Directory(path).absolute.path.replaceAll('\\', '/');
  while (text.length > 1 && text.endsWith('/')) {
    text = text.substring(0, text.length - 1);
  }
  var prefix = '';
  if (RegExp(r'^[A-Za-z]:/').hasMatch(text)) {
    prefix = text.substring(0, 3);
    text = text.substring(3);
  } else if (text.startsWith('/')) {
    prefix = '/';
    text = text.substring(1);
  }
  final parts = <String>[];
  for (final part in text.split('/')) {
    if (part.isEmpty || part == '.') {
      continue;
    }
    if (part == '..') {
      if (parts.isNotEmpty) {
        parts.removeLast();
      }
      continue;
    }
    parts.add(part);
  }
  var result = '$prefix${parts.join('/')}';
  if (prefix == '/' && parts.isEmpty) {
    result = '/';
  }
  if (Platform.isWindows) {
    result = result.toLowerCase();
  }
  return result;
}

bool _isSafeExecutableName(String name) {
  return name == 'tempest_dashboard.exe' || name == 'tempest_dashboard';
}

Future<void> _copyContents(
  Directory source,
  Directory target, {
  required bool skipUserDataAtTop,
}) async {
  await target.create(recursive: true);
  await for (final entity in source.list(followLinks: false)) {
    final name = _baseName(entity.path);
    if (skipUserDataAtTop &&
        name.toLowerCase() == portableDataFolderName.toLowerCase()) {
      continue;
    }
    if (entity is Link) {
      continue;
    }
    if (entity is Directory) {
      await _copyContents(
        entity,
        Directory(_join(target.path, name)),
        skipUserDataAtTop: false,
      );
    } else if (entity is File) {
      final destination = File(_join(target.path, name));
      await destination.parent.create(recursive: true);
      await entity.copy(destination.path);
    }
  }
}

Future<void> _deleteAppContentsExceptUserData(Directory appDir) async {
  if (!await appDir.exists()) {
    return;
  }
  await for (final entity in appDir.list(followLinks: false)) {
    final name = _baseName(entity.path);
    if (name.toLowerCase() == portableDataFolderName.toLowerCase()) {
      continue;
    }
    await entity.delete(recursive: true);
  }
}

// FB Changed (20261225): writes the error note for the next app start. The
// installer process uses this when a download or install step fails before
// the applier writes its own note.
Future<void> writeUpdateErrorNote(String errorFile, String message) async {
  try {
    final file = File(errorFile);
    await file.parent.create(recursive: true);
    await file.writeAsString(message, flush: true);
  } catch (_) {
    // A note that cannot be saved must not hide the update error.
  }
}

Future<void> _deleteDirectoryIfExists(Directory dir) async {
  try {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  } catch (_) {
    // A leftover backup folder is removed on the next try.
  }
}

String _baseName(String path) {
  final parts = path
      .replaceAll('\\', '/')
      .split('/')
      .where((part) => part.isNotEmpty)
      .toList();
  return parts.isEmpty ? '' : parts.last;
}

String _join(String a, String b) {
  if (a.endsWith(Platform.pathSeparator)) {
    return '$a$b';
  }
  return '$a${Platform.pathSeparator}$b';
}
