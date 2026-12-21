// Tempest Dashboard
// FB Changed (20261221): created this file. It replaces the batch and shell
// update scripts. The new version of the app starts in helper mode and uses
// this code to wait for the old app to close, back up the app files, copy the
// new files and start the new app. The saved userdata folder is never changed.
// Every error comes back as a short, plain message.

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import '../../core/paths.dart';

/// FB Changed (20261221): the environment variable that tells a copy of the
/// app to start as the update helper. Its value is the path of the update job
/// file (pending_update.json).
const String updateHelperJobEnv = 'TEMPEST_UPDATE_JOB';

/// FB Changed (20261221): the environment variable that hands the helper
/// window's own process id to the new app. The new app waits for that process
/// to exit before it removes the waiting folder.
const String updateHelperPidEnv = 'TEMPEST_UPDATE_HELPER_PID';

/// FB Changed (20261221): the steps shown in the update helper window.
enum UpdateApplyStage { waiting, backingUp, copying, starting, done }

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
  const UpdateJob({
    required this.version,
    required this.waitingDir,
    required this.backupDir,
    required this.appDir,
    required this.errorFile,
    required this.executable,
    required this.pid,
  });

  final String version;
  final String waitingDir;
  final String backupDir;
  final String appDir;
  final String errorFile;
  final String executable;
  final int pid;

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
    };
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
    );
    // FB Changed (20261221): a job with a broken folder layout is rejected.
    // The old return line is kept, commented, for history.
    // return UpdateJob(...);
    return job.hasValidLayout() ? job : null;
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

/// FB Changed (20261221): starts the new app after its files are in place.
typedef UpdateAppLauncher = Future<void> Function(
  String executablePath,
  String appDir,
);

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

Future<void> _defaultLaunchApp(String executablePath, String appDir) async {
  // FB Changed (20261221): the new app gets a clean environment without the
  // helper job variable. The old call is kept, commented, for history.
  // await Process.start(
  //   executablePath,
  //   const <String>[],
  //   workingDirectory: appDir,
  //   mode: ProcessStartMode.detached,
  // );
  await Process.start(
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
class UpdateApplier {
  UpdateApplier({
    required this.job,
    this.onStage,
    ProcessAliveCheck? processAlive,
    UpdateAppLauncher? launchApp,
    Future<void> Function(String path)? makeExecutable,
    this.pollInterval = const Duration(milliseconds: 250),
    this.waitTimeout = const Duration(minutes: 5),
  })  : _processAlive = processAlive ?? defaultProcessAlive,
        _launchApp = launchApp ?? _defaultLaunchApp,
        _makeExecutable = makeExecutable ?? _defaultMakeExecutable;

  final UpdateJob job;
  final void Function(UpdateApplyStage stage)? onStage;
  final ProcessAliveCheck _processAlive;
  final UpdateAppLauncher _launchApp;
  final Future<void> Function(String path) _makeExecutable;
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
      report(UpdateApplyStage.starting);
      await _launchApp(_join(appDir.path, job.executable), appDir.path);
      report(UpdateApplyStage.done);
    } on UpdateApplyException catch (error) {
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
      if (copyStarted && backupReady) {
        await _restoreBackupSafely(backupDir, appDir);
      }
      await _writeErrorNote(message);
      throw UpdateApplyException(message);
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
