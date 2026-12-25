// Tempest Dashboard
// FB Changed (20261221): added tests for the script-free updater. They cover
// job reading, waiting for the old app, the backup and copy without userdata,
// restore on failure, and the Flutter updater window.

import 'dart:async';
// FB Changed (20261221): the JSON import is not needed in this test file. The
// old line is kept, commented, for history.
// import 'dart:convert';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261224): the started marker test checks that the marker holds
// the running appVersion.
import 'package:tempest_dashboard/core/app_info.dart';
// FB Changed (20261225): the installer step log test attaches the app log.
import 'package:tempest_dashboard/core/log.dart';
import 'package:tempest_dashboard/data/update/update_applier.dart';
// FB Changed (20261225): the ready marker test uses the shared path function.
import 'package:tempest_dashboard/data/update/update_installer.dart';
import 'package:tempest_dashboard/ui/update/update_helper_app.dart';

void main() {
  test('an update job reads the saved fields and rejects broken entries', () {
    // FB Changed (20261221): the job uses the real app folder layout
    // (app/userdata/updates) so the layout check can pass on every platform.
    final temp = Directory.systemTemp.createTempSync('tempest_job_read');
    addTearDown(() => temp.deleteSync(recursive: true));
    final appDir = Directory('${temp.path}/app')..createSync();
    final updates = Directory('${appDir.path}/userdata/updates')
      ..createSync(recursive: true);
    final waiting = Directory(
      '${updates.path}/waiting/tempest-dashboard-0.0.8',
    )..createSync(recursive: true);
    final backup = Directory('${updates.path}/backup');
    final errorFile = File('${updates.path}/update_error.txt');
    final job = UpdateJob.fromJson(<String, dynamic>{
      'version': '0.0.8',
      'waiting': waiting.path,
      'backup': backup.path,
      'appDir': appDir.path,
      'errorFile': errorFile.path,
      'executable': 'tempest_dashboard.exe',
      'pid': 4321,
    });
    expect(job, isNotNull);
    expect(job!.version, '0.0.8');
    expect(job.pid, 4321);
    expect(job.executable, 'tempest_dashboard.exe');
    expect(job.waitingDir, waiting.path);
    final roundTrip = UpdateJob.fromJson(job.toJson());
    expect(roundTrip, isNotNull);
    expect(roundTrip!.toJson(), job.toJson());
    expect(UpdateJob.fromJson(<String, dynamic>{'version': '0.0.8'}), isNull);
    expect(UpdateJob.fromJson('bad'), isNull);
    // FB Changed (20261221): a job outside the expected folder layout is
    // rejected before it can change any file.
    final badWaiting = Map<String, dynamic>.from(job.toJson())
      ..['waiting'] = '${temp.path}/elsewhere';
    expect(UpdateJob.fromJson(badWaiting), isNull);
    final badBackup = Map<String, dynamic>.from(job.toJson())
      ..['backup'] = '${updates.path}/other';
    expect(UpdateJob.fromJson(badBackup), isNull);
    final badExecutable = Map<String, dynamic>.from(job.toJson())
      ..['executable'] = '../evil.exe';
    expect(UpdateJob.fromJson(badExecutable), isNull);
    final relative = Map<String, dynamic>.from(job.toJson())
      ..['appDir'] = 'relative/app';
    expect(UpdateJob.fromJson(relative), isNull);
  });

  test('the new app environment drops the helper job path and adds its id',
      () {
    final env = newAppEnvironment(
      parent: const <String, String>{
        'PATH': '/bin',
        'tempest_update_job': 'job.json',
        'TEMPEST_UPDATE_JOB': 'job.json',
      },
      helperPid: 4321,
    );
    expect(env['PATH'], '/bin');
    expect(env.containsKey('TEMPEST_UPDATE_JOB'), isFalse);
    expect(env.containsKey('tempest_update_job'), isFalse);
    expect(env[updateHelperPidEnv], '4321');
  });

  test('waitForProcessExit waits until the helper is gone', () async {
    var checks = 0;
    final result = await waitForProcessExit(
      4321,
      timeout: const Duration(seconds: 1),
      pollInterval: Duration.zero,
      processAlive: (targetPid) async {
        checks++;
        return checks < 3;
      },
    );
    expect(result, isTrue);
    expect(checks, 3);
  });

  test('the applier waits, backs up, copies new files and keeps userdata',
      () async {
    final temp = Directory.systemTemp.createTempSync('tempest_applier_ok');
    addTearDown(() => temp.deleteSync(recursive: true));
    final appDir = Directory('${temp.path}/app')..createSync();
    File('${appDir.path}/tempest_dashboard.exe').writeAsStringSync('old exe');
    Directory('${appDir.path}/data').createSync();
    File('${appDir.path}/data/old.txt').writeAsStringSync('old data');
    final userdata = Directory('${appDir.path}/userdata')..createSync();
    File('${userdata.path}/profile.json').writeAsStringSync('keep');
    final updates = Directory('${userdata.path}/updates')..createSync();
    final waiting = Directory('${updates.path}/waiting/new')
      ..createSync(recursive: true);
    File('${waiting.path}/tempest_dashboard.exe').writeAsStringSync('new exe');
    Directory('${waiting.path}/data').createSync();
    File('${waiting.path}/data/new.txt').writeAsStringSync('new data');
    Directory('${waiting.path}/userdata').createSync();
    File('${waiting.path}/userdata/bad.txt').writeAsStringSync('do not copy');
    final backup = Directory('${updates.path}/backup');
    final errorFile = File('${updates.path}/update_error.txt');
    final job = UpdateJob(
      version: '0.0.8',
      waitingDir: waiting.path,
      backupDir: backup.path,
      appDir: appDir.path,
      errorFile: errorFile.path,
      executable: 'tempest_dashboard.exe',
      pid: 4321,
    );
    final stages = <UpdateApplyStage>[];
    var aliveChecks = 0;
    String? launchedExe;
    String? launchedDir;
    final applier = UpdateApplier(
      job: job,
      onStage: stages.add,
      // FB Changed (20261224): the new app process stays alive for the start
      // check, and the launch writer below returns its process id. The old
      // callback and launch lines are kept, commented, for history.
      // processAlive: (pid) async {
      //   aliveChecks++;
      //   return aliveChecks < 3;
      // },
      // launchApp: (exe, dir) async {
      //   launchedExe = exe;
      //   launchedDir = dir;
      // },
      processAlive: (pid) async {
        if (pid == 4321) {
          aliveChecks++;
          return aliveChecks < 3;
        }
        return true;
      },
      launchApp: (exe, dir) async {
        launchedExe = exe;
        launchedDir = dir;
        // FB Changed (20261224): write the started marker like the new app does
        // after its first frame, then return the new process id.
        File('${updates.path}/$updateStartedMarkerName')
            .writeAsStringSync(job.version);
        return 9999;
      },
      makeExecutable: (path) async {},
      // FB Changed (20261224): this test checks the happy path, so the short
      // start check has no settle wait.
      startupSettle: Duration.zero,
      pollInterval: Duration.zero,
    );
    await applier.run();
    expect(aliveChecks, 3);
    expect(stages, <UpdateApplyStage>[
      UpdateApplyStage.waiting,
      UpdateApplyStage.backingUp,
      UpdateApplyStage.copying,
      UpdateApplyStage.starting,
      UpdateApplyStage.done,
    ]);
    expect(
      File('${appDir.path}/tempest_dashboard.exe').readAsStringSync(),
      'new exe',
    );
    expect(File('${appDir.path}/data/new.txt').readAsStringSync(), 'new data');
    expect(File('${appDir.path}/data/old.txt').readAsStringSync(), 'old data');
    expect(File('${userdata.path}/profile.json').readAsStringSync(), 'keep');
    expect(File('${userdata.path}/bad.txt').existsSync(), isFalse);
    expect(
      File('${backup.path}/tempest_dashboard.exe').readAsStringSync(),
      'old exe',
    );
    expect(File('${backup.path}/data/old.txt').readAsStringSync(), 'old data');
    expect(Directory('${backup.path}/userdata').existsSync(), isFalse);
    expect(launchedExe, endsWith('tempest_dashboard.exe'));
    expect(launchedDir, appDir.path);
    expect(errorFile.existsSync(), isFalse);
  });

  test('a failed start puts the old app files back and writes a note',
      () async {
    final temp = Directory.systemTemp.createTempSync('tempest_applier_fail');
    addTearDown(() => temp.deleteSync(recursive: true));
    final appDir = Directory('${temp.path}/app')..createSync();
    File('${appDir.path}/tempest_dashboard.exe').writeAsStringSync('old exe');
    Directory('${appDir.path}/data').createSync();
    File('${appDir.path}/data/old.txt').writeAsStringSync('old data');
    final userdata = Directory('${appDir.path}/userdata')..createSync();
    File('${userdata.path}/profile.json').writeAsStringSync('keep');
    final updates = Directory('${userdata.path}/updates')..createSync();
    final waiting = Directory('${updates.path}/waiting/new')
      ..createSync(recursive: true);
    File('${waiting.path}/tempest_dashboard.exe').writeAsStringSync('new exe');
    Directory('${waiting.path}/data').createSync();
    File('${waiting.path}/data/new.txt').writeAsStringSync('new data');
    final backup = Directory('${updates.path}/backup');
    final errorFile = File('${updates.path}/update_error.txt');
    final job = UpdateJob(
      version: '0.0.8',
      waitingDir: waiting.path,
      backupDir: backup.path,
      appDir: appDir.path,
      errorFile: errorFile.path,
      executable: 'tempest_dashboard.exe',
      pid: 4321,
    );
    final applier = UpdateApplier(
      job: job,
      processAlive: (pid) async => false,
      // FB Changed (20261224): the launcher now returns int?, so the throwing
      // closure has a block body. The old line is kept, commented, for history.
      // launchApp: (exe, dir) async => throw StateError('boom'),
      launchApp: (exe, dir) async {
        throw StateError('boom');
      },
      makeExecutable: (path) async {},
      pollInterval: Duration.zero,
    );
    await expectLater(
      applier.run(),
      throwsA(
        isA<UpdateApplyException>().having(
          (error) => error.message,
          'message',
          'The update could not start. The old version was kept.',
        ),
      ),
    );
    expect(
      File('${appDir.path}/tempest_dashboard.exe').readAsStringSync(),
      'old exe',
    );
    expect(File('${appDir.path}/data/old.txt').readAsStringSync(), 'old data');
    expect(File('${appDir.path}/data/new.txt').existsSync(), isFalse);
    expect(File('${userdata.path}/profile.json').readAsStringSync(), 'keep');
    expect(
      File('${backup.path}/tempest_dashboard.exe').readAsStringSync(),
      'old exe',
    );
    expect(
      errorFile.readAsStringSync(),
      'The update could not start. The old version was kept.',
    );
  });

  test('a missing waiting folder gives a plain error and a note', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_applier_miss');
    addTearDown(() => temp.deleteSync(recursive: true));
    final appDir = Directory('${temp.path}/app')..createSync();
    // FB Changed (20261221): the missing waiting folder sits in the normal
    // app/userdata/updates layout so the job layout check passes. The old
    // paths are kept, commented, for history.
    // final errorFile = File('${temp.path}/updates/update_error.txt');
    // waitingDir: '${temp.path}/missing',
    // backupDir: '${temp.path}/backup',
    final updates = Directory('${appDir.path}/userdata/updates');
    final errorFile = File('${updates.path}/update_error.txt');
    final job = UpdateJob(
      version: '0.0.8',
      waitingDir: '${updates.path}/waiting/missing',
      backupDir: '${updates.path}/backup',
      appDir: appDir.path,
      errorFile: errorFile.path,
      executable: 'tempest_dashboard.exe',
      pid: 4321,
    );
    final applier = UpdateApplier(
      job: job,
      processAlive: (pid) async => false,
      // FB Changed (20261224): the launcher now returns int?. The old line is
      // kept, commented, for history.
      // launchApp: (exe, dir) async {},
      launchApp: (exe, dir) async => null,
      makeExecutable: (path) async {},
      pollInterval: Duration.zero,
    );
    await expectLater(
      applier.run(),
      throwsA(isA<UpdateApplyException>()),
    );
    expect(
      errorFile.readAsStringSync(),
      contains('The update files were not found.'),
    );
  });

  // FB Changed (20261224): the new version starts but exits before it writes
  // the started marker. The helper must stop it if needed, put the old files
  // back and write a plain error note.
  test('a new version that exits before it starts is rolled back', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_applier_crash');
    addTearDown(() => temp.deleteSync(recursive: true));
    final appDir = Directory('${temp.path}/app')..createSync();
    File('${appDir.path}/tempest_dashboard.exe').writeAsStringSync('old exe');
    Directory('${appDir.path}/data').createSync();
    File('${appDir.path}/data/old.txt').writeAsStringSync('old data');
    final userdata = Directory('${appDir.path}/userdata')..createSync();
    File('${userdata.path}/profile.json').writeAsStringSync('keep');
    final updates = Directory('${userdata.path}/updates')..createSync();
    final waiting = Directory('${updates.path}/waiting/new')
      ..createSync(recursive: true);
    File('${waiting.path}/tempest_dashboard.exe').writeAsStringSync('new exe');
    Directory('${waiting.path}/data').createSync();
    File('${waiting.path}/data/new.txt').writeAsStringSync('new data');
    final backup = Directory('${updates.path}/backup');
    final errorFile = File('${updates.path}/update_error.txt');
    final job = UpdateJob(
      version: '0.0.8',
      waitingDir: waiting.path,
      backupDir: backup.path,
      appDir: appDir.path,
      errorFile: errorFile.path,
      executable: 'tempest_dashboard.exe',
      pid: 4321,
    );
    final applier = UpdateApplier(
      job: job,
      processAlive: (pid) async => false,
      launchApp: (exe, dir) async => 7777,
      makeExecutable: (path) async {},
      startupTimeout: const Duration(seconds: 1),
      startupSettle: Duration.zero,
      pollInterval: Duration.zero,
    );
    await expectLater(
      applier.run(),
      throwsA(
        isA<UpdateApplyException>().having(
          (error) => error.message,
          'message',
          'The new version did not start. The old version was kept.',
        ),
      ),
    );
    expect(
      File('${appDir.path}/tempest_dashboard.exe').readAsStringSync(),
      'old exe',
    );
    expect(File('${appDir.path}/data/old.txt').readAsStringSync(), 'old data');
    expect(File('${appDir.path}/data/new.txt').existsSync(), isFalse);
    expect(File('${userdata.path}/profile.json').readAsStringSync(), 'keep');
    expect(
      errorFile.readAsStringSync(),
      'The new version did not start. The old version was kept.',
    );
  });

  // FB Changed (20261224): the new version starts but never writes the started
  // marker. The helper stops it, puts the backup back and writes a note.
  test('a new version that never confirms its start is stopped and rolled back',
      () async {
    final temp = Directory.systemTemp.createTempSync('tempest_applier_hang');
    addTearDown(() => temp.deleteSync(recursive: true));
    final appDir = Directory('${temp.path}/app')..createSync();
    File('${appDir.path}/tempest_dashboard.exe').writeAsStringSync('old exe');
    Directory('${appDir.path}/data').createSync();
    File('${appDir.path}/data/old.txt').writeAsStringSync('old data');
    final userdata = Directory('${appDir.path}/userdata')..createSync();
    File('${userdata.path}/profile.json').writeAsStringSync('keep');
    final updates = Directory('${userdata.path}/updates')..createSync();
    final waiting = Directory('${updates.path}/waiting/new')
      ..createSync(recursive: true);
    File('${waiting.path}/tempest_dashboard.exe').writeAsStringSync('new exe');
    Directory('${waiting.path}/data').createSync();
    File('${waiting.path}/data/new.txt').writeAsStringSync('new data');
    final backup = Directory('${updates.path}/backup');
    final errorFile = File('${updates.path}/update_error.txt');
    final job = UpdateJob(
      version: '0.0.8',
      waitingDir: waiting.path,
      backupDir: backup.path,
      appDir: appDir.path,
      errorFile: errorFile.path,
      executable: 'tempest_dashboard.exe',
      pid: 4321,
    );
    var newAlive = true;
    var stoppedPid = 0;
    final applier = UpdateApplier(
      job: job,
      processAlive: (pid) async {
        if (pid == 4321) {
          return false;
        }
        return newAlive;
      },
      launchApp: (exe, dir) async => 7777,
      killProcess: (pid) async {
        stoppedPid = pid;
        newAlive = false;
        return true;
      },
      makeExecutable: (path) async {},
      startupTimeout: const Duration(milliseconds: 30),
      startupSettle: Duration.zero,
      pollInterval: const Duration(milliseconds: 2),
    );
    await expectLater(
      applier.run(),
      throwsA(
        isA<UpdateApplyException>().having(
          (error) => error.message,
          'message',
          'The new version did not start. The old version was kept.',
        ),
      ),
    );
    expect(stoppedPid, 7777);
    expect(
      File('${appDir.path}/tempest_dashboard.exe').readAsStringSync(),
      'old exe',
    );
    expect(File('${appDir.path}/data/old.txt').readAsStringSync(), 'old data');
    expect(File('${appDir.path}/data/new.txt').existsSync(), isFalse);
    expect(File('${userdata.path}/profile.json').readAsStringSync(), 'keep');
    expect(
      errorFile.readAsStringSync(),
      'The new version did not start. The old version was kept.',
    );
  });

  // FB Changed (20261224): the new version writes the started marker but then
  // stops during the short live check. The helper puts the old files back.
  test('a new version that stops soon after it starts is rolled back', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_applier_stop');
    addTearDown(() => temp.deleteSync(recursive: true));
    final appDir = Directory('${temp.path}/app')..createSync();
    File('${appDir.path}/tempest_dashboard.exe').writeAsStringSync('old exe');
    Directory('${appDir.path}/data').createSync();
    File('${appDir.path}/data/old.txt').writeAsStringSync('old data');
    final userdata = Directory('${appDir.path}/userdata')..createSync();
    File('${userdata.path}/profile.json').writeAsStringSync('keep');
    final updates = Directory('${userdata.path}/updates')..createSync();
    final waiting = Directory('${updates.path}/waiting/new')
      ..createSync(recursive: true);
    File('${waiting.path}/tempest_dashboard.exe').writeAsStringSync('new exe');
    Directory('${waiting.path}/data').createSync();
    File('${waiting.path}/data/new.txt').writeAsStringSync('new data');
    final backup = Directory('${updates.path}/backup');
    final errorFile = File('${updates.path}/update_error.txt');
    final job = UpdateJob(
      version: '0.0.8',
      waitingDir: waiting.path,
      backupDir: backup.path,
      appDir: appDir.path,
      errorFile: errorFile.path,
      executable: 'tempest_dashboard.exe',
      pid: 4321,
    );
    var newAliveChecks = 0;
    final applier = UpdateApplier(
      job: job,
      processAlive: (pid) async {
        if (pid == 4321) {
          return false;
        }
        newAliveChecks++;
        return newAliveChecks < 4;
      },
      launchApp: (exe, dir) async {
        File('${updates.path}/$updateStartedMarkerName')
            .writeAsStringSync(job.version);
        return 7777;
      },
      makeExecutable: (path) async {},
      startupTimeout: const Duration(seconds: 1),
      startupSettle: const Duration(seconds: 1),
      pollInterval: const Duration(milliseconds: 2),
    );
    await expectLater(
      applier.run(),
      throwsA(
        isA<UpdateApplyException>().having(
          (error) => error.message,
          'message',
          'The new version stopped soon after it started. The old version was kept.',
        ),
      ),
    );
    expect(
      File('${appDir.path}/tempest_dashboard.exe').readAsStringSync(),
      'old exe',
    );
    expect(File('${appDir.path}/data/old.txt').readAsStringSync(), 'old data');
    expect(File('${appDir.path}/data/new.txt').existsSync(), isFalse);
    expect(File('${userdata.path}/profile.json').readAsStringSync(), 'keep');
    expect(
      errorFile.readAsStringSync(),
      'The new version stopped soon after it started. The old version was kept.',
    );
    // FB Changed (20261224): the helper removes the start marker left by the
    // failed start, so an older app version cannot leave a stale file behind.
    expect(
      File('${updates.path}/$updateStartedMarkerName').existsSync(),
      isFalse,
    );
  });

  // FB Changed (20261224): the new app writes the started marker only when a
  // pending update exists, and the marker holds appVersion.
  test('the new app writes the started marker for a pending update', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_start_marker');
    addTearDown(() => temp.deleteSync(recursive: true));
    final support = Directory('${temp.path}/userdata')..createSync();
    final updates = Directory('${support.path}/updates')..createSync();
    final pending = File('${updates.path}/pending_update.json')
      ..writeAsStringSync('{"version":"0.0.8"}');
    await markUpdateStarted(support);
    final marker = File('${updates.path}/$updateStartedMarkerName');
    expect(marker.existsSync(), isTrue);
    expect(marker.readAsStringSync(), appVersion);
    pending.deleteSync();
    marker.deleteSync();
    await markUpdateStarted(support);
    expect(marker.existsSync(), isFalse);
  });

  testWidgets('the updater window shows steps and closes on success',
      (WidgetTester tester) async {
    final completer = Completer<void>();
    var closed = false;
    await tester.pumpWidget(
      UpdateHelperApp(
        jobPath: 'job.json',
        finishDelay: Duration.zero,
        // FB Changed (20261224): this test checks the steps and the close, not
        // the visible time, so the shortest time is zero here.
        minimumVisibleDuration: Duration.zero,
        closeApp: () => closed = true,
        runJob: (path, onStage) async {
          onStage(UpdateApplyStage.backingUp);
          await completer.future;
        },
      ),
    );
    await tester.pump();
    // FB Changed (20261225): the window now says Installing, because it is the
    // separate installer process. The old title check is kept, commented, for
    // history.
    // expect(find.text('Updating Tempest Dashboard'), findsOneWidget);
    expect(find.text('Installing Tempest Dashboard'), findsOneWidget);
    expect(find.text('Backing up the current version…'), findsOneWidget);
    completer.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(closed, isTrue);
  });

  // FB Changed (20261224): the updater window must stay visible for its
  // shortest time before it closes, so a fast update on Windows is seen.
  testWidgets('the updater window stays visible for the minimum time',
      (WidgetTester tester) async {
    var closed = false;
    await tester.pumpWidget(
      UpdateHelperApp(
        jobPath: 'job.json',
        finishDelay: Duration.zero,
        closeApp: () => closed = true,
        runJob: (path, onStage) async {
          onStage(UpdateApplyStage.done);
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(closed, isFalse);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(closed, isTrue);
  });

  testWidgets('the updater window shows an error and a Close button',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      UpdateHelperApp(
        jobPath: 'job.json',
        closeApp: () {},
        runJob: (path, onStage) async {
          throw const UpdateApplyException('The update could not be copied.');
        },
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('The update could not be copied.'), findsOneWidget);
    expect(find.byKey(const Key('update-helper-close')), findsOneWidget);
  });

  // FB Changed (20261225): the installer job carries the release file details
  // and rejects an unsafe address, hash or file name.
  test('an update job reads the download details and rejects bad ones', () {
    final temp = Directory.systemTemp.createTempSync('tempest_job_fields');
    addTearDown(() => temp.deleteSync(recursive: true));
    final sep = Platform.pathSeparator;
    final appDir = '${temp.path}${sep}app';
    final updates = '$appDir${sep}userdata${sep}updates';
    final base = <String, dynamic>{
      'version': '0.7.3',
      'waiting': '$updates${sep}waiting',
      'backup': '$updates${sep}backup',
      'appDir': appDir,
      'errorFile': '$updates${sep}update_error.txt',
      'executable': 'tempest_dashboard.exe',
      'pid': 1234,
    };
    expect(UpdateJob.fromJson(base), isNotNull);
    final good = <String, dynamic>{
      ...base,
      'downloadUrl': 'https://github.com/blainejt/TempestDashboard/releases/'
          'download/v0.7.3/tempest-dashboard-0.7.3-windows-x64.zip',
      'sha256': 'a' * 64,
      'assetSize': 1024,
      'assetName': 'tempest-dashboard-0.7.3-windows-x64.zip',
      'platformKey': 'windows-x64',
    };
    final job = UpdateJob.fromJson(good);
    expect(job, isNotNull);
    expect(job!.hasDownload, isTrue);
    expect(job.downloadUrl, contains('v0.7.3'));
    expect(job.sha256, 'a' * 64);
    expect(job.assetSize, 1024);
    expect(job.platformKey, 'windows-x64');
    expect(
      job.withWaitingDir('$updates${sep}waiting${sep}root').waitingDir,
      endsWith('root'),
    );
    expect(
      UpdateJob.fromJson(<String, dynamic>{
        ...good,
        'downloadUrl': 'http://example.com/file.zip',
      }),
      isNull,
    );
    expect(
      UpdateJob.fromJson(<String, dynamic>{...good, 'sha256': 'not-a-hash'}),
      isNull,
    );
    expect(
      UpdateJob.fromJson(<String, dynamic>{...good, 'assetName': '../x.zip'}),
      isNull,
    );
    expect(
      UpdateJob.fromJson(<String, dynamic>{...good, 'platformKey': 'android'}),
      isNull,
    );
    expect(
      UpdateJob.fromJson(<String, dynamic>{...good, 'assetSize': 0}),
      isNull,
    );
  });

  // FB Changed (20261225): the installer window shows the download percent and
  // the Installing label while the copy step runs.
  testWidgets('the installer window shows download progress and the install step',
      (WidgetTester tester) async {
    final downloadWait = Completer<void>();
    final copyWait = Completer<void>();
    await tester.pumpWidget(
      UpdateHelperApp(
        jobPath: 'job.json',
        finishDelay: Duration.zero,
        minimumVisibleDuration: const Duration(minutes: 5),
        closeApp: () {},
        runJob: (path, onStage) async {
          onStage(UpdateApplyStage.downloading, fraction: 0.42);
          await downloadWait.future;
          onStage(UpdateApplyStage.copying);
          await copyWait.future;
        },
      ),
    );
    await tester.pump();
    expect(find.text('Installing Tempest Dashboard'), findsOneWidget);
    expect(find.text('Downloading the new version… 42%'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, closeTo(0.42, 0.001));
    downloadWait.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text('Installing the new version…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    copyWait.complete();
  });

  // FB Changed (20261225): the installer writes the ready marker next to the
  // job file after its first frame, so the dashboard can close after the window
  // is on screen. The checking step names the SHA-256 check.
  testWidgets('the installer marks itself ready and names the SHA-256 check',
      (WidgetTester tester) async {
    final temp = Directory.systemTemp.createTempSync('tempest_helper_ready');
    // FB Changed (20261225): retry the delete, because a file handle can stay
    // busy for a moment on Windows. The old teardown line is kept, commented,
    // for history.
    // addTearDown(() => temp.deleteSync(recursive: true));
    addTearDown(() async {
      for (var i = 0; i < 20; i++) {
        try {
          if (temp.existsSync()) {
            temp.deleteSync(recursive: true);
          }
          return;
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
    });
    final updates = Directory('${temp.path}/updates')..createSync();
    final jobFile = File('${updates.path}/pending_update.json')
      ..writeAsStringSync('{}');
    final stageWait = Completer<void>();
    await tester.pumpWidget(
      UpdateHelperApp(
        jobPath: jobFile.path,
        finishDelay: Duration.zero,
        minimumVisibleDuration: Duration.zero,
        closeApp: () {},
        runJob: (path, onStage) async {
          onStage(UpdateApplyStage.checking);
          await stageWait.future;
        },
      ),
    );
    await tester.pump();
    final marker = File(installerReadyMarkerPath(updates.path));
    // FB Changed (20261225): wait for the whole marker write, not only for the
    // file to appear, so the read sees the ready text.
    var readyText = '';
    for (var i = 0; i < 40; i++) {
      try {
        if (marker.existsSync()) {
          readyText = marker.readAsStringSync();
          if (readyText == 'ready') {
            break;
          }
        }
      } on FileSystemException {
        readyText = '';
      }
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      });
      await tester.pump();
    }
    expect(readyText, 'ready');
    expect(find.text('Checking the SHA-256 value…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    stageWait.complete();
  });

  // FB Changed (20261225): each new installer step goes to the app log once,
  // including the first download step and the done step. Progress updates of
  // one step do not add more lines.
  testWidgets('the installer logs each new step once',
      (WidgetTester tester) async {
    final temp = Directory.systemTemp.createTempSync('tempest_helper_log');
    addTearDown(() async {
      for (var i = 0; i < 20; i++) {
        try {
          if (temp.existsSync()) {
            temp.deleteSync(recursive: true);
          }
          return;
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
    });
    final logs = Directory('${temp.path}${Platform.pathSeparator}logs')
      ..createSync(recursive: true);
    AppLog.instance.attach(logs);
    final stageWait = Completer<void>();
    await tester.pumpWidget(
      UpdateHelperApp(
        jobPath: 'job.json',
        finishDelay: Duration.zero,
        minimumVisibleDuration: Duration.zero,
        closeApp: () {},
        runJob: (path, onStage) async {
          onStage(UpdateApplyStage.downloading, fraction: 0.1);
          onStage(UpdateApplyStage.downloading, fraction: 0.6);
          onStage(UpdateApplyStage.checking);
          onStage(UpdateApplyStage.done);
          await stageWait.future;
        },
      ),
    );
    await tester.pump();
    final logFile = File('${logs.path}/tempest_dashboard.log');
    var text = '';
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      });
      await tester.pump();
      try {
        text = logFile.existsSync() ? logFile.readAsStringSync() : '';
      } on FileSystemException {
        text = '';
      }
      if (text.contains('Installer step: done')) {
        break;
      }
    }
    expect('Installer step: downloading'.allMatches(text).length, 1);
    expect('Installer step: checking'.allMatches(text).length, 1);
    expect('Installer step: done'.allMatches(text).length, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    stageWait.complete();
  });

  test('a job file with bad JSON gives null', () async {
    final temp = Directory.systemTemp.createTempSync('tempest_applier_json');
    addTearDown(() => temp.deleteSync(recursive: true));
    final file = File('${temp.path}/pending_update.json')
      ..writeAsStringSync('{not json');
    expect(await UpdateJob.read(file.path), isNull);
    expect(
      await UpdateJob.read('${temp.path}/missing.json'),
      isNull,
    );
  });
}
