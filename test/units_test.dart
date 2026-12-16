// Tempest Console
// FB Changed (20261212): added tests for the unit conversions and compass.

import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/units.dart';
import 'package:tempest_dashboard/core/units.dart';

void main() {
  test('temperature converts C to F', () {
    const units = Units(temp: TempUnit.fahrenheit);
    expect(units.temperature(0), closeTo(32, 0.001));
    expect(units.temperature(100), closeTo(212, 0.001));
    expect(units.temperatureLabel(20, digits: 1), '68.0°F');
  });

  // FB Changed (20261214): a temperature change has no 32 degree offset. A
  // 2°C change is 3.6°F, not 35.6°F. This keeps the trend and 24 hour change
  // from showing an absolute Fahrenheit value.
  test('temperature differences use the scale only', () {
    const fahrenheit = Units(temp: TempUnit.fahrenheit);
    const celsius = Units(temp: TempUnit.celsius);
    expect(fahrenheit.temperatureDelta(2), closeTo(3.6, 0.001));
    expect(fahrenheit.temperatureDeltaLabel(2), '3.6°F');
    expect(fahrenheit.temperatureDeltaLabel(-2), '-3.6°F');
    expect(celsius.temperatureDeltaLabel(2), '2.0°C');
  });

  test('wind converts m/s to mph and km/h', () {
    const mph = Units(wind: WindUnit.mph);
    const kph = Units(wind: WindUnit.kph);
    expect(mph.windSpeed(10), closeTo(22.369, 0.01));
    expect(kph.windSpeed(10), closeTo(36, 0.001));
  });

  test('rain converts mm to inches', () {
    const inches = Units(rain: RainUnit.inch);
    expect(inches.rainAmount(25.4), closeTo(1, 0.0001));
    expect(inches.rainLabel(12.7), '0.50 in');
  });

  // FB Changed (20261214): the pressure unit choice. One millibar is one
  // hectopascal; the mercury units are the same pressure in another scale.
  test('pressure converts mbar to the chosen unit', () {
    const mbar = Units(pressureUnit: PressureUnit.mbar);
    const hpa = Units(pressureUnit: PressureUnit.hpa);
    const inhg = Units(pressureUnit: PressureUnit.inhg);
    const mmhg = Units(pressureUnit: PressureUnit.mmhg);
    expect(mbar.pressure(1013.2), closeTo(1013.2, 0.001));
    expect(mbar.pressureLabel(1013.2), '1013.2 mbar');
    expect(hpa.pressureLabel(1013.2), '1013.2 hPa');
    expect(inhg.pressure(1013.2), closeTo(29.92, 0.01));
    // FB Changed (20261216): inHg values and scale labels now keep three
    // decimal places. The old lines are kept, commented, for history.
    // expect(inhg.pressureLabel(1013.2), '29.92 inHg');
    expect(inhg.pressureDigits, 3);
    expect(inhg.pressureLabel(1013.2), '29.920 inHg');
    expect(mmhg.pressure(1013.2), closeTo(759.96, 0.1));
    expect(mmhg.pressureLabel(1013.2), '760.0 mmHg');
    // FB Changed (20261215): the graph and gauge scale labels use whole
    // numbers for mbar, hPa and mmHg, and two decimal places for inHg.
    // FB Changed (20261216): inHg scale labels now use three decimal places.
    expect(mbar.pressureScaleLabel(1013.2), '1013');
    expect(hpa.pressureScaleLabel(1013.2), '1013');
    // expect(inhg.pressureScaleLabel(1013.2), '29.92');
    expect(inhg.pressureScaleLabel(1013.2), '29.920');
    expect(mmhg.pressureScaleLabel(1013.2), '760');
  });

  test('compass points', () {
    expect(Units.compass(0), 'N');
    expect(Units.compass(90), 'E');
    expect(Units.compass(225), 'SW');
    expect(Units.compass(359), 'N');
  });

  test('beaufort bands', () {
    const units = Units();
    expect(units.beaufort(0.1), 0);
    expect(units.beaufort(10), 5);
    expect(units.beaufort(40), 12);
  });
}
