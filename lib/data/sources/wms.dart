// Tempest Console
// FB Changed (20261212): created this file. It fills a source URL template with
// a map box, size, time and layer. It also builds the list of past frame times
// for radar and satellite loops.

import 'registry.dart';

class WmsUrl {
  static String build({
    required String template,
    required LatLngBounds bounds,
    required int width,
    required int height,
    String? layer,
    String? time,
    String? matrixSet,
    String? key,
  }) {
    final west = bounds.west.toStringAsFixed(4);
    final south = bounds.south.toStringAsFixed(4);
    final east = bounds.east.toStringAsFixed(4);
    final north = bounds.north.toStringAsFixed(4);
    final iso = (time == null || time.isEmpty)
        ? ''
        : Uri.encodeQueryComponent(time);
    return template
        .replaceAll('{west}', west)
        .replaceAll('{south}', south)
        .replaceAll('{east}', east)
        .replaceAll('{north}', north)
        .replaceAll('{bbox}', '$west,$south,$east,$north')
        .replaceAll('{bbox4326}', '$south,$west,$north,$east')
        .replaceAll('{width}', '$width')
        .replaceAll('{height}', '$height')
        .replaceAll('{layer}', Uri.encodeQueryComponent(layer ?? ''))
        .replaceAll('{time}', iso)
        .replaceAll('{matrixSet}', matrixSet ?? '')
        .replaceAll('{key}', key ?? '');
  }

  /// Frame times for GIBS-like sources: now floored to the step, minus the
  /// source latency, then one step per frame into the past.
  static List<DateTime> frames({
    required int count,
    required int stepMinutes,
    Duration latency = const Duration(minutes: 45),
    DateTime? now,
  }) {
    final current = (now ?? DateTime.now().toUtc()).toUtc();
    final step = Duration(minutes: stepMinutes);
    final latestMs =
        ((current.millisecondsSinceEpoch - latency.inMilliseconds) ~/
                step.inMilliseconds) *
            step.inMilliseconds;
    final latest = DateTime.fromMillisecondsSinceEpoch(latestMs, isUtc: true);
    // FB Changed (20261213): the list is oldest first, so every loop plays in
    // time order from the oldest frame to the newest. The old lines are kept
    // for history. They put the newest frame first, so the satellite and the
    // local radar loops played backwards.
    // return List<DateTime>.generate(
    //   count,
    //   (index) => latest.subtract(step * index),
    //   growable: false,
    // );
    return List<DateTime>.generate(
      count,
      (index) => latest.subtract(step * (count - 1 - index)),
      growable: false,
    );
  }
}
