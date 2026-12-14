// Tempest Console
// FB Changed (20261212): created this file. It turns the station's cumulative
// rain counter into a smoothed rate in mm per hour. A counter reset is treated
// as a new rain day, not as negative rain.

class RainTracker {
  RainTracker({this.smoothing = 3});

  final int smoothing;
  double? _lastTotal;
  DateTime? _lastTime;
  final List<double> _rates = <double>[];

  /// The current smoothed rate in mm/h, or null until two reports arrive.
  double? get rate => _rates.isEmpty ? null : _rates.last;

  /// Feed every obs_st report. Returns the smoothed rate.
  double? add(DateTime time, double totalMm) {
    final lastTotal = _lastTotal;
    final lastTime = _lastTime;
    if (lastTotal == null || lastTime == null) {
      _lastTotal = totalMm;
      _lastTime = time;
      return null;
    }
    final elapsedHours =
        time.difference(lastTime).inMilliseconds / Duration.millisecondsPerHour;
    if (elapsedHours <= 0) {
      return rate;
    }
    var delta = totalMm - lastTotal;
    if (delta < -0.01) {
      // The station reset the counter at local midnight.
      delta = 0;
    }
    if (delta < 0) {
      delta = 0;
    }
    final instant = (delta / elapsedHours).clamp(0.0, 500.0).toDouble();
    _rates.add(instant);
    while (_rates.length > smoothing) {
      _rates.removeAt(0);
    }
    _lastTotal = totalMm;
    _lastTime = time;
    final total = _rates.fold<double>(0, (sum, value) => sum + value);
    return total / _rates.length;
  }

  void reset() {
    _lastTotal = null;
    _lastTime = null;
    _rates.clear();
  }
}
