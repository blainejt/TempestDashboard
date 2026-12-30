// Tempest Console
// FB Changed (20261212): created this file. It keeps one live socket open,
// listens for obs_st, rapid wind and strikes, and reconnects with backoff after
// the server's 10-minute idle close. It never keeps a second connection open.

import 'dart:async';
import 'dart:convert';
// FB Changed (20261226): the socket checks the test run marker before it opens
// a real connection.
import 'dart:io' show Platform;

// FB Changed (20261223): the socket exposes a test-only raw frame entry point.
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/backoff.dart';
import '../../core/log.dart';
import 'models.dart';

enum SocketState { stopped, connecting, live, waiting, rejected }

class WeatherFlowSocket {
  // FB Changed (20261228): every socket log line starts with this label, so a
  // report shows which tiles the socket feeds. This constant is new.
  // FB Changed (20261228): the label now comes from the shared log constant, so
  // the socket and the controller use one text. The old literal lines are kept,
  // commented, for history.
  // static const String _logLabel =
  //     'Tempest station tiles (Temperature, Wind, Rain, Lightning, Pressure)';
  // FB Changed (20261228): the local label alias is cut now. Every active log
  // line uses the shared log constant directly. The old line is kept,
  // commented, for history.
  // static const String _logLabel = tempestStationTilesLogLabel;

  // FB Changed (20261226): a station can hold several devices, so one socket
  // listens to every device id of the active stations on the account. The old
  // single device constructor is kept, commented, for history.
  // WeatherFlowSocket({
  //   required this.token,
  //   required this.deviceId,
  //   required this.onObservation,
  //   required this.onRapidWind,
  //   required this.onStrike,
  //   required this.onState,
  // });
  WeatherFlowSocket({
    required this.token,
    required List<int> deviceIds,
    required this.onObservation,
    required this.onRapidWind,
    required this.onStrike,
    required this.onState,
    // FB Changed (20261228): optional callback that reports a masked socket
    // failure, so the station health entry and the Data status dialog show the
    // cause. This parameter is new.
    this.onProblem,
    // FB Changed (20261228): optional channel opener for focused socket tests.
    // A test passes a fake channel, so the connect, failure and close paths run
    // without a network. The app leaves it null and opens a real channel. This
    // parameter is new.
    this.connectChannelForTest,
  }) : deviceIds = List<int>.unmodifiable(
         deviceIds.where((id) => id > 0).toSet(),
       );

  final String token;
  // FB Changed (20261226): the old single device id, the old callbacks and
  // the new multi device list are kept together for history. The callbacks
  // now get the device id of the frame.
  // final int deviceId;
  // final void Function(Observation) onObservation;
  // final void Function(RapidWind) onRapidWind;
  // final void Function(Strike) onStrike;
  final List<int> deviceIds;
  final void Function(int deviceId, Observation) onObservation;
  final void Function(int deviceId, RapidWind) onRapidWind;
  final void Function(int deviceId, Strike) onStrike;
  final void Function(SocketState state, String? message) onState;
  // FB Changed (20261228): reports a masked socket problem to the owner. This
  // field is new.
  final void Function(String message)? onProblem;
  // FB Changed (20261228): opens the WebSocket channel for this socket. It is
  // null in the app; a focused test can pass a fake channel opener. This field
  // is new.
  @visibleForTesting
  final WebSocketChannel Function(Uri uri)? connectChannelForTest;

  final Backoff _backoff = Backoff();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retry;
  int _attempt = 0;
  bool _stopped = false;
  SocketState _state = SocketState.stopped;
  // FB Changed (20261228): the next retry time and the last live time are shown
  // in the Data status row. These fields are new.
  DateTime? _nextRetryAt;
  DateTime? _lastLiveAt;
  // FB Changed (20261230): a retry with the same cause no longer writes a new
  // log line. These fields hold the current cause, its repeat count and the
  // last time it happened. They are new.
  String? _lastProblemKey;
  String? _lastProblemLogLine;
  int _problemRepeatCount = 0;
  DateTime? _lastProblemAt;

  SocketState get state => _state;
  // FB Changed (20261230): the repeat count and last time of the current socket
  // problem for checks and support. These getters are new.
  int get problemRepeatCount => _problemRepeatCount;
  DateTime? get lastProblemAt => _lastProblemAt;
  // FB Changed (20261228): getters for the Data status row: the retry attempt
  // count, the next retry time and the last live time. These getters are new.
  int get attemptCount => _attempt;
  DateTime? get nextRetryAt => _nextRetryAt;
  DateTime? get lastLiveAt => _lastLiveAt;

  void start() {
    _stopped = false;
    _open();
  }

  void stop() {
    _stopped = true;
    _retry?.cancel();
    _retry = null;
    // FB Changed (20261228): a stopped socket has no pending retry and no retry
    // attempt count. The old last live time stays for the Data status row.
    // These lines are new.
    _nextRetryAt = null;
    _attempt = 0;
    // FB Changed (20261230): stopping is a state change, so a repeat summary is
    // written before the problem history is cleared. This call is new.
    _flushProblemSummary();
    _lastProblemKey = null;
    _lastProblemLogLine = null;
    _problemRepeatCount = 0;
    _lastProblemAt = null;
    _subscription?.cancel();
    _subscription = null;
    // FB Changed (20261228): close through _closeChannel, so an asynchronous
    // close error on a failed socket stays out of the app zone. The old line
    // is kept, commented, for history.
    // _channel?.sink.close();
    _closeChannel(_channel);
    _channel = null;
    _setState(SocketState.stopped, null);
  }

  Future<void> _open() async {
    if (_stopped || _channel != null) {
      return;
    }
    // FB Changed (20261226): a socket with no device id has nothing to listen
    // to, so it stays stopped. This guard is new.
    if (deviceIds.isEmpty) {
      _setState(SocketState.stopped, null);
      return;
    }
    // FB Changed (20261226): a test run never opens a real WebSocket. The
    // flutter_test binding marks a test run with FLUTTER_TEST. A blocked start
    // leaves the socket stopped, so no widget test can hold a network
    // connection or leave a retry timer behind.
    // FB Changed (20261228): a focused socket test that passes its own channel
    // opener can run the real connect logic with a fake channel, so the test
    // run block applies only to a real WebSocket. The old line is kept,
    // commented, for history.
    // if (_isFlutterTestRun()) {
    if (_isFlutterTestRun() && connectChannelForTest == null) {
      _setState(SocketState.stopped, null);
      return;
    }
    // FB Changed (20261228): a retry timer has fired, so no future retry time is
    // pending while the new connection opens. This line is new.
    _nextRetryAt = null;
    _setState(SocketState.connecting, null);
    try {
      final uri = Uri.parse(
        'wss://ws.weatherflow.com/swd/data?token=${Uri.encodeQueryComponent(token)}',
      );
      // FB Changed (20261228): a focused socket test can supply a fake channel
      // opener, so the real connect logic runs without a network. The old line
      // is kept, commented, for history.
      // final channel = WebSocketChannel.connect(uri);
      final channel =
          connectChannelForTest?.call(uri) ?? WebSocketChannel.connect(uri);
      _channel = channel;
      // FB Changed (20261228): one failed connection can report on the stream,
      // on the ready future and on the sink done future. The fail helper logs
      // once for this channel and starts one retry. The old stream listeners
      // called _dropAndRetry from onError and onDone without this guard, and
      // the ready and sink done errors were never caught, so a failed host
      // lookup became an uncaught error in the app zone. This block is new.
      var failureHandled = false;
      // FB Changed (20261228): remembers that the connection opened, so a late
      // sink close error after a good connection does not log a false connect
      // failure. This line is new.
      var readyReached = false;
      void fail(Object error, String message) {
        if (failureHandled) {
          return;
        }
        failureHandled = true;
        // FB Changed (20261228): the warning starts with the tile label, so a
        // socket error in the log names the tiles it feeds. The old line is
        // kept, commented, for history.
        // AppLog.instance.warn('$message: $error');
        // FB Changed (20261228): the error text is masked before it goes to
        // the log, so a token in a socket URL never shows in a bug report. The
        // old line is kept, commented, for history.
        // AppLog.instance.warn('$_logLabel $message: $error');
        final reason = AppLog.instance.mask('$error');
        // FB Changed (20261228): the warning uses the shared tile label now.
        // The old line is kept, commented, for history.
        // AppLog.instance.warn('$_logLabel $message: $reason');
        // FB Changed (20261230): a retry with the same cause only adds to the
        // repeat count and updates the last time. The old log and report lines
        // are kept, commented, for history.
        // AppLog.instance.warn('$tempestStationTilesLogLabel $message: $reason');
        // FB Changed (20261228): the same masked cause goes to the owner, so
        // the footer data status icon and the Data status dialog show why the
        // live socket failed. This line is new.
        // FB Changed (20261228): the fail messages already name the socket, so
        // the owner text no longer repeats the word socket. The old line is
        // kept, commented, for history.
        // _reportProblem('Live socket $message: $reason');
        // _reportProblem('Live $message: $reason');
        _recordSocketProblem(message, reason);
        if (identical(_channel, channel)) {
          _dropAndRetry();
        }
      }

      _subscription = channel.stream.listen(
        _onMessage,
        onError: (Object error) {
          // FB Changed (20261228): the old warn and drop lines are kept,
          // commented, for history.
          // AppLog.instance.warn('WeatherFlow socket error: $error');
          // _dropAndRetry();
          // FB Changed (20261228): the fail helper adds the tile label, so the
          // message no longer names the socket. The old line is kept,
          // commented, for history.
          // fail(error, 'WeatherFlow socket error');
          fail(error, 'socket error');
        },
        onDone: () {
          final code = channel.closeCode;
          if (code == 401 || code == 403 || code == 1008) {
            _reject('WeatherFlow closed the socket: check the token');
            return;
          }
          // FB Changed (20261228): a close drops the socket once, and a close
          // after a handled failure does nothing. The old line is kept,
          // commented, for history.
          // _dropAndRetry();
          // FB Changed (20261228): onDone no longer marks the failure as
          // handled, so a connect error that arrives after the close still
          // writes its cause to the log. The old line is kept, commented, for
          // history.
          // failureHandled = true;
          if (!failureHandled) {
            if (identical(_channel, channel)) {
              _dropAndRetry();
            }
          }
        },
        cancelOnError: false,
      );
      // FB Changed (20261226): send listen_start and listen_rapid_start for
      // every device id on the account. The client id now includes the device
      // id. The old single device sends are kept, commented, for history.
      // _send(<String, dynamic>{
      //   'type': 'listen_start',
      //   'device_id': deviceId,
      //   // FB Changed (20261215): the client ids use the Tempest Dashboard
      //   // name now. The old ids are kept, commented, for history.
      //   // 'id': 'tempest-console-obs',
      //   'id': 'tempest-dashboard-obs',
      // });
      // _send(<String, dynamic>{
      //   'type': 'listen_rapid_start',
      //   'device_id': deviceId,
      //   // 'id': 'tempest-console-rapid',
      //   'id': 'tempest-dashboard-rapid',
      // });
      // FB Changed (20261228): the send block, the attempt reset and the live
      // state moved into the ready handler below, so they run only after the
      // connection is open. The old lines are kept, commented, for history.
      // for (final deviceId in deviceIds) {
      //   _send(<String, dynamic>{
      //     'type': 'listen_start',
      //     'device_id': deviceId,
      //     'id': 'tempest-dashboard-obs-$deviceId',
      //   });
      //   _send(<String, dynamic>{
      //     'type': 'listen_rapid_start',
      //     'device_id': deviceId,
      //     'id': 'tempest-dashboard-rapid-$deviceId',
      //   });
      // }
      // _attempt = 0;
      // _setState(SocketState.live, null);
      // FB Changed (20261228): the listen frames are sent, and the socket is
      // marked live, only after the connection is ready. The retry count now
      // resets on a real connection, so a failed lookup waits 1, 2, 4, 8, 16
      // and 30 seconds between tries instead of trying every second. The
      // ready error handler also keeps a failed connection from escaping as
      // an uncaught error. This block is new.
      unawaited(
        channel.ready.then<void>(
          (_) {
            if (_stopped || !identical(_channel, channel)) {
              return;
            }
            // FB Changed (20261228): mark the open connection ready. This line
            // is new.
            readyReached = true;
            for (final deviceId in deviceIds) {
              _send(<String, dynamic>{
                'type': 'listen_start',
                'device_id': deviceId,
                'id': 'tempest-dashboard-obs-$deviceId',
              });
              _send(<String, dynamic>{
                'type': 'listen_rapid_start',
                'device_id': deviceId,
                'id': 'tempest-dashboard-rapid-$deviceId',
              });
            }
            // FB Changed (20261228): the socket is live now, so the retry count
            // resets, no retry time stays pending and the last live time is
            // saved for the Data status row. The old lines are kept, commented,
            // for history.
            // _attempt = 0;
            // _setState(SocketState.live, null);
            _attempt = 0;
            _nextRetryAt = null;
            _lastLiveAt = DateTime.now().toUtc();
            // FB Changed (20261230): the socket is live again, so a repeated
            // problem gets its summary line and the problem history clears.
            // These lines are new.
            _flushProblemSummary();
            _lastProblemKey = null;
            _lastProblemLogLine = null;
            _problemRepeatCount = 0;
            _lastProblemAt = null;
            _setState(SocketState.live, null);
          },
          onError: (Object error, StackTrace stackTrace) {
            // FB Changed (20261228): the fail helper adds the tile label. The
            // old line is kept, commented, for history.
            // fail(error, 'WeatherFlow socket connect failed');
            fail(error, 'socket connect failed');
          },
        ),
      );
      // FB Changed (20261228): the sink done future can also finish with the
      // connection error. This handler keeps that error in the socket and
      // sends it to the same one time retry path. This block is new.
      unawaited(
        channel.sink.done.then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) {
            // FB Changed (20261228): the fail helper adds the tile label. The
            // old line is kept, commented, for history.
            // fail(error, 'WeatherFlow socket connect failed');
            // FB Changed (20261228): only a connect time sink error is a
            // connect failure; a late error after the socket was live is not
            // reported as one. The old call is kept, commented, for history.
            // fail(error, 'socket connect failed');
            if (!readyReached) {
              fail(error, 'socket connect failed');
            }
          },
        ),
      );
    } catch (error) {
      // FB Changed (20261228): the warning starts with the tile label. The old
      // line is kept, commented, for history.
      // AppLog.instance.warn('WeatherFlow socket connect failed: $error');
      // FB Changed (20261228): the error text is masked before it goes to the
      // log, so a token in a socket URL never shows in a bug report. The old
      // line is kept, commented, for history.
      // AppLog.instance.warn('$_logLabel socket connect failed: $error');
      final reason = AppLog.instance.mask('$error');
      // FB Changed (20261228): the warning uses the shared tile label now. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('$_logLabel socket connect failed: $reason');
      // FB Changed (20261230): repeated connect failures with the same cause
      // now go through the shared guard. The old log and report lines are kept,
      // commented, for history.
      // AppLog.instance.warn(
      //   '$tempestStationTilesLogLabel socket connect failed: $reason',
      // );
      // FB Changed (20261228): report the connect failure cause to the owner
      // too, so the footer dialog can show it. This line is new.
      // _reportProblem('Live socket connect failed: $reason');
      _recordSocketProblem('socket connect failed', reason);
      _channel = null;
      _scheduleRetry();
    }
  }

  // FB Changed (20261226): true during a `flutter test` run, which FLUTTER_TEST
  // marks. Any other launch, including the real app, returns false.
  bool _isFlutterTestRun() {
    try {
      // FB Changed (20261226): the rule now matches the flutter_test binding:
      // FLUTTER_TEST is set and is not 'false'. The old line is kept,
      // commented, for history.
      // return Platform.environment['FLUTTER_TEST'] == 'true';
      final value = Platform.environment['FLUTTER_TEST'];
      return value != null && value != 'false';
    } catch (error) {
      // FB Changed (20261228): the warning starts with the tile label. The old
      // line is kept, commented, for history.
      // AppLog.instance.warn('WeatherFlow test check failed: $error');
      // FB Changed (20261228): the warning uses the shared tile label now. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('$_logLabel socket test check failed: $error');
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel socket test check failed: $error',
      );
      return false;
    }
  }

  // FB Changed (20261228): closes a socket and catches both a synchronous and
  // an asynchronous close error. A failed connection can make the close
  // future fail too, and an unhandled future error becomes an uncaught zone
  // error. This helper is new.
  void _closeChannel(WebSocketChannel? channel) {
    if (channel == null) {
      return;
    }
    try {
      unawaited(
        channel.sink.close().then<void>(
          (_) {},
          onError: (Object error, StackTrace stackTrace) {
            // FB Changed (20261228): the warning starts with the tile label.
            // The old line is kept, commented, for history.
            // AppLog.instance.warn('WeatherFlow socket close failed: $error');
            // FB Changed (20261228): the warning uses the shared tile label
            // now. The old line is kept, commented, for history.
            // AppLog.instance.warn('$_logLabel socket close failed: $error');
            AppLog.instance.warn(
              '$tempestStationTilesLogLabel socket close failed: $error',
            );
          },
        ),
      );
    } catch (error) {
      // FB Changed (20261228): the warning starts with the tile label. The old
      // line is kept, commented, for history.
      // AppLog.instance.warn('WeatherFlow socket close failed: $error');
      // FB Changed (20261228): the warning uses the shared tile label now. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('$_logLabel socket close failed: $error');
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel socket close failed: $error',
      );
    }
  }

  void _dropAndRetry() {
    _subscription?.cancel();
    _subscription = null;
    // FB Changed (20261228): close through _closeChannel, so an asynchronous
    // close error on a failed socket stays out of the app zone. The old block
    // is kept, commented, for history.
    // try {
    //   _channel?.sink.close();
    // } catch (_) {
    //   // Closing an already closed socket is not an error.
    // }
    final channel = _channel;
    _channel = null;
    _closeChannel(channel);
    if (!_stopped) {
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    if (_stopped) {
      return;
    }
    _attempt++;
    final delay = _backoff.delay(_attempt);
    // FB Changed (20261228): save the next retry time for the Data status row.
    // This line is new.
    _nextRetryAt = DateTime.now().toUtc().add(delay);
    _setState(
      SocketState.waiting,
      'Reconnecting in ${delay.inSeconds}s',
    );
    _retry?.cancel();
    _retry = Timer(delay, _open);
  }

  void _send(Map<String, dynamic> message) {
    try {
      _channel?.sink.add(jsonEncode(message));
    } catch (error) {
      // FB Changed (20261228): the warning starts with the tile label. The old
      // line is kept, commented, for history.
      // AppLog.instance.warn('WeatherFlow socket send failed: $error');
      // FB Changed (20261228): the warning uses the shared tile label now. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('$_logLabel socket send failed: $error');
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel socket send failed: $error',
      );
    }
  }

  void _onMessage(dynamic raw) {
    if (raw is! String) {
      return;
    }
    // FB Changed (20261228): a frame on an open socket is live traffic, so the
    // last live time stays current before a later disconnect. This line is new.
    if (_state == SocketState.live) {
      _lastLiveAt = DateTime.now().toUtc();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return;
      }
      final type = decoded['type'];
      // FB Changed (20261226): route a frame by its device_id. A frame with no
      // device_id uses the only device of a single device socket. An unknown
      // device id or a bad device id value is ignored.
      final rawDevice = decoded['device_id'];
      int? frameDevice;
      var badDevice = false;
      if (rawDevice is num) {
        frameDevice = rawDevice.toInt();
      } else if (rawDevice == null) {
        if (deviceIds.length == 1) {
          frameDevice = deviceIds.first;
        }
      } else {
        badDevice = true;
      }
      final validDevice = !badDevice &&
          frameDevice != null &&
          deviceIds.contains(frameDevice);
      switch (type) {
        case 'obs_st':
          final obs = decoded['obs'];
          if (validDevice && obs is List && obs.isNotEmpty && obs.first is List) {
            final observation =
                Observation.fromObsSt(obs.first as List<dynamic>);
            if (observation != null) {
              // FB Changed (20261226): the analyzer knows frameDevice is not
              // null here, so the old force unwrap is kept, commented, for
              // history.
              // onObservation(frameDevice!, observation);
              onObservation(frameDevice, observation);
            }
          }
        case 'rapid_wind':
          final ob = decoded['ob'];
          if (validDevice && ob is List && ob.length >= 3) {
            final seconds = ob[0];
            final speed = ob[1];
            final direction = ob[2];
            if (seconds is num && speed is num && direction is num) {
              onRapidWind(
                // FB Changed (20261226): frameDevice is not null here. The old
                // force unwrap is kept, commented, for history.
                // frameDevice!,
                frameDevice,
                RapidWind(
                  time: DateTime.fromMillisecondsSinceEpoch(
                    seconds.toInt() * 1000,
                    isUtc: true,
                  ),
                  speed: speed.toDouble(),
                  direction: direction.toDouble(),
                ),
              );
            }
          }
        case 'evt_strike':
          final evt = decoded['evt'];
          if (validDevice && evt is List && evt.length >= 3) {
            final seconds = evt[0];
            final distance = evt[1];
            if (seconds is num && distance is num) {
              onStrike(
                // FB Changed (20261226): frameDevice is not null here. The old
                // force unwrap is kept, commented, for history.
                // frameDevice!,
                frameDevice,
                Strike(
                  time: DateTime.fromMillisecondsSinceEpoch(
                    seconds.toInt() * 1000,
                    isUtc: true,
                  ),
                  distanceKm: distance.toDouble(),
                ),
              );
            }
          }
        case 'evt_precip':
          // Rain onset is used by the rain tile through the rain counter.
          break;
        case 'error':
          // FB Changed (20261212): the service reports a rejected token in an
          // error frame. Stop retrying instead of cycling every 30 seconds.
          // FB Changed (20261228): the error frame can carry its status and
          // reason in a nested status map or in the top level fields. Read both
          // shapes, so a rejected token is still caught and the reason text
          // reaches the log. The old lines are kept, commented, for history.
          // final status =
          //     decoded['status_code'] is num ? (decoded['status_code'] as num).toInt() : null;
          final statusRaw = decoded['status'];
          final statusMap = statusRaw is Map ? statusRaw : null;
          final codeRaw = decoded['status_code'] ?? statusMap?['status_code'];
          final status = codeRaw is num ? codeRaw.toInt() : null;
          final messageRaw =
              decoded['status_message'] ?? statusMap?['status_message'];
          final reason = messageRaw is String && messageRaw.trim().isNotEmpty
              ? messageRaw.trim()
              : 'no reason text';
          if (status == 401 || status == 403) {
            _reject('WeatherFlow rejected the token');
            return;
          }
          // FB Changed (20261228): the warning starts with the tile label, so
          // a service error frame names the tiles it feeds. The reason text is
          // masked. The old line is kept, commented, for history.
          // AppLog.instance.warn('WeatherFlow socket error frame: ${decoded['status_message']}');
          final maskedReason = AppLog.instance.mask(reason);
          // FB Changed (20261228): the warning uses the shared tile label now.
          // The old lines are kept, commented, for history.
          // AppLog.instance.warn(
          //   '$_logLabel socket error frame: '
          //   '${status == null ? '' : '[$status] '}'
          //   '$maskedReason',
          // );
          // FB Changed (20261230): a repeated service error frame goes through
          // the shared problem guard, so the log keeps one line and a repeat
          // count instead of one line per frame. The old log and report lines
          // are kept, commented, for history.
          // AppLog.instance.warn(
          //   '$tempestStationTilesLogLabel socket error frame: '
          //   '${status == null ? '' : '[$status] '}'
          //   '$maskedReason',
          // );
          // FB Changed (20261228): a service error frame also reaches the
          // owner, so the footer and the Data status dialog show its cause.
          // This line is new.
          // _reportProblem(
          //   'Live socket error frame: '
          //   '${status == null ? '' : '[$status] '}'
          //   '$maskedReason',
          // );
          final frameMessage =
              'socket error frame${status == null ? '' : ': [$status]'}';
          _recordSocketProblem(frameMessage, maskedReason);
        case 'ack':
          break;
        default:
          break;
      }
    } catch (error) {
      // FB Changed (20261228): the warning starts with the tile label. The old
      // line is kept, commented, for history.
      // AppLog.instance.warn('WeatherFlow socket message skipped: $error');
      // FB Changed (20261228): the warning uses the shared tile label now. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('$_logLabel socket message skipped: $error');
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel socket message skipped: $error',
      );
    }
  }

  // FB Changed (20261223): let tests send a raw WebSocket frame through the
  // real message handler without a network connection. Production still uses
  // only the connected channel stream.
  @visibleForTesting
  void handleMessageForTest(dynamic raw) {
    _onMessage(raw);
  }

  // FB Changed (20261228): lets a focused test send a socket state with retry
  // details through the real state callback without a network connection. This
  // method is new.
  @visibleForTesting
  void handleStateForTest(
    SocketState state,
    String? message, {
    int? attempt,
    DateTime? nextRetry,
    DateTime? lastLive,
  }) {
    if (attempt != null) {
      _attempt = attempt;
    }
    _nextRetryAt = nextRetry;
    if (lastLive != null) {
      _lastLiveAt = lastLive;
    }
    _setState(state, message);
  }

  // FB Changed (20261230): writes the socket problem only when its cause or
  // state changes. Repeats add to the count and move the last time. This
  // method is new.
  void _recordSocketProblem(String message, String maskedReason) {
    try {
      final key = '$message|$maskedReason';
      final now = DateTime.now().toUtc();
      if (key == _lastProblemKey) {
        _problemRepeatCount++;
        _lastProblemAt = now;
        return;
      }
      _flushProblemSummary();
      final logLine =
          '$tempestStationTilesLogLabel $message: $maskedReason';
      _lastProblemKey = key;
      _lastProblemLogLine = logLine;
      _problemRepeatCount = 1;
      _lastProblemAt = now;
      AppLog.instance.warn(logLine);
      _reportProblem('Live $message: $maskedReason');
    } catch (error) {
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel socket problem guard failed: '
        '${AppLog.instance.mask('$error')}',
      );
    }
  }

  // FB Changed (20261230): a repeated problem writes one summary line when the
  // cause or state changes, so the log does not fill with retries. This
  // method is new.
  void _flushProblemSummary() {
    if (_problemRepeatCount <= 1) {
      return;
    }
    final line = _lastProblemLogLine;
    final lastAt = _lastProblemAt;
    if (line == null || lastAt == null) {
      return;
    }
    try {
      AppLog.instance.warn(
        '$line (repeated $_problemRepeatCount times, last at '
        '${lastAt.toIso8601String()})',
      );
    } catch (error) {
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel socket summary failed: '
        '${AppLog.instance.mask('$error')}',
      );
    }
  }

  // FB Changed (20261228): sends a masked socket problem to the owner callback.
  // A callback error is logged and never escapes the socket. This method is
  // new.
  void _reportProblem(String message) {
    final callback = onProblem;
    if (callback == null) {
      return;
    }
    try {
      callback(message);
    } catch (error) {
      // FB Changed (20261228): the warning uses the shared tile label now. The
      // old lines are kept, commented, for history.
      // AppLog.instance.warn(
      //   '$_logLabel socket problem callback failed: '
      //   '${AppLog.instance.mask('$error')}',
      // );
      AppLog.instance.warn(
        '$tempestStationTilesLogLabel socket problem callback failed: '
        '${AppLog.instance.mask('$error')}',
      );
    }
  }

  void _reject(String message) {
    _stopped = true;
    _subscription?.cancel();
    _subscription = null;
    // FB Changed (20261228): close through _closeChannel, so an asynchronous
    // close error on a failed socket stays out of the app zone. The old block
    // is kept, commented, for history.
    // try {
    //   _channel?.sink.close();
    // } catch (_) {
    //   // Closing an already closed socket is not an error.
    // }
    final channel = _channel;
    _channel = null;
    _closeChannel(channel);
    // FB Changed (20261228): a rejected socket waits for no retry, so the Data
    // status row shows no stale next retry time. This line is new.
    _nextRetryAt = null;
    _setState(SocketState.rejected, message);
  }

  void _setState(SocketState state, String? message) {
    _state = state;
    onState(state, message);
  }
}
