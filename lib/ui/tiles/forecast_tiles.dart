// Tempest Console
// FB Changed (20261231): moved the forecast tile widgets and helpers out of
// tiles.dart into this part file, so both forecast tiles have one owner. This
// file is a part of tiles.dart and shares its imports and private names.

part of 'tiles.dart';

class _ForecastTile extends StatelessWidget {
  const _ForecastTile({required this.controller, required this.station, required this.count});

  final AppController controller;
  // FB Changed (20261226): the station runtime for this tile.
  final StationRuntime station;
  final int count;

  @override
  Widget build(BuildContext context) {
    final days = station.forecast?.days ?? const [];
    if (days.isEmpty) {
      // FB Changed (20261222): with no Tempest station set the tile says it
      // needs one, instead of the waiting text.
      return _Empty(
        message: 'Forecast not loaded',
      );
    }
    final units = controller.profile.units;
    // FB Changed (20261231): the Tempest forecast tile uses the same six
    // columns and icon headings as the Open-Meteo forecast tile: the day, the
    // sky icon, the conditions, the precipitation chance with amount and type,
    // the high and low, and the wind speed with direction. A short tile hides
    // the heading row.
    final shown = days.take(count).toList(growable: false);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final Widget list = ListView.builder(
          padding: EdgeInsets.zero,
          itemCount: shown.length,
          itemBuilder: (context, index) {
            final day = shown[index];
            final chance = day.precipProbability.clamp(0, 100).toInt();
            // FB Changed (20261231): missing wind or rain values now show a
            // dash, and the direction comes from the shared helper so both
            // forecast tiles hide the direction on a calm day.
            final amount = day.precipKnown
                ? units.rainLabel(day.precipMm, digits: 1)
                : '—';
            final windSpeed = day.windKnown
                ? units.windLabel(day.windAvg)
                : '—';
            final windDirection = _forecastWindDirectionLabel(
              day.windKnown ? day.windAvg : null,
              day.windDirectionDeg,
            );
            return _ForecastColumnDayRow(
              key: ValueKey<String>(
                'forecast-day-${day.time.millisecondsSinceEpoch}',
              ),
              keyPrefix: 'forecast',
              dayMs: day.time.millisecondsSinceEpoch,
              dayLabel: dayShort(day.time),
              icon: day.icon,
              iconLabel: day.conditions,
              conditions: day.conditions.isEmpty ? '—' : day.conditions,
              precipitation: '$chance% $amount',
              precipitationType: _forecastPrecipTypeLabel(
                day.precipType,
                chance: chance,
                amountMm: day.precipKnown ? day.precipMm : null,
              ),
              high: units.temperatureLabel(day.max, digits: 0),
              low: units.temperatureLabel(day.min, digits: 0),
              windSpeed: windSpeed,
              windDirection: windDirection,
            );
          },
        );
        // FB Changed (20261231): a tile body under 64 pixels is too short for
        // the heading block, so only the day list shows, like the Open-Meteo
        // tile.
        if (box.maxHeight < 64.0) {
          return list;
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // FB Changed (20261231): the Tempest wind value is the daily
            // average, so the wind tooltip names it.
            const _ForecastColumnHeadingRow(
              keyPrefix: 'forecast',
              windTooltip: 'Average wind speed and direction',
            ),
            const SizedBox(height: 3),
            Container(
              height: 1,
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.10),
            ),
            const SizedBox(height: 2),
            Expanded(child: list),
          ],
        );
      },
    );
  }
}

// FB Changed (20261231): the precipitation type in the short title form both
// forecast tiles show, such as Rain, Snow, Sleet, Storm or Freezing rain. The
// API sends the Tempest type in lower case and Open-Meteo sends None on a dry
// day. A day with no chance and no rain total shows no type, so a dry day does
// not look wet. Blank means no type line.
String _forecastPrecipTypeLabel(
  String rawType, {
  required num? chance,
  required double? amountMm,
}) {
  final trimmed = rawType.trim();
  if (trimmed.isEmpty || trimmed.toLowerCase() == 'none') {
    return '';
  }
  final noChance = chance != null && chance <= 0;
  final noAmount = amountMm == null || amountMm <= 0;
  if (noChance && noAmount) {
    return '';
  }
  return '${trimmed[0].toUpperCase()}${trimmed.substring(1)}';
}

// FB Changed (20261231): the wind direction text both forecast tiles show. A
// missing speed, a calm day, or a missing direction shows no compass point.
String _forecastWindDirectionLabel(double? speed, double? directionDeg) {
  if (speed == null || speed <= 0 || directionDeg == null) {
    return '';
  }
  return Units.compass(directionDeg);
}

/// FB Changed (20261215): the forecast icon string to the sky look used by the
/// rain tile painter. A forecast icon is a sky state, not measured rain, so
/// this mapping is separate from rainLookFor.
RainLook _forecastLook(String icon) {
  final night = icon.contains('night');
  if (icon.contains('snow')) {
    return RainLook.snow;
  }
  // FB Changed (20261231): Open-Meteo drizzle uses the rain look.
  if (icon.contains('rain') ||
      icon.contains('thunder') ||
      icon.contains('drizzle')) {
    return RainLook.rain;
  }
  if (icon.contains('cloudy') ||
      icon.contains('partly') ||
      icon.contains('fog') ||
      icon.contains('wind') ||
      icon.isEmpty ||
      icon == 'unknown') {
    return night ? RainLook.cloudyNight : RainLook.cloudyDay;
  }
  return night ? RainLook.clearNight : RainLook.clearDay;
}

/// FB Changed (20261215): a small forecast sky icon.
class _ForecastIcon extends StatelessWidget {
  const _ForecastIcon({
    super.key,
    required this.icon,
    required this.label,
  });

  final String icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Forecast sky',
      value: label,
      child: SizedBox(
        width: 24,
        height: 24,
        child: CustomPaint(
          // FB Changed (20261231): the sky look is in the key so the forecast
          // golden widget checks can prove each day has the right icon shape
          // and colour. This line is new.
          key: ValueKey<String>('forecast-sky-look-${_forecastLook(icon).name}'),
          painter: _WeatherIconPainter(
            look: _forecastLook(icon),
            progress: 0.0,
          ),
        ),
      ),
    );
  }
}

// FB Changed (20261228): the separate Open-Meteo forecast tile. Each day shows
// the low and high temperature, the average wind with its direction, and the
// precipitation chance with its type. The Open-Meteo credit line sits at the
// bottom of the tile and opens https://open-meteo.com/.
class _OpenMeteoTile extends StatelessWidget {
  const _OpenMeteoTile({
    required this.location,
    required this.point,
    required this.units,
    required this.count,
  });

  final LocationRuntime location;
  final LatLng? point;
  final Units units;
  final int count;

  @override
  Widget build(BuildContext context) {
    final days = location.openMeteo?.days ?? const <OpenMeteoDay>[];
    final Widget body;
    if (point == null) {
      body = const _Empty(
        message: 'Set a location on this tile',
        icon: Icons.cloud_outlined,
      );
    } else if (days.isEmpty) {
      body = _Empty(
        message: location.openMeteoMessage ?? 'Forecast not loaded',
        icon: Icons.cloud_outlined,
      );
    } else {
      final shown = days.take(count).toList(growable: false);
      body = LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final Widget list = ListView.builder(
            padding: EdgeInsets.zero,
            itemCount: shown.length,
            itemBuilder: (context, index) {
              final day = shown[index];
              return _OpenMeteoDayRow(
                key: ValueKey<String>(
                  'open-meteo-day-${day.date.millisecondsSinceEpoch}',
                ),
                day: day,
                units: units,
              );
            },
          );
          // FB Changed (20261231): the heading block takes 19 pixels, so below
          // 64 pixels the tile shows the list only.
          if (box.maxHeight < 64.0) {
            return list;
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const _ForecastColumnHeadingRow(
                keyPrefix: 'open-meteo',
                // FB Changed (20261231): the Open-Meteo tile now shows the daily
                // average wind, like the Tempest tile, so the tooltip names the
                // average.
                // FB Changed (20261231): the fallback wind is the daily maximum,
                // so the tooltip stays neutral. The old line is kept,
                // commented, for history.
                // windTooltip: 'Average wind speed and direction',
                windTooltip: 'Wind speed and direction',
              ),
              const SizedBox(height: 3),
              Container(
                height: 1,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.10),
              ),
              const SizedBox(height: 2),
              Expanded(child: list),
            ],
          );
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: body),
        const _OpenMeteoCredit(),
      ],
    );
  }
}

// FB Changed (20261231): the flex shares of the six forecast tile columns. The
// Tempest forecast tile and the Open-Meteo forecast tile both use them. The
// order is day, sky icon, conditions, precipitation, temperature and wind. The
// heading row and every day row use the same shares, so their columns line up
// at any tile width.
const List<int> _forecastColumnFlex = <int>[16, 7, 24, 17, 11, 17];

// FB Changed (20261231): one cell of the shared forecast column layout. It gets
// a flex share of the row and scales its content down, so a narrow tile never
// overflows. The heading row and the day rows share it, so their columns line
// up.
class _ForecastColumnCell extends StatelessWidget {
  const _ForecastColumnCell({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: _forecastColumnFlex[index],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: child,
        ),
      ),
    );
  }
}

// FB Changed (20261231): two values stacked inside one forecast column, such as
// the chance and amount over the type, the high over the low, or the wind
// speed over the direction. An empty second value keeps a blank line, so the
// top values stay on the same line across all days.
class _ForecastColumnStack extends StatelessWidget {
  const _ForecastColumnStack({
    required this.top,
    required this.bottom,
    required this.topStyle,
    required this.bottomStyle,
  });

  final String top;
  final String bottom;
  final TextStyle topStyle;
  final TextStyle bottomStyle;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Text(top, maxLines: 1, style: topStyle),
        Text(bottom.isEmpty ? ' ' : bottom, maxLines: 1, style: bottomStyle),
      ],
    );
  }
}

// FB Changed (20261231): the heading row shared by both forecast tiles. Each
// column has an icon heading with a tooltip. The key prefix names the tile in
// the heading keys, such as forecast-heading-day or open-meteo-heading-day.
class _ForecastColumnHeadingRow extends StatelessWidget {
  // FB Changed (20261231): each tile passes its own wind tooltip, so the
  // tooltip says what the wind value means.
  const _ForecastColumnHeadingRow({
    required this.keyPrefix,
    required this.windTooltip,
  });

  final String keyPrefix;
  // FB Changed (20261231): the wind tooltip text for this tile.
  final String windTooltip;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.55);
    // FB Changed (20261231): the heading row has the same 2 pixel side padding
    // as a day row, so every heading sits exactly over its column.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: <Widget>[
          _ForecastColumnCell(
            index: 0,
            child: Tooltip(
              key: ValueKey<String>('$keyPrefix-heading-day'),
              message: 'Day',
              child: Icon(
                Icons.calendar_today_outlined,
                size: 13,
                color: color,
              ),
            ),
          ),
          _ForecastColumnCell(
            index: 1,
            child: Tooltip(
              key: ValueKey<String>('$keyPrefix-heading-sky'),
              message: 'Sky',
              child: Icon(Icons.cloud_outlined, size: 13, color: color),
            ),
          ),
          _ForecastColumnCell(
            index: 2,
            child: Tooltip(
              key: ValueKey<String>('$keyPrefix-heading-conditions'),
              message: 'Conditions',
              child: Icon(Icons.notes, size: 13, color: color),
            ),
          ),
          _ForecastColumnCell(
            index: 3,
            child: Tooltip(
              key: ValueKey<String>('$keyPrefix-heading-precipitation'),
              message: 'Precipitation chance, amount and type',
              child: Icon(Icons.water_drop_outlined, size: 13, color: color),
            ),
          ),
          _ForecastColumnCell(
            index: 4,
            child: Tooltip(
              key: ValueKey<String>('$keyPrefix-heading-temperature'),
              message: 'High and low temperature',
              child: Icon(Icons.thermostat, size: 13, color: color),
            ),
          ),
          _ForecastColumnCell(
            index: 5,
            child: Tooltip(
              key: ValueKey<String>('$keyPrefix-heading-wind'),
              // FB Changed (20261231): the wind tooltip comes from the tile, so
              // it names the wind value.
              message: windTooltip,
              child: Icon(Icons.air, size: 13, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

// FB Changed (20261231): one shared day row for both forecast tiles. It keeps
// the row style of the Open-Meteo tile: one line in six columns under the icon
// headings, with the chance and amount over the type, the high over the low,
// and the wind speed over the direction. The key prefix names the tile in the
// sky icon key.
class _ForecastColumnDayRow extends StatelessWidget {
  const _ForecastColumnDayRow({
    super.key,
    required this.keyPrefix,
    required this.dayMs,
    required this.dayLabel,
    required this.icon,
    required this.iconLabel,
    required this.conditions,
    required this.precipitation,
    required this.precipitationType,
    required this.high,
    required this.low,
    required this.windSpeed,
    required this.windDirection,
  });

  final String keyPrefix;
  final int dayMs;
  final String dayLabel;
  final String icon;
  final String iconLabel;
  final String conditions;
  final String precipitation;
  final String precipitationType;
  final String high;
  final String low;
  final String windSpeed;
  final String windDirection;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Tooltip(
        message: conditions,
        // FB Changed (20261231): the conditions text is visible in its column,
        // so the tooltip does not repeat it to screen readers.
        excludeFromSemantics: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            _ForecastColumnCell(
              index: 0,
              child: Text(
                dayLabel,
                maxLines: 1,
                style: _labelStyle(context, size: 12),
              ),
            ),
            _ForecastColumnCell(
              index: 1,
              child: _ForecastIcon(
                key: ValueKey<String>('$keyPrefix-icon-$dayMs'),
                icon: icon,
                label: iconLabel,
              ),
            ),
            _ForecastColumnCell(
              index: 2,
              child: Text(
                conditions,
                maxLines: 1,
                style: _labelStyle(context, size: 11.5),
              ),
            ),
            _ForecastColumnCell(
              index: 3,
              child: _ForecastColumnStack(
                top: precipitation,
                bottom: precipitationType,
                topStyle: _labelStyle(
                  context,
                  size: 12,
                ).copyWith(fontWeight: FontWeight.w600),
                bottomStyle: _labelStyle(context, size: 11),
              ),
            ),
            _ForecastColumnCell(
              index: 4,
              child: _ForecastColumnStack(
                top: high,
                bottom: low,
                topStyle: _labelStyle(
                  context,
                  size: 12.5,
                ).copyWith(fontWeight: FontWeight.w600),
                bottomStyle: _labelStyle(context, size: 11),
              ),
            ),
            _ForecastColumnCell(
              index: 5,
              child: _ForecastColumnStack(
                top: windSpeed,
                bottom: windDirection,
                topStyle: _labelStyle(context, size: 12),
                bottomStyle: _labelStyle(context, size: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// FB Changed (20261228): one day row of the Open-Meteo forecast tile.
class _OpenMeteoDayRow extends StatelessWidget {
  const _OpenMeteoDayRow({super.key, required this.day, required this.units});

  final OpenMeteoDay day;
  final Units units;

  @override
  Widget build(BuildContext context) {
    final high = day.tempMaxC == null
        ? '—'
        : units.temperatureLabel(day.tempMaxC!, digits: 0);
    final low = day.tempMinC == null
        ? '—'
        : units.temperatureLabel(day.tempMinC!, digits: 0);
    // FB Changed (20261231): the tile now shows the daily hourly average wind
    // speed, like the Tempest forecast tile.
    final speed = day.windAvgMps;
    final direction = day.windDirectionDeg;
    final windSpeedText = speed == null ? '—' : units.windLabel(speed);
    // FB Changed (20261231): calm wind now hides the direction on both tiles,
    // through the shared helper.
    final windDirectionText = _forecastWindDirectionLabel(speed, direction);
    final chance = day.precipProbabilityMax;
    final chanceText = chance == null
        ? '—'
        : '${chance.round().clamp(0, 100)}%';
    // FB Changed (20261231): the precipitation column now shows the rain total
    // after the chance, like the Tempest forecast tile. A missing total shows a
    // dash.
    final precipTotal = day.precipitationSumMm;
    final amountText = precipTotal == null
        ? '—'
        : units.rainLabel(precipTotal, digits: 1);
    // FB Changed (20261231): the type now follows the shared dry day rule, so a
    // rainy sky code with no chance and no rain total shows no type, like the
    // Tempest tile.
    final precipitationType = _forecastPrecipTypeLabel(
      day.precipitationType,
      chance: chance,
      amountMm: precipTotal,
    );
    // FB Changed (20261231): the row now uses the shared forecast column row,
    // so the Tempest forecast tile and the Open-Meteo tile have the same look.
    return _ForecastColumnDayRow(
      keyPrefix: 'open-meteo',
      dayMs: day.date.millisecondsSinceEpoch,
      dayLabel: dayShort(day.date),
      icon: openMeteoWeatherIcon(day.weatherCode),
      iconLabel: day.conditions,
      conditions: day.conditions,
      precipitation: '$chanceText $amountText',
      precipitationType: precipitationType,
      high: high,
      low: low,
      windSpeed: windSpeedText,
      windDirection: windDirectionText,
    );
  }
}

// FB Changed (20261228): the credit line on the Open-Meteo forecast tile. The
// Open-Meteo licence asks for a link next to displayed data.
class _OpenMeteoCredit extends StatelessWidget {
  const _OpenMeteoCredit();

  Future<void> _openOpenMeteo() async {
    try {
      final opened = await launchUrl(
        Uri.parse(openMeteoHomeUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        AppLog.instance.warn('Open-Meteo link did not open: $openMeteoHomeUrl');
      }
    } catch (error) {
      AppLog.instance.warn('Open-Meteo link failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      label: openMeteoAttribution,
      child: Tooltip(
        message: 'Open open-meteo.com',
        child: InkWell(
          key: const ValueKey<String>('open-meteo-attribution'),
          onTap: _openOpenMeteo,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Align(
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  openMeteoAttribution,
                  maxLines: 1,
                  style: _labelStyle(context, size: 10).copyWith(
                    color: accent.withValues(alpha: 0.9),
                    decoration: TextDecoration.underline,
                    decorationColor: accent.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
