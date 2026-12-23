// Tempest Console
// FB Changed (20261212): created this file. It keeps one live socket open,
// listens for obs_st, rapid wind and strikes, and reconnects with backoff after
// the server's 10-minute idle close. It never keeps a second connection open.

import 'dart:async';
import 'dart:convert';

// FB Changed (20261223): the socket exposes a test-only raw frame entry point.
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/backoff.dart';
import '../../core/log.dart';
import 'models.dart';

enum SocketState { stopped, connecting, live, waiting, rejected }

class WeatherFlowSocket {
  WeatherFlowSocket({
    required this.token,
    required this.deviceId,
    required this.onObservation,
    required this.onRapidWind,
    required this.onStrike,
    required this.onState,
  });

  final String token;
  final int deviceId;
  final void Function(Observation) onObservation;
  final void Function(RapidWind) onRapidWind;
  final void Function(Strike) onStrike;
  final void Function(SocketState state, String? message) onState;

  final Backoff _backoff = Backoff();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retry;
  int _attempt = 0;
  bool _stopped = false;
  SocketState _state = SocketState.stopped;

  SocketState get state => _state;

  void start() {
    _stopped = false;
    _open();
  }

  void stop() {
    _stopped = true;
    _retry?.cancel();
    _retry = null;
    _subscription?.cancel();
    _subscription = null;
    _channel?.sink.close();
    _channel = null;
    _setState(SocketState.stopped, null);
  }

  Future<void> _open() async {
    if (_stopped || _channel != null) {
      return;
    }
    _setState(SocketState.connecting, null);
    try {
      final uri = Uri.parse(
        'wss://ws.weatherflow.com/swd/data?token=${Uri.encodeQueryComponent(token)}',
      );
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      _subscription = channel.stream.listen(
        _onMessage,
        onError: (Object error) {
          AppLog.instance.warn('WeatherFlow socket error: $error');
          _dropAndRetry();
        },
        onDone: () {
          final code = channel.closeCode;
          if (code == 401 || code == 403 || code == 1008) {
            _reject('WeatherFlow closed the socket: check the token');
            return;
          }
          _dropAndRetry();
        },
        cancelOnError: false,
      );
      _send(<String, dynamic>{
        'type': 'listen_start',
        'device_id': deviceId,
        // FB Changed (20261215): the client ids use the Tempest Dashboard
        // name now. The old ids are kept, commented, for history.
        // 'id': 'tempest-console-obs',
        'id': 'tempest-dashboard-obs',
      });
      _send(<String, dynamic>{
        'type': 'listen_rapid_start',
        'device_id': deviceId,
        // 'id': 'tempest-console-rapid',
        'id': 'tempest-dashboard-rapid',
      });
      _attempt = 0;
      _setState(SocketState.live, null);
    } catch (error) {
      AppLog.instance.warn('WeatherFlow socket connect failed: $error');
      _channel = null;
      _scheduleRetry();
    }
  }

  void _dropAndRetry() {
    _subscription?.cancel();
    _subscription = null;
    try {
      _channel?.sink.close();
    } catch (_) {
      // Closing an already closed socket is not an error.
    }
    _channel = null;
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
      AppLog.instance.warn('WeatherFlow socket send failed: $error');
    }
  }

  void _onMessage(dynamic raw) {
    if (raw is! String) {
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return;
      }
      final type = decoded['type'];
      switch (type) {
        case 'obs_st':
          final obs = decoded['obs'];
          if (obs is List && obs.isNotEmpty && obs.first is List) {
            final observation =
                Observation.fromObsSt(obs.first as List<dynamic>);
            if (observation != null) {
              onObservation(observation);
            }
          }
        case 'rapid_wind':
          final ob = decoded['ob'];
          if (ob is List && ob.length >= 3) {
            final seconds = ob[0];
            final speed = ob[1];
            final direction = ob[2];
            if (seconds is num && speed is num && direction is num) {
              onRapidWind(RapidWind(
                time: DateTime.fromMillisecondsSinceEpoch(
                  seconds.toInt() * 1000,
                  isUtc: true,
                ),
                speed: speed.toDouble(),
                direction: direction.toDouble(),
              ));
            }
          }
        case 'evt_strike':
          final evt = decoded['evt'];
          if (evt is List && evt.length >= 3) {
            final seconds = evt[0];
            final distance = evt[1];
            if (seconds is num && distance is num) {
              onStrike(Strike(
                time: DateTime.fromMillisecondsSinceEpoch(
                  seconds.toInt() * 1000,
                  isUtc: true,
                ),
                distanceKm: distance.toDouble(),
              ));
            }
          }
        case 'evt_precip':
          // Rain onset is used by the rain tile through the rain counter.
          break;
        case 'error':
          // FB Changed (20261212): the service reports a rejected token in an
          // error frame. Stop retrying instead of cycling every 30 seconds.
          final status =
              decoded['status_code'] is num ? (decoded['status_code'] as num).toInt() : null;
          if (status == 401 || status == 403) {
            _reject('WeatherFlow rejected the token');
            return;
          }
          AppLog.instance.warn('WeatherFlow socket error frame: ${decoded['status_message']}');
        case 'ack':
          break;
        default:
          break;
      }
    } catch (error) {
      AppLog.instance.warn('WeatherFlow socket message skipped: $error');
    }
  }

  // FB Changed (20261223): let tests send a raw WebSocket frame through the
  // real message handler without a network connection. Production still uses
  // only the connected channel stream.
  @visibleForTesting
  void handleMessageForTest(dynamic raw) {
    _onMessage(raw);
  }

  void _reject(String message) {
    _stopped = true;
    _subscription?.cancel();
    _subscription = null;
    try {
      _channel?.sink.close();
    } catch (_) {
      // Closing an already closed socket is not an error.
    }
    _channel = null;
    _setState(SocketState.rejected, message);
  }

  void _setState(SocketState state, String? message) {
    _state = state;
    onState(state, message);
  }
}
