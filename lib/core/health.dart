// Tempest Console
// FB Changed (20261212): created this file. It tracks the state of every data
// source so the status strip and the settings screen can show what is wrong.

import 'package:flutter/foundation.dart';

enum HealthState { unknown, ok, stale, error, disabled }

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
    item
      ..state = HealthState.ok
      ..message = message
      ..lastSuccess = DateTime.now().toUtc();
    // FB Changed (20261214): keep the slow source honest for its own period.
    if (staleAfter != null) {
      item.staleAfter = staleAfter;
    }
    notifyListeners();
  }

  void markError(String id, String message) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    item
      ..state = HealthState.error
      ..message = message;
    notifyListeners();
  }

  void markStale(String id, String message) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    item
      ..state = HealthState.stale
      ..message = message;
    notifyListeners();
  }

  void markDisabled(String id, String reason) {
    final item = _items[id];
    if (item == null) {
      return;
    }
    item
      ..state = HealthState.disabled
      ..message = reason;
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
