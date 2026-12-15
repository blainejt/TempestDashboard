// Tempest Console
// FB Changed (20261215): the lightning tile shows several forked strokes during
// a strike. This test checks that at least two forks overlap and that bad
// progress values stay quiet.

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/lightning_icon.dart';

void main() {
  test('a lightning strike shows several forked strokes', () {
    var peak = 0;
    for (var i = 0; i <= 100; i++) {
      final alphas = lightningForkAlphas(i / 100);
      final visible = alphas.where((alpha) => alpha > 0.3).length;
      if (visible > peak) {
        peak = visible;
      }
    }
    // FB Changed (20261215): all three forks overlap around the middle of
    // the strike, so the icon reads as a multi-stroke flash.
    expect(peak, 3);
    expect(lightningForkAlphas(0).every((alpha) => alpha == 0), isTrue);
    expect(lightningForkAlphas(1).every((alpha) => alpha == 0), isTrue);
    expect(
      lightningForkAlphas(double.nan).every((alpha) => alpha == 0),
      isTrue,
    );
    expect(lightningForkAlphas(-1).every((alpha) => alpha == 0), isTrue);
    expect(lightningForkAlphas(2).every((alpha) => alpha == 0), isTrue);
  });
}
