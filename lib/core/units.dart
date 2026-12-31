// Tempest Console
// FB Changed (20261212): created this file. It converts metric station values
// to the units the owner picked, and formats them for the tiles.

import 'dart:math' as math;

enum TempUnit { celsius, fahrenheit }

enum WindUnit { mph, kph, ms }

enum RainUnit { inch, mm, cm }

// FB Changed (20261214): the owner can pick the pressure unit too. Millibar
// and hectopascal are the same size. Inches and millimetres of mercury show
// the same station pressure in another unit.
enum PressureUnit { mbar, hpa, inhg, mmhg }

class Units {
  const Units({
    this.temp = TempUnit.fahrenheit,
    this.wind = WindUnit.mph,
    this.rain = RainUnit.inch,
    // FB Changed (20261214): millibar is the default, because the station
    // sends millibar.
    this.pressureUnit = PressureUnit.mbar,
  });

  final TempUnit temp;
  final WindUnit wind;
  final RainUnit rain;
  final PressureUnit pressureUnit;

  // FB Changed (20261214): the pressure unit joins the copy. The old call is
  // kept for history.
  // Units copyWith({TempUnit? temp, WindUnit? wind, RainUnit? rain}) {
  Units copyWith({
    TempUnit? temp,
    WindUnit? wind,
    RainUnit? rain,
    PressureUnit? pressureUnit,
  }) {
    return Units(
      temp: temp ?? this.temp,
      wind: wind ?? this.wind,
      rain: rain ?? this.rain,
      pressureUnit: pressureUnit ?? this.pressureUnit,
    );
  }

  double temperature(double celsius) =>
      temp == TempUnit.celsius ? celsius : celsius * 9 / 5 + 32;

  String temperatureLabel(double celsius, {int digits = 1}) {
    final value = temperature(celsius);
    final suffix = temp == TempUnit.celsius ? '°C' : '°F';
    return '${value.toStringAsFixed(digits)}$suffix';
  }

  // FB Changed (20261214): a temperature difference is not an absolute
  // temperature. Fahrenheit adds 32 only to an absolute value, so a difference
  // uses the 9/5 scale alone. The trend used temperatureLabel before and showed
  // about +35°F for a +2°C change.
  double temperatureDelta(double celsiusDelta) =>
      temp == TempUnit.celsius ? celsiusDelta : celsiusDelta * 9 / 5;

  String temperatureDeltaLabel(double celsiusDelta, {int digits = 1}) {
    final value = temperatureDelta(celsiusDelta);
    final suffix = temp == TempUnit.celsius ? '°C' : '°F';
    return '${value.toStringAsFixed(digits)}$suffix';
  }

  double windSpeed(double metersPerSecond) {
    switch (wind) {
      case WindUnit.mph:
        return metersPerSecond * 2.2369362920544;
      case WindUnit.kph:
        return metersPerSecond * 3.6;
      case WindUnit.ms:
        return metersPerSecond;
    }
  }

  String windLabel(double metersPerSecond, {int digits = 0}) {
    final suffix = switch (wind) {
      WindUnit.mph => 'mph',
      WindUnit.kph => 'km/h',
      WindUnit.ms => 'm/s',
    };
    return '${windSpeed(metersPerSecond).toStringAsFixed(digits)} $suffix';
  }

  double rainAmount(double millimeters) {
    switch (rain) {
      case RainUnit.inch:
        return millimeters / 25.4;
      case RainUnit.mm:
        return millimeters;
      case RainUnit.cm:
        return millimeters / 10;
    }
  }

  String rainLabel(double millimeters, {int digits = 2}) {
    final suffix = switch (rain) {
      RainUnit.inch => 'in',
      RainUnit.mm => 'mm',
      RainUnit.cm => 'cm',
    };
    return '${rainAmount(millimeters).toStringAsFixed(digits)} $suffix';
  }

  // FB Changed (20261214): the old label always said hPa. The new one follows
  // the owner's choice. One millibar is one hectopascal.
  // String pressureLabel(double hPa, {int digits = 1}) =>
  //     '${hPa.toStringAsFixed(digits)} hPa';

  /// The station value in millibar, converted to the chosen unit.
  double pressure(double mbar) {
    switch (pressureUnit) {
      case PressureUnit.mbar:
      case PressureUnit.hpa:
        return mbar;
      case PressureUnit.inhg:
        return mbar * 0.029529983071445;
      case PressureUnit.mmhg:
        return mbar * 0.75006168270417;
    }
  }

  String get pressureSuffix {
    switch (pressureUnit) {
      case PressureUnit.mbar:
        return 'mbar';
      case PressureUnit.hpa:
        return 'hPa';
      case PressureUnit.inhg:
        return 'inHg';
      case PressureUnit.mmhg:
        return 'mmHg';
    }
  }

  // FB Changed (20261216): old doc line kept, commented, for history.
  // /// Inches of mercury need two places to tell 29.92 from 29.93.
  /// Inches of mercury show three decimal places, like the Tempest app.
  // FB Changed (20261216): inches of mercury show three decimal places, like
  // the Tempest app, so 29.920 keeps the third digit the station reports. The
  // old line is kept, commented, for history.
  // int get pressureDigits => pressureUnit == PressureUnit.inhg ? 2 : 1;
  int get pressureDigits => pressureUnit == PressureUnit.inhg ? 3 : 1;

  String pressureLabel(double mbar, {int? digits}) =>
      '${pressure(mbar).toStringAsFixed(digits ?? pressureDigits)} '
      '$pressureSuffix';

  // FB Changed (20261216): old doc lines kept, commented, for history.
  // /// FB Changed (20261215): the short scale numbers drawn on the pressure
  // /// graph and gauge. mbar, hPa and mmHg use whole numbers; inHg uses two
  // /// decimal places, so 29.92 reads 29.92 on the scale like the main value
  // /// and the trend rows.
  /// FB Changed (20261216): the short scale numbers drawn on the pressure
  /// graph and gauge. mbar, hPa and mmHg use whole numbers; inHg uses three
  /// decimal places, so 29.920 reads the same on the scale as the main value
  /// and the trend rows.
  String pressureScaleLabel(double mbar) {
    // final digits = pressureUnit == PressureUnit.inhg ? 2 : 0;
    final digits = pressureUnit == PressureUnit.inhg ? 3 : 0;
    return pressure(mbar).toStringAsFixed(digits);
  }

  /// Beaufort number from a wind speed in m/s.
  int beaufort(double metersPerSecond) {
    const limits = <double>[
      0.3, 1.6, 3.4, 5.5, 8.0, 10.8, 13.9, 17.2, 20.8, 24.5, 28.5, 32.7,
    ];
    for (var i = 0; i < limits.length; i++) {
      if (metersPerSecond < limits[i]) {
        return i;
      }
    }
    return 12;
  }

  static String compass(double degrees) {
    const points = <String>[
      'N', 'NNE', 'NE', 'ENE', 'E', 'ESE', 'SE', 'SSE',
      'S', 'SSW', 'SW', 'WSW', 'W', 'WNW', 'NW', 'NNW',
    ];
    final normalized = ((degrees % 360) + 360) % 360;
    final index = (normalized / 22.5).round() % 16;
    return points[index];
  }

  /// Wind chill in °C for temperatures at or below 10 °C.
  static double windChill(double celsius, double metersPerSecond) {
    final kph = metersPerSecond * 3.6;
    if (celsius > 10 || kph < 4.8) {
      return celsius;
    }
    return 13.12 +
        0.6215 * celsius -
        11.37 * math.pow(kph, 0.16) +
        0.3965 * celsius * math.pow(kph, 0.16);
  }

  /// Heat index in °C. Uses the Rothfusz fit.
  static double heatIndex(double celsius, double relativeHumidity) {
    if (celsius < 27 || relativeHumidity < 40) {
      return celsius;
    }
    final t = celsius * 9 / 5 + 32;
    final r = relativeHumidity;
    var index = -42.379 +
        2.04901523 * t +
        10.14333127 * r -
        0.22475541 * t * r -
        0.00683783 * t * t -
        0.05481717 * r * r +
        0.00122874 * t * t * r +
        0.00085282 * t * r * r -
        0.00000199 * t * t * r * r;
    if (r < 13 && t >= 80 && t <= 112) {
      index -= ((13 - r) / 4) * math.sqrt((17 - (t - 95).abs()) / 17);
    }
    return (index - 32) * 5 / 9;
  }
}

// FB Changed (20261231): the speed weighted average wind direction used by the
// Tempest forecast parsing and the Open-Meteo client, so the math lives in one
// place. This class is new.
class WindDirectionAverage {
  double _east = 0;
  double _north = 0;
  double _weight = 0;

  /// FB Changed (20261231): adds one wind sample. A missing or calm speed and a
  /// missing or non-finite direction have no effect. This method is new.
  void add(double? speed, double? directionDeg) {
    if (speed == null ||
        !speed.isFinite ||
        speed <= 0 ||
        directionDeg == null ||
        !directionDeg.isFinite) {
      return;
    }
    final radians = directionDeg * math.pi / 180;
    _east += math.sin(radians) * speed;
    _north += math.cos(radians) * speed;
    _weight += speed;
  }

  /// FB Changed (20261231): the mean direction in degrees from 0 to 360, or
  /// null when no sample has a speed and a direction. This getter is new.
  double? get meanDeg {
    if (_weight <= 0) {
      return null;
    }
    var degrees = math.atan2(_east, _north) * 180 / math.pi;
    degrees = (degrees + 360) % 360;
    return degrees;
  }
}
