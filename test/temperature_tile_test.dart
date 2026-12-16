// Tempest Console
// FB Changed (20261214): the temperature tile now shows the number on its own
// line, the 24hr diff under it and the 1h and 10m trends under that. This test
// renders the tile and checks the order, the label and that nothing overflows.

import 'dart:io';

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/paths.dart';
import 'package:tempest_dashboard/core/paths.dart';
// import 'package:tempest_console/core/time_format.dart';
import 'package:tempest_dashboard/core/time_format.dart';
// import 'package:tempest_console/data/weatherflow/models.dart';
import 'package:tempest_dashboard/data/weatherflow/models.dart';
// import 'package:tempest_console/state/app_controller.dart';
import 'package:tempest_dashboard/state/app_controller.dart';
// import 'package:tempest_console/ui/layout/layout_spec.dart';
import 'package:tempest_dashboard/ui/layout/layout_spec.dart';
// import 'package:tempest_console/ui/tiles/tiles.dart';
import 'package:tempest_dashboard/ui/tiles/tiles.dart';

// FB Changed (20261216): the tooltip text gives both formulas and the reason
// the numbers differ.
const String _proof1h =
    '1h change: now minus the reading 1 hour ago. PiConsole 3h rate: '
    '(now minus the reading 3 hours ago) divided by the actual hours between '
    'them. The numbers differ because one is a 1 hour change and the other is '
    'a 3 hour average rate. Both use the same station data.';
const String _proof3h =
    'PiConsole 3h rate: (now minus the reading 3 hours ago) divided by the '
    'actual hours between them. 1h change: now minus the reading 1 hour ago. '
    'The numbers differ because one is a 1 hour change and the other is a 3 '
    'hour average rate. Both use the same station data.';

void main() {
  testWidgets('the trends sit under the 24hr diff', (WidgetTester tester) async {
    final support = Directory.systemTemp.createTempSync('tempest_temp_tile');
    addTearDown(() => support.deleteSync(recursive: true));
    final controller = AppController(
      paths: AppPaths(supportDir: support, cacheDir: support),
      bundle: rootBundle,
    );
    addTearDown(controller.dispose);
    const tile = TileSpec(
      id: 'temp',
      type: 'temperature',
      title: 'Temperature',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
    );

    final now = DateTime.now();
    final lowTime = DateTime(now.year, now.month, now.day, 8, 26);
    final highTime = DateTime(now.year, now.month, now.day, 15, 2);
    final utc = DateTime.now().toUtc();
    controller.observation = Observation(
      time: utc,
      windLull: 0,
      windAvg: 0,
      windGust: 0,
      windDirection: 0,
      pressure: 1013,
      temperature: 10,
      humidity: 60,
      illuminance: 0,
      uv: 0,
      solarRadiation: 0,
      rainAccumulated: 0,
      precipType: 0,
      strikeDistance: 0,
      strikeCount: 0,
      battery: 2.6,
      reportIntervalMinutes: 1,
      dayRain: 0,
      rainFinal: null,
      dayRainFinal: 0,
    );
    // A 24 hour difference of 2 C, a one hour rise of 0.5 C and a ten minute
    // rise of 0.2 C. The measured low is the 08:26 row from the station.
    controller.temperature24hAgo = 8;
    controller.temperatureHistory
      ..clear()
      // FB Changed (20261216): a three hour old row of 8.5 C gives the
      // PiConsole 3h rate of (10 - 8.5) / 3 = 0.5 C per hour.
      ..add(PressurePoint(utc.subtract(const Duration(hours: 3)), 8.5))
      ..add(PressurePoint(utc.subtract(const Duration(hours: 1)), 9.5))
      ..add(PressurePoint(utc.subtract(const Duration(minutes: 10)), 9.8));
    controller.todayLowMeasured = DayExtreme(2, lowTime);
    controller.todayHighMeasured = DayExtreme(15, highTime);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              height: 170,
              child: TileBuilder(tile: tile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    final units = controller.profile.units;
    final number = units.temperatureLabel(10, digits: 1);
    final diff = '24hr diff +${units.temperatureDeltaLabel(2)}';
    expect(find.text(number), findsOneWidget);
    expect(find.text(diff), findsOneWidget);
    expect(find.text('Trends'), findsOneWidget);
    // FB Changed (20261216): the 1h tooltip now gives both formulas and the
    // reason the numbers differ. The old expectation is kept, commented, for
    // history.
    // // FB Changed (20261215): the 1h trend says in its hover hint that it is
    // // the measured change over the last hour, not an average hourly rate.
    // expect(
    //   find.byTooltip(
    //     'Measured change over the last hour from the station readings, not '
    //     'an average hourly rate',
    //   ),
    //   findsOneWidget,
    // );
    expect(find.byTooltip(_proof1h), findsOneWidget);
    // The label no longer reads as a clock time.
    expect(find.textContaining('24h '), findsNothing);

    double top(Finder finder) => tester.getTopLeft(finder).dy;
    double left(Finder finder) => tester.getTopLeft(finder).dx;
    // FB Changed (20261214): the temperature is on the left and the trends
    // column sits on its right, under the Trends label.
    expect(left(find.text(number)), lessThan(left(find.text('Trends'))));
    expect(top(find.text('Trends')), lessThan(top(find.text(diff))));
    expect(top(find.text(diff)), lessThan(top(find.textContaining('10m '))));
    expect(
      top(find.textContaining('10m ')),
      lessThan(top(find.textContaining('1h '))),
    );
    expect(
      top(find.textContaining('1h ')),
      lessThan(top(find.textContaining('Feels like'))),
    );

    // The low line shows the measured minute, not the bucket end.
    final lowLine = 'L ${units.temperatureLabel(2, digits: 1)} at '
        '${clock(lowTime, hour12: controller.profile.hour12)}';
    expect(find.textContaining(lowLine), findsOneWidget);
    expect(find.textContaining('at 8:30'), findsNothing);

    // FB Changed (20261214): the tile's own unit must reach the big number as
    // well as the small lines. A Celsius tile shows Celsius here.
    const celsiusTile = TileSpec(
      id: 'temp-c',
      type: 'temperature',
      title: 'Temperature',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
      options: <String, dynamic>{'tempUnit': 'c'},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              height: 170,
              child: TileBuilder(tile: celsiusTile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('10.0°C'), findsOneWidget);
    expect(find.text(number), findsNothing);
    expect(find.textContaining('Feels like 10.0°C'), findsOneWidget);

    // FB Changed (20261216): the PiConsole 3h rate switch is off by default.
    expect(find.textContaining('3h '), findsNothing);

    // FB Changed (20261216): with the switch on the tile shows both the 1h
    // change and the PiConsole 3h average rate, with both tooltips.
    const rateTile = TileSpec(
      id: 'temp-rate',
      type: 'temperature',
      title: 'Temperature',
      x: 0,
      y: 0,
      w: 2,
      h: 2,
      options: <String, dynamic>{'showPiConsoleTrend': true},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              height: 170,
              child: TileBuilder(tile: rateTile, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('1h '), findsOneWidget);
    final rate = (10 - 8.5) / 3;
    final rateLine = '3h +${units.temperatureDeltaLabel(rate)}/hr';
    expect(find.text(rateLine), findsOneWidget);
    expect(find.byTooltip(_proof1h), findsOneWidget);
    expect(find.byTooltip(_proof3h), findsOneWidget);
    expect(
      top(find.textContaining('1h ')),
      lessThan(top(find.textContaining('3h '))),
    );
    expect(
      top(find.textContaining('3h ')),
      lessThan(top(find.textContaining('Feels like'))),
    );
  });
}
