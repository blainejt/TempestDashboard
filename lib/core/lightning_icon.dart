// Tempest Console
// FB Changed (20261215): pure helpers for the lightning tile icon. The tile and
// its test use the same fork stroke timing.

import 'dart:math' as math;

/// FB Changed (20261215): the opacity of the three forked strokes at a point
/// in the strike animation. The main stroke is always visible. The forks fade
/// in and out at different times, so one strike shows several strokes.
List<double> lightningForkAlphas(double progress) {
  final t = progress.isFinite ? progress.clamp(0.0, 1.0).toDouble() : 0.0;
  double window(double start, double end) {
    if (t <= start || t >= end) {
      return 0.0;
    }
    final local = (t - start) / (end - start);
    return math.sin(local * math.pi).clamp(0.0, 1.0).toDouble();
  }

  // FB Changed (20261215): the windows overlap around the middle of the
  // strike, so all three forks show together at the brightest point. The old
  // widths are kept, commented, for history.
  // return <double>[
  //   window(0.02, 0.52),
  //   window(0.18, 0.72),
  //   window(0.32, 0.88),
  // ];
  return <double>[
    window(0.02, 0.62),
    window(0.12, 0.72),
    window(0.22, 0.88),
  ];
}
