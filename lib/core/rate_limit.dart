// Tempest Console
// FB Changed (20261212): created this helper. It turns an HTTP 429 answer into
// a typed error with the time the source allows the next request. Every client
// uses it so the app waits as long as Retry-After asks, and no longer guesses.

import 'package:http/http.dart' as http;

class RateLimited implements Exception {
  const RateLimited(this.message, this.retryAt);

  final String message;
  final DateTime retryAt;

  @override
  String toString() => message;
}

/// Reads Retry-After. The header is either a number of seconds or an HTTP date.
/// A missing or broken header gives a five-minute pause, which is the shorter
/// documented WeatherFlow window and is safe for the other sources.
DateTime retryAfterFrom(http.BaseResponse response, {DateTime? now}) {
  final clock = (now ?? DateTime.now()).toUtc();
  final raw = response.headers['retry-after'];
  if (raw != null) {
    final seconds = int.tryParse(raw.trim());
    if (seconds != null && seconds > 0) {
      return clock.add(Duration(seconds: seconds.clamp(1, 86400)));
    }
    final date = DateTime.tryParse(raw.trim());
    if (date != null) {
      final utc = date.toUtc();
      if (utc.isAfter(clock)) {
        return utc;
      }
    }
  }
  return clock.add(const Duration(minutes: 5));
}
