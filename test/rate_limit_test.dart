// Tempest Console
// FB Changed (20261212): added this test. It pins the Retry-After rules used by
// every client after an HTTP 429 answer.

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
// FB Changed (20261215): the package name is tempest_dashboard now. The old
// package imports are kept, commented, for history.
// import 'package:tempest_console/core/rate_limit.dart';
import 'package:tempest_dashboard/core/rate_limit.dart';

void main() {
  final now = DateTime.utc(2026, 12, 12, 12);

  http.Response response(String? retryAfter) {
    return http.Response(
      '',
      429,
      headers: retryAfter == null
          ? const <String, String>{}
          : <String, String>{'retry-after': retryAfter},
    );
  }

  test('seconds in Retry-After become a wait time', () {
    final until = retryAfterFrom(response('120'), now: now);
    expect(until, now.add(const Duration(seconds: 120)));
  });

  test('an HTTP date in Retry-After is used as it is', () {
    final until = retryAfterFrom(
      response('Sat, 12 Dec 2026 12:05:00 GMT'),
      now: now,
    );
    expect(until, DateTime.utc(2026, 12, 12, 12, 5));
  });

  test('a missing header gives a five minute pause', () {
    final until = retryAfterFrom(response(null), now: now);
    expect(until, now.add(const Duration(minutes: 5)));
  });

  test('a broken header gives a five minute pause', () {
    final until = retryAfterFrom(response('soon'), now: now);
    expect(until, now.add(const Duration(minutes: 5)));
  });

  test('a past HTTP date still gives a short pause', () {
    final until = retryAfterFrom(
      response('Sat, 12 Dec 2026 11:00:00 GMT'),
      now: now,
    );
    expect(until, now.add(const Duration(minutes: 5)));
  });
}
