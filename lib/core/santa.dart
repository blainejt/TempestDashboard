// Tempest Console
// FB Changed (20261225): created this file. Pure Santa tracker logic for the
// Santa tile. It parses the Google Santa Tracker route feed, moves the route
// stops to the current year's 25 hour trip window, and gives Santa's position,
// heading and presents delivered for any time. No Flutter and no network code
// here, so the tile and the tests use the same rules.

import 'dart:convert';
import 'dart:math' as math;

/// FB Changed (20261225): Santa's home at the North Pole. These are the
/// takeoff and landing coordinates in the Google Santa Tracker route.
const double santaHomeLatitude = 84.6;
const double santaHomeLongitude = 168.0;

/// FB Changed (20261225): the trip starts at 10:00 UTC on 24 December. At that
/// moment 25 December begins in the first time zone (UTC+14). The trip lasts
/// 25 hours, the same length as the Google Santa Tracker window.
const int santaStartHourUtc = 10;
const Duration santaTripDuration = Duration(hours: 25);

/// FB Changed (20261225): presents shares from the Google Santa Tracker. A
/// leg of the trip delivers 30 percent of the presents, spread over the
/// flight. The stay in a city delivers the other 70 percent.
const double santaTransitShare = 0.3;
const double santaCityShare = 0.7;

/// FB Changed (20261225): the total presents in the Google route for 2019 to
/// 2024, used by the built-in fallback route.
const int santaTotalPresents = 7700000000;

/// FB Changed (20261225): the trip start in UTC for a year: 10:00 UTC on
/// 24 December.
DateTime santaStartUtc(int year) => DateTime.utc(year, 12, 24, santaStartHourUtc);

/// FB Changed (20261225): the trip end in UTC for a year: 11:00 UTC on
/// 25 December, 25 hours after the start.
DateTime santaEndUtc(int year) => santaStartUtc(year).add(santaTripDuration);

/// FB Changed (20261225): what the tile shows at a given moment.
enum SantaPhase {
  /// Before the trip starts: Santa is at the North Pole.
  northPole,

  /// The trip is on: Santa moves around the world.
  tracking,

  /// The trip ended: Santa is back at the North Pole.
  delivered,
}

/// FB Changed (20261225): the phase for a moment. Before 10:00 UTC on
/// 24 December it is [SantaPhase.northPole]; until 11:00 UTC on 25 December it
/// is [SantaPhase.tracking]; after that it is [SantaPhase.delivered].
SantaPhase santaPhaseAt(DateTime nowUtc) {
  final utc = nowUtc.toUtc();
  if (utc.isBefore(santaStartUtc(utc.year))) {
    return SantaPhase.northPole;
  }
  if (utc.isBefore(santaEndUtc(utc.year))) {
    return SantaPhase.tracking;
  }
  return SantaPhase.delivered;
}

/// FB Changed (20261225): the next trip start after a moment. Before the start
/// in the same year it is this year; otherwise it is next year.
DateTime santaNextStartUtc(DateTime nowUtc) {
  final utc = nowUtc.toUtc();
  final start = santaStartUtc(utc.year);
  return utc.isBefore(start) ? start : santaStartUtc(utc.year + 1);
}

/// FB Changed (20261225): a simple latitude and longitude pair for the Santa
/// map and the route maths. The core layer does not use the data layer types.
class SantaPoint {
  const SantaPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

/// FB Changed (20261225): one stop in the Santa route. Times are milliseconds
/// since the epoch, in the frame of the route file. [skewSantaStops] moves them
/// to the current year's window. A city stop has an arrival and a departure.
/// The first stop is the takeoff at the North Pole and the last stop is the
/// landing at the North Pole.
class SantaStop {
  const SantaStop({
    required this.id,
    required this.city,
    required this.region,
    required this.latitude,
    required this.longitude,
    required this.arrivalMs,
    required this.departureMs,
    this.population = 0,
    this.presentsDelivered = 0,
  });

  final String id;
  final String city;
  final String region;
  final double latitude;
  final double longitude;
  final int arrivalMs;
  final int departureMs;
  final int population;
  final int presentsDelivered;

  DateTime get arrivalUtc =>
      DateTime.fromMillisecondsSinceEpoch(arrivalMs, isUtc: true);
  DateTime get departureUtc =>
      DateTime.fromMillisecondsSinceEpoch(departureMs, isUtc: true);

  bool get isLanding => id == 'landing';
  bool get isTakeoff => id == 'takeoff';

  SantaStop copyWithTimes({required int arrivalMs, required int departureMs}) {
    return SantaStop(
      id: id,
      city: city,
      region: region,
      latitude: latitude,
      longitude: longitude,
      arrivalMs: arrivalMs,
      departureMs: departureMs,
      population: population,
      presentsDelivered: presentsDelivered,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'city': city,
    'region': region,
    'lat': latitude,
    'lng': longitude,
    'arrival': arrivalMs,
    'departure': departureMs,
    'population': population,
    'presentsDelivered': presentsDelivered,
  };
}

/// FB Changed (20261225): the link and times from the Santa Tracker info file.
class SantaInfo {
  const SantaInfo({required this.routeUrl, this.takeoffMs, this.durationMs});

  final String routeUrl;
  final int? takeoffMs;
  final int? durationMs;
}

/// FB Changed (20261225): the route hosts the app trusts for a route link. A
/// damaged or hostile info file cannot point the app at another server.
const Set<String> santaRouteHosts = <String>{
  'firebasestorage.googleapis.com',
  'santa-api.appspot.com',
};

/// FB Changed (20261225): reads the Santa Tracker info text. The status must be
/// OK. The route link must be HTTPS and on a trusted host. A bad text throws a
/// [FormatException] with a plain message.
SantaInfo parseSantaInfoJson(String text) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    throw FormatException('The Santa tracker feed is not JSON');
  }
  if (decoded is! Map) {
    throw FormatException('The Santa tracker feed is not an object');
  }
  if (decoded['status'] != 'OK') {
    throw FormatException('The Santa tracker feed is not ready');
  }
  // FB Changed (20261225): the live feed sends the route link in a one item
  // list, and an older feed sends it as plain text. Both shapes are read, and
  // the first link on a trusted HTTPS host is used.
  final route = decoded['route'];
  final List<Object?> candidates;
  if (route is String) {
    candidates = <Object?>[route];
  } else if (route is List) {
    candidates = route;
  } else {
    throw FormatException('The Santa tracker feed has no route link');
  }
  String? routeUrl;
  var sawLink = false;
  for (final item in candidates) {
    if (item is! String || item.trim().isEmpty) {
      continue;
    }
    sawLink = true;
    final uri = Uri.tryParse(item.trim());
    if (uri != null &&
        uri.scheme == 'https' &&
        santaRouteHosts.contains(uri.host)) {
      routeUrl = item.trim();
      break;
    }
  }
  if (routeUrl == null) {
    throw FormatException(
      sawLink
          ? 'The Santa tracker route link is not trusted'
          : 'The Santa tracker feed has no route link',
    );
  }
  final takeoff = decoded['takeoff'];
  final duration = decoded['duration'];
  return SantaInfo(
    routeUrl: routeUrl,
    takeoffMs: takeoff is num && takeoff.isFinite ? takeoff.round() : null,
    durationMs: duration is num && duration.isFinite ? duration.round() : null,
  );
}

/// FB Changed (20261225): one route stop from a decoded map. Bad stops give
/// null, so one damaged entry does not break the whole route.
SantaStop? _santaStopFromMap(Object? item) {
  if (item is! Map) {
    return null;
  }
  final id = item['id'];
  if (id is! String || id.isEmpty) {
    return null;
  }
  // FB Changed (20261225): the live feed keeps the point in a location map.
  // A saved route keeps the same two values at the top level, so both shapes
  // are read here.
  final location = item['location'];
  final Object? lat;
  final Object? lng;
  if (location is Map) {
    lat = location['lat'];
    lng = location['lng'];
  } else {
    lat = item['lat'];
    lng = item['lng'];
  }
  if (lat is! num || lng is! num || !lat.isFinite || !lng.isFinite) {
    return null;
  }
  final latitude = lat.toDouble();
  final longitude = lng.toDouble();
  // FB Changed (20261225): the live feed and the saved route both keep the
  // times under arrival and departure.
  final arrival = item['arrival'];
  final departure = item['departure'];
  if (arrival is! num || departure is! num) {
    return null;
  }
  if (!arrival.isFinite || !departure.isFinite) {
    return null;
  }
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    return null;
  }
  final arrivalMs = arrival.round();
  final departureMs = departure.round();
  if (departureMs < arrivalMs) {
    return null;
  }
  final city = item['city'];
  final region = item['region'];
  final population = item['population'];
  final presents = item['presentsDelivered'];
  return SantaStop(
    id: id,
    city: city is String ? city : '',
    region: region is String ? region : '',
    latitude: latitude,
    longitude: longitude,
    arrivalMs: arrivalMs,
    departureMs: departureMs,
    population: population is num && population.isFinite
        ? population.round()
        : 0,
    presentsDelivered: presents is num && presents.isFinite
        ? presents.round()
        : 0,
  );
}

/// FB Changed (20261225): keeps the stops in time order. A stop that starts
/// before the stop before it ends is dropped, so the route can never run
/// backwards.
List<SantaStop> _orderedSantaStops(List<SantaStop> raw) {
  final stops = <SantaStop>[];
  for (final stop in raw) {
    if (stops.isNotEmpty && stop.arrivalMs < stops.last.departureMs) {
      continue;
    }
    stops.add(stop);
  }
  return stops;
}

/// FB Changed (20261225): reads the route text from the Santa Tracker feed. It
/// is a list of stops. Bad stops are skipped. Too few good stops, or a route
/// that does not move forward in time, throws a [FormatException].
List<SantaStop> parseSantaRouteJson(String text) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    throw FormatException('The Santa route is not JSON');
  }
  // FB Changed (20261225): the live route file wraps the stops in an object
  // with a destinations list. A bare list is still read too.
  final Object? list;
  if (decoded is List) {
    list = decoded;
  } else if (decoded is Map && decoded['destinations'] is List) {
    list = decoded['destinations'];
  } else {
    throw FormatException('The Santa route is not a list');
  }
  final raw = <SantaStop>[];
  for (final item in list as List) {
    final stop = _santaStopFromMap(item);
    if (stop != null) {
      raw.add(stop);
    }
  }
  final stops = _orderedSantaStops(raw);
  if (stops.length < 2) {
    throw FormatException('The Santa route has too few stops');
  }
  if (stops.last.arrivalMs <= stops.first.departureMs) {
    throw FormatException('The Santa route times are not in order');
  }
  return stops;
}

/// FB Changed (20261225): moves the route times to the trip window for a year,
/// the same way the Google Santa Tracker web app does. The first departure
/// maps to [fromUtc] and the last arrival maps to [toUtc]; every other time
/// keeps its relative place on that line. The last stop departure belongs to
/// next year, so it lands outside the window; it is kept inside one year of
/// the window, so the time arithmetic cannot overflow.
List<SantaStop> skewSantaStops(
  List<SantaStop> stops, {
  required DateTime fromUtc,
  required DateTime toUtc,
}) {
  if (stops.length < 2) {
    return stops;
  }
  final actualFrom = stops.first.departureMs;
  final actualTo = stops.last.arrivalMs;
  if (actualTo <= actualFrom) {
    return stops;
  }
  final fromMs = fromUtc.toUtc().millisecondsSinceEpoch;
  final toMs = toUtc.toUtc().millisecondsSinceEpoch;
  if (toMs <= fromMs) {
    return stops;
  }
  final low = fromMs - const Duration(days: 366).inMilliseconds;
  final high = toMs + const Duration(days: 366).inMilliseconds;
  int skew(int value) {
    final ratio = (value - actualFrom) / (actualTo - actualFrom);
    final mapped = fromMs + ratio * (toMs - fromMs);
    if (!mapped.isFinite) {
      return toMs;
    }
    if (mapped <= low) {
      return low;
    }
    if (mapped >= high) {
      return high;
    }
    return mapped.round();
  }

  return <SantaStop>[
    for (final stop in stops)
      stop.copyWithTimes(
        arrivalMs: skew(stop.arrivalMs),
        departureMs: skew(stop.departureMs),
      ),
  ];
}

/// FB Changed (20261225): one city of the built-in fallback route.
class _FallbackCity {
  const _FallbackCity(this.name, this.region, this.latitude, this.longitude);

  final String name;
  final String region;
  final double latitude;
  final double longitude;
}

/// FB Changed (20261225): the built-in fallback route, used when the live
/// tracker feed cannot be reached and no saved route exists. The cities run
/// west around the world from the North Pole and back, so the map still shows
/// a trip that makes sense with a countdown and presents delivered.
const List<_FallbackCity> _fallbackCities = <_FallbackCity>[
  _FallbackCity('Provideniya', 'Russia', 64.436249, -173.233337),
  _FallbackCity('Anchorage', 'Alaska', 61.218056, -149.900277),
  _FallbackCity('Vancouver', 'Canada', 49.282729, -123.120738),
  _FallbackCity('San Francisco', 'California', 37.774929, -122.419418),
  _FallbackCity('Denver', 'Colorado', 39.739236, -104.990251),
  _FallbackCity('Chicago', 'Illinois', 41.878114, -87.629798),
  _FallbackCity('New York', 'New York', 40.712784, -74.005941),
  _FallbackCity('Rio de Janeiro', 'Brazil', -22.906847, -43.172896),
  _FallbackCity('London', 'United Kingdom', 51.507351, -0.127758),
  _FallbackCity('Berlin', 'Germany', 52.520007, 13.404954),
  _FallbackCity('Cairo', 'Egypt', 30.04442, 31.235712),
  _FallbackCity('Moscow', 'Russia', 55.755826, 37.6173),
  _FallbackCity('Delhi', 'India', 28.613939, 77.209021),
  _FallbackCity('Beijing', 'China', 39.9042, 116.407396),
  _FallbackCity('Tokyo', 'Japan', 35.689487, 139.691706),
];

/// FB Changed (20261225): the built-in fallback route for a year, already in
/// that year's trip window. It starts at the North Pole at the trip start,
/// visits 15 cities, and lands at the North Pole at the trip end.
List<SantaStop> fallbackSantaStops(int year) {
  final start = santaStartUtc(year);
  final end = santaEndUtc(year);
  final stops = <SantaStop>[
    SantaStop(
      id: 'takeoff',
      city: "Santa's Village",
      region: 'North Pole',
      latitude: santaHomeLatitude,
      longitude: santaHomeLongitude,
      arrivalMs: start.millisecondsSinceEpoch,
      departureMs: start.millisecondsSinceEpoch,
      presentsDelivered: 0,
    ),
  ];
  final count = _fallbackCities.length;
  for (var index = 0; index < count; index++) {
    final city = _fallbackCities[index];
    final arrival = start.add(Duration(minutes: 60 + index * 75));
    final departure = arrival.add(const Duration(minutes: 40));
    stops.add(
      SantaStop(
        id: 'fallback-${index + 1}',
        city: city.name,
        region: city.region,
        latitude: city.latitude,
        longitude: city.longitude,
        arrivalMs: arrival.millisecondsSinceEpoch,
        departureMs: departure.millisecondsSinceEpoch,
        presentsDelivered: (santaTotalPresents * (index + 1) / (count + 1))
            .round(),
      ),
    );
  }
  stops.add(
    SantaStop(
      id: 'landing',
      city: "Santa's Village",
      region: 'North Pole',
      latitude: santaHomeLatitude,
      longitude: santaHomeLongitude,
      arrivalMs: end.millisecondsSinceEpoch,
      departureMs: end.add(const Duration(hours: 24)).millisecondsSinceEpoch,
      presentsDelivered: santaTotalPresents,
    ),
  );
  return stops;
}

/// FB Changed (20261225): where Santa is at one moment, with the numbers the
/// tile shows.
class SantaFix {
  const SantaFix({
    required this.latitude,
    required this.longitude,
    required this.atStop,
    required this.home,
    required this.stop,
    required this.target,
    required this.untilNext,
    required this.presentsDelivered,
    required this.totalPresents,
    required this.headingDeg,
    required this.stopIndex,
    required this.stopCount,
  });

  final double latitude;
  final double longitude;

  /// True when Santa stays in a city or at the North Pole.
  final bool atStop;

  /// True when Santa is at the North Pole (takeoff, landing, or before or
  /// after the trip).
  final bool home;

  /// The city where Santa stays now, or null in transit and at the North Pole.
  final SantaStop? stop;

  /// The stop Santa heads to now, or the next stop when he leaves a city.
  final SantaStop? target;

  /// Time to the next arrival in transit, or to the departure from a city.
  final Duration untilNext;

  /// Presents delivered so far, from 0 to [totalPresents].
  final double presentsDelivered;

  final int totalPresents;

  /// Compass direction of travel in degrees, 0 is north, 90 is east.
  final double headingDeg;

  /// Index of the current or target stop in the route.
  final int stopIndex;

  final int stopCount;
}

double santaBearingDeg(
  double lat1,
  double lon1,
  double lat2,
  double lon2,
) {
  const toRad = math.pi / 180.0;
  const toDeg = 180.0 / math.pi;
  final phi1 = lat1 * toRad;
  final phi2 = lat2 * toRad;
  final deltaLon = (lon2 - lon1) * toRad;
  final y = math.sin(deltaLon) * math.cos(phi2);
  final x =
      math.cos(phi1) * math.sin(phi2) -
      math.sin(phi1) * math.cos(phi2) * math.cos(deltaLon);
  if (y == 0 && x == 0) {
    return 0;
  }
  final deg = math.atan2(y, x) * toDeg;
  return (deg + 360.0) % 360.0;
}

/// FB Changed (20261225): the point a share [t] along the great circle from
/// [a] to [b], the same spherical interpolation the Google Santa Tracker uses
/// for the sleigh between stops.
SantaPoint santaSlerp(SantaPoint a, SantaPoint b, double t) {
  final ratio = t.isFinite ? t.clamp(0.0, 1.0).toDouble() : 0.0;
  const toRad = math.pi / 180.0;
  const toDeg = 180.0 / math.pi;
  double xOf(SantaPoint p) =>
      math.cos(p.latitude * toRad) * math.cos(p.longitude * toRad);
  double yOf(SantaPoint p) =>
      math.cos(p.latitude * toRad) * math.sin(p.longitude * toRad);
  double zOf(SantaPoint p) => math.sin(p.latitude * toRad);
  final ax = xOf(a);
  final ay = yOf(a);
  final az = zOf(a);
  final bx = xOf(b);
  final by = yOf(b);
  final bz = zOf(b);
  final dot = (ax * bx + ay * by + az * bz).clamp(-1.0, 1.0).toDouble();
  final omega = math.acos(dot);
  final sinOmega = math.sin(omega);
  double w1;
  double w2;
  if (omega < 1e-6) {
    w1 = 1.0 - ratio;
    w2 = ratio;
  } else if (sinOmega.abs() < 1e-6) {
    // Opposite points have no single short path; stay near the start.
    return SantaPoint(a.latitude, a.longitude);
  } else {
    w1 = math.sin((1.0 - ratio) * omega) / sinOmega;
    w2 = math.sin(ratio * omega) / sinOmega;
  }
  final x = ax * w1 + bx * w2;
  final y = ay * w1 + by * w2;
  final z = az * w1 + bz * w2;
  final latitude = math.atan2(z, math.sqrt(x * x + y * y)) * toDeg;
  final longitude = math.atan2(y, x) * toDeg;
  if (!latitude.isFinite || !longitude.isFinite) {
    return SantaPoint(a.latitude, a.longitude);
  }
  return SantaPoint(latitude, longitude);
}

/// FB Changed (20261225): Santa's position and numbers at [nowUtc], using the
/// Google Santa Tracker rules: at the North Pole until the takeoff, then the
/// stop with the first departure not before the time. At a stop Santa is in
/// the city; otherwise he moves along the great circle from the stop before.
/// Presents are 30 percent spread over the flights and 70 percent spread over
/// the stays in the cities. Gives null when the route is too short or its
/// times do not move forward.
SantaFix? santaFixAt({
  required List<SantaStop> stops,
  required DateTime nowUtc,
}) {
  if (stops.length < 2) {
    return null;
  }
  final first = stops.first;
  final last = stops.last;
  if (last.arrivalMs <= first.departureMs) {
    return null;
  }
  var total = last.presentsDelivered;
  if (total <= 0) {
    for (final stop in stops) {
      if (stop.presentsDelivered > total) {
        total = stop.presentsDelivered;
      }
    }
  }
  final time = nowUtc.toUtc().millisecondsSinceEpoch;
  if (time <= first.departureMs) {
    final target = stops[1];
    return SantaFix(
      latitude: first.latitude,
      longitude: first.longitude,
      atStop: true,
      home: true,
      stop: null,
      target: target,
      untilNext: Duration(milliseconds: first.departureMs - time),
      presentsDelivered: 0,
      totalPresents: total,
      headingDeg: santaBearingDeg(
        first.latitude,
        first.longitude,
        target.latitude,
        target.longitude,
      ),
      stopIndex: 0,
      stopCount: stops.length,
    );
  }
  var index = stops.length - 1;
  for (var k = 1; k < stops.length; k++) {
    if (time <= stops[k].departureMs) {
      index = k;
      break;
    }
  }
  final current = stops[index];
  final previous = stops[index - 1];
  if (time >= current.arrivalMs) {
    final next = index + 1 < stops.length ? stops[index + 1] : null;
    final stay = current.departureMs - current.arrivalMs;
    final stayRatio = stay <= 0
        ? 1.0
        : ((time - current.arrivalMs) / stay).clamp(0.0, 1.0).toDouble();
    // FB Changed (20261225): at the landing stop all presents are delivered.
    // The landing departure in the feed belongs to the next year, so the stay
    // share there must not shrink the presents total.
    final presentsRatio = index == stops.length - 1
        ? 1.0
        : (santaTransitShare + stayRatio * santaCityShare)
              .clamp(0.0, 1.0)
              .toDouble();
    final remaining = current.departureMs - time;
    return SantaFix(
      latitude: current.latitude,
      longitude: current.longitude,
      atStop: true,
      home: index == stops.length - 1,
      stop: index == 0 ? null : current,
      target: next,
      untilNext: Duration(milliseconds: remaining < 0 ? 0 : remaining),
      presentsDelivered: total * presentsRatio,
      totalPresents: total,
      headingDeg: next == null
          ? 0
          : santaBearingDeg(
              current.latitude,
              current.longitude,
              next.latitude,
              next.longitude,
            ),
      stopIndex: index,
      stopCount: stops.length,
    );
  }
  final flight = current.arrivalMs - previous.departureMs;
  final flightRatio = flight <= 0
      ? 1.0
      : ((time - previous.departureMs) / flight).clamp(0.0, 1.0).toDouble();
  final point = santaSlerp(
    SantaPoint(previous.latitude, previous.longitude),
    SantaPoint(current.latitude, current.longitude),
    flightRatio,
  );
  final remaining = current.arrivalMs - time;
  return SantaFix(
    latitude: point.latitude,
    longitude: point.longitude,
    atStop: false,
    home: false,
    stop: null,
    target: current,
    untilNext: Duration(milliseconds: remaining < 0 ? 0 : remaining),
    presentsDelivered: total * flightRatio * santaTransitShare,
    totalPresents: total,
    headingDeg: santaBearingDeg(
      point.latitude,
      point.longitude,
      current.latitude,
      current.longitude,
    ),
    stopIndex: index,
    stopCount: stops.length,
  );
}

/// FB Changed (20261225): the points of Santa's path from the takeoff to where
/// he is now, for the trail on the map. It lists the stops he has passed and
/// ends at his current point.
List<SantaPoint> santaTrailPoints(
  List<SantaStop> stops,
  SantaFix fix, {
  int maxPoints = 400,
}) {
  if (stops.length < 2) {
    return const <SantaPoint>[];
  }
  final lastIndex = fix.stopIndex.clamp(0, stops.length - 1).toInt();
  // FB Changed (20261225): in transit, stopIndex is the stop Santa is heading
  // to. The trail must stop at the stop before it, or the line jumps ahead to
  // the target city and back to Santa.
  final lastDone = fix.atStop ? lastIndex : lastIndex - 1;
  final step = lastDone <= maxPoints ? 1 : (lastDone / maxPoints).ceil();
  final points = <SantaPoint>[
    SantaPoint(stops[0].latitude, stops[0].longitude),
  ];
  for (var index = step; index <= lastDone; index += step) {
    points.add(SantaPoint(stops[index].latitude, stops[index].longitude));
  }
  final current = SantaPoint(fix.latitude, fix.longitude);
  final tail = points.last;
  if ((tail.latitude - current.latitude).abs() > 1e-6 ||
      (tail.longitude - current.longitude).abs() > 1e-6) {
    points.add(current);
  }
  return points;
}

/// FB Changed (20261225): how close a city stop must be to the saved latitude
/// and longitude before Santa counts as at that place while he stays in the
/// city. About 25 km covers a city and its nearby towns.
const double santaLocationReachKm = 25.0;

/// FB Changed (20261225): when Santa reaches the latitude and longitude in
/// use. [atUtc] is the time of the closest approach on the remaining route,
/// [until] is the time from now to [atUtc], [distanceKm] is how close the
/// path comes to the place, and [hereNow] is true while Santa stays in the
/// city at that place.
class SantaArrival {
  const SantaArrival({
    required this.atUtc,
    required this.until,
    required this.distanceKm,
    required this.hereNow,
  });

  final DateTime atUtc;
  final Duration until;
  final double distanceKm;
  final bool hereNow;
}

const double _earthRadiusKm = 6371.0088;

/// FB Changed (20261225): the unit vector for a latitude and longitude pair,
/// so the great circle maths works across the edge of the map.
List<double> _santaVector(double latitude, double longitude) {
  const toRad = math.pi / 180.0;
  final lat = latitude * toRad;
  final lon = longitude * toRad;
  final cosLat = math.cos(lat);
  return <double>[
    cosLat * math.cos(lon),
    cosLat * math.sin(lon),
    math.sin(lat),
  ];
}

/// FB Changed (20261225): the dot product of two vectors.
double _santaDot(List<double> a, List<double> b) {
  return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

/// FB Changed (20261225): the cross product of two vectors.
List<double> _santaCross(List<double> a, List<double> b) {
  return <double>[
    a[1] * b[2] - a[2] * b[1],
    a[2] * b[0] - a[0] * b[2],
    a[0] * b[1] - a[1] * b[0],
  ];
}

/// FB Changed (20261225): the angle in radians between two unit vectors.
double _santaAngle(List<double> a, List<double> b) {
  final dot = _santaDot(a, b).clamp(-1.0, 1.0).toDouble();
  return math.acos(dot);
}

/// FB Changed (20261225): the point on the shortest arc from [a] to [b] that
/// comes closest to [p]. Returns the fraction along the arc, 0 at [a] and 1
/// at [b], and the angular distance to [p] in radians.
({double fraction, double distance}) _santaClosestOnArc(
  List<double> a,
  List<double> b,
  List<double> p,
) {
  final ab = _santaAngle(a, b);
  if (ab < 1e-9) {
    return (fraction: 0.0, distance: _santaAngle(a, p));
  }
  final normal = _santaCross(a, b);
  final normalLength = math.sqrt(_santaDot(normal, normal));
  if (normalLength < 1e-9) {
    // Opposite points have no short arc; slerp stays at the start.
    return (fraction: 0.0, distance: _santaAngle(a, p));
  }
  final n = <double>[
    normal[0] / normalLength,
    normal[1] / normalLength,
    normal[2] / normalLength,
  ];
  final pn = _santaDot(p, n);
  final projected = <double>[
    p[0] - pn * n[0],
    p[1] - pn * n[1],
    p[2] - pn * n[2],
  ];
  final projectedLength = math.sqrt(_santaDot(projected, projected));
  if (projectedLength < 1e-9) {
    // The place is at the pole of the leg's great circle. Every point on the
    // arc is the same distance away, so the leg start is the first arrival.
    return (fraction: 0.0, distance: math.pi / 2);
  }
  final q = <double>[
    projected[0] / projectedLength,
    projected[1] / projectedLength,
    projected[2] / projectedLength,
  ];
  final aq = _santaAngle(a, q);
  final qb = _santaAngle(q, b);
  if (aq + qb <= ab + 1e-9) {
    final fraction = (aq / ab).clamp(0.0, 1.0).toDouble();
    return (fraction: fraction, distance: _santaAngle(p, q));
  }
  final da = _santaAngle(a, p);
  final db = _santaAngle(b, p);
  return da <= db
      ? (fraction: 0.0, distance: da)
      : (fraction: 1.0, distance: db);
}

/// FB Changed (20261225): when Santa's route next comes to the latitude and
/// longitude in use. A place at the city where Santa stays is "here now".
/// Otherwise every remaining flight leg is checked and the leg with the
/// closest approach wins; the time of that closest point gives the countdown.
/// Returns null for a bad route or a place outside the map.
SantaArrival? santaArrivalAt({
  required List<SantaStop> stops,
  required DateTime nowUtc,
  required double latitude,
  required double longitude,
}) {
  if (stops.length < 2) {
    return null;
  }
  if (!latitude.isFinite || !longitude.isFinite) {
    return null;
  }
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    return null;
  }
  if (stops.last.arrivalMs <= stops.first.departureMs) {
    return null;
  }
  final time = nowUtc.toUtc().millisecondsSinceEpoch;
  final target = _santaVector(latitude, longitude);
  final reachAngle = santaLocationReachKm / _earthRadiusKm;
  // While Santa stays in a city at the place, the arrival is now.
  for (final stop in stops) {
    if (time < stop.arrivalMs || time > stop.departureMs) {
      continue;
    }
    final angle = _santaAngle(
      target,
      _santaVector(stop.latitude, stop.longitude),
    );
    if (angle <= reachAngle) {
      return SantaArrival(
        atUtc: DateTime.fromMillisecondsSinceEpoch(time, isUtc: true),
        until: Duration.zero,
        distanceKm: angle * _earthRadiusKm,
        hereNow: true,
      );
    }
  }
  // FB Changed (20261225): the best time is a whole millisecond count.
  int? bestTime;
  double bestAngle = double.infinity;
  for (var index = 1; index < stops.length; index++) {
    final previous = stops[index - 1];
    final next = stops[index];
    final legStart = previous.departureMs;
    final legEnd = next.arrivalMs;
    if (legEnd <= legStart || legEnd <= time) {
      continue;
    }
    final fromMs = time > legStart ? time : legStart;
    final ratio = (fromMs - legStart) / (legEnd - legStart);
    final aPoint = fromMs <= legStart
        ? SantaPoint(previous.latitude, previous.longitude)
        : santaSlerp(
            SantaPoint(previous.latitude, previous.longitude),
            SantaPoint(next.latitude, next.longitude),
            ratio,
          );
    final a = _santaVector(aPoint.latitude, aPoint.longitude);
    final b = _santaVector(next.latitude, next.longitude);
    final closest = _santaClosestOnArc(a, b, target);
    final arrivalMs = (fromMs + closest.fraction * (legEnd - fromMs)).round();
    // FB Changed (20261225): when Santa has already passed the place on the
    // current leg, the closest point of the rest of that leg is where Santa
    // is now. That is only an arrival when he is within reach of the place;
    // otherwise the leg is skipped, so the tile never says "now" for a place
    // far behind him.
    if (fromMs == time && arrivalMs <= time) {
      if (closest.distance <= reachAngle) {
        return SantaArrival(
          atUtc: DateTime.fromMillisecondsSinceEpoch(time, isUtc: true),
          until: Duration.zero,
          distanceKm: closest.distance * _earthRadiusKm,
          hereNow: true,
        );
      }
      continue;
    }
    final closer = closest.distance < bestAngle - 1e-12;
    final same = (closest.distance - bestAngle).abs() <= 1e-12;
    if (closer || (same && (bestTime == null || arrivalMs < bestTime))) {
      bestAngle = closest.distance;
      bestTime = arrivalMs;
    }
  }
  if (bestTime == null) {
    return null;
  }
  final atUtc = DateTime.fromMillisecondsSinceEpoch(bestTime, isUtc: true);
  return SantaArrival(
    atUtc: atUtc,
    until: Duration(milliseconds: bestTime > time ? bestTime - time : 0),
    distanceKm: bestAngle * _earthRadiusKm,
    hereNow: false,
  );
}

String _groupDigits(int value) {
  final text = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) {
      buffer.write(',');
    }
    buffer.write(text[i]);
  }
  return value < 0 ? '-$buffer' : buffer.toString();
}

String _trimZeros(String text) {
  if (!text.contains('.')) {
    return text;
  }
  var end = text.length;
  while (end > 0 && text[end - 1] == '0') {
    end--;
  }
  if (end > 0 && text[end - 1] == '.') {
    end--;
  }
  return text.substring(0, end);
}

/// FB Changed (20261225): a short presents count for the tile. A billion is
/// shown as "3.46 billion", a million as "1.2 million", and a smaller count
/// with commas. A zero or bad value gives "0".
String santaPresentsLabel(double presents) {
  if (!presents.isFinite || presents <= 0) {
    return '0';
  }
  if (presents >= 1e9) {
    return '${_trimZeros((presents / 1e9).toStringAsFixed(2))} billion';
  }
  if (presents >= 1e6) {
    return '${_trimZeros((presents / 1e6).toStringAsFixed(1))} million';
  }
  return _groupDigits(presents.round());
}

/// FB Changed (20261225): a saved route and the time it was fetched.
class CachedSantaRoute {
  const CachedSantaRoute({required this.fetchedAtUtc, required this.stops});

  final DateTime fetchedAtUtc;
  final List<SantaStop> stops;
}

/// FB Changed (20261225): turns a fetched route into one JSON text file. The
/// raw route times are kept, so the file still works in a later year.
String encodeSantaRouteCache(DateTime fetchedAtUtc, List<SantaStop> stops) {
  return jsonEncode(<String, dynamic>{
    'fetchedAt': fetchedAtUtc.toUtc().toIso8601String(),
    'stops': <Map<String, dynamic>>[for (final stop in stops) stop.toJson()],
  });
}

/// FB Changed (20261225): reads a saved route. A bad or empty file gives null,
/// so the app simply asks the feed again.
CachedSantaRoute? decodeSantaRouteCache(String text) {
  try {
    final Object? decoded = jsonDecode(text);
    if (decoded is! Map) {
      return null;
    }
    final fetched = decoded['fetchedAt'];
    final rawStops = decoded['stops'];
    if (fetched is! String || rawStops is! List) {
      return null;
    }
    final fetchedAt = DateTime.tryParse(fetched);
    if (fetchedAt == null) {
      return null;
    }
    final raw = <SantaStop>[];
    for (final item in rawStops) {
      final stop = _santaStopFromMap(item);
      if (stop != null) {
        raw.add(stop);
      }
    }
    final stops = _orderedSantaStops(raw);
    if (stops.length < 2 || stops.last.arrivalMs <= stops.first.departureMs) {
      return null;
    }
    return CachedSantaRoute(
      fetchedAtUtc: fetchedAt.toUtc(),
      stops: stops,
    );
  } on FormatException {
    return null;
  }
}
