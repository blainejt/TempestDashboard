// Tempest Console
// FB Changed (20261212): created this file. It holds the retry rules: 1 to 30
// seconds with jitter, no fast retry on 401 or 403, and Retry-After on 429.

import 'dart:math';

class Backoff {
  Backoff({Random? random, this.maxSeconds = 30}) : _random = random ?? Random();

  final Random _random;
  final int maxSeconds;

  /// Attempt starts at 1 for the first retry.
  Duration delay(int attempt, {int? retryAfterSeconds}) {
    if (retryAfterSeconds != null && retryAfterSeconds > 0) {
      return Duration(seconds: min(retryAfterSeconds, 600));
    }
    final safeAttempt = attempt < 1 ? 1 : attempt;
    final base = min(1 << (safeAttempt - 1), maxSeconds);
    final jitter = _random.nextInt(max(1, (base * 250) ~/ 1000));
    return Duration(seconds: base) + Duration(milliseconds: jitter);
  }

  bool isFatalStatus(int? status) => status == 401 || status == 403;
}
