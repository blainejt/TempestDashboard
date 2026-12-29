// Tempest Dashboard
// FB Changed (20261218): added tests for the update installer. They cover the
// SHA-256 check, archive unpacking, the Windows and Linux helper scripts, the
// Android installer call, pending update cleanup, the controller install
// state and the update dialog progress and error lines. No real network,
// helper script, app exit or Android installer is used.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempest_dashboard/core/app_info.dart';
import 'package:tempest_dashboard/core/paths.dart';
import 'package:tempest_dashboard/data/update/update_cache.dart';
import 'package:tempest_dashboard/data/update/update_client.dart';
import 'package:tempest_dashboard/data/update/update_installer.dart';
// FB Changed (20261224): the cleanup tests use the started marker file name.
import 'package:tempest_dashboard/data/update/update_applier.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
import 'package:tempest_dashboard/ui/update/update_dialog.dart';
// FB Changed (20261228): import the shared next patch helper, so the update
// tests follow the running app version without a fixed number.
import 'version_test_support.dart';

const String _downloadUrl =
    'https://github.com/blainejt/TempestDashboard/releases/download/v0.0.4/';

// FB Changed (20261228): the pending update version is the next patch
// version after the running app, so a release bump does not need edits.
final String _nextVersion = nextPatchVersion();

UpdateInfo _update({
  String version = '0.0.4',
  String name = 'tempest-dashboard-0.0.4-windows-x64.zip',
  String? sha256,
  int size = 0,
}) {
  return UpdateInfo(
    tag: 'v$version',
    version: version,
    notes: "What's new\n\n• Update install added.",
    releasePageUrl:
        'https://github.com/blainejt/TempestDashboard/releases/tag/v$version',
    asset: UpdateAsset(
      name: name,
      downloadUrl: '$_downloadUrl$name',
      size: size,
      sha256: sha256,
    ),
  );
}

List<int> _zipBytes({String version = '0.0.4'}) {
  final archive = Archive();
  final root = 'tempest-dashboard-$version-windows-x64';
  archive.addFile(
    ArchiveFile('$root/tempest_dashboard.exe', 2, <int>[77, 90]),
  );
  archive.addFile(
    ArchiveFile('$root/flutter_windows.dll', 2, <int>[1, 2]),
  );
  archive.addFile(
    ArchiveFile('$root/data/app.so', 2, <int>[3, 4]),
  );
  return ZipEncoder().encode(archive) ?? <int>[];
}

List<int> _tarGzBytes({String version = '0.0.4'}) {
  final archive = Archive();
  final root = 'tempest-dashboard-$version-linux-x64';
  archive.addFile(
    ArchiveFile('$root/tempest_dashboard', 2, <int>[77, 90]),
  );
  archive.addFile(
    ArchiveFile('$root/lib/libflutter_linux_gtk.so', 2, <int>[1, 2]),
  );
  archive.addFile(
    ArchiveFile('$root/data/app.so', 2, <int>[3, 4]),
  );
  final tar = TarEncoder().encode(archive);
  return GZipEncoder().encode(tar) ?? <int>[];
}

String _sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

AppPaths _paths(Directory support, Directory cache) {
  for (final name in <String>['layouts', 'themes', 'sources', 'secrets', 'logs']) {
    Directory('${support.path}/$name').createSync(recursive: true);
  }
  return AppPaths(supportDir: support, cacheDir: cache);
}

class _FakeInstallService extends UpdateInstallService {
  _FakeInstallService() : super(platformKey: 'windows-x64');

  final Completer<UpdateInstallOutcome> completer =
      Completer<UpdateInstallOutcome>();
  UpdateInstallCancelToken? token;
  bool called = false;
  bool finishCalled = false;
  String? finishMessage;

  @override
  Future<UpdateInstallOutcome> install(
    UpdateInfo update, {
    required AppPaths paths,
    required UpdateInstallCancelToken cancel,
    required void Function(UpdateInstallProgress progress) onProgress,
  }) {
    called = true;
    token = cancel;
    onProgress(
      const UpdateInstallProgress(
        UpdateInstallStage.downloading,
        received: 5,
        total: 10,
      ),
    );
    return completer.future;
  }

  @override
  Future<String?> finishPendingUpdate({
    required Directory supportDir,
    required Directory cacheDir,
  }) async {
    finishCalled = true;
    return finishMessage;
  }
}

// FB Changed (20261228): a test client that sends part of the file, drops the
// connection, then answers a Range request with the rest. This class is new.
class _ResumeClient extends http.BaseClient {
  _ResumeClient({required this.bytes, required this.cut});

  final List<int> bytes;
  final int cut;
  int requests = 0;
  final List<String?> rangeHeaders = <String?>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests++;
    final range = request.headers['Range'] ?? request.headers['range'];
    rangeHeaders.add(range);
    if (requests == 1) {
      final controller = StreamController<List<int>>();
      scheduleMicrotask(() {
        controller.add(bytes.sublist(0, cut));
        controller.addError(http.ClientException('connection closed'));
        controller.close();
      });
      return http.StreamedResponse(
        controller.stream,
        200,
        contentLength: bytes.length,
        headers: <String, String>{'content-length': '${bytes.length}'},
      );
    }
    final rest = bytes.sublist(cut);
    return http.StreamedResponse(
      Stream<List<int>>.value(rest),
      206,
      contentLength: rest.length,
      headers: <String, String>{
        'content-length': '${rest.length}',
        'content-range': 'bytes $cut-${bytes.length - 1}/${bytes.length}',
      },
    );
  }
}

// FB Changed (20261228): a test client that sends the file in short ranges. A
// 206 reply can be shorter than the rest of the file; the next Range request
// continues after it. This class is new.
class _PartialRangeClient extends http.BaseClient {
  _PartialRangeClient({required this.bytes, required this.chunk});

  final List<int> bytes;
  final int chunk;
  int requests = 0;
  final List<String?> rangeHeaders = <String?>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests++;
    final range = request.headers['Range'] ?? request.headers['range'];
    rangeHeaders.add(range);
    if (requests == 1) {
      final first = bytes.sublist(0, chunk);
      return http.StreamedResponse(
        Stream<List<int>>.value(first),
        200,
        contentLength: null,
      );
    }
    final match = RegExp(r'bytes=(\d+)-').firstMatch(range ?? '');
    final start = match == null ? 0 : int.parse(match.group(1)!);
    final end = start + chunk > bytes.length ? bytes.length : start + chunk;
    final part = bytes.sublist(start, end);
    return http.StreamedResponse(
      Stream<List<int>>.value(part),
      206,
      contentLength: part.length,
      headers: <String, String>{
        'content-length': '${part.length}',
        'content-range': 'bytes $start-${end - 1}/${bytes.length}',
      },
    );
  }
}

// FB Changed (20261228): a fake installer that sends a burst of progress events,
// like a real download. This class is new.
class _BurstInstallService extends UpdateInstallService {
  _BurstInstallService() : super(platformKey: 'android');

  final Completer<UpdateInstallOutcome> completer =
      Completer<UpdateInstallOutcome>();
  int emitted = 0;

  @override
  Future<UpdateInstallOutcome> install(
    UpdateInfo update, {
    required AppPaths paths,
    required UpdateInstallCancelToken cancel,
    required void Function(UpdateInstallProgress progress) onProgress,
  }) {
    for (var i = 1; i <= 200; i++) {
      emitted++;
      onProgress(
        UpdateInstallProgress(
          UpdateInstallStage.downloading,
          received: i,
          total: 200,
        ),
      );
    }
    return completer.future;
  }
}

// FB Changed (20261229): a test client that sends one piece and then keeps the
// answer open, like a stalled connection. This class is new.
class _StalledBodyClient extends http.BaseClient {
  _StalledBodyClient({required this.bytes});

  final List<int> bytes;
  final StreamController<List<int>> controller = StreamController<List<int>>();
  int requests = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests++;
    scheduleMicrotask(() {
      controller.add(bytes);
    });
    return http.StreamedResponse(controller.stream, 200);
  }

  @override
  void close() {
    if (!controller.isClosed) {
      unawaited(controller.close());
    }
  }
}

// FB Changed (20261229): a test client that waits before it answers, like a
// slow server. This class is new.
class _SlowAnswerClient extends http.BaseClient {
  final Completer<void> release = Completer<void>();
  int requests = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests++;
    await release.future;
    return http.StreamedResponse(
      Stream<List<int>>.value(<int>[1, 2, 3]),
      200,
      contentLength: 3,
    );
  }
}

void main() {
  // FB Changed (20261229): the cancel token runs listeners at once, once only,
  // and a listener error does not stop the cancel. This test is new.
  test('the cancel token runs listeners once', () {
    final token = UpdateInstallCancelToken();
    var calls = 0;
    token.addListener(() {
      calls++;
      throw StateError('listener failed');
    });
    token.addListener(() {
      calls++;
    });
    token.cancel();
    token.cancel();
    expect(token.isCancelled, isTrue);
    expect(calls, 2);
    var lateCalls = 0;
    token.addListener(() => lateCalls++);
    expect(lateCalls, 1);
  });

  // FB Changed (20261229): Cancel stops a stalled download at once and removes
  // the partial file. This test is new.
  test('cancel stops a stalled download at once', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_stall');
    addTearDown(() => temp.deleteSync(recursive: true));
    final downloadDir = Directory('${temp.path}/download');
    final bytes = List<int>.generate(32, (index) => index);
    final client = _StalledBodyClient(bytes: bytes);
    addTearDown(client.close);
    final cancel = UpdateInstallCancelToken();
    final stopwatch = Stopwatch()..start();
    Object? error;
    try {
      await downloadUpdateFile(
        downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/'
            'download/v0.0.4/tempest-dashboard-0.0.4-android.apk',
        sha256Hex: 'a' * 64,
        expectedSize: 0,
        assetName: 'tempest-dashboard-0.0.4-android.apk',
        currentVersion: '0.0.3',
        downloadDir: downloadDir,
        cancel: cancel,
        onProgress: (progress) {
          if (progress.stage == UpdateInstallStage.downloading &&
              (progress.received ?? 0) > 0 &&
              !cancel.isCancelled) {
            cancel.cancel();
          }
        },
        httpClient: client,
      ).timeout(const Duration(seconds: 2));
    } catch (caught) {
      error = caught;
    }
    expect(error, isA<UpdateInstallCancelled>());
    expect(stopwatch.elapsedMilliseconds, lessThan(1000));
    expect(downloadDir.listSync(), isEmpty);
  });

  // FB Changed (20261229): Cancel stops a download that still waits for the
  // server answer. This test is new.
  test('cancel stops a download while it waits for the server answer',
      () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_slow');
    addTearDown(() => temp.deleteSync(recursive: true));
    final downloadDir = Directory('${temp.path}/download');
    final client = _SlowAnswerClient();
    final cancel = UpdateInstallCancelToken();
    final stopwatch = Stopwatch()..start();
    final running = downloadUpdateFile(
      downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/'
          'download/v0.0.4/tempest-dashboard-0.0.4-android.apk',
      sha256Hex: 'a' * 64,
      expectedSize: 3,
      assetName: 'tempest-dashboard-0.0.4-android.apk',
      currentVersion: '0.0.3',
      downloadDir: downloadDir,
      cancel: cancel,
      onProgress: (_) {},
      httpClient: client,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    cancel.cancel();
    Object? error;
    try {
      await running.timeout(const Duration(seconds: 2));
    } catch (caught) {
      error = caught;
    }
    expect(error, isA<UpdateInstallCancelled>());
    expect(stopwatch.elapsedMilliseconds, lessThan(1000));
    client.release.complete();
    await Future<void>.delayed(Duration.zero);
  });

  // FB Changed (20261228): a dropped connection resumes from the byte already
  // saved. This test is new.
  test('a dropped download resumes with a Range request', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_resume');
    addTearDown(() => temp.deleteSync(recursive: true));
    final bytes = List<int>.generate(128, (index) => index);
    const cut = 48;
    final client = _ResumeClient(bytes: bytes, cut: cut);
    addTearDown(client.close);
    final downloadDir = Directory('${temp.path}/download');
    final file = await downloadUpdateFile(
      downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/'
          'download/v0.0.4/tempest-dashboard-0.0.4-android.apk',
      sha256Hex: _sha256Hex(bytes),
      expectedSize: bytes.length,
      assetName: 'tempest-dashboard-0.0.4-android.apk',
      currentVersion: '0.0.3',
      downloadDir: downloadDir,
      cancel: UpdateInstallCancelToken(),
      onProgress: (_) {},
      httpClient: client,
    );
    expect(file.readAsBytesSync(), bytes);
    expect(client.requests, 2);
    expect(client.rangeHeaders, <String?>[null, 'bytes=$cut-']);
    expect(downloadDir.listSync(), hasLength(1));
  });

  // FB Changed (20261228): a shorter 206 range is kept and the next Range
  // request continues after it. This test is new.
  test('a shorter 206 range continues with the next Range request', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_range');
    addTearDown(() => temp.deleteSync(recursive: true));
    final bytes = List<int>.generate(128, (index) => index);
    final client = _PartialRangeClient(bytes: bytes, chunk: 50);
    addTearDown(client.close);
    final file = await downloadUpdateFile(
      downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/'
          'download/v0.0.4/tempest-dashboard-0.0.4-android.apk',
      sha256Hex: _sha256Hex(bytes),
      expectedSize: bytes.length,
      assetName: 'tempest-dashboard-0.0.4-android.apk',
      currentVersion: '0.0.3',
      downloadDir: Directory('${temp.path}/download'),
      cancel: UpdateInstallCancelToken(),
      onProgress: (_) {},
      httpClient: client,
    );
    expect(file.readAsBytesSync(), bytes);
    expect(client.requests, 3);
    expect(client.rangeHeaders, <String?>[null, 'bytes=50-', 'bytes=100-']);
  });

  // FB Changed (20261228): a burst of download progress events does not rebuild
  // the dashboard for every chunk. This test is new.
  test('the controller throttles a burst of download progress', () async {
    final support = Directory.systemTemp.createTempSync('tempest_install_burst');
    addTearDown(() => support.deleteSync(recursive: true));
    final fake = _BurstInstallService();
    final controller = AppController(
      paths: _paths(support, support),
      bundle: rootBundle,
      updateClient: UpdateClient(
        httpClient: MockClient((request) async => http.Response('{}', 500)),
        currentVersion: appVersion,
        platformKey: 'android',
      ),
      updateCache: UpdateCache(File('${support.path}/updates/update_check.json')),
      updateInstaller: fake,
    );
    addTearDown(controller.dispose);
    controller.availableUpdate = _update();
    var notifications = 0;
    void listener() => notifications++;
    controller.addListener(listener);
    addTearDown(() => controller.removeListener(listener));
    final pending = controller.installUpdate();
    await Future<void>.delayed(Duration.zero);
    expect(fake.emitted, 200);
    expect(notifications, lessThanOrEqualTo(4));
    fake.completer.complete(const UpdateInstallOutcome.cancelled());
    await pending;
  });

  test('a zip update unpacks and the app folder is found', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_zip');
    addTearDown(() => temp.deleteSync(recursive: true));
    final bytes = _zipBytes();
    final archiveFile = File('${temp.path}/update.zip')
      ..writeAsBytesSync(bytes);
    final waiting = Directory('${temp.path}/waiting')..createSync();
    await extractUpdateArchive(archiveFile, waiting, 'windows-x64');
    final root = await findUpdateRoot(waiting, 'windows-x64');
    expect(root, isNotNull);
    expect(File('${root!.path}/tempest_dashboard.exe').existsSync(), isTrue);
    expect(File('${root.path}/data/app.so').existsSync(), isTrue);
  });

  test('a tar.gz update unpacks and the app folder is found', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_tar');
    addTearDown(() => temp.deleteSync(recursive: true));
    final bytes = _tarGzBytes();
    final archiveFile = File('${temp.path}/update.tar.gz')
      ..writeAsBytesSync(bytes);
    final waiting = Directory('${temp.path}/waiting')..createSync();
    await extractUpdateArchive(archiveFile, waiting, 'linux-x64');
    final root = await findUpdateRoot(waiting, 'linux-x64');
    expect(root, isNotNull);
    expect(File('${root!.path}/tempest_dashboard').existsSync(), isTrue);
    expect(Directory('${root.path}/lib').existsSync(), isTrue);
  });

  test('an archive entry that leaves the folder is rejected', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_slip');
    addTearDown(() => temp.deleteSync(recursive: true));
    final archive = Archive();
    archive.addFile(ArchiveFile('../evil.txt', 2, <int>[1, 2]));
    final bytes = ZipEncoder().encode(archive) ?? <int>[];
    final archiveFile = File('${temp.path}/bad.zip')..writeAsBytesSync(bytes);
    final waiting = Directory('${temp.path}/waiting')..createSync();
    await expectLater(
      extractUpdateArchive(archiveFile, waiting, 'windows-x64'),
      throwsA(isA<Exception>()),
    );
    expect(File('${temp.path}/evil.txt').existsSync(), isFalse);
  });

  // FB Changed (20261221): the old script builders are retired, so their old
  // test is kept, commented, for history.
  /*
  test('the helper scripts wait, back up, copy and restart', () {
    final windows = buildWindowsUpdateScript(
      appDir: r'C:\Apps\Tempest Dashboard',
      newDir: r'C:\Data\waiting',
      backupDir: r'C:\Data\backup',
      errorFile: r'C:\Data\update_error.txt',
      pid: 4321,
    );
    expect(windows, contains('tasklist /FI "PID eq %PID%"'));
    expect(windows, contains('robocopy "%APP_DIR%" "%BACKUP_DIR%" /MIR'));
    expect(windows, contains('robocopy "%NEW_DIR%" "%APP_DIR%"'));
    expect(windows, contains('robocopy "%BACKUP_DIR%" "%APP_DIR%" /MIR'));
    expect(windows, contains(r'start "" "%APP_DIR%\tempest_dashboard.exe"'));
    expect(windows, contains('set "PID=4321"'));
    // FB Changed (20261220): the saved userdata folder is left out of the
    // update backup and the restore, so an update keeps the saved data.
    expect(
      windows,
      contains(
        r'robocopy "%APP_DIR%" "%BACKUP_DIR%" /MIR /XD "%APP_DIR%\userdata"',
      ),
    );
    expect(
      windows,
      contains(
        r'robocopy "%BACKUP_DIR%" "%APP_DIR%" /MIR /XD "%APP_DIR%\userdata"',
      ),
    );

    final linux = buildLinuxUpdateScript(
      appDir: '/home/pi/Tempest Dashboard',
      newDir: '/home/pi/.local/share/waiting',
      backupDir: '/home/pi/.local/share/backup',
      errorFile: '/home/pi/.local/share/update_error.txt',
      pid: 4321,
    );
    expect(linux, contains('while kill -0 "\$PID" 2>/dev/null; do'));
    // FB Changed (20261220): the Linux backup copies each top-level item
    // except userdata now, not the whole folder in one call. The old line is
    // kept, commented, for history.
    // expect(linux, contains('cp -a "\$APP_DIR"/. "\$BACKUP_DIR"/'));
    expect(
      linux,
      contains(r'for item in "$APP_DIR"/* "$APP_DIR"/.[!.]* "$APP_DIR"/..?*; do'),
    );
    expect(linux, contains(r'cp -a "$item" "$BACKUP_DIR"/ || backup_ok=0'));
    expect(linux, contains('cp -a "\$NEW_DIR"/. "\$APP_DIR"/'));
    expect(linux, contains('find "\$APP_DIR" -mindepth 1 -maxdepth 1'));
    expect(linux, contains('nohup "\$APP_DIR/tempest_dashboard"'));
    // FB Changed (20261220): the saved userdata folder is left out of the
    // Linux backup and the failed copy cleanup.
    expect(
      linux,
      contains(r'[ "$item" = "$APP_DIR/userdata" ] && continue'),
    );
    expect(linux, contains('! -name userdata -exec rm -rf'));
    expect(linux, contains("APP_DIR='/home/pi/Tempest Dashboard'"));
    // FB Changed (20261220): both builders take the kept folder name from one
    // parameter, so a rename cannot leave the helper scripts out of date.
    final renamedWin = buildWindowsUpdateScript(
      appDir: r'C:\\Apps\\Tempest Dashboard',
      newDir: r'C:\\Data\\waiting',
      backupDir: r'C:\\Data\\backup',
      errorFile: r'C:\\Data\\update_error.txt',
      pid: 4321,
      dataFolderName: 'saved',
    );
    expect(renamedWin, contains(r'/XD "%APP_DIR%\saved"'));
    expect(renamedWin, isNot(contains('userdata')));
    final renamedLinux = buildLinuxUpdateScript(
      appDir: '/home/pi/Tempest Dashboard',
      newDir: '/home/pi/.local/share/waiting',
      backupDir: '/home/pi/.local/share/backup',
      errorFile: '/home/pi/.local/share/update_error.txt',
      pid: 4321,
      dataFolderName: 'saved',
    );
    expect(
      renamedLinux,
      contains(r'[ "$item" = "$APP_DIR/saved" ] && continue'),
    );
    expect(renamedLinux, contains('! -name saved -exec rm -rf'));
  });
  */
  */

  // FB Changed (20261225): the dashboard no longer downloads. It copies its app
  // folder to the updates folder, writes the job with the release file details
  // and starts that copy as the separate installer window. The old test is
  // kept, commented, for history.
  /*
  test('desktop install downloads, checks, unpacks and starts the helper',
      () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_win');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final appDir = Directory('${temp.path}/app')..createSync();
    File('${appDir.path}/tempest_dashboard.exe').writeAsStringSync('old');
    final paths = _paths(support, cache);
    final bytes = _zipBytes();
    final update = _update(
      name: 'tempest-dashboard-0.0.4-windows-x64.zip',
      sha256: _sha256Hex(bytes),
      size: bytes.length,
    );
    String? launched;
    // FB Changed (20261221): the helper launch now also reports the update
    // job file path. The old variable line is kept below.
    String? launchedJob;
    int? exitCode;
    final progress = <UpdateInstallProgress>[];
    final service = UpdateInstallService(
      httpClient: MockClient(
        (request) async => http.Response.bytes(bytes, 200),
      ),
      currentVersion: '0.0.3',
      platformKey: 'windows-x64',
      appDir: appDir,
      // FB Changed (20261221): the helper launcher now gets the helper app
      // path and the job file path. The old lines are kept, commented, for
      // history.
      // launchHelper: (scriptPath, windows) async {
      //   launched = scriptPath;
      // },
      launchHelper: (helperPath, jobPath) async {
        launched = helperPath;
        launchedJob = jobPath;
      },
      exitApp: (code) => exitCode = code,
    );
    final outcome = await service.install(
      update,
      paths: paths,
      cancel: UpdateInstallCancelToken(),
      onProgress: progress.add,
    );
    expect(outcome.ok, isTrue);
    expect(outcome.restarting, isTrue);
    expect(exitCode, 0);
    // FB Changed (20261221): the new app in the waiting folder is the helper
    // now, not a batch script. The old check is kept, commented, for history.
    // expect(launched, endsWith('apply_update.cmd'));
    expect(launched, endsWith('tempest_dashboard.exe'));
    expect(
      progress.any((item) => item.stage == UpdateInstallStage.checking),
      isTrue,
    );
    expect(
      progress.any((item) => item.stage == UpdateInstallStage.unpacking),
      isTrue,
    );
    expect(
      progress.any((item) => item.stage == UpdateInstallStage.starting),
      isTrue,
    );
    final updates = Directory('${support.path}/updates');
    final pendingFile = File('${updates.path}/pending_update.json');
    expect(pendingFile.existsSync(), isTrue);
    // FB Changed (20261221): no update script is written now. The pending job
    // holds the old process id, error file and executable name for the
    // Flutter helper. The old script check is kept, commented, for history.
    // expect(File('${updates.path}/apply_update.cmd').existsSync(), isTrue);
    expect(File('${updates.path}/apply_update.cmd').existsSync(), isFalse);
    final pendingJob =
        jsonDecode(pendingFile.readAsStringSync()) as Map<String, dynamic>;
    expect(pendingJob['pid'], isA<int>());
    expect(pendingJob['errorFile'], endsWith('update_error.txt'));
    expect(pendingJob['executable'], 'tempest_dashboard.exe');
    // FB Changed (20261221): the job must point at the unpacked app folder,
    // because the helper copies the files inside it into the app folder.
    expect(
      pendingJob['waiting'],
      endsWith('tempest-dashboard-0.0.4-windows-x64'),
    );
    expect(
      File('${pendingJob['waiting']}${Platform.pathSeparator}'
              'tempest_dashboard.exe')
          .existsSync(),
      isTrue,
    );
    expect(launchedJob, endsWith('pending_update.json'));
    expect(
      File('${updates.path}/waiting/tempest-dashboard-0.0.4-windows-x64/'
              'tempest_dashboard.exe')
          .existsSync(),
      isTrue,
    );
    expect(
      Directory('${cache.path}/updates/download').listSync(),
      isEmpty,
    );

    // The next start with the new version removes the waiting folder.
    final next = UpdateInstallService(
      currentVersion: '0.0.4',
      platformKey: 'windows-x64',
    );
    // FB Changed (20261224): add a started marker like the new app writes, so
    // this test checks that cleanup removes it too.
    final startedMarker = File('${updates.path}/$updateStartedMarkerName')
      ..writeAsStringSync('0.0.4');
    final done = await next.finishPendingUpdate(
      supportDir: support,
      cacheDir: cache,
    );
    expect(done, isNull);
    expect(File('${updates.path}/pending_update.json').existsSync(), isFalse);
    expect(Directory('${updates.path}/waiting').existsSync(), isFalse);
    // FB Changed (20261224): the started marker is removed with the other
    // helper files.
    expect(startedMarker.existsSync(), isFalse);
  });
  */
  test('desktop install starts the separate installer with the download details',
      () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_win');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final appDir = Directory('${temp.path}/app')..createSync();
    File('${appDir.path}/tempest_dashboard.exe').writeAsStringSync('old');
    Directory('${appDir.path}/data').createSync();
    File('${appDir.path}/data/app.so').writeAsStringSync('app');
    Directory('${appDir.path}/userdata').createSync();
    File('${appDir.path}/userdata/profile.json').writeAsStringSync('{}');
    final paths = _paths(support, cache);
    final bytes = _zipBytes();
    final update = _update(
      name: 'tempest-dashboard-0.0.4-windows-x64.zip',
      sha256: _sha256Hex(bytes),
      size: bytes.length,
    );
    String? launched;
    String? launchedJob;
    int? exitCode;
    // FB Changed (20261225): the exit callback records whether the installer
    // ready marker was there before the dashboard closed.
    bool? readyAtExit;
    var requests = 0;
    final progress = <UpdateInstallProgress>[];
    final readyFile = File(
      installerReadyMarkerPath('${support.path}/updates'),
    );
    final service = UpdateInstallService(
      httpClient: MockClient((request) async {
        requests++;
        return http.Response.bytes(bytes, 200);
      }),
      currentVersion: '0.0.3',
      platformKey: 'windows-x64',
      appDir: appDir,
      // FB Changed (20261225): the fake installer writes the ready marker like
      // the real installer window does after its first frame. The old
      // launcher lines are kept, commented, for history.
      // launchHelper: (helperPath, jobPath) async {
      //   launched = helperPath;
      //   launchedJob = jobPath;
      // },
      launchHelper: (helperPath, jobPath) async {
        launched = helperPath;
        launchedJob = jobPath;
        File(installerReadyMarkerPath(File(jobPath).parent.path))
            .writeAsStringSync('ready');
      },
      // FB Changed (20261225): record whether the ready marker was there when
      // the dashboard closed. The old line is kept, commented, for history.
      // exitApp: (code) => exitCode = code,
      exitApp: (code) {
        exitCode = code;
        readyAtExit = readyFile.existsSync();
      },
    );
    final outcome = await service.install(
      update,
      paths: paths,
      cancel: UpdateInstallCancelToken(),
      onProgress: progress.add,
    );
    expect(outcome.ok, isTrue);
    expect(outcome.restarting, isTrue);
    expect(exitCode, 0);
    // FB Changed (20261225): the dashboard closes only after the installer
    // window wrote its ready marker.
    expect(readyAtExit, isTrue);
    // FB Changed (20261225): the dashboard does not download. The installer
    // window started from the copied app folder does that work.
    expect(requests, 0);
    expect(launched, endsWith('tempest_dashboard.exe'));
    expect(launched, contains('installer'));
    expect(
      progress.any((item) => item.stage == UpdateInstallStage.installing),
      isTrue,
    );
    expect(
      progress.any((item) => item.stage == UpdateInstallStage.starting),
      isTrue,
    );
    expect(
      progress.any((item) => item.stage == UpdateInstallStage.downloading),
      isFalse,
    );
    final updates = Directory('${support.path}/updates');
    final pendingFile = File('${updates.path}/pending_update.json');
    expect(pendingFile.existsSync(), isTrue);
    expect(File('${updates.path}/apply_update.cmd').existsSync(), isFalse);
    expect(
      File('${updates.path}/installer/tempest_dashboard.exe').existsSync(),
      isTrue,
    );
    expect(
      File('${updates.path}/installer/data/app.so').existsSync(),
      isTrue,
    );
    expect(
      File('${updates.path}/installer/userdata/profile.json').existsSync(),
      isFalse,
    );
    // The installer unpacks the new version into the waiting folder later.
    expect(Directory('${updates.path}/waiting').existsSync(), isFalse);
    final pendingJob =
        jsonDecode(pendingFile.readAsStringSync()) as Map<String, dynamic>;
    expect(pendingJob['version'], '0.0.4');
    expect(pendingJob['pid'], isA<int>());
    expect(pendingJob['errorFile'], endsWith('update_error.txt'));
    expect(pendingJob['executable'], 'tempest_dashboard.exe');
    expect(pendingJob['waiting'], endsWith('waiting'));
    expect(pendingJob['downloadUrl'], update.asset.downloadUrl);
    expect(pendingJob['sha256'], _sha256Hex(bytes));
    expect(pendingJob['assetSize'], bytes.length);
    expect(
      pendingJob['assetName'],
      'tempest-dashboard-0.0.4-windows-x64.zip',
    );
    expect(pendingJob['platformKey'], 'windows-x64');
    expect(launchedJob, endsWith('pending_update.json'));

    // The next start with the new version removes the installer copy, the
    // waiting folder and the started marker.
    Directory('${updates.path}/waiting').createSync(recursive: true);
    File('${updates.path}/waiting/tempest_dashboard.exe')
        .writeAsStringSync('new');
    final next = UpdateInstallService(
      currentVersion: '0.0.4',
      platformKey: 'windows-x64',
    );
    final startedMarker = File('${updates.path}/$updateStartedMarkerName')
      ..writeAsStringSync('0.0.4');
    final done = await next.finishPendingUpdate(
      supportDir: support,
      cacheDir: cache,
    );
    expect(done, isNull);
    expect(File('${updates.path}/pending_update.json').existsSync(), isFalse);
    expect(Directory('${updates.path}/waiting').existsSync(), isFalse);
    expect(Directory('${updates.path}/installer').existsSync(), isFalse);
    expect(startedMarker.existsSync(), isFalse);
    // FB Changed (20261225): the ready marker is removed with the other helper
    // files, so a later update cannot close before its installer window shows.
    expect(readyFile.existsSync(), isFalse);
  });

  // FB Changed (20261224): the cleanup wait must cover the full updater start
  // check, so the backup is never removed while the helper can still restore
  // it. The failed update wait stays short because the backup was already put
  // back.
  test('the update cleanup waits for the whole updater start check', () {
    final wait = updateHelperExitTimeout(finished: true);
    expect(
      wait,
      greaterThanOrEqualTo(
        updateStartupTimeout +
            updateStartupSettle +
            updateHelperMinimumVisible +
            updateHelperFinishDelay,
      ),
    );
    expect(
      updateHelperExitTimeout(finished: false),
      const Duration(seconds: 5),
    );
    expect(
      updateStartedMarkerPath('/tmp/updates'),
      endsWith(updateStartedMarkerName),
    );
  });

  // FB Changed (20261225): the dashboard waits for the ready marker that the
  // installer window writes after its first frame. It closes after the short
  // wait when the installer writes no marker.
  test('the installer ready wait ends on the marker or the timeout', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_ready_wait');
    addTearDown(() => temp.deleteSync(recursive: true));
    final readyFile = File(installerReadyMarkerPath(temp.path));
    expect(readyFile.path, installerReadyMarkerPath(temp.path));
    final slow = Stopwatch()..start();
    await waitForInstallerReady(
      readyFile,
      timeout: const Duration(milliseconds: 150),
      pollInterval: const Duration(milliseconds: 20),
    );
    expect(slow.elapsedMilliseconds, greaterThanOrEqualTo(100));
    readyFile.writeAsStringSync('ready');
    final quick = Stopwatch()..start();
    await waitForInstallerReady(
      readyFile,
      timeout: const Duration(seconds: 5),
      pollInterval: const Duration(milliseconds: 20),
    );
    expect(quick.elapsedMilliseconds, lessThan(2000));
  });

  test('a failed update leaves the error note for the next start', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_note');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final updates = Directory('${support.path}/updates')..createSync();
    // FB Changed (20261218): the app version is 0.0.4 now, so the pending
    // version is 0.0.5 to model an update that did not finish.
    // FB Changed (20261220): the app version is 0.0.5 now, so the pending
    // version is 0.0.6 to model an update that did not finish. The old line is
    // kept, commented, for history.
    // FB Changed (20261221): the app version is 0.0.6 now, so the pending
    // version is 0.0.7 to model an update that did not finish. The old line is
    // kept, commented, for history.
    // FB Changed (20261221): the app version is 0.0.7 now, so the pending
    // version is 0.0.8 to model an update that did not finish. The old line is
    // kept, commented, for history.
    File('${updates.path}/pending_update.json').writeAsStringSync(
      // jsonEncode(<String, dynamic>{'version': '0.0.5'}),
      // jsonEncode(<String, dynamic>{'version': '0.0.6'}),
      // jsonEncode(<String, dynamic>{'version': '0.0.7'}),
      // FB Changed (20261221): the app version is 0.0.8 now, so the pending
      // version is 0.0.9 to model an update that did not finish. The old line
      // is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.0.8'}),
      // FB Changed (20261221): the app version is 0.0.9 now, so the pending
      // version is 0.0.10 to model an update that did not finish. The old line
      // is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.0.9'}),
      // FB Changed (20261221): the app version is 0.0.10 now, so the pending
      // version is 0.0.11 to model an update that did not finish. The old line
      // is kept, commented, for history.
      // FB Changed (20261222): the app version is 0.5.0 now, so the pending
      // version is 0.5.1 to model an update that did not finish. The old line
      // is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.0.11'}),
      // FB Changed (20261222): the app version is 0.5.1 now, so the pending version is 0.5.2 to model an update that did not finish. The old line is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.5.1'}),
      // FB Changed (20261222): the app version is 0.6.0 now, so the pending version is 0.6.1 to model an update that did not finish. The old line is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.5.2'}),
      // FB Changed (20261222): the app version is 0.6.1 now, so the pending version is 0.6.2 to model an update that did not finish. The old line is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.6.1'}),
      // FB Changed (20261223): the app version is 0.6.2 now, so the pending version is 0.6.3 to model an update that did not finish. The old line is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.6.2'}),
      // FB Changed (20261223): the app version is 0.6.3 now, so the pending version is 0.6.4 to model an update that did not finish. The old line is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.6.3'}),
      // FB Changed (20261224): the app version is 0.6.4 now, so the pending version is 0.6.5 to model an update that did not finish. The old line is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.6.4'}),
      // FB Changed (20261224): the app version is 0.6.5 now, so the pending version is 0.6.6 to model an update that did not finish. The old line is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.6.5'}),
      // FB Changed (20261224): the app version is 0.6.6 now, so the pending version is 0.6.7 to model an update that did not finish. The old line is kept, commented, for history.
      // FB Changed (20261224): the app version is 0.6.7 now, so the pending version is 0.6.8 to model an update that did not finish. The old line is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.6.7'}),
      // FB Changed (20261225): the app version is 0.7.2 now, so the pending
      // version is 0.7.3 to model an update that did not finish. The old line
      // is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.6.8'}),
      // FB Changed (20261225): the app version is 0.7.3 now, so the pending
      // version is 0.7.4 to model an update that did not finish. The old line
      // is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.7.3'}),
      // FB Changed (20261225): the app version is 0.7.4 now, so the pending version is 0.7.5 to model an update that did not finish. The old line is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.7.4'}),
      // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.7.5'}),
      // FB Changed (20261227): the app version is 0.8.1 now, so the pending version is 0.8.2 to model an update that did not finish. The old line is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.8.1'}),
      // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.8.2'}),
      // FB Changed (20261228): build the pending version from the shared next
      // patch helper instead of a fixed number. The old line is kept,
      // commented, for history.
      // jsonEncode(<String, dynamic>{'version': '0.8.3'}),
      jsonEncode(<String, dynamic>{'version': _nextVersion}),
    );
    File('${updates.path}/update_error.txt').writeAsStringSync(
      'The update could not be copied. The old version was kept.',
    );
    Directory('${updates.path}/waiting').createSync();
    // FB Changed (20261224): add a started marker, so this failed update test
    // checks that cleanup removes it too.
    // FB Changed (20261224): the started marker holds the pending version 0.6.8 now. The old line is kept, commented, for history.
    // ..writeAsStringSync('0.6.7');
    // FB Changed (20261225): the started marker holds the pending version 0.7.3
    // now. The old line is kept, commented, for history.
    // ..writeAsStringSync('0.6.8');
    // FB Changed (20261225): the started marker holds the pending version 0.7.4
    // now. The old line is kept, commented, for history.
    // ..writeAsStringSync('0.7.3');
    final startedMarker = File('${updates.path}/$updateStartedMarkerName')
      // FB Changed (20261225): the app version is 0.7.4 now, so the pending version is 0.7.5 to model an update that did not finish. The old line is kept, commented, for history.
      // ..writeAsStringSync('0.7.4');
      // FB Changed (20261226): the app version is 0.8.0 now, so the current and next values change. The old line is kept, commented, for history.
      // ..writeAsStringSync('0.7.5');
      // FB Changed (20261227): the app version is 0.8.1 now, so the pending version is 0.8.2 to model an update that did not finish. The old line is kept, commented, for history.
      // ..writeAsStringSync('0.8.1');
      // FB Changed (20261227): the app version is 0.8.2 now, so the demo update is 0.8.3 to stay newer than the app. The old line is kept, commented, for history.
      // ..writeAsStringSync('0.8.2');
      // FB Changed (20261228): write the next patch version from the shared
      // helper into the started marker. The old line is kept, commented, for
      // history.
      // ..writeAsStringSync('0.8.3');
      ..writeAsStringSync(_nextVersion);
    // FB Changed (20261225): add a ready marker, so this failed update test
    // checks that cleanup removes it too.
    final readyMarker = File(installerReadyMarkerPath(updates.path))
      ..writeAsStringSync('ready');
    final service = UpdateInstallService(platformKey: 'windows-x64');
    final note = await service.finishPendingUpdate(
      supportDir: support,
      cacheDir: cache,
    );
    expect(note, 'The update could not be copied. The old version was kept.');
    expect(File('${updates.path}/pending_update.json').existsSync(), isFalse);
    expect(File('${updates.path}/update_error.txt').existsSync(), isFalse);
    expect(Directory('${updates.path}/waiting').existsSync(), isFalse);
    // FB Changed (20261224): the started marker is removed with the other
    // helper files.
    expect(startedMarker.existsSync(), isFalse);
    // FB Changed (20261225): the ready marker is removed too.
    expect(readyMarker.existsSync(), isFalse);
  });

  // FB Changed (20261229): after a cancel removes the pending job, the next
  // dashboard start removes the stale installer copy and folders too. This
  // test is new.
  test('no pending job still removes the stale installer copy', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_stale');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final updates = Directory('${support.path}/updates')
      ..createSync(recursive: true);
    final installer = Directory('${updates.path}/installer')..createSync();
    File('${installer.path}/tempest_dashboard.exe').writeAsStringSync('old');
    final waiting = Directory('${updates.path}/waiting')..createSync();
    final backup = Directory('${updates.path}/backup')..createSync();
    final download = Directory('${updates.path}/download')..createSync();
    final cacheDownload = Directory('${cache.path}/updates/download')
      ..createSync(recursive: true);
    final readyMarker = File(installerReadyMarkerPath(updates.path))
      ..writeAsStringSync('ready');
    final service = UpdateInstallService(
      currentVersion: '0.0.4',
      platformKey: 'windows-x64',
    );
    final note = await service.finishPendingUpdate(
      supportDir: support,
      cacheDir: cache,
    );
    expect(note, isNull);
    expect(Directory('${updates.path}/installer').existsSync(), isFalse);
    expect(waiting.existsSync(), isFalse);
    expect(backup.existsSync(), isFalse);
    expect(download.existsSync(), isFalse);
    expect(cacheDownload.existsSync(), isFalse);
    expect(readyMarker.existsSync(), isFalse);
  });

  test('an app newer than the pending update counts as finished', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_newer');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final updates = Directory('${support.path}/updates')..createSync();
    File('${updates.path}/pending_update.json').writeAsStringSync(
      jsonEncode(<String, dynamic>{'version': '0.0.3'}),
    );
    // FB Changed (20261225): a stale ready marker is removed when no pending
    // update is left.
    final readyMarker = File(installerReadyMarkerPath(updates.path))
      ..writeAsStringSync('ready');
    final service = UpdateInstallService(
      currentVersion: '0.0.4',
      platformKey: 'windows-x64',
    );
    final note = await service.finishPendingUpdate(
      supportDir: support,
      cacheDir: cache,
    );
    expect(note, isNull);
    expect(File('${updates.path}/pending_update.json').existsSync(), isFalse);
    // FB Changed (20261225): the stale ready marker is removed too.
    expect(readyMarker.existsSync(), isFalse);
  });

  // FB Changed (20261225): the SHA-256 check runs in the installer process
  // now, so this test calls the shared download function. The old test is
  // kept, commented, for history.
  /*
  test('a bad SHA-256 stops the install and removes the file', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_hash');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final appDir = Directory('${temp.path}/app')..createSync();
    final paths = _paths(support, cache);
    final bytes = _zipBytes();
    final update = _update(
      sha256: '0' * 64,
      size: bytes.length,
    );
    var launched = false;
    final service = UpdateInstallService(
      httpClient: MockClient(
        (request) async => http.Response.bytes(bytes, 200),
      ),
      currentVersion: '0.0.3',
      platformKey: 'windows-x64',
      appDir: appDir,
      // FB Changed (20261221): the helper launcher now gets the helper path
      // and job path. The old line is kept, commented, for history.
      // launchHelper: (scriptPath, windows) async => launched = true,
      launchHelper: (helperPath, jobPath) async => launched = true,
      exitApp: (code) {},
    );
    final outcome = await service.install(
      update,
      paths: paths,
      cancel: UpdateInstallCancelToken(),
      onProgress: (_) {},
    );
    expect(outcome.ok, isFalse);
    expect(outcome.error, 'The update file did not pass the security check.');
    expect(launched, isFalse);
    expect(Directory('${cache.path}/updates/download').listSync(), isEmpty);
  });
  */
  test('a bad SHA-256 stops the download and removes the file', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_hash');
    addTearDown(() => temp.deleteSync(recursive: true));
    final downloadDir = Directory('${temp.path}/download');
    final bytes = _zipBytes();
    Object? error;
    try {
      await downloadUpdateFile(
        downloadUrl: 'https://github.com/blainejt/TempestDashboard/releases/'
            'download/v0.0.4/tempest-dashboard-0.0.4-windows-x64.zip',
        sha256Hex: '0' * 64,
        expectedSize: bytes.length,
        assetName: 'tempest-dashboard-0.0.4-windows-x64.zip',
        currentVersion: '0.0.3',
        downloadDir: downloadDir,
        cancel: UpdateInstallCancelToken(),
        onProgress: (_) {},
        httpClient: MockClient(
          (request) async => http.Response.bytes(bytes, 200),
        ),
      );
    } catch (caught) {
      error = caught;
    }
    expect(error, isA<UpdateInstallException>());
    expect(
      (error as UpdateInstallException).message,
      'The update file did not pass the security check.',
    );
    expect(downloadDir.listSync(), isEmpty);
  });

  test('a missing SHA-256 stops the install before the download', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_nohash');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final appDir = Directory('${temp.path}/app')..createSync();
    final paths = _paths(support, cache);
    var requests = 0;
    final service = UpdateInstallService(
      httpClient: MockClient((request) async {
        requests++;
        return http.Response('', 200);
      }),
      currentVersion: '0.0.3',
      platformKey: 'windows-x64',
      appDir: appDir,
      // FB Changed (20261221): the helper launcher now gets the helper path
      // and job path. The old line is kept, commented, for history.
      // launchHelper: (scriptPath, windows) async {},
      launchHelper: (helperPath, jobPath) async {},
      exitApp: (code) {},
    );
    final outcome = await service.install(
      _update(),
      paths: paths,
      cancel: UpdateInstallCancelToken(),
      onProgress: (_) {},
    );
    expect(outcome.ok, isFalse);
    expect(outcome.error, contains('could not be checked'));
    expect(requests, 0);
  });

  test('cancel stops the download and starts no helper', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_cancel');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final appDir = Directory('${temp.path}/app')..createSync();
    final paths = _paths(support, cache);
    final bytes = _zipBytes();
    final update = _update(
      sha256: _sha256Hex(bytes),
      size: bytes.length,
    );
    var launched = false;
    final service = UpdateInstallService(
      httpClient: MockClient(
        (request) async => http.Response.bytes(bytes, 200),
      ),
      currentVersion: '0.0.3',
      platformKey: 'windows-x64',
      appDir: appDir,
      // FB Changed (20261221): the helper launcher now gets the helper path
      // and job path. The old line is kept, commented, for history.
      // launchHelper: (scriptPath, windows) async => launched = true,
      launchHelper: (helperPath, jobPath) async => launched = true,
      exitApp: (code) {},
    );
    final cancel = UpdateInstallCancelToken()..cancel();
    final outcome = await service.install(
      update,
      paths: paths,
      cancel: cancel,
      onProgress: (_) {},
    );
    expect(outcome.cancelled, isTrue);
    expect(outcome.ok, isFalse);
    expect(launched, isFalse);
    // FB Changed (20261225): the dashboard no longer creates a download folder,
    // so the test checks that it stays absent. The old line is kept, commented,
    // for history.
    // expect(Directory('${cache.path}/updates/download').listSync(), isEmpty);
    expect(Directory('${cache.path}/updates/download').existsSync(), isFalse);
  });

  // FB Changed (20261225): Cancel now stops before the installer copy starts,
  // because the installer window does the download and unpack. The old test is
  // kept, commented, for history.
  /*
  test('cancel after the download stops before unpacking', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_late');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final appDir = Directory('${temp.path}/app')..createSync();
    final paths = _paths(support, cache);
    final bytes = _zipBytes();
    final update = _update(
      sha256: _sha256Hex(bytes),
      size: bytes.length,
    );
    var launched = false;
    final service = UpdateInstallService(
      httpClient: MockClient(
        (request) async => http.Response.bytes(bytes, 200),
      ),
      currentVersion: '0.0.3',
      platformKey: 'windows-x64',
      appDir: appDir,
      // FB Changed (20261221): the helper launcher now gets the helper path
      // and job path. The old line is kept, commented, for history.
      // launchHelper: (scriptPath, windows) async => launched = true,
      launchHelper: (helperPath, jobPath) async => launched = true,
      exitApp: (code) {},
    );
    final cancel = UpdateInstallCancelToken();
    final outcome = await service.install(
      update,
      paths: paths,
      cancel: cancel,
      onProgress: (progress) {
        if (progress.stage == UpdateInstallStage.checking) {
          cancel.cancel();
        }
      },
    );
    expect(outcome.cancelled, isTrue);
    expect(launched, isFalse);
    expect(
      Directory('${support.path}/updates/waiting').existsSync(),
      isFalse,
    );
    expect(
      File('${support.path}/updates/pending_update.json').existsSync(),
      isFalse,
    );
  });
  */
  test('cancel after the installer copy stops before the installer starts',
      () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_late');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final appDir = Directory('${temp.path}/app')..createSync();
    File('${appDir.path}/tempest_dashboard.exe').writeAsStringSync('old');
    final paths = _paths(support, cache);
    final bytes = _zipBytes();
    final update = _update(
      sha256: _sha256Hex(bytes),
      size: bytes.length,
    );
    var launched = false;
    final service = UpdateInstallService(
      httpClient: MockClient(
        (request) async => http.Response.bytes(bytes, 200),
      ),
      currentVersion: '0.0.3',
      platformKey: 'windows-x64',
      appDir: appDir,
      launchHelper: (helperPath, jobPath) async => launched = true,
      exitApp: (code) {},
    );
    final cancel = UpdateInstallCancelToken();
    final outcome = await service.install(
      update,
      paths: paths,
      cancel: cancel,
      onProgress: (progress) {
        if (progress.stage == UpdateInstallStage.installing) {
          cancel.cancel();
        }
      },
    );
    expect(outcome.cancelled, isTrue);
    expect(launched, isFalse);
    expect(
      Directory('${support.path}/updates/waiting').existsSync(),
      isFalse,
    );
    expect(
      Directory('${support.path}/updates/installer').existsSync(),
      isFalse,
    );
    expect(
      File('${support.path}/updates/pending_update.json').existsSync(),
      isFalse,
    );
  });

  test('a Linux update writes the shell helper script', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_linux');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final appDir = Directory('${temp.path}/app')..createSync();
    File('${appDir.path}/tempest_dashboard').writeAsStringSync('old');
    final paths = _paths(support, cache);
    final bytes = _tarGzBytes();
    final update = _update(
      name: 'tempest-dashboard-0.0.4-linux-x64.tar.gz',
      sha256: _sha256Hex(bytes),
      size: bytes.length,
    );
    String? launched;
    final service = UpdateInstallService(
      httpClient: MockClient(
        (request) async => http.Response.bytes(bytes, 200),
      ),
      currentVersion: '0.0.3',
      platformKey: 'linux-x64',
      appDir: appDir,
      // FB Changed (20261221): the helper launcher now gets the helper app
      // path and the job file path. The old lines are kept, commented, for
      // history.
      // launchHelper: (scriptPath, windows) async {
      //   launched = scriptPath;
      // },
      // FB Changed (20261225): the fake installer writes the ready marker like
      // the real installer window does after its first frame. The old launcher
      // lines are kept, commented, for history.
      // launchHelper: (helperPath, jobPath) async {
      //   launched = helperPath;
      // },
      launchHelper: (helperPath, jobPath) async {
        launched = helperPath;
        File(installerReadyMarkerPath(File(jobPath).parent.path))
            .writeAsStringSync('ready');
      },
      exitApp: (code) {},
    );
    final outcome = await service.install(
      update,
      paths: paths,
      cancel: UpdateInstallCancelToken(),
      onProgress: (_) {},
    );
    expect(outcome.ok, isTrue);
    // FB Changed (20261221): the Linux update now starts the new app's
    // Flutter helper, not a shell script. The old lines are kept, commented,
    // for history.
    // expect(launched, endsWith('apply_update.sh'));
    expect(launched, endsWith('tempest_dashboard'));
    // final script = File('${support.path}/updates/apply_update.sh')
    //     .readAsStringSync();
    // expect(script, startsWith('#!/bin/sh'));
    // expect(script, contains('cp -a "\$NEW_DIR"/. "\$APP_DIR"/'));
    expect(
      File('${support.path}/updates/apply_update.sh').existsSync(),
      isFalse,
    );
    final pendingJob = jsonDecode(
      File('${support.path}/updates/pending_update.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(pendingJob['executable'], 'tempest_dashboard');
    expect(pendingJob['pid'], isA<int>());
    expect(pendingJob['errorFile'], endsWith('update_error.txt'));
    // FB Changed (20261225): the job now points at the waiting folder, because
    // the installer process unpacks the new version there after the download.
    // The old unpacked folder check is kept, commented, for history.
    // expect(
    //   pendingJob['waiting'],
    //   endsWith('tempest-dashboard-0.0.4-linux-x64'),
    // );
    expect(pendingJob['waiting'], endsWith('waiting'));
    expect(pendingJob['platformKey'], 'linux-x64');
    expect(pendingJob['downloadUrl'], contains('linux-x64.tar.gz'));
    expect(
      File('${support.path}/updates/installer/tempest_dashboard').existsSync(),
      isTrue,
    );
  });

  test('Android install hands the checked APK to the system installer',
      () async {
    final temp = Directory.systemTemp.createTempSync('tempest_install_apk');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final paths = _paths(support, cache);
    final bytes = <int>[1, 2, 3, 4, 5];
    final update = _update(
      name: 'tempest-dashboard-0.0.4-android.apk',
      sha256: _sha256Hex(bytes),
      size: bytes.length,
    );
    String? handedPath;
    final service = UpdateInstallService(
      httpClient: MockClient(
        (request) async => http.Response.bytes(bytes, 200),
      ),
      currentVersion: '0.0.3',
      platformKey: 'android',
      androidInstall: (path) async {
        handedPath = path;
        return 'opened';
      },
    );
    final outcome = await service.install(
      update,
      paths: paths,
      cancel: UpdateInstallCancelToken(),
      onProgress: (_) {},
    );
    expect(outcome.ok, isTrue);
    expect(outcome.message, 'Tap Install on the next screen.');
    expect(handedPath, endsWith('tempest-dashboard-0.0.4-android.apk'));
    expect(File(handedPath!).existsSync(), isTrue);

    final permission = UpdateInstallService(
      httpClient: MockClient(
        (request) async => http.Response.bytes(bytes, 200),
      ),
      currentVersion: '0.0.3',
      platformKey: 'android',
      androidInstall: (path) async => 'permission',
    );
    final denied = await permission.install(
      update,
      paths: paths,
      cancel: UpdateInstallCancelToken(),
      onProgress: (_) {},
    );
    expect(denied.ok, isFalse);
    expect(denied.error, contains('Allow installs'));
  });

  test('the controller shows install progress, success and errors', () async {
    final support = Directory.systemTemp.createTempSync('tempest_install_ctl');
    addTearDown(() => support.deleteSync(recursive: true));
    final fake = _FakeInstallService();
    final controller = AppController(
      paths: _paths(support, support),
      bundle: rootBundle,
      updateClient: UpdateClient(
        httpClient: MockClient((request) async => http.Response('{}', 500)),
        currentVersion: appVersion,
        platformKey: 'windows-x64',
      ),
      updateCache: UpdateCache(File('${support.path}/updates/update_check.json')),
      updateInstaller: fake,
    );
    addTearDown(controller.dispose);
    controller.availableUpdate = _update();

    final pending = controller.installUpdate();
    await Future<void>.delayed(Duration.zero);
    expect(fake.called, isTrue);
    expect(controller.updateInstalling, isTrue);
    expect(controller.updateInstallStage, 'Downloading… 50%');
    expect(controller.updateInstallProgress, 0.5);

    fake.completer.complete(const UpdateInstallOutcome.ok(restarting: true));
    await pending;
    expect(controller.updateInstalling, isFalse);
    expect(controller.updateInstallRestarting, isTrue);
    expect(controller.updateInstallError, isNull);

    // A failed install keeps the reason for the dialog and Settings.
    final failing = _FakeInstallService();
    final second = AppController(
      paths: _paths(support, support),
      bundle: rootBundle,
      updateClient: UpdateClient(
        httpClient: MockClient((request) async => http.Response('{}', 500)),
        currentVersion: appVersion,
        platformKey: 'windows-x64',
      ),
      updateCache: UpdateCache(File('${support.path}/updates/update_check.json')),
      updateInstaller: failing,
    );
    addTearDown(second.dispose);
    second.availableUpdate = _update();
    final secondPending = second.installUpdate();
    await Future<void>.delayed(Duration.zero);
    failing.completer.complete(
      const UpdateInstallOutcome.failed('No internet connection.'),
    );
    await secondPending;
    expect(second.updateInstallError, 'No internet connection.');
    expect(second.updateInstallRestarting, isFalse);
  });

  test('the controller cancel sets the token and clears the state', () async {
    final support = Directory.systemTemp.createTempSync('tempest_install_stop');
    addTearDown(() => support.deleteSync(recursive: true));
    final fake = _FakeInstallService();
    final controller = AppController(
      paths: _paths(support, support),
      bundle: rootBundle,
      updateClient: UpdateClient(
        httpClient: MockClient((request) async => http.Response('{}', 500)),
        currentVersion: appVersion,
        platformKey: 'windows-x64',
      ),
      updateCache: UpdateCache(File('${support.path}/updates/update_check.json')),
      updateInstaller: fake,
    );
    addTearDown(controller.dispose);
    controller.availableUpdate = _update();
    final pending = controller.installUpdate();
    await Future<void>.delayed(Duration.zero);
    controller.cancelUpdateInstall();
    expect(fake.token!.isCancelled, isTrue);
    fake.completer.complete(const UpdateInstallOutcome.cancelled());
    await pending;
    expect(controller.updateInstalling, isFalse);
    expect(controller.updateInstallError, isNull);
    expect(controller.updateInstallMessage, isNull);
  });

  testWidgets('the update dialog shows progress, Cancel and Try again',
      (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_install_ui');
    addTearDown(() => support.deleteSync(recursive: true));
    final fake = _FakeInstallService();
    final controller = AppController(
      paths: _paths(support, support),
      bundle: rootBundle,
      updateClient: UpdateClient(
        httpClient: MockClient((request) async => http.Response('{}', 500)),
        currentVersion: appVersion,
        platformKey: 'windows-x64',
      ),
      updateCache: UpdateCache(File('${support.path}/updates/update_check.json')),
      updateInstaller: fake,
    );
    addTearDown(controller.dispose);
    final update = _update();
    controller.availableUpdate = update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateDialog(update: update, controller: controller),
        ),
      ),
    );
    // FB Changed (20261220): Install update is Yes now. The old lines are kept,
    // commented, for history.
    // expect(find.text('Install update'), findsOneWidget);
    // await tester.tap(find.text('Install update'));
    expect(find.text('Yes'), findsOneWidget);
    await tester.tap(find.text('Yes'));
    await tester.pump();
    expect(find.text('Downloading… 50%'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    fake.completer.complete(
      const UpdateInstallOutcome.failed('No internet connection.'),
    );
    await tester.pumpAndSettle();
    expect(find.text('No internet connection.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Open release page'), findsOneWidget);
  });

  // FB Changed (20261229): Android install uses the same prompt cancel and
  // opens no installer. This test is new.
  test('Android cancel stops a stalled download and opens no installer',
      () async {
    final temp =
        Directory.systemTemp.createTempSync('tempest_install_android_stop');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/support')..createSync();
    final cache = Directory('${temp.path}/cache')..createSync();
    final paths = _paths(support, cache);
    final bytes = List<int>.generate(32, (index) => index);
    final client = _StalledBodyClient(bytes: bytes);
    addTearDown(client.close);
    var opened = false;
    final service = UpdateInstallService(
      httpClient: client,
      currentVersion: '0.0.3',
      platformKey: 'android',
      androidInstall: (path) async {
        opened = true;
        return 'opened';
      },
      exitApp: (code) {},
      launchHelper: (helperPath, jobPath) async {},
    );
    final update = _update(
      name: 'tempest-dashboard-0.0.4-android.apk',
      sha256: 'a' * 64,
      size: 0,
    );
    final cancel = UpdateInstallCancelToken();
    final stopwatch = Stopwatch()..start();
    final outcome = await service
        .install(
          update,
          paths: paths,
          cancel: cancel,
          onProgress: (progress) {
            if (progress.stage == UpdateInstallStage.downloading &&
                (progress.received ?? 0) > 0 &&
                !cancel.isCancelled) {
              cancel.cancel();
            }
          },
        )
        .timeout(const Duration(seconds: 2));
    expect(outcome.cancelled, isTrue);
    expect(outcome.ok, isFalse);
    expect(opened, isFalse);
    expect(stopwatch.elapsedMilliseconds, lessThan(1000));
  });
}
