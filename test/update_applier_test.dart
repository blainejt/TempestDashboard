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
import 'package:tempest_dashboard/data/update/update_applier.dart';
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
      processAlive: (pid) async {
        aliveChecks++;
        return aliveChecks < 3;
      },
      launchApp: (exe, dir) async {
        launchedExe = exe;
        launchedDir = dir;
      },
      makeExecutable: (path) async {},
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
      launchApp: (exe, dir) async => throw StateError('boom'),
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
      launchApp: (exe, dir) async {},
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
    expect(find.text('Updating Tempest Dashboard'), findsOneWidget);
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
