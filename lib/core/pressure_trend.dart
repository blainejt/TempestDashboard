// Tempest Console
// FB Changed (20261213): created this file. It turns the pressure history into
// the three-hour tendency and rate that the pressure tile shows.

/// The three tendency words the pressure tile can show.
enum PressureTendency { rising, falling, steady }

/// One pressure value and the time it was measured.
class PressureSample {
  const PressureSample(this.time, this.value);

  final DateTime time;
  final double value;
}

/// A pressure change over a span and the word that describes it.
class PressureTrend {
  // FB Changed (20261214): the change is scaled to the caller's span, not
  // always three hours, so a one hour row shows a one hour change.
  // const PressureTrend(this.changePer3h, this.tendency);
  const PressureTrend(this.changePer, this.tendency);

  /// The change in hPa over the reporting span, scaled to that span. It is
  /// three hours by default and one hour when the caller asks for that.
  // final double changePer3h;
  final double changePer;

  final PressureTendency tendency;

  String get label {
    switch (tendency) {
      case PressureTendency.rising:
        return 'Rising';
      case PressureTendency.falling:
        return 'Falling';
      case PressureTendency.steady:
        return 'Steady';
    }
  }

  /// Example: -1.4 hPa / 3h.
  String get rateLabel {
    // FB Changed (20261214): read the new field.
    // final sign = changePer3h >= 0 ? '+' : '-';
    // return '$sign${changePer3h.abs().toStringAsFixed(1)} hPa / 3h';
    final sign = changePer >= 0 ? '+' : '-';
    return '$sign${changePer.abs().toStringAsFixed(1)} hPa / 3h';
  }
}

/// The pressure change over the last [window], normally three hours.
///
/// The anchor is the sample nearest to the start of the window, not the oldest
/// sample in the buffer. A long buffer therefore cannot dilute the rate. If the
/// history is shorter than the window, the oldest sample is the anchor and the
/// change is scaled to three hours. The function returns null until the history
/// covers at least 15 minutes, because a shorter span is only noise.
///
/// A change of [steadyBand] hPa or less is steady. The default 0.5 hPa is the
/// usual band between a rising and a falling tendency on a home barometer.
PressureTrend? pressureTrendFor(
  List<PressureSample> samples, {
  Duration window = const Duration(hours: 3),
  double steadyBand = 0.5,
  // FB Changed (20261214): the span the change is reported over. Three hours
  // keeps the old numbers; one hour gives the real one hour change.
  Duration per = const Duration(hours: 3),
}) {
  if (samples.length < 2 ||
      window <= Duration.zero ||
      steadyBand < 0 ||
      per <= Duration.zero) {
    return null;
  }
  final sorted = List<PressureSample>.of(samples)
    ..sort((a, b) => a.time.compareTo(b.time));
  // FB Changed (20261215): drop a sample with a bad pressure value, so one
  // bad row cannot poison the trend. The old list of one sample check stays
  // above for history.
  sorted.removeWhere((sample) => !sample.value.isFinite);
  if (sorted.length < 2) {
    return null;
  }
  final last = sorted.last;
  final target = last.time.subtract(window);
  var anchor = sorted.first;
  var nearest = const Duration(days: 3650);
  for (final sample in sorted) {
    final gap = sample.time.difference(target).abs();
    if (gap < nearest) {
      nearest = gap;
      anchor = sample;
    }
  }
  final span = last.time.difference(anchor.time);
  if (span.inMinutes < 15) {
    return null;
  }
  final hours = span.inSeconds / 3600.0;
  if (hours <= 0) {
    return null;
  }
  // FB Changed (20261214): scale to the caller's span instead of a fixed
  // three hours. The old line is kept for history.
  // final change = (last.value - anchor.value) / hours * 3.0;
  final change =
      (last.value - anchor.value) / hours * per.inSeconds / 3600.0;
  final tendency = change >= steadyBand
      ? PressureTendency.rising
      : change <= -steadyBand
      ? PressureTendency.falling
      : PressureTendency.steady;
  return PressureTrend(change, tendency);
}
