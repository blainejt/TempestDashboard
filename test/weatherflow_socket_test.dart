// Tempest Dashboard
// FB Changed (20261228): focused tests for the WeatherFlow socket connect
// failure paths, the nested error frame paths and the late error after onDone
// log path. The tests use a fake channel opener, so the real socket logic runs
// without a network.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/log.dart';
import 'package:tempest_dashboard/data/weatherflow/weatherflow_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

// FB Changed (20261228): fake WebSocket sink that records sent frames and lets
// a test fail the sink done future. The close future completes normally, so a
// test can still fail sink done after a close. This class is new.
class _FakeWebSocketSink implements WebSocketSink {
  final Completer<void> _done = Completer<void>();
  final List<Object?> sent = <Object?>[];

  bool get isDone => _done.isCompleted;

  @override
  Future<void> get done => _done.future;

  @override
  void add(Object? event) {
    sent.add(event);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<dynamic> stream) async {
    await stream.forEach(add);
  }

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {}

  // FB Changed (20261228): completes the sink done future with an error, so a
  // test can drive the connect failure path. This method is new.
  void completeDoneError(Object error) {
    if (!_done.isCompleted) {
      _done.completeError(error);
    }
  }
}

// FB Changed (20261228): fake WebSocket channel driven by a test. It keeps the
// ready and sink done futures separate, so a test can fail each one in any
// order. This class is new.
class _FakeWebSocketChannel implements WebSocketChannel {
  final StreamController<dynamic> _incoming = StreamController<dynamic>();
  final Completer<void> _ready = Completer<void>();
  final _FakeWebSocketSink _sink = _FakeWebSocketSink();
  int? _closeCode;

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  WebSocketSink get sink => _sink;

  @override
  Future<void> get ready => _ready.future;

  @override
  String? get protocol => null;

  @override
  int? get closeCode => _closeCode;

  @override
  String? get closeReason => null;

  // FB Changed (20261228): sent frames from the socket under test. This getter
  // is new.
  List<Object?> get sent => _sink.sent;

  // FB Changed (20261228): completes the ready future, so the socket sends its
  // listen frames and becomes live. This method is new.
  void completeReady() {
    if (!_ready.isCompleted) {
      _ready.complete();
    }
  }

  // FB Changed (20261228): completes the ready future with an error, so a test
  // can drive the ready connect failure path. This method is new.
  void completeReadyError(Object error) {
    if (!_ready.isCompleted) {
      _ready.completeError(error);
    }
  }

  // FB Changed (20261228): forwards a sink done error to the fake sink. This
  // method is new.
  void completeDoneError(Object error) {
    _sink.completeDoneError(error);
  }

  // FB Changed (20261228): adds a raw server frame to the channel stream. This
  // method is new.
  void addIncoming(String frame) {
    if (!_incoming.isClosed) {
      _incoming.add(frame);
    }
  }

  // FB Changed (20261228): adds a stream error to the channel stream. This
  // method is new.
  void addIncomingError(Object error) {
    if (!_incoming.isClosed) {
      _incoming.addError(error);
    }
  }

  // FB Changed (20261228): closes the stream from the server side and sets the
  // close code the socket reads in onDone. This method is new.
  void closeFromServer({int? code}) {
    _closeCode = code;
    if (!_incoming.isClosed) {
      unawaited(_incoming.close());
    }
  }

  // FB Changed (20261228): closes the fake channel after a test and catches a
  // close error, so teardown never fails the test. This method is new.
  Future<void> dispose() async {
    try {
      if (!_incoming.isClosed) {
        await _incoming.close();
      }
    } catch (_) {
      // A fake stream that cannot close must not fail the test teardown.
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// FB Changed (20261228): creates the socket under test and collects its state
// and problem callbacks. This class is new.
class _SocketHarness {
  _SocketHarness({required WebSocketChannel Function(Uri uri) connect}) {
    socket = WeatherFlowSocket(
      token: 'tok-focus-test',
      deviceIds: <int>[101],
      onObservation: (deviceId, observation) {},
      onRapidWind: (deviceId, wind) {},
      onStrike: (deviceId, strike) {},
      onState: (state, message) {
        states.add(state);
        stateMessages.add(message);
      },
      onProblem: problems.add,
      connectChannelForTest: connect,
    );
  }

  final List<String> problems = <String>[];
  final List<SocketState> states = <SocketState>[];
  final List<String?> stateMessages = <String?>[];
  late final WeatherFlowSocket socket;
}

// FB Changed (20261228): attaches the app log to a fresh temp folder, so a
// test can read the log lines the socket writes. This helper is new.
Directory _attachTempLog() {
  final temp = Directory.systemTemp.createTempSync('tempest_socket_focus');
  final logs = Directory('${temp.path}/logs');
  logs.createSync(recursive: true);
  AppLog.instance.attach(logs);
  return temp;
}

// FB Changed (20261228): removes a temp log folder and handles a file system
// error, so cleanup never fails a test. This helper is new.
void _removeTempLog(Directory temp) {
  try {
    if (temp.existsSync()) {
      temp.deleteSync(recursive: true);
    }
  } on FileSystemException {
    // A temp folder that cannot be removed must not fail the test.
  }
}

// FB Changed (20261228): reads the written log lines and returns an empty list
// when the file is missing or unreadable. This helper is new.
List<String> _logLines(Directory temp) {
  final file = File('${temp.path}/logs/tempest_dashboard.log');
  try {
    if (!file.existsSync()) {
      return const <String>[];
    }
    return file.readAsLinesSync();
  } on FileSystemException {
    return const <String>[];
  }
}

// FB Changed (20261228): waits for a log line with the given text, then waits
// until the log stops growing so every queued line is on disk. This helper is
// new.
Future<List<String>> _waitForLog(Directory temp, String text) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    final lines = _logLines(temp);
    if (lines.any((line) => line.contains(text))) {
      var stable = 0;
      var count = lines.length;
      for (var check = 0; check < 25 && stable < 3; check++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final next = _logLines(temp);
        if (next.length == count) {
          stable++;
        } else {
          stable = 0;
          count = next.length;
        }
      }
      return _logLines(temp);
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  return _logLines(temp);
}

// FB Changed (20261228): sets up a fake channel, a socket harness and a temp
// log folder for a test, and cleans them up in teardown. This class is new.
class _FakeSocketFixture {
  _FakeSocketFixture() {
    harness = _SocketHarness(connect: (_) => fake);
    addTearDown(dispose);
  }

  final Directory temp = _attachTempLog();
  final _FakeWebSocketChannel fake = _FakeWebSocketChannel();
  late final _SocketHarness harness;
  bool _disposed = false;

  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    harness.socket.stop();
    await fake.dispose();
    _removeTempLog(temp);
  }
}

void main() {
  // FB Changed (20261228): a connect that throws before a channel exists logs
  // the masked cause, reports it to the owner and waits for a retry. This test
  // is new.
  test('a synchronous connect failure logs its masked cause and waits', () async {
    final temp = _attachTempLog();
    addTearDown(() => _removeTempLog(temp));
    Uri? opened;
    final harness = _SocketHarness(
      connect: (uri) {
        opened = uri;
        throw SocketException('Failed host lookup token=sync-secret');
      },
    );
    addTearDown(harness.socket.stop);
    harness.socket.start();
    await pumpEventQueue();
    expect(
      opened.toString(),
      'wss://ws.weatherflow.com/swd/data?token=tok-focus-test',
    );
    expect(harness.problems, hasLength(1));
    expect(harness.problems.single, contains('Live socket connect failed:'));
    expect(harness.problems.single, contains('token=***'));
    expect(harness.problems.single, isNot(contains('sync-secret')));
    expect(harness.states, <SocketState>[
      SocketState.connecting,
      SocketState.waiting,
    ]);
    final lines = await _waitForLog(temp, 'socket connect failed');
    final failures = lines
        .where((line) => line.contains('socket connect failed'))
        .toList();
    expect(failures, hasLength(1));
    expect(failures.single, contains(tempestStationTilesLogLabel));
    expect(failures.single, contains('Failed host lookup'));
    expect(failures.single, contains('token=***'));
    expect(failures.single, isNot(contains('sync-secret')));
  });

  // FB Changed (20261228): a failed ready future and a failed sink done future
  // log, report and schedule one retry only. This test is new.
  test('a ready and sink done connect failure logs and reports once', () async {
    final fixture = _FakeSocketFixture();
    final harness = fixture.harness;
    harness.socket.start();
    expect(harness.socket.state, SocketState.connecting);
    fixture.fake.completeReadyError(
      WebSocketChannelException('Failed host lookup token=ready-secret'),
    );
    fixture.fake.completeDoneError(
      WebSocketChannelException('Connection refused token=done-secret'),
    );
    await pumpEventQueue();
    expect(harness.problems, hasLength(1));
    expect(harness.problems.single, contains('Live socket connect failed:'));
    expect(harness.problems.single, contains('token=***'));
    expect(harness.problems.single, isNot(contains('ready-secret')));
    expect(harness.problems.single, isNot(contains('done-secret')));
    expect(
      harness.states.where((state) => state == SocketState.waiting),
      hasLength(1),
    );
    final lines = await _waitForLog(fixture.temp, 'socket connect failed');
    final failures = lines
        .where((line) => line.contains('socket connect failed'))
        .toList();
    expect(failures, hasLength(1));
    expect(failures.single, contains('token=***'));
    expect(failures.single, isNot(contains('ready-secret')));
    expect(failures.single, isNot(contains('done-secret')));
    expect(lines.any((line) => line.contains('done-secret')), isFalse);
  });

  // FB Changed (20261228): a sink done error before ready logs the masked
  // connect failure and reports it to the owner. This test is new.
  test('a sink done error before ready logs the masked connect failure', () async {
    final fixture = _FakeSocketFixture();
    final harness = fixture.harness;
    harness.socket.start();
    await pumpEventQueue();
    expect(harness.socket.state, SocketState.connecting);
    fixture.fake.completeDoneError(
      WebSocketChannelException('Connection refused token=done-secret'),
    );
    await pumpEventQueue();
    expect(harness.problems, hasLength(1));
    expect(harness.problems.single, contains('Live socket connect failed:'));
    expect(harness.problems.single, contains('token=***'));
    expect(harness.problems.single, isNot(contains('done-secret')));
    final lines = await _waitForLog(fixture.temp, 'socket connect failed');
    final failures = lines
        .where((line) => line.contains('socket connect failed'))
        .toList();
    expect(failures, hasLength(1));
    expect(failures.single, contains('Connection refused'));
    expect(failures.single, contains('token=***'));
    expect(failures.single, isNot(contains('done-secret')));
  });

  // FB Changed (20261228): after the server closes the stream, a late ready
  // error still writes its masked cause to the log and reaches the owner. This
  // test is new.
  test('a late ready error after onDone still logs its masked cause', () async {
    final fixture = _FakeSocketFixture();
    final harness = fixture.harness;
    harness.socket.start();
    fixture.fake.closeFromServer();
    await pumpEventQueue();
    expect(harness.socket.state, SocketState.waiting);
    expect(harness.problems, isEmpty);
    fixture.fake.completeReadyError(
      WebSocketChannelException('Failed host lookup token=late-secret'),
    );
    await pumpEventQueue();
    expect(harness.problems, hasLength(1));
    expect(harness.problems.single, contains('Live socket connect failed:'));
    expect(harness.problems.single, contains('token=***'));
    expect(harness.problems.single, isNot(contains('late-secret')));
    expect(
      harness.states.where((state) => state == SocketState.waiting),
      hasLength(1),
    );
    final lines = await _waitForLog(fixture.temp, 'socket connect failed');
    final failures = lines
        .where((line) => line.contains('socket connect failed'))
        .toList();
    expect(failures, hasLength(1));
    expect(failures.single, contains(tempestStationTilesLogLabel));
    expect(failures.single, contains('Failed host lookup'));
    expect(failures.single, contains('token=***'));
    expect(failures.single, isNot(contains('late-secret')));
  });

  // FB Changed (20261228): after the server closes the stream, a late sink
  // done error still writes its masked cause to the log and reaches the owner.
  // This test is new.
  test('a late sink done error after onDone still logs its masked cause', () async {
    final fixture = _FakeSocketFixture();
    final harness = fixture.harness;
    harness.socket.start();
    fixture.fake.closeFromServer();
    await pumpEventQueue();
    expect(harness.socket.state, SocketState.waiting);
    expect(harness.problems, isEmpty);
    fixture.fake.completeDoneError(
      WebSocketChannelException('Connection refused token=late-done-secret'),
    );
    await pumpEventQueue();
    expect(harness.problems, hasLength(1));
    expect(harness.problems.single, contains('Live socket connect failed:'));
    expect(harness.problems.single, contains('token=***'));
    expect(harness.problems.single, isNot(contains('late-done-secret')));
    expect(
      harness.states.where((state) => state == SocketState.waiting),
      hasLength(1),
    );
    final lines = await _waitForLog(fixture.temp, 'socket connect failed');
    final failures = lines
        .where((line) => line.contains('socket connect failed'))
        .toList();
    expect(failures, hasLength(1));
    expect(failures.single, contains('Connection refused'));
    expect(failures.single, contains('token=***'));
    expect(failures.single, isNot(contains('late-done-secret')));
  });

  // FB Changed (20261228): a sink done error after the socket is live does not
  // log a false connect failure. This test is new.
  test('a sink done error after ready does not log a connect failure', () async {
    final fixture = _FakeSocketFixture();
    final harness = fixture.harness;
    harness.socket.start();
    fixture.fake.completeReady();
    await pumpEventQueue();
    expect(harness.socket.state, SocketState.live);
    expect(fixture.fake.sent, hasLength(2));
    fixture.fake.completeDoneError(
      WebSocketChannelException('closed token=after-ready-secret'),
    );
    await pumpEventQueue();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(harness.socket.state, SocketState.live);
    expect(harness.problems, isEmpty);
    final lines = _logLines(fixture.temp);
    expect(
      lines.where((line) => line.contains('socket connect failed')),
      isEmpty,
    );
    expect(lines.any((line) => line.contains('after-ready-secret')), isFalse);
  });

  // FB Changed (20261228): a stream error logs its masked cause, reports it to
  // the owner and waits for a retry. This test is new.
  test('a stream error logs its masked cause and reports the problem', () async {
    final fixture = _FakeSocketFixture();
    final harness = fixture.harness;
    harness.socket.start();
    fixture.fake.completeReady();
    await pumpEventQueue();
    expect(harness.socket.state, SocketState.live);
    fixture.fake.addIncomingError(
      WebSocketChannelException('stream broke token=stream-secret'),
    );
    await pumpEventQueue();
    expect(harness.socket.state, SocketState.waiting);
    expect(harness.problems, hasLength(1));
    expect(harness.problems.single, contains('Live socket error:'));
    expect(harness.problems.single, contains('token=***'));
    expect(harness.problems.single, isNot(contains('stream-secret')));
    final lines = await _waitForLog(fixture.temp, 'socket error:');
    final errors = lines
        .where((line) => line.contains('socket error:'))
        .toList();
    expect(errors, hasLength(1));
    expect(errors.single, contains(tempestStationTilesLogLabel));
    expect(errors.single, contains('token=***'));
    expect(errors.single, isNot(contains('stream-secret')));
  });

  // FB Changed (20261228): a nested error frame with a non-auth status logs
  // its masked reason, reports it to the owner and keeps the socket live. This
  // test is new.
  test('a nested error frame logs its masked reason and reports the problem', () async {
    final fixture = _FakeSocketFixture();
    final harness = fixture.harness;
    harness.socket.start();
    fixture.fake.completeReady();
    await pumpEventQueue();
    expect(harness.socket.state, SocketState.live);
    fixture.fake.addIncoming(
      jsonEncode(<String, dynamic>{
        'type': 'error',
        'status': <String, dynamic>{
          'status_code': 400,
          'status_message': 'listen_start failed token=frame-secret',
        },
      }),
    );
    await pumpEventQueue();
    expect(harness.problems, hasLength(1));
    expect(harness.problems.single, contains('Live socket error frame:'));
    expect(harness.problems.single, contains('[400]'));
    expect(harness.problems.single, contains('listen_start failed token=***'));
    expect(harness.problems.single, isNot(contains('frame-secret')));
    expect(harness.socket.state, SocketState.live);
    final lines = await _waitForLog(fixture.temp, 'socket error frame');
    final frameLines = lines
        .where((line) => line.contains('socket error frame'))
        .toList();
    expect(frameLines, hasLength(1));
    expect(frameLines.single, contains(tempestStationTilesLogLabel));
    expect(frameLines.single, contains('[400]'));
    expect(frameLines.single, contains('listen_start failed token=***'));
    expect(frameLines.single, isNot(contains('frame-secret')));
    // FB Changed (20261230): a second identical error frame only adds to the
    // repeat count and writes no new log line. These lines are new.
    fixture.fake.addIncoming(
      jsonEncode(<String, dynamic>{
        'type': 'error',
        'status': <String, dynamic>{
          'status_code': 400,
          'status_message': 'listen_start failed token=frame-secret',
        },
      }),
    );
    await pumpEventQueue();
    expect(harness.problems, hasLength(1));
    expect(harness.socket.problemRepeatCount, 2);
    final repeatedLines = await _waitForLog(fixture.temp, 'socket error frame');
    expect(
      repeatedLines
          .where((line) => line.contains('socket error frame'))
          .toList(),
      hasLength(1),
    );
  });

  // FB Changed (20261228): nested 401 and 403 error frames reject the socket
  // and do not report a problem. This test is new.
  test('nested 401 and 403 error frames reject the socket', () async {
    for (final code in <int>[401, 403]) {
      final fixture = _FakeSocketFixture();
      final harness = fixture.harness;
      harness.socket.start();
      fixture.fake.completeReady();
      await pumpEventQueue();
      expect(harness.socket.state, SocketState.live);
      fixture.fake.addIncoming(
        jsonEncode(<String, dynamic>{
          'type': 'error',
          'status': <String, dynamic>{
            'status_code': code,
            'status_message': 'bad token token=nested-secret',
          },
        }),
      );
      await pumpEventQueue();
      expect(harness.socket.state, SocketState.rejected);
      expect(harness.states.last, SocketState.rejected);
      expect(harness.stateMessages.last, 'WeatherFlow rejected the token');
      expect(harness.problems, isEmpty);
      await fixture.dispose();
    }
  });

  // FB Changed (20261228): the socket exposes the retry attempt count, the next
  // retry time and the last live time for the Data status row. This test is
  // new.
  test('the socket tracks retry and last live times', () async {
    final fixture = _FakeSocketFixture();
    final harness = fixture.harness;
    final before = DateTime.now().toUtc();
    harness.socket.start();
    await pumpEventQueue();
    expect(harness.socket.attemptCount, 0);
    expect(harness.socket.nextRetryAt, isNull);
    expect(harness.socket.lastLiveAt, isNull);

    fixture.fake.completeReady();
    await pumpEventQueue();
    expect(harness.socket.state, SocketState.live);
    expect(harness.socket.attemptCount, 0);
    expect(harness.socket.nextRetryAt, isNull);
    final firstLive = harness.socket.lastLiveAt;
    expect(firstLive, isNotNull);
    expect(firstLive!.isBefore(before), isFalse);

    fixture.fake.closeFromServer();
    await pumpEventQueue();
    expect(harness.socket.state, SocketState.waiting);
    expect(harness.socket.attemptCount, 1);
    final nextRetry = harness.socket.nextRetryAt;
    expect(nextRetry, isNotNull);
    expect(nextRetry!.isAfter(DateTime.now().toUtc()), isTrue);
    expect(harness.socket.lastLiveAt, firstLive);

    harness.socket.stop();
    expect(harness.socket.state, SocketState.stopped);
    expect(harness.socket.attemptCount, 0);
    expect(harness.socket.nextRetryAt, isNull);
    expect(harness.socket.lastLiveAt, firstLive);
  });

  // FB Changed (20261228): after the retry timer fires the socket connects
  // again, clears the pending retry time and resets the attempt count when the
  // new connection is live. This test is new.
  test('a retry clears the next retry time and resets on live', () async {
    final temp = _attachTempLog();
    final first = _FakeWebSocketChannel();
    final second = _FakeWebSocketChannel();
    var opens = 0;
    final harness = _SocketHarness(
      connect: (uri) {
        opens++;
        return opens == 1 ? first : second;
      },
    );
    addTearDown(() async {
      harness.socket.stop();
      await first.dispose();
      await second.dispose();
      _removeTempLog(temp);
    });
    harness.socket.start();
    await pumpEventQueue();
    first.completeReady();
    await pumpEventQueue();
    expect(harness.socket.state, SocketState.live);
    final firstLive = harness.socket.lastLiveAt;
    expect(firstLive, isNotNull);

    first.closeFromServer();
    await pumpEventQueue();
    expect(harness.socket.state, SocketState.waiting);
    expect(harness.socket.attemptCount, 1);
    expect(harness.socket.nextRetryAt, isNotNull);

    final end = DateTime.now().add(const Duration(seconds: 3));
    while (opens < 2 && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await pumpEventQueue();
    expect(opens, 2);
    expect(harness.socket.state, SocketState.connecting);
    expect(harness.socket.attemptCount, 1);
    expect(harness.socket.nextRetryAt, isNull);
    expect(harness.socket.lastLiveAt, firstLive);

    second.completeReady();
    await pumpEventQueue();
    expect(harness.socket.state, SocketState.live);
    expect(harness.socket.attemptCount, 0);
    expect(harness.socket.nextRetryAt, isNull);
    expect(harness.socket.lastLiveAt, isNotNull);
    expect(
      harness.socket.lastLiveAt!.isBefore(firstLive!),
      isFalse,
    );
  });

  // FB Changed (20261230): repeated retries with the same cause write one log
  // line and one problem report, while the repeat count and last time move.
  // A new cause writes one summary line for the repeats, then the new cause.
  // This test is new.
  test('same socket failures log once and keep a repeat count', () async {
    final temp = _attachTempLog();
    addTearDown(() => _removeTempLog(temp));
    var cause = 'Failed host lookup';
    final harness = _SocketHarness(
      connect: (uri) {
        throw SocketException('$cause token=repeat-secret');
      },
    );
    addTearDown(harness.socket.stop);
    harness.socket.start();
    await pumpEventQueue();
    expect(harness.problems, hasLength(1));
    expect(harness.socket.problemRepeatCount, 1);
    final firstAt = harness.socket.lastProblemAt;
    expect(firstAt, isNotNull);
    final retryEnd = DateTime.now().add(const Duration(seconds: 4));
    while (harness.socket.problemRepeatCount < 2 &&
        DateTime.now().isBefore(retryEnd)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await pumpEventQueue();
    expect(harness.socket.problemRepeatCount, greaterThanOrEqualTo(2));
    expect(harness.socket.lastProblemAt!.isBefore(firstAt!), isFalse);
    expect(harness.problems, hasLength(1));
    final firstLines = await _waitForLog(temp, 'socket connect failed');
    final directFirst = firstLines
        .where(
          (line) =>
              line.contains('socket connect failed') &&
              !line.contains('(repeated'),
        )
        .toList();
    expect(directFirst, hasLength(1));

    cause = 'Connection refused';
    final changeEnd = DateTime.now().add(const Duration(seconds: 6));
    while (DateTime.now().isBefore(changeEnd)) {
      final current = _logLines(temp);
      if (current.any((line) => line.contains('Connection refused'))) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    final lines = await _waitForLog(temp, 'Connection refused');
    await pumpEventQueue();
    expect(harness.problems, hasLength(2));
    expect(harness.socket.problemRepeatCount, 1);
    final summary = lines
        .where((line) => line.contains('(repeated') && line.contains('socket connect failed'))
        .toList();
    expect(summary, hasLength(1));
    expect(summary.single, contains('last at'));
    final direct = lines
        .where(
          (line) =>
              line.contains('socket connect failed') &&
              !line.contains('(repeated'),
        )
        .toList();
    expect(direct, hasLength(2));
    expect(direct.last, contains('Connection refused'));
  });
}
