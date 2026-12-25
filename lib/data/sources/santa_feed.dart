// Tempest Dashboard
// FB Changed (20261225): created this file. It downloads the Santa Tracker
// route from the feed the open source Google Santa Tracker web app uses. The
// info file gives the link of the route file for the current year. The app
// keeps a small cache, so it does not ask for the same route more than once
// per update cycle. The position is calculated on the device from the route.

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/rate_limit.dart';
import '../../core/santa.dart';

/// FB Changed (20261225): the Santa Tracker info link. It is the request the
/// open source Google Santa Tracker web app makes (github.com/google/
/// santa-tracker-web, client=web).
const String santaInfoUrl =
    'https://santa-api.appspot.com/info'
    '?client=web&language=en&fingerprint=&routeOffset=0&streamOffset=0';

/// FB Changed (20261225): how long a saved route is used before the app asks
/// the feed again. The route changes only at the start of the trip, so six
/// hours keeps the trip start fresh without extra traffic.
const Duration santaRouteRefresh = Duration(hours: 6);

/// FB Changed (20261225): a failed Santa tracker fetch with a plain message.
class SantaFeedException implements Exception {
  SantaFeedException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// FB Changed (20261225): downloads the Santa Tracker route. It never throws
/// anything except [SantaFeedException] or [RateLimited].
class SantaRouteClient {
  SantaRouteClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const String _userAgent = 'TempestDashboard/1.0';

  Future<List<SantaStop>> fetch() async {
    final infoText = await _get(santaInfoUrl);
    final SantaInfo info;
    try {
      info = parseSantaInfoJson(infoText);
    } on FormatException catch (error) {
      throw SantaFeedException(
        'The Santa tracker feed is not valid: ${error.message}',
      );
    }
    final routeText = await _get(info.routeUrl);
    try {
      return parseSantaRouteJson(routeText);
    } on FormatException catch (error) {
      throw SantaFeedException('The Santa route is not valid: ${error.message}');
    }
  }

  Future<String> _get(String url) async {
    final uri = Uri.tryParse(url);
    // FB Changed (20261225): only HTTPS links are fetched, so a bad link can
    // never send the request in clear text.
    if (uri == null || uri.scheme != 'https') {
      throw SantaFeedException('The Santa tracker link is not secure');
    }
    final http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: const <String, String>{
              'User-Agent': _userAgent,
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 20));
    } catch (error) {
      throw SantaFeedException('The Santa tracker data could not be reached');
    }
    if (response.statusCode == 429) {
      throw RateLimited(
        'The Santa tracker asked us to slow down',
        retryAfterFrom(response),
      );
    }
    if (response.statusCode != 200) {
      throw SantaFeedException(
        'The Santa tracker returned HTTP ${response.statusCode}',
      );
    }
    try {
      return utf8.decode(response.bodyBytes);
    } on FormatException {
      throw SantaFeedException('The Santa tracker data is not text');
    }
  }

  void close() {
    try {
      _client.close();
    } catch (_) {
      // A closed client is not an error.
    }
  }
}
