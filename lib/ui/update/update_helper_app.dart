// Tempest Dashboard
// FB Changed (20261221): created this file. It is the Flutter window that runs
// while an update is applied. It replaces the old command and shell script
// helper. The window shows each step, reports an error in plain words with a
// Close button, and closes itself when the new app starts.

import 'dart:async';
import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/app_info.dart';
import '../../data/update/update_applier.dart';

/// FB Changed (20261221): runs one update job and reports each stage. Tests
/// pass their own runner so no real app files or processes are touched.
typedef UpdateJobRunner = Future<void> Function(
  String jobPath,
  void Function(UpdateApplyStage stage) onStage,
);

/// FB Changed (20261221): starts the app in updater mode for [jobPath]. The
/// window is small, centered and shows the update steps.
Future<void> runUpdateHelper(String jobPath) async {
  WidgetsFlutterBinding.ensureInitialized();
  await _prepareHelperWindow();
  runApp(UpdateHelperApp(jobPath: jobPath));
}

Future<void> _prepareHelperWindow() async {
  if (!Platform.isWindows && !Platform.isLinux) {
    return;
  }
  try {
    await windowManager.ensureInitialized();
    final options = WindowOptions(
      size: const Size(520, 310),
      minimumSize: const Size(460, 270),
      center: true,
      title: '$appName Updater',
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
  });

  final String jobPath;
  final UpdateJobRunner? runJob;
  final void Function()? closeApp;
  final Duration finishDelay;
  // FB Changed (20261224): the shortest time the updater window stays on
  // screen before it closes after a successful update.
  final Duration minimumVisibleDuration;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '$appName Updater',
      theme: ThemeData.dark(useMaterial3: true),
      home: UpdateHelperScreen(
        jobPath: jobPath,
        runJob: runJob,
        closeApp: closeApp,
        finishDelay: finishDelay,
        // FB Changed (20261224): pass the shortest visible time to the screen.
        minimumVisibleDuration: minimumVisibleDuration,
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
  });

  final String jobPath;
  final UpdateJobRunner? runJob;
  final void Function()? closeApp;
  final Duration finishDelay;
  // FB Changed (20261224): the shortest time the updater window stays on
  // screen before it closes after a successful update.
  final Duration minimumVisibleDuration;

  @override
  State<UpdateHelperScreen> createState() => _UpdateHelperScreenState();
}

class _UpdateHelperScreenState extends State<UpdateHelperScreen> {
  UpdateApplyStage? _stage;
  String? _error;
  bool _running = false;
  // FB Changed (20261224): completes after the shortest time the updater
  // window must stay visible. The timer is cancelled if the window shows an
  // error or closes, so no timer is left behind.
  final Completer<void> _minimumVisible = Completer<void>();
  Timer? _minimumTimer;

  @override
  void initState() {
    super.initState();
    // FB Changed (20261224): start the minimum visible timer as soon as the
    // screen is created, so this time covers the whole update.
    _minimumTimer = Timer(widget.minimumVisibleDuration, _stopMinimumWait);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_run());
    });
  }

  @override
  void dispose() {
    // FB Changed (20261224): a closed window does not leave a timer behind.
    _stopMinimumWait();
    super.dispose();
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
      _stage = UpdateApplyStage.waiting;
    });
    try {
      final runner = widget.runJob ?? _defaultRunJob;
      await runner(widget.jobPath, (stage) {
        if (!mounted) {
          return;
        }
        setState(() => _stage = stage);
      });
      if (!mounted) {
        return;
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
    }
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
        return 'Preparing the update…';
      case UpdateApplyStage.waiting:
        return 'Waiting for Tempest Dashboard to close…';
      case UpdateApplyStage.backingUp:
        return 'Backing up the current version…';
      case UpdateApplyStage.copying:
        return 'Copying the new version…';
      case UpdateApplyStage.starting:
        return 'Starting Tempest Dashboard…';
      case UpdateApplyStage.done:
        return 'Update complete. Starting Tempest Dashboard…';
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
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
                  error == null
                      ? Icons.system_update_alt_rounded
                      : Icons.warning_amber_rounded,
                  color: const Color(0xFFFFB347),
                  size: 44,
                ),
                const SizedBox(height: 14),
                Text(
                  'Updating $appName',
                  key: const Key('update-helper-title'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFE6F1FF),
                    fontSize: 21,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                if (error != null) ...<Widget>[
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
                    onPressed: _close,
                    child: const Text('Close'),
                  ),
                ] else ...<Widget>[
                  Text(
                    _stageLabel(_stage),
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
                      value: _stage == UpdateApplyStage.done ? 1 : null,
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
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
