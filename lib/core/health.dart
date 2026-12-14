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

  Duration get age => lastSuccess == null
      ? const Duration(days: 3650)
      : DateTime.now().toUtc().difference(lastSuccess!);

  bool get isBad => state == HealthState.error || state == HealthState.stale;
}

class HealthRegistry extends ChangeNotifier {
  final Map<String, SourceHealth> _items = <String, SourceHealth>{};

  List<SourceHealth> get items => _items.values.toList(growable: false);

  SourceHealth ensure(String id, String label) {
    return _items.putIfAbsent(id, () => SourceHealth(id: id, label: label));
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
