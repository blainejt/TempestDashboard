// Tempest Dashboard
// FB Changed (20261225): unit tests for the Santa tracker maths, the route
// feed parsing, the year skew, the fallback route and the route cache. No
// network call is made.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tempest_dashboard/core/rate_limit.dart';
import 'package:tempest_dashboard/core/santa.dart';
import 'package:tempest_dashboard/data/sources/santa_feed.dart';

// FB Changed (20261225): the older Santa Tracker info file shape, with the
// route link as plain text.
const String _sampleInfo =
    '{"status":"OK","v":"co20","now":1798106417793,'
    '"takeoff":1798106417793,"duration":90000000,'
    '"location":"35.652832,-97.478095",'
    '"route":"https://firebasestorage.googleapis.com/v0/b/santa-api.appspot.com/'
    'o/route%2Fsanta.json?alt=media&token=x"}';

// FB Changed (20261225): the live Santa Tracker info file sends the route link
// in a one item list. This is the shape seen on 2026-12-25.
const String _liveInfo =
    '{"status":"OK","v":"co20","now":1798165283122,'
    '"takeoff":1798145640000,"duration":90000000,'
    '"location":"35.652832,-97.478095",'
    '"route":["https://firebasestorage.googleapis.com/v0/b/santa-api.appspot.com/'
    'o/route%2Fsanta.json?alt=media&token=x"]}';

// FB Changed (20261225): a small route in the 2019 frame, the same shape and
// time span as the real route (25 hours, 24 Dec 10:00 UTC to 25 Dec 11:00 UTC).
List<Map<String, dynamic>> _routeMaps() => <Map<String, dynamic>>[
  <String, dynamic>{
    'id': 'takeoff',
    'city': "Santa's Village",
    'region': 'North Pole',
    'location': <String, dynamic>{'lat': 84.6, 'lng': 168.0},
    'arrival': 1577181600000,
    'departure': 1577181600000,
    'presentsDelivered': 0,
    'population': 0,
    'details': <String, dynamic>{'timezone': '-12'},
  },
  <String, dynamic>{
    'id': 'provideniya',
    'city': 'Provideniya',
    'region': 'Russia',
    'location': <String, dynamic>{'lat': 64.436249, 'lng': -173.233337},
    'arrival': 1577183400000,
    'departure': 1577185800000,
    'presentsDelivered': 1000,
    'population': 3000,
  },
  <String, dynamic>{
    'id': 'nome',
    'city': 'Nome',
    'region': 'Alaska',
    'location': <String, dynamic>{'lat': 64.501111, 'lng': -165.406389},
    'arrival': 1577188800000,
    'departure': 1577190600000,
    'presentsDelivered': 2000,
    'population': 3600,
  },
  <String, dynamic>{
    'id': 'landing',
    'city': "Santa's Village",
    'region': 'North Pole',
    'location': <String, dynamic>{'lat': 84.6, 'lng': 168.0},
    'arrival': 1577271600000,
    'departure': 1608717600000,
    'presentsDelivered': 7700000000,
    'population': 0,
  },
];

void main() {
  test('the Santa trip starts at 10:00 UTC on 24 December and lasts 25 hours',
      () {
    final start = santaStartUtc(2026);
    final end = santaEndUtc(2026);
    expect(start, DateTime.utc(2026, 12, 24, 10));
    expect(end, DateTime.utc(2026, 12, 25, 11));
    expect(end.difference(start), const Duration(hours: 25));
    // FB Changed (20261225): the first time zone (UTC+14) reaches 25 December
    // at the same moment the trip starts.
    expect(start.add(const Duration(hours: 14)), DateTime.utc(2026, 12, 25));
    expect(santaPhaseAt(DateTime.utc(2026, 12, 24, 9, 59, 59)),
        SantaPhase.northPole);
    expect(santaPhaseAt(start), SantaPhase.tracking);
    expect(santaPhaseAt(end.subtract(const Duration(seconds: 1))),
        SantaPhase.tracking);
    expect(santaPhaseAt(end), SantaPhase.delivered);
    expect(santaPhaseAt(DateTime.utc(2026, 12, 31, 23)), SantaPhase.delivered);
    expect(santaPhaseAt(DateTime.utc(2027, 1, 1)), SantaPhase.northPole);
  });

  test('the next Santa trip start moves to next year after the start', () {
    expect(santaNextStartUtc(DateTime.utc(2026, 11, 1)),
        DateTime.utc(2026, 12, 24, 10));
    expect(santaNextStartUtc(DateTime.utc(2026, 12, 24, 9, 59)),
        DateTime.utc(2026, 12, 24, 10));
    expect(santaNextStartUtc(DateTime.utc(2026, 12, 24, 10)),
        DateTime.utc(2027, 12, 24, 10));
    expect(santaNextStartUtc(DateTime.utc(2026, 12, 26)),
        DateTime.utc(2027, 12, 24, 10));
  });

  test('the Santa info text gives the route link and rejects bad links', () {
    final info = parseSantaInfoJson(_sampleInfo);
    expect(info.routeUrl, startsWith('https://firebasestorage.googleapis.com/'));
    expect(info.takeoffMs, 1798106417793);
    expect(info.durationMs, 90000000);
    // FB Changed (20261225): the live info file sends the route link in a
    // list. A bad link before a good link is skipped.
    final live = parseSantaInfoJson(_liveInfo);
    expect(live.routeUrl, startsWith('https://firebasestorage.googleapis.com/'));
    final mixed = parseSantaInfoJson(
      '{"status":"OK","route":["http://example.com/x",'
      '"https://example.com/x",'
      '"https://firebasestorage.googleapis.com/v0/b/x/o/route.json"]}',
    );
    expect(
      mixed.routeUrl,
      startsWith('https://firebasestorage.googleapis.com/'),
    );
    expect(
      () => parseSantaInfoJson('{"status":"OK","route":[]}'),
      throwsFormatException,
    );
    expect(
      () => parseSantaInfoJson(
        '{"status":"OK","route":["https://example.com/x"]}',
      ),
      throwsFormatException,
    );
    // FB Changed (20261225): a bad status, a clear text link, a foreign host
    // and a text that is not JSON all throw a FormatException.
    expect(
      () => parseSantaInfoJson('{"status":"WAIT","route":"$_sampleInfo"}'),
      throwsFormatException,
    );
    expect(
      () => parseSantaInfoJson(
        '{"status":"OK","route":"http://firebasestorage.googleapis.com/x"}',
      ),
      throwsFormatException,
    );
    expect(
      () => parseSantaInfoJson(
        '{"status":"OK","route":"https://example.com/route.json"}',
      ),
      throwsFormatException,
    );
    expect(() => parseSantaInfoJson('not json'), throwsFormatException);
    expect(() => parseSantaInfoJson('[]'), throwsFormatException);
    expect(() => parseSantaInfoJson('{"status":"OK"}'), throwsFormatException);
  });

  test('the Santa route text is parsed and bad stops are skipped', () {
    final stops = parseSantaRouteJson(jsonEncode(_routeMaps()));
    expect(stops.length, 4);
    expect(stops.first.id, 'takeoff');
    expect(stops.first.latitude, 84.6);
    expect(stops.first.longitude, 168.0);
    expect(stops[1].city, 'Provideniya');
    expect(stops[1].latitude, 64.436249);
    expect(stops.last.id, 'landing');
    expect(stops.last.presentsDelivered, 7700000000);
    // FB Changed (20261225): the live route file wraps the stops in an object
    // with a destinations list.
    final wrapped = parseSantaRouteJson(
      jsonEncode(<String, dynamic>{'destinations': _routeMaps()}),
    );
    expect(wrapped.length, 4);
    expect(wrapped[1].city, 'Provideniya');

    // FB Changed (20261225): a stop with no location, a stop with a departure
    // before its arrival and a stop that starts before the stop before it ends
    // are skipped. The good stops stay.
    final maps = _routeMaps();
    maps.insert(1, <String, dynamic>{
      'id': 'broken',
      'city': 'Broken',
      'arrival': 1577181600000,
      'departure': 1577181600000,
    });
    maps.insert(1, <String, dynamic>{
      'id': 'backwards',
      'city': 'Backwards',
      'location': <String, dynamic>{'lat': 10.0, 'lng': 10.0},
      'arrival': 1577183000000,
      'departure': 1577182000000,
    });
    maps.insert(1, <String, dynamic>{
      'id': 'early',
      'city': 'Early',
      'location': <String, dynamic>{'lat': 10.0, 'lng': 10.0},
      'arrival': 1577181500000,
      'departure': 1577181550000,
    });
    final cleaned = parseSantaRouteJson(jsonEncode(maps));
    expect(cleaned.map((stop) => stop.id).toList(),
        <String>['takeoff', 'provideniya', 'nome', 'landing']);
    expect(
      () => parseSantaRouteJson('{"stops":[]}'),
      throwsFormatException,
    );
    expect(() => parseSantaRouteJson('not json'), throwsFormatException);
    expect(
      () => parseSantaRouteJson(jsonEncode(_routeMaps().sublist(0, 1))),
      throwsFormatException,
    );
  });

  test('the Santa route is moved to the current year window', () {
    final raw = parseSantaRouteJson(jsonEncode(_routeMaps()));
    final skewed = skewSantaStops(
      raw,
      fromUtc: santaStartUtc(2026),
      toUtc: santaEndUtc(2026),
    );
    expect(skewed.length, raw.length);
    // FB Changed (20261225): the route spans the same 25 hours as the trip
    // window, so each stop keeps its offset. The first departure is the start
    // and the last arrival is the end.
    expect(skewed.first.arrivalUtc, DateTime.utc(2026, 12, 24, 10));
    expect(skewed.first.departureUtc, DateTime.utc(2026, 12, 24, 10));
    expect(skewed[1].arrivalUtc, DateTime.utc(2026, 12, 24, 10, 30));
    expect(skewed[1].departureUtc, DateTime.utc(2026, 12, 24, 11, 10));
    expect(skewed[2].arrivalUtc, DateTime.utc(2026, 12, 24, 12));
    expect(skewed.last.arrivalUtc, DateTime.utc(2026, 12, 25, 11));
    // FB Changed (20261225): the last departure belongs to the next year in
    // the feed. It stays after the trip end and within one year of it.
    expect(skewed.last.departureMs, greaterThan(skewed.last.arrivalMs));
    expect(
      skewed.last.departureMs - skewed.last.arrivalMs,
      lessThanOrEqualTo(const Duration(days: 367).inMilliseconds),
    );
    // FB Changed (20261225): a shorter raw frame spreads over the window.
    final shortRaw = <SantaStop>[
      SantaStop(
        id: 'takeoff',
        city: '',
        region: '',
        latitude: 84.6,
        longitude: 168.0,
        arrivalMs: 1000,
        departureMs: 1000,
      ),
      SantaStop(
        id: 'middle',
        city: 'Middle',
        region: '',
        latitude: 10.0,
        longitude: 10.0,
        arrivalMs: 3000,
        departureMs: 3000,
      ),
      SantaStop(
        id: 'landing',
        city: '',
        region: '',
        latitude: 84.6,
        longitude: 168.0,
        arrivalMs: 5000,
        departureMs: 5000,
      ),
    ];
    final wide = skewSantaStops(
      shortRaw,
      fromUtc: DateTime.utc(2026, 12, 24, 10),
      toUtc: DateTime.utc(2026, 12, 25, 11),
    );
    expect(wide[1].arrivalUtc, DateTime.utc(2026, 12, 24, 22, 30));
  });

  test('Santa waits at the North Pole before takeoff and after landing', () {
    final stops = skewSantaStops(
      parseSantaRouteJson(jsonEncode(_routeMaps())),
      fromUtc: santaStartUtc(2026),
      toUtc: santaEndUtc(2026),
    );
    final before = santaFixAt(
      stops: stops,
      nowUtc: DateTime.utc(2026, 12, 24, 9),
    );
    expect(before, isNotNull);
    expect(before!.atStop, isTrue);
    expect(before.home, isTrue);
    expect(before.stop, isNull);
    expect(before.latitude, 84.6);
    expect(before.longitude, 168.0);
    expect(before.target?.city, 'Provideniya');
    expect(before.untilNext, const Duration(hours: 1));
    expect(before.presentsDelivered, 0);

    final after = santaFixAt(
      stops: stops,
      nowUtc: DateTime.utc(2026, 12, 25, 11),
    );
    expect(after, isNotNull);
    expect(after!.atStop, isTrue);
    expect(after.home, isTrue);
    expect(after.latitude, 84.6);
    expect(after.longitude, 168.0);
    expect(after.presentsDelivered, closeTo(7700000000.0, 0.001));
  });

  test('Santa is in a city with a presents share that grows while he stays',
      () {
    final stops = skewSantaStops(
      parseSantaRouteJson(jsonEncode(_routeMaps())),
      fromUtc: santaStartUtc(2026),
      toUtc: santaEndUtc(2026),
    );
    final fix = santaFixAt(
      stops: stops,
      nowUtc: DateTime.utc(2026, 12, 24, 10, 50),
    );
    expect(fix, isNotNull);
    expect(fix!.atStop, isTrue);
    expect(fix.home, isFalse);
    expect(fix.stop?.city, 'Provideniya');
    expect(fix.target?.city, 'Nome');
    expect(fix.latitude, 64.436249);
    expect(fix.longitude, -173.233337);
    expect(fix.untilNext, const Duration(minutes: 20));
    // FB Changed (20261225): half the stay in the city is half of the 70
    // percent city share, on top of the 30 percent transit share.
    expect(fix.presentsDelivered, closeTo(7700000000.0 * 0.65, 1.0));
    expect(
      fix.headingDeg,
      closeTo(
        santaBearingDeg(
          64.436249,
          -173.233337,
          64.501111,
          -165.406389,
        ),
        0.001,
      ),
    );
    // FB Changed (20261225): at the arrival time Santa is in the city with
    // only the transit share delivered.
    final arrived = santaFixAt(
      stops: stops,
      nowUtc: DateTime.utc(2026, 12, 24, 12),
    );
    expect(arrived!.atStop, isTrue);
    expect(arrived.stop?.city, 'Nome');
    expect(arrived.presentsDelivered, closeTo(7700000000.0 * 0.3, 1.0));
    expect(arrived.untilNext, const Duration(minutes: 30));
  });

  test('Santa flies along the great circle between stops', () {
    final stops = skewSantaStops(
      parseSantaRouteJson(jsonEncode(_routeMaps())),
      fromUtc: santaStartUtc(2026),
      toUtc: santaEndUtc(2026),
    );
    final fix = santaFixAt(
      stops: stops,
      nowUtc: DateTime.utc(2026, 12, 24, 11, 35),
    );
    expect(fix, isNotNull);
    expect(fix!.atStop, isFalse);
    expect(fix.home, isFalse);
    expect(fix.stop, isNull);
    expect(fix.target?.city, 'Nome');
    expect(fix.untilNext, const Duration(minutes: 25));
    final expected = santaSlerp(
      const SantaPoint(64.436249, -173.233337),
      const SantaPoint(64.501111, -165.406389),
      0.5,
    );
    expect(fix.latitude, closeTo(expected.latitude, 0.001));
    expect(fix.longitude, closeTo(expected.longitude, 0.001));
    // FB Changed (20261225): half of the flight delivers half of the 30
    // percent transit share.
    expect(fix.presentsDelivered, closeTo(7700000000.0 * 0.15, 1.0));
    // FB Changed (20261225): the trail ends at Santa's current point and does
    // not jump ahead to the target city.
    final trail = santaTrailPoints(stops, fix);
    expect(trail.length, 3);
    expect(trail[1].latitude, closeTo(64.436249, 0.0001));
    expect(
      trail.any(
        (point) =>
            (point.latitude - 64.501111).abs() < 0.0001 &&
            (point.longitude + 165.406389).abs() < 0.0001,
      ),
      isFalse,
    );
    expect(trail.last.latitude, closeTo(fix.latitude, 0.0001));
    expect(trail.last.longitude, closeTo(fix.longitude, 0.0001));
    // FB Changed (20261225): a bad route gives no fix.
    expect(santaFixAt(stops: const <SantaStop>[], nowUtc: DateTime.utc(2026)),
        isNull);
    expect(
      santaFixAt(
        stops: <SantaStop>[
          stops.first,
          SantaStop(
            id: 'landing',
            city: '',
            region: '',
            latitude: 84.6,
            longitude: 168.0,
            arrivalMs: stops.first.departureMs,
            departureMs: stops.first.departureMs,
          ),
        ],
        nowUtc: DateTime.utc(2026, 12, 24, 12),
      ),
      isNull,
    );
  });

  test('the spherical maths gives the start, the end and the headings', () {
    const a = SantaPoint(0.0, 0.0);
    const b = SantaPoint(0.0, 90.0);
    final start = santaSlerp(a, b, 0.0);
    expect(start.latitude, closeTo(0.0, 1e-6));
    expect(start.longitude, closeTo(0.0, 1e-6));
    final end = santaSlerp(a, b, 1.0);
    expect(end.latitude, closeTo(0.0, 1e-6));
    expect(end.longitude, closeTo(90.0, 1e-6));
    final middle = santaSlerp(a, b, 0.5);
    expect(middle.latitude, closeTo(0.0, 1e-6));
    expect(middle.longitude, closeTo(45.0, 1e-6));
    // FB Changed (20261225): a bad share stays at the start.
    final bad = santaSlerp(a, b, double.nan);
    expect(bad.longitude, closeTo(0.0, 1e-6));
    expect(santaBearingDeg(0.0, 0.0, 10.0, 0.0), closeTo(0.0, 1e-6));
    expect(santaBearingDeg(0.0, 0.0, 0.0, 10.0), closeTo(90.0, 1e-6));
    expect(santaBearingDeg(0.0, 0.0, -10.0, 0.0), closeTo(180.0, 1e-6));
    expect(santaBearingDeg(0.0, 0.0, 0.0, -10.0), closeTo(270.0, 1e-6));
    expect(santaBearingDeg(5.0, 5.0, 5.0, 5.0), 0.0);
  });

  // FB Changed (20261225): the arrival time at the latitude and longitude in
  // use comes from the closest point of the route ahead to that place.
  test('the Santa arrival time finds the next pass closest to a location', () {
    final stops = fallbackSantaStops(2026);
    // Provideniya runs from 11:00 to 11:40 UTC and Anchorage from 12:15 to
    // 12:55 UTC. At 11:20 UTC the next arrival at Anchorage is 55 minutes away.
    final anchorage = santaArrivalAt(
      stops: stops,
      nowUtc: DateTime.utc(2026, 12, 24, 11, 20),
      latitude: 61.218056,
      longitude: -149.900277,
    );
    expect(anchorage, isNotNull);
    expect(anchorage!.atUtc, DateTime.utc(2026, 12, 24, 12, 15));
    expect(anchorage.until, const Duration(minutes: 55));
    expect(anchorage.distanceKm, lessThan(1.0));
    expect(anchorage.hereNow, isFalse);
    // While Santa stays in Anchorage the place is "here now".
    final staying = santaArrivalAt(
      stops: stops,
      nowUtc: DateTime.utc(2026, 12, 24, 12, 20),
      latitude: 61.218056,
      longitude: -149.900277,
    );
    expect(staying, isNotNull);
    expect(staying!.hereNow, isTrue);
    expect(staying.until, Duration.zero);
    // A place on the great circle halfway between the two cities is reached
    // halfway through the 35 minute flight from 11:40 to 12:15 UTC.
    final midpoint = santaSlerp(
      const SantaPoint(64.436249, -173.233337),
      const SantaPoint(61.218056, -149.900277),
      0.5,
    );
    final overMidpoint = santaArrivalAt(
      stops: stops,
      nowUtc: DateTime.utc(2026, 12, 24, 11, 40),
      latitude: midpoint.latitude,
      longitude: midpoint.longitude,
    );
    expect(overMidpoint, isNotNull);
    expect(overMidpoint!.distanceKm, lessThan(1.0));
    expect(overMidpoint.until.inSeconds, closeTo(17 * 60 + 30, 2));
    // A place passed on the current flight leg is not "here now". At 12:00
    // UTC Santa has just passed the midpoint of the Provideniya to Anchorage
    // leg, so the result is ahead of him and not now.
    final passed = santaArrivalAt(
      stops: stops,
      nowUtc: DateTime.utc(2026, 12, 24, 12, 0),
      latitude: midpoint.latitude,
      longitude: midpoint.longitude,
    );
    expect(passed, isNotNull);
    expect(passed!.hereNow, isFalse);
    expect(passed.until, greaterThan(Duration.zero));
    expect(passed.distanceKm, greaterThan(santaLocationReachKm));
    // A place far from the route still gives a time, and is not "now".
    final offRoute = santaArrivalAt(
      stops: stops,
      nowUtc: DateTime.utc(2026, 12, 24, 10, 30),
      latitude: 0,
      longitude: 0,
    );
    expect(offRoute, isNotNull);
    expect(offRoute!.hereNow, isFalse);
    expect(offRoute.until, greaterThan(Duration.zero));
    expect(offRoute.distanceKm, greaterThan(santaLocationReachKm));
    // A bad place or a short route gives no arrival time.
    expect(
      santaArrivalAt(
        stops: stops,
        nowUtc: DateTime.utc(2026, 12, 24, 11, 20),
        latitude: 100,
        longitude: 0,
      ),
      isNull,
    );
    expect(
      santaArrivalAt(
        stops: stops.sublist(0, 1),
        nowUtc: DateTime.utc(2026, 12, 24, 11, 20),
        latitude: 10,
        longitude: 10,
      ),
      isNull,
    );
  });

  test('the presents label is short and readable', () {
    expect(santaPresentsLabel(0), '0');
    expect(santaPresentsLabel(-5), '0');
    expect(santaPresentsLabel(double.nan), '0');
    expect(santaPresentsLabel(950), '950');
    expect(santaPresentsLabel(1250), '1,250');
    expect(santaPresentsLabel(999999), '999,999');
    expect(santaPresentsLabel(2000000), '2 million');
    expect(santaPresentsLabel(3460000000), '3.46 billion');
    expect(santaPresentsLabel(7700000000), '7.7 billion');
  });

  test('the fallback route covers the trip window for any year', () {
    final stops = fallbackSantaStops(2026);
    expect(stops.length, greaterThanOrEqualTo(3));
    expect(stops.first.id, 'takeoff');
    expect(stops.first.departureUtc, santaStartUtc(2026));
    expect(stops.first.latitude, santaHomeLatitude);
    expect(stops.first.longitude, santaHomeLongitude);
    expect(stops.last.id, 'landing');
    expect(stops.last.arrivalUtc, santaEndUtc(2026));
    expect(stops.last.presentsDelivered, santaTotalPresents);
    for (var i = 1; i < stops.length; i++) {
      expect(stops[i].arrivalMs, greaterThanOrEqualTo(stops[i - 1].departureMs));
      expect(stops[i].departureMs, greaterThanOrEqualTo(stops[i].arrivalMs));
    }
    final fix = santaFixAt(
      stops: stops,
      nowUtc: DateTime.utc(2026, 12, 24, 15),
    );
    expect(fix, isNotNull);
    expect(fix!.presentsDelivered, greaterThan(0));
    expect(fix.presentsDelivered, lessThanOrEqualTo(7700000000.0));
    final trail = santaTrailPoints(stops, fix);
    expect(trail.length, greaterThanOrEqualTo(2));
    expect(trail.last.latitude, fix.latitude);
    expect(trail.last.longitude, fix.longitude);
    // FB Changed (20261225): a long route keeps the trail short.
    final longStops = <SantaStop>[
      for (var i = 0; i < 600; i++)
        SantaStop(
          id: 'stop-$i',
          city: 'City $i',
          region: '',
          latitude: 10.0 + i * 0.01,
          longitude: -100.0 + i * 0.1,
          arrivalMs: i * 1000,
          departureMs: i * 1000,
          presentsDelivered: i,
        ),
    ];
    final longFix = santaFixAt(
      stops: longStops,
      nowUtc: DateTime.fromMillisecondsSinceEpoch(599500, isUtc: true),
    );
    expect(longFix, isNotNull);
    final longTrail = santaTrailPoints(longStops, longFix!, maxPoints: 50);
    expect(longTrail.length, lessThanOrEqualTo(53));
  });

  // FB Changed (20261225): the route client reads the live feed shapes and
  // turns failures into SantaFeedException or RateLimited.
  test('the Santa route client reads the live feed shapes', () async {
    final client = SantaRouteClient(
      client: MockClient((request) async {
        if (request.url.host == 'santa-api.appspot.com') {
          return http.Response(_liveInfo, 200);
        }
        expect(request.url.scheme, 'https');
        expect(request.url.host, 'firebasestorage.googleapis.com');
        return http.Response(
          jsonEncode(<String, dynamic>{'destinations': _routeMaps()}),
          200,
        );
      }),
    );
    addTearDown(client.close);
    final stops = await client.fetch();
    expect(stops.length, 4);
    expect(stops[1].city, 'Provideniya');
    expect(stops.last.presentsDelivered, 7700000000);
  });

  test('the Santa route client reports feed errors', () async {
    final failing = SantaRouteClient(
      client: MockClient((request) async => http.Response('no', 500)),
    );
    addTearDown(failing.close);
    await expectLater(failing.fetch(), throwsA(isA<SantaFeedException>()));
    final limited = SantaRouteClient(
      client: MockClient(
        (request) async => http.Response(
          'slow',
          429,
          headers: <String, String>{'retry-after': '120'},
        ),
      ),
    );
    addTearDown(limited.close);
    await expectLater(limited.fetch(), throwsA(isA<RateLimited>()));
    final badLink = SantaRouteClient(
      client: MockClient(
        (request) async => http.Response(
          '{"status":"OK","route":["http://example.com/x"]}',
          200,
        ),
      ),
    );
    addTearDown(badLink.close);
    await expectLater(badLink.fetch(), throwsA(isA<SantaFeedException>()));
    final badJson = SantaRouteClient(
      client: MockClient((request) async => http.Response('not json', 200)),
    );
    addTearDown(badJson.close);
    await expectLater(badJson.fetch(), throwsA(isA<SantaFeedException>()));
  });

  test('the Santa route cache keeps the raw route for a later year', () {
    final stops = parseSantaRouteJson(jsonEncode(_routeMaps()));
    final fetchedAt = DateTime.utc(2026, 12, 24, 9);
    final text = encodeSantaRouteCache(fetchedAt, stops);
    final cached = decodeSantaRouteCache(text);
    expect(cached, isNotNull);
    expect(cached!.fetchedAtUtc, fetchedAt);
    expect(cached.stops.length, stops.length);
    for (var i = 0; i < stops.length; i++) {
      expect(cached.stops[i].id, stops[i].id);
      expect(cached.stops[i].city, stops[i].city);
      expect(cached.stops[i].latitude, stops[i].latitude);
      expect(cached.stops[i].longitude, stops[i].longitude);
      expect(cached.stops[i].arrivalMs, stops[i].arrivalMs);
      expect(cached.stops[i].departureMs, stops[i].departureMs);
      expect(
        cached.stops[i].presentsDelivered,
        stops[i].presentsDelivered,
      );
    }
    // FB Changed (20261225): a bad cache gives null, so the app asks again.
    expect(decodeSantaRouteCache('not json'), isNull);
    expect(decodeSantaRouteCache('{}'), isNull);
    expect(
      decodeSantaRouteCache('{"fetchedAt":"bad","stops":[]}'),
      isNull,
    );
    expect(
      decodeSantaRouteCache('{"fetchedAt":"2026-12-24T09:00:00Z","stops":[]}'),
      isNull,
    );
  });
}
