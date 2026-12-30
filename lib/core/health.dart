// Tempest Console
// FB Changed (20261212): created this file. It tracks the state of every data
// source so the status strip and the settings screen can show what is wrong.

import 'package:flutter/foundation.dart';
// FB Changed (20261230): the Data status report text uses the shared masked log
// writer and the exact local time format. These import lines are new.
import 'log.dart';
import 'time_format.dart';

enum HealthState { unknown, ok, stale, error, disabled }

// FB Changed (20261228): the live WebSocket phase shown in the Data status row.
// This enum is new.
enum LiveSocketPhase { stopped, connecting, live, reconnecting, rejected }

class SourceHealth {
  SourceHealth({
    required this.id,
    required this.label,
    this.state = HealthState.unknown,
    this.message,
    this.lastSuccess,
    this.staleAfter = const Duration(minutes: 15),
    // FB Changed (20261224): local file checks, such as Config files, can turn
    // the stale timer off. The old default behavior stays true for data feeds.
    this.monitorStale = true,
    // FB Changed (20261228): a hidden entry stays tracked but is left out of
    // the footer and the Source health lists, so old single station entries do
    // not show as waiting while saved accounts supply the data. This parameter
    // is new.
    this.hidden = false,
    // FB Changed (20261228): the Data status row shows the live WebSocket
    // phase, retry attempt count, next retry time and last live time for a
    // station source. These parameters are new.
    this.liveSocketPhase,
    this.liveSocketAttempt = 0,
    this.liveSocketNextRetry,
    this.liveSocketLastLive,
    // FB Changed (20261228): true when the current error came from the live
    // WebSocket, so a REST success cannot clear it before the socket is live
    // again. This parameter is new.
    this.liveSocketError = false,
  });

  final String id;
  final String label;
  HealthState state;
  String? message;
  DateTime? lastSuccess;
  // FB Changed (20261214): a slow source, such as the half-hour station
  // statistics, says when it counts as stale. The old sweep used 15 minutes
  // for every source.
  Duration staleAfter;

  // FB Changed (20261224): true means a long gap without a new success marks
  // the source stale. Config files set this to false because they reload when
  // their files change. This field is new.
  final bool monitorStale;

  // FB Changed (20261228): true hides the entry from the visible health lists
  // without a state change. This field is new.
  bool hidden;

  // FB Changed (20261228): the live WebSocket phase, retry attempt count, next
  // retry time and last live time for the Data status row. These fields are
  // new. A null phase means this source has no live WebSocket row.
  LiveSocketPhase? liveSocketPhase;
  int liveSocketAttempt;
  DateTime? liveSocketNextRetry;
  DateTime? liveSocketLastLive;
  // FB Changed (20261228): true while the current error belongs to the live
  // WebSocket. This field is new.
  bool liveSocketError;
  // FB Changed (20261230): REST pause end, retry in progress flag and the last
  // retry result, so Data status shows pause times and retry progress. These
  // fields are new.
  DateTime? pauseUntil;
  bool retrying = false;
  String? lastRetryResult;

  Duration get age => lastSuccess == null
      ? const Duration(days: 3650)
      : DateTime.now().toUtc().difference(lastSuccess!);

  bool get isBad => state == HealthState.error || state == HealthState.stale;
}

class HealthRegistry extends ChangeNotifier {
  final Map<String, SourceHealth> _items = <String, SourceHealth>{};

  // FB Changed (20261228): hidden entries are left out of the visible health
  // lists. The old getter line is kept, commented, for history.
  // List<SourceHealth> get items => _items.values.toList(growable: false);
  List<SourceHealth> get items => _items.values
      .where((item) => !item.hidden)
      .toList(growable: false);

  // FB Changed (20261222): the sources that are stale or in error, in the
  // order they were added. The footer uses this for its data status icon.
  // FB Changed (20261228): hidden entries no longer count as problems. The old
  // getter lines are kept, commented, for history.
  // List<SourceHealth> get badItems =>
  //     _items.values.where((item) => item.isBad).toList(growable: false);
  List<SourceHealth> get badItems => _items.values
      .where((item) => !item.hidden && item.isBad)
      .toList(growable: false);

  // FB Changed (20261224): the config health entry when a config file failed to
  // load. The footer uses this for the full-width error bar. This getter is new.
  SourceHealth? get configError {
    for (final item in _items.values) {
      if (item.id == 'config' && item.state == HealthState.error) {
        return item;
      }
    }
    return null;
  }

  // FB Changed (20261222): the worst state across all sources. An error beats
  // a stale source. Disabled, waiting and healthy sources do not count as a
  // problem, so the icon stays green while a feed is simply off.
  HealthState get worstState {
    var worst = HealthState.ok;
    for (final item in _items.values) {
      // FB Changed (20261228): hidden entries do not set the footer icon.
      if (item.hidden) {
        continue;
      }
      if (item.state == HealthState.error) {
        return HealthState.error;
      }
      if (item.state == HealthState.stale) {
        worst = HealthState.stale;
      }
    }
    return worst;
  }

  // FB Changed (20261222): a short plain text tooltip for the footer data
  // status icon. It names up to four bad sources, so a lost internet
  // connection or an offline Tempest station can be read at a glance.
  String get statusSummary {
    final bad = badItems;
    if (bad.isEmpty) {
      return 'Data status: no problems';
    }
    final parts = bad.take(4).map(
          (item) => '${item.label} '
              '${item.state == HealthState.error ? 'error' : 'stale'}',
        );
    final extra = bad.length > 4 ? ' and ${bad.length - 4} more' : '';
    return 'Data status: ${parts.join(', ')}$extra';
  }

  // FB Changed (20261230): the masked Data status summary used by the Copy
  // status action and the saved error reports. It lists each visible source,
  // its state, cause, exact local last good time and live WebSocket details.
  // This method is new.
  String dataStatusReportText({DateTime? now}) {
    try {
      final items = this.items
          .where((item) => item.id != 'config')
          .toList(growable: false);
      // FB Changed (20261230): the summary line now comes from the shared Data
      // status text helper, so the dialog and the copied report use the same
      // words. The old lines are kept, commented, for history.
      // final problemCount = items.where((item) => item.isBad).length;
      // final summary = problemCount == 0
      //     ? 'No problems. Every data source is current.'
      //     : '$problemCount '
      //           '${problemCount == 1 ? 'source needs' : 'sources need'} '
      //           'attention.';
      final summary = HealthRegistry.dataStatusSummaryText(items);
      final checkTime = (now ?? DateTime.now()).toUtc();
      final buffer = StringBuffer();
      buffer.writeln('Data status · checked ${clock(checkTime, seconds: true)}');
      buffer.writeln(summary);
      for (final item in items) {
        // FB Changed (20261230): the state name now comes from the shared Data
        // status text helper. The old line is kept, commented, for history.
        // final stateLabel = _healthStateLabel(item.state);
        final stateLabel = HealthRegistry.dataStatusStateLabel(item.state);
        buffer.writeln('${item.label}: $stateLabel');
        final message = item.message?.trim() ?? '';
        if (message.isNotEmpty) {
          buffer.writeln('  Cause: $message');
        }
        // FB Changed (20261230): the last good time and age now come from the
        // shared Data status text helper. The old lines are kept, commented, for
        // history.
        // final lastSuccess = item.lastSuccess;
        // if (lastSuccess == null) {
        //   buffer.writeln('  Last good: none yet');
        // } else {
        //   buffer.writeln(
        //     '  Last good: ${clock(lastSuccess, seconds: true)} '
        //     '(${age(lastSuccess)})',
        //   );
        // }
        final lastGood = HealthRegistry.dataStatusLastGood(item);
        if (lastGood.clockText == null) {
          buffer.writeln('  Last good: ${lastGood.ageText}');
        } else {
          buffer.writeln(
            '  Last good: ${lastGood.clockText} (${lastGood.ageText})',
          );
        }
        // FB Changed (20261230): the copied report now includes the pause end,
        // the retry progress and the last retry result. These lines are new.
        final retryText = HealthRegistry.dataStatusRetryText(item);
        if (retryText != null) {
          buffer.writeln('  $retryText');
        }
        final lastRetryText = HealthRegistry.dataStatusLastRetryText(item);
        if (lastRetryText != null) {
          buffer.writeln('  $lastRetryText');
        }
        final phase = item.liveSocketPhase;
        if (phase != null) {
          // FB Changed (20261230): the live WebSocket lines now come from the
          // shared Data status text helpers. The old lines are kept, commented,
          // for history.
          // final nextRetry = item.liveSocketNextRetry;
          // final nextText = nextRetry == null
          //     ? 'none'
          //     : clock(nextRetry, seconds: true);
          // buffer.writeln(
          //   '  Live WebSocket: ${_liveSocketPhaseLabel(phase)} · '
          //   'Attempt ${item.liveSocketAttempt} · Next retry: $nextText',
          // );
          // final lastLive = item.liveSocketLastLive;
          // buffer.writeln(
          //   lastLive == null
          //       ? '  Last live: none yet'
          //       : '  Last live: ${clock(lastLive, seconds: true)} '
          //             '(${age(lastLive)})',
          // );
          buffer.writeln(
            '  ${HealthRegistry.dataStatusSocketText(item)}',
          );
          buffer.writeln(
            '  ${HealthRegistry.dataStatusLastLiveText(item)}',
          );
        }
      }
      return AppLog.instance.mask(buffer.toString().trim());
    } catch (_) {
      return 'Data status summary is not available.';
    }
  }

  // FB Changed (20261230): the Data status text helpers below are shared by the
  // Data status dialog and the copied status report, so their state, last good
  // and socket text cannot drift apart. The old report-only helpers are kept,
  // commented, for history.
  /*
  // FB Changed (20261230): the short state name used in the report text. This
  // helper is new.
  static String _healthStateLabel(HealthState state) {
    switch (state) {
      case HealthState.error:
        return 'Error';
      case HealthState.stale:
        return 'Stale';
      case HealthState.disabled:
        return 'Off';
      case HealthState.unknown:
        return 'Waiting';
      case HealthState.ok:
        return 'OK';
    }
  }

  // FB Changed (20261230): the short live WebSocket phase name for the report
  // text. This helper is new.
  static String _liveSocketPhaseLabel(LiveSocketPhase phase) {
    switch (phase) {
      case LiveSocketPhase.stopped:
        return 'Off';
      case LiveSocketPhase.connecting:
        return 'Connecting';
      case LiveSocketPhase.live:
        return 'Live';
      case LiveSocketPhase.reconnecting:
        return 'Reconnecting';
      case LiveSocketPhase.rejected:
        return 'Rejected';
    }
  }
  */

  // FB Changed (20261230): the one line Data status summary for the dialog
  // header and the copied report. This method is new.
  static String dataStatusSummaryText(Iterable<SourceHealth> items) {
    final problemCount = items.where((item) => item.isBad).length;
    return problemCount == 0
        ? 'No problems. Every data source is current.'
        : '$problemCount '
              '${problemCount == 1 ? 'source needs' : 'sources need'} '
              'attention.';
  }

  // FB Changed (20261230): the short state name for the Data status dialog and
  // the copied report. This method is new.
  static String dataStatusStateLabel(HealthState state) {
    switch (state) {
      case HealthState.error:
        return 'Error';
      case HealthState.stale:
        return 'Stale';
      case HealthState.disabled:
        return 'Off';
      case HealthState.unknown:
        return 'Waiting';
      case HealthState.ok:
        return 'OK';
    }
  }

  // FB Changed (20261230): the short live WebSocket phase name for the Data
  // status dialog and the copied report. This method is new.
  static String dataStatusPhaseLabel(LiveSocketPhase phase) {
    switch (phase) {
      case LiveSocketPhase.stopped:
        return 'Off';
      case LiveSocketPhase.connecting:
        return 'Connecting';
      case LiveSocketPhase.live:
        return 'Live';
      case LiveSocketPhase.reconnecting:
        return 'Reconnecting';
      case LiveSocketPhase.rejected:
        return 'Rejected';
    }
  }

  // FB Changed (20261230): the last good age text and exact local clock text
  // for the Data status dialog and the copied report. A null clock means there
  // is no last good time yet. This method is new.
  static ({String ageText, String? clockText}) dataStatusLastGood(
    SourceHealth item,
  ) {
    final lastSuccess = item.lastSuccess;
    if (lastSuccess == null) {
      return (ageText: 'none yet', clockText: null);
    }
    return (
      ageText: age(lastSuccess),
      clockText: clock(lastSuccess, seconds: true),
    );
  }

  // FB Changed (20261230): the retry progress line for the Data status dialog
  // and the copied report. It returns null when no retry is running and no
  // pause end is known. This method is new.
  static String? dataStatusRetryText(SourceHealth item) {
    if (item.retrying) {
      return 'Retry in progress...';
    }
    final until = item.pauseUntil;
    // FB Changed (20261230): a pause end in the past no longer shows a next
    // retry time. The old condition line is kept, commented, for history.
    // if (until != null) {
    if (until != null && until.isAfter(DateTime.now().toUtc())) {
      return 'Next retry at: ${clock(until.toLocal(), seconds: true)}';
    }
    return null;
  }

  // FB Changed (20261230): the last retry result line for the Data status row.
  // It returns null when no retry result is saved. This method is new.
  static String? dataStatusLastRetryText(SourceHealth item) {
    final result = item.lastRetryResult?.trim() ?? '';
    if (result.isEmpty) {
      return null;
    }
    return 'Last retry: $result';
  }

  // FB Changed (20261230): the live WebSocket line for the Data status dialog
  // and the copied report. This method is new.
  static String dataStatusSocketText(SourceHealth item) {
    final phase = item.liveSocketPhase;
    final label = phase == null ? 'Unknown' : dataStatusPhaseLabel(phase);
    final nextRetry = item.liveSocketNextRetry;
    final nextText = nextRetry == null
        ? 'none'
        : clock(nextRetry, seconds: true);
    return 'Live WebSocket: $label · Attempt ${item.liveSocketAttempt} · '
        'Next retry: $nextText';
  }

  // FB Changed (20261230): the last live line for the Data status dialog and
  // the copied report. This method is new.
  static String dataStatusLastLiveText(SourceHealth item) {
    final lastLive = item.liveSocketLastLive;
    if (lastLive == null) {
      return 'Last live: none yet';
    }
    return 'Last live: ${clock(lastLive, seconds: true)} (${age(lastLive)})';
  }

  // FB Changed (20261224): a caller can turn the stale timer off for local file
  // checks. The old method is kept, commented, for history.
  // SourceHealth ensure(String id, String label) {
  //   return _items.putIfAbsent(id, () => SourceHealth(id: id, label: label));
  // }
  SourceHealth ensure(String id, String label, {bool monitorStale = true}) {
    return _items.putIfAbsent(
      id,
      () => SourceHealth(
        id: id,
        label: label,
        monitorStale: monitorStale,
      ),
    );
  }

  // FB Changed (20261226): changes the label of an existing health entry and
  // keeps its state, message and last success. A bound station gets its name
  // after the station list loads.
  void relabel(String id, String label) {
    final item = _items[id];
    if (item == null || item.label == label) {
      return;
    }
    _items[id] = SourceHealth(
      id: item.id,
      label: label,
      state: item.state,
      message: item.message,
      lastSuccess: item.lastSuccess,
      staleAfter: item.staleAfter,
      monitorStale: item.monitorStale,
      // FB Changed (20261228): keep the hidden flag across a relabel.
      hidden: item.hidden,
      // FB Changed (20261228): keep the live WebSocket row details across a
      // relabel too. These lines are new.
      liveSocketPhase: item.liveSocketPhase,
      liveSocketAttempt: item.liveSocketAttempt,
      liveSocketNextRetry: item.liveSocketNextRetry,
      liveSocketLastLive: item.liveSocketLastLive,
      // FB Changed (20261228): keep the live socket error owner across a
      // relabel too. This line is new.
      liveSocketError: item.liveSocketError,
    );
    notifyListeners();
  }

  // FB Changed (20261228): hides or shows a health entry without a state
  // change. Saved accounts hide the old single station entries, so the footer
  // and the Data status dialog do not show them as waiting. This method is new.
  void setHidden(String id, bool hidden) {
    final item = _items[id];
    if (item == null || item.hidden == hidden) {
      return;
    }
    item.hidden = hidden;
    notifyListeners();
  }

  // FB Changed (20261228): stores the live WebSocket details for one health
  // entry for the Data status row. A new last live time is kept; a null one
  // leaves the old time in place, so a retry does not erase it. This method is
  // new.
  void updateLiveSocket(
    String id, {
    required LiveSocketPhase phase,
    int attempt = 0,
    DateTime? nextRetry,
    DateTime? lastLive,
  }) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    final cleanAttempt = attempt < 0 ? 0 : attempt;
    final keepLastLive = lastLive ?? item.liveSocketLastLive;
    final changed =
        item.liveSocketPhase != phase ||
        item.liveSocketAttempt != cleanAttempt ||
        item.liveSocketNextRetry != nextRetry ||
        item.liveSocketLastLive != keepLastLive;
    if (!changed) {
      return;
    }
    item
      ..liveSocketPhase = phase
      ..liveSocketAttempt = cleanAttempt
      ..liveSocketNextRetry = nextRetry
      ..liveSocketLastLive = keepLastLive;
    notifyListeners();
  }

  // FB Changed (20261228): keeps the last live time current while the socket is
  // still live, without a rebuild on every live frame. It never moves the time
  // backwards. This method is new.
  void noteLiveSocketTime(String id, DateTime time) {
    final item = _items[id];
    if (item == null || item.liveSocketPhase != LiveSocketPhase.live) {
      return;
    }
    final old = item.liveSocketLastLive;
    if (old != null && !time.isAfter(old)) {
      return;
    }
    item.liveSocketLastLive = time;
  }

  // FB Changed (20261228): marks an error that belongs to the live WebSocket.
  // It stays until the socket is live again, even if a REST read succeeds.
  // This method is new.
  void markLiveSocketError(String id, String message) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    // FB Changed (20261230): a retry with the same cause no longer marks the
    // row again and again, so health listeners wake only on a new cause or
    // state. The old direct lines are kept, commented, for history.
    // item
    //   ..liveSocketError = true
    //   ..state = HealthState.error
    //   ..message = message;
    // notifyListeners();
    final sameCause =
        item.liveSocketError &&
        item.state == HealthState.error &&
        // FB Changed (20261230): the old last condition line is kept,
        // commented, for history. The new condition lines below also end the
        // check while a retry runs, so the retry result is written.
        // item.message == message;
        item.message == message &&
        !item.retrying;
    if (sameCause) {
      return;
    }
    item
      ..liveSocketError = true
      ..state = HealthState.error
      ..message = message;
    // FB Changed (20261230): a socket failure closes retry progress with a
    // failed result, the same as a REST error. This line is new.
    _finishRetry(item, ok: false);
    notifyListeners();
  }

  // FB Changed (20261228): clears a live WebSocket error when the socket is
  // live again. An error from another source is kept. This method is new.
  void markLiveSocketLive(String id, {String message = 'Live'}) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    if (item.state == HealthState.error && !item.liveSocketError) {
      // FB Changed (20261230): a live socket still closes a running retry
      // progress when a REST error stays open, so the row cannot stay on
      // Retry in progress.... These lines are new.
      if (item.retrying) {
        _finishRetry(item, ok: true);
        notifyListeners();
      }
      return;
    }
    item
      ..liveSocketError = false
      ..state = HealthState.ok
      ..message = message
      ..lastSuccess = DateTime.now().toUtc();
    // FB Changed (20261230): a live socket closes retry progress with a
    // successful result, the same as a good REST read. This line is new.
    _finishRetry(item, ok: true);
    notifyListeners();
  }

  // FB Changed (20261230): stores the pause end of a REST source, so Data
  // status shows when the next try can run. This method is new.
  void notePause(String id, DateTime until) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    item
      ..pauseUntil = until
      ..retrying = false;
    // FB Changed (20261230): an automatic pause does not write a retry result,
    // so a source that never retried does not show Last retry. The old line is
    // kept, commented, for history.
    // ..lastRetryResult = 'Paused after a rate limit';
    notifyListeners();
  }

  // FB Changed (20261230): marks a source retry as started, so Data status
  // shows retry progress until the next success or error clears it. This
  // method is new.
  void beginRetry(String id) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    item
      ..retrying = true
      ..pauseUntil = null
      ..lastRetryResult =
          'Retry requested at ${clock(DateTime.now().toUtc(), seconds: true)}';
    notifyListeners();
  }

  // FB Changed (20261230): ends a running retry when no fetch follows it, such
  // as a retry with no active tile view, and keeps a short result. This method
  // is new.
  void endRetry(String id, String result) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    item
      ..retrying = false
      ..pauseUntil = null
      ..lastRetryResult = result;
    notifyListeners();
  }

  // FB Changed (20261230): closes a running retry and keeps its result when a
  // source reports success or error. This helper is new.
  void _finishRetry(SourceHealth item, {required bool ok}) {
    if (!item.retrying) {
      return;
    }
    item
      ..retrying = false
      ..lastRetryResult = ok ? 'Retry succeeded' : 'Retry failed';
  }

  /// FB Changed (20261214): the last good read of one source. The tile frame
  /// writes it as the tile update time.
  DateTime? lastSuccessOf(String id) => _items[id]?.lastSuccess;

  // FB Changed (20261214): a source can give its own stale limit. The old
  // signature is kept for history.
  // void markOk(String id, {String? message}) {
  void markOk(String id, {String? message, Duration? staleAfter}) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    // FB Changed (20261228): while a live WebSocket error is open, a good REST
    // read keeps the error and still records the last good data time and the
    // stale limit. The old first lines are kept, commented, for history.
    // item
    //   ..state = HealthState.ok
    //   ..message = message
    //   ..lastSuccess = DateTime.now().toUtc();
    if (item.liveSocketError &&
        item.liveSocketPhase != LiveSocketPhase.live) {
      item.lastSuccess = DateTime.now().toUtc();
      if (staleAfter != null) {
        item.staleAfter = staleAfter;
      }
      // FB Changed (20261230): a good read clears retry progress and pause end.
      // These lines are new.
      _finishRetry(item, ok: true);
      item.pauseUntil = null;
      notifyListeners();
      return;
    }
    item
      ..liveSocketError = false
      ..state = HealthState.ok
      ..message = message
      ..lastSuccess = DateTime.now().toUtc();
    // FB Changed (20261214): keep the slow source honest for its own period.
    if (staleAfter != null) {
      item.staleAfter = staleAfter;
    }
    // FB Changed (20261230): a good read ends retry progress and any pause.
    // These lines are new.
    _finishRetry(item, ok: true);
    item.pauseUntil = null;
    notifyListeners();
  }

  void markError(String id, String message) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    // FB Changed (20261228): a normal source error is not owned by the live
    // socket. The old lines are kept, commented, for history.
    // item
    //   ..state = HealthState.error
    //   ..message = message;
    item
      ..liveSocketError = false
      ..state = HealthState.error
      ..message = message;
    // FB Changed (20261230): an error closes retry progress; a later pause note
    // sets the pause end again. These lines are new.
    _finishRetry(item, ok: false);
    item.pauseUntil = null;
    notifyListeners();
  }

  void markStale(String id, String message) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    // FB Changed (20261228): a stale source is not owned by the live socket.
    // The old lines are kept, commented, for history.
    // item
    //   ..state = HealthState.stale
    //   ..message = message;
    item
      ..liveSocketError = false
      ..state = HealthState.stale
      ..message = message;
    // FB Changed (20261230): stale clears retry progress and pause end. These
    // lines are new.
    _finishRetry(item, ok: false);
    item.pauseUntil = null;
    notifyListeners();
  }

  void markDisabled(String id, String reason) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    // FB Changed (20261228): an off source is not owned by the live socket.
    // The old lines are kept, commented, for history.
    // item
    //   ..state = HealthState.disabled
    //   ..message = reason;
    item
      ..liveSocketError = false
      ..state = HealthState.disabled
      ..message = reason;
    // FB Changed (20261230): an off source clears retry progress and pause end.
    // These lines are new.
    _finishRetry(item, ok: false);
    item.pauseUntil = null;
    notifyListeners();
  }

  /// Mark every source older than its limit as stale, without touching a
  /// source that is already in error.
  void sweep(Duration limit) {
    var changed = false;
    for (final item in _items.values) {
      // FB Changed (20261224): local checks with the stale timer off keep their
      // state, so Config files never reports stale just because it was not read
      // again. The old sweep had no such skip.
      if (!item.monitorStale) {
        continue;
      }
      // FB Changed (20261214): a slow source uses its own limit. The old line
      // applied the short limit to every source.
      // if (item.state == HealthState.ok && item.age > limit) {
      final sourceLimit = item.staleAfter > limit ? item.staleAfter : limit;
      if (item.state == HealthState.ok && item.age > sourceLimit) {
        item
          ..state = HealthState.stale
          ..message = 'No fresh data for ${item.age.inMinutes} min';
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
    }
  }
}
