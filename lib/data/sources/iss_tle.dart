// Tempest Dashboard
// FB Changed (20261220): created this file. It downloads the official orbit
// record of the International Space Station from CelesTrak and keeps a small
// cache so the app does not ask for the same record more than once per update
// cycle. CelesTrak publishes the NORAD element sets for the ISS (catalog
// number 25544) and asks clients to fetch each update once.

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/iss_orbit.dart';
import '../../core/rate_limit.dart';

/// FB Changed (20261220): the CelesTrak GP query for the ISS in TLE format.
/// The example on the CelesTrak GP data page has this exact form.
const String issTleUrl =
    'https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=TLE';

/// FB Changed (20261220): the NORAD catalog number of the ISS.
const String issCatalogNumber = '25544';

/// FB Changed (20261220): how long a saved record is used before the app asks
/// CelesTrak again. CelesTrak updates the element sets every two hours, so six
/// hours is well inside the usage policy and still gives fresh passes.
const Duration issTleRefresh = Duration(hours: 6);

/// FB Changed (20261220): a failed orbit record fetch with a plain message.
class IssTleException implements Exception {
  IssTleException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// FB Changed (20261220): a saved record and the time it was fetched.
class CachedIssTle {
  const CachedIssTle({required this.fetchedAtUtc, required this.tle});

  final DateTime fetchedAtUtc;
  final IssTle tle;
}

/// FB Changed (20261220): downloads the ISS orbit record. It never throws
/// anything except [IssTleException] or [RateLimited].
class IssTleClient {
  IssTleClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const String _userAgent = 'TempestDashboard/1.0';

  Future<IssTle> fetch() async {
    final http.Response response;
    try {
      response = await _client
          .get(
            Uri.parse(issTleUrl),
            headers: const <String, String>{
              'User-Agent': _userAgent,
              'Accept': 'text/plain',
            },
          )
          .timeout(const Duration(seconds: 20));
    } catch (error) {
      throw IssTleException('The ISS orbit data could not be reached');
    }
    if (response.statusCode == 429) {
      throw RateLimited(
        'CelesTrak asked us to slow down',
        retryAfterFrom(response),
      );
    }
    if (response.statusCode != 200) {
      throw IssTleException('CelesTrak returned HTTP ${response.statusCode}');
    }
    final String text;
    try {
      text = utf8.decode(response.bodyBytes);
    } on FormatException {
      throw IssTleException('The ISS orbit data is not text');
    }
    final IssTle tle;
    try {
      tle = IssTle.parse(text);
    } on FormatException catch (error) {
      throw IssTleException(
        'CelesTrak did not send a valid ISS orbit record: ${error.message}',
      );
    }
    if (tle.satelliteNumber != issCatalogNumber) {
      throw IssTleException('The orbit record is not for the ISS');
    }
    return tle;
  }

  void close() {
    try {
      _client.close();
    } catch (_) {
      // A closed client is not an error.
    }
  }
}

/// FB Changed (20261220): turns a saved record into one text file. The first
/// line is the fetch time in UTC, then the three TLE lines.
String encodeCachedIssTle(DateTime fetchedAtUtc, IssTle tle) {
  final name = tle.name.trim().isEmpty ? 'ISS (ZARYA)' : tle.name.trim();
  return '${fetchedAtUtc.toUtc().toIso8601String()}\n'
      '$name\n'
      '${tle.line1}\n'
      '${tle.line2}\n';
}

/// FB Changed (20261220): reads a saved record. Bad or old files give null, so
/// the app simply asks CelesTrak again.
CachedIssTle? decodeCachedIssTle(String text) {
  try {
    final lines = text
        .split(RegExp(r'\r?\n'))
        .where((line) => line.trim().isNotEmpty)
        .toList(growable: false);
    if (lines.length < 4) {
      return null;
    }
    final fetchedAt = DateTime.tryParse(lines[0].trim());
    if (fetchedAt == null) {
      return null;
    }
    final tle = IssTle.parse(lines.sublist(1, 4).join('\n'));
    if (tle.satelliteNumber != issCatalogNumber) {
      return null;
    }
    return CachedIssTle(fetchedAtUtc: fetchedAt.toUtc(), tle: tle);
  } on FormatException {
    return null;
  }
}
