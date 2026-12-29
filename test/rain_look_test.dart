// Tempest Console
// FB Changed (20261213): table test for the rain tile sky icon. A forecast
// that says possible rain must stay cloudy.
// FB Changed (20261213): the drops and the icon now share one rule. Only
// measured precipitation shows rain, so a rainy forecast with no measured rain
// is cloudy. The old note is kept for history: only measured precipitation or
// an actual rainy forecast showed drops.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261213): the trace test reads the owner's rain unit.
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/units.dart';
import 'package:tempest_dashboard/core/units.dart';
// import 'package:tempest_console/ui/tiles/tiles.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

void main() {
  RainLook look(
    String icon, {
    bool night = false,
    double rate = 0,
    int precipType = 0,
    double cloudCover = 0,
  }) {
    return rainLookFor(
      night: night,
      rate: rate,
      precipType: precipType,
      icon: icon,
      cloudCover: cloudCover,
    );
  }

  // FB Changed (20261214): the current condition line uses measured rain and
  // the official rate bands. Snow and hail have their own words.
  test('the current condition words follow the rain rate', () {
    expect(
      rainConditionLabel(rate: 0, precipType: 0, look: RainLook.cloudyDay),
      'No rain',
    );
    expect(
      rainConditionLabel(rate: 1, precipType: 1, look: RainLook.rain),
      'Light rain',
    );
    expect(
      rainConditionLabel(rate: 4, precipType: 1, look: RainLook.rain),
      'Moderate rain',
    );
    expect(
      rainConditionLabel(rate: 10, precipType: 1, look: RainLook.rain),
      'Heavy rain',
    );
    expect(
      rainConditionLabel(rate: 4, precipType: 2, look: RainLook.rain),
      'Hail',
    );
    expect(
      rainConditionLabel(rate: 0, precipType: 0, look: RainLook.snow),
      'Snow',
    );
  });

  // FB Changed (20261228): a clear day is a still sun. The other looks keep
  // their motion. This test is new.
  test('only a clear day sun stays still', () {
    expect(rainLookAnimates(RainLook.clearDay), isFalse);
    expect(rainLookAnimates(RainLook.clearNight), isTrue);
    expect(rainLookAnimates(RainLook.cloudyDay), isTrue);
    expect(rainLookAnimates(RainLook.cloudyNight), isTrue);
    expect(rainLookAnimates(RainLook.rain), isTrue);
    expect(rainLookAnimates(RainLook.snow), isTrue);
  });

  test('clear sky follows day and night', () {
    expect(look('clear-day'), RainLook.clearDay);
    expect(look('clear-night', night: true), RainLook.clearNight);
  });

  test('cloudy sky follows day and night', () {
    expect(look('partly-cloudy-day'), RainLook.cloudyDay);
    expect(look('partly-cloudy-night', night: true), RainLook.cloudyNight);
    expect(look('cloudy'), RainLook.cloudyDay);
    expect(look('', cloudCover: 80), RainLook.cloudyDay);
  });

  test('possible rain stays cloudy', () {
    expect(look('possibly-rainy-day'), RainLook.cloudyDay);
    expect(look('possibly-rainy-night', night: true), RainLook.cloudyNight);
    expect(look('possibly-snow-day'), RainLook.cloudyDay);
    expect(look('possibly-snow-night', night: true), RainLook.cloudyNight);
  });

  // FB Changed (20261213): the old test expected a rainy forecast to show
  // rain with no measured rain. That was the bug: the icon kept raining after
  // the drops stopped. The old test is kept for history.
  // test('measured rain and an actual rainy forecast show rain', () {
  //   expect(look('rainy'), RainLook.rain);
  //   expect(look('clear-day', rate: 0.5), RainLook.rain);
  //   expect(look('clear-night', night: true, precipType: 1), RainLook.rain);
  // });
  test('measured rain shows rain', () {
    expect(look('rainy', rate: 0.5), RainLook.rain);
    expect(look('clear-day', rate: 0.5), RainLook.rain);
    expect(look('clear-night', night: true, precipType: 1), RainLook.rain);
    // FB Changed (20261213): a rate below the measured limit is not rain, so
    // the icon and the Today total agree. The old line expected rain.
    // expect(look('rainy', rate: 0.01), RainLook.rain);
    expect(look('rainy', rate: 0.01), RainLook.cloudyDay);
  });

  // FB Changed (20261213): a rainy forecast with no measured rain is a cloudy
  // sky. The tile then shows no drops and no rain icon.
  test('a rainy forecast with no measured rain stays cloudy', () {
    expect(look('rainy'), RainLook.cloudyDay);
    expect(look('rainy', night: true), RainLook.cloudyNight);
    expect(look('thunderstorm'), RainLook.cloudyDay);
  });

  test('snow shows flakes instead of drops', () {
    expect(look('snow'), RainLook.snow);
    expect(look('snow', rate: 0.2), RainLook.snow);
    expect(look('rain-snow'), RainLook.snow);
  });

  // FB Changed (20261213): the rain tile says Trace when rain fell but the
  // day total is below the measurable limit.
  test('a wet day below the measurable limit says Trace', () {
    final units = const Units();
    expect(
      rainTotalLabel(
        units,
        dayRain: 0,
        precipType: 0,
        rate: 0,
        sawRain: false,
      ),
      '0.00 in',
    );
    expect(
      rainTotalLabel(
        units,
        dayRain: 0,
        precipType: 0,
        rate: 0.5,
        sawRain: true,
      ),
      'Trace',
    );
    expect(
      rainTotalLabel(
        units,
        dayRain: 0,
        precipType: 1,
        rate: 0,
        sawRain: true,
      ),
      'Trace',
    );
    expect(
      rainTotalLabel(
        units,
        dayRain: 0.1,
        precipType: 0,
        rate: 0,
        sawRain: true,
      ),
      'Trace',
    );
    // FB Changed (20261213): a little rain earlier today keeps the word after
    // the rain stops.
    expect(
      rainTotalLabel(
        units,
        dayRain: 0,
        precipType: 0,
        rate: 0,
        sawRain: true,
      ),
      'Trace',
    );
    expect(
      rainTotalLabel(
        units,
        dayRain: 0.254,
        precipType: 0,
        rate: 0,
        sawRain: true,
      ),
      '0.01 in',
    );
    expect(
      rainTotalLabel(
        units,
        dayRain: 3.81,
        precipType: 0,
        rate: 0,
        sawRain: true,
      ),
      '0.15 in',
    );
    // FB Changed (20261214): an unknown total is a dash, not a false zero.
    // The old expectation is kept for history.
    // '0.00 in',
    expect(
      rainTotalLabel(
        units,
        dayRain: null,
        precipType: 0,
        rate: 0,
        sawRain: false,
      ),
      '—',
    );
  });
}
