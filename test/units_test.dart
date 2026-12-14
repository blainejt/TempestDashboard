// Tempest Console
// FB Changed (20261212): added tests for the unit conversions and compass.

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_console/core/units.dart';

void main() {
  test('temperature converts C to F', () {
    const units = Units(temp: TempUnit.fahrenheit);
    expect(units.temperature(0), closeTo(32, 0.001));
    expect(units.temperature(100), closeTo(212, 0.001));
    expect(units.temperatureLabel(20, digits: 1), '68.0°F');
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
