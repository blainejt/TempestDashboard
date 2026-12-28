// Tempest Console
// FB Changed (20261212): created this file. It reads active alerts from NWS in
// the US and from the ECCC GeoMet weather-alerts collection in Canada. Both
// feeds are free and need no key.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/log.dart';
import '../../core/rate_limit.dart';
import 'registry.dart';

// FB Changed (20261228): one alert area from the feed geometry. The first ring
// is the outer edge and any other rings are holes. Each ring is a list of
// points; the closing point may repeat the first point, which is harmless.
class WeatherAlertArea {
  const WeatherAlertArea(this.rings);

  final List<List<LatLng>> rings;
}

class WeatherAlert {
  WeatherAlert({
    required this.id,
    required this.title,
    required this.severity,
    required this.source,
    this.onset,
    this.sent,
    this.ends,
    this.url,
    this.area,
    // FB Changed (20261222): event keeps the feed's own event name, so the
    // alert ticker can count warnings, watches, advisories and other alerts.
    // The old constructor stayed the same and this field is optional.
    this.event,
    // FB Changed (20261222): the full warning text and the safety steps from
    // the feed. Both are optional, so an old alert without them still works.
    this.description,
    this.instruction,
    // FB Changed (20261222): the issuing office name from NWS, such as
    // "NWS State College PA". Optional, so older alerts still work.
    this.senderName,
    // FB Changed (20261228): the alert area polygons from the feed geometry.
    // The list is empty when the feed gives no polygon, so old alerts work.
    this.areas = const <WeatherAlertArea>[],
  });

  final String id;
  final String title;
  final String severity;
  final String source;
  final DateTime? onset;
  // FB Changed (20261212): sent is when the office issued the alert. onset is
  // when the hazard starts. They are different, so both are kept.
  final DateTime? sent;
  final DateTime? ends;
  final String? url;
  final String? area;

  // FB Changed (20261222): event is the official event name when the feed
  // gives one, such as "Wind Advisory". A missing value is null.
  final String? event;

  // FB Changed (20261222): description is the full warning text from the
  // feed, with its own line breaks. instruction is the advised safety steps.
  // A missing value is null.
  final String? description;
  final String? instruction;

  // FB Changed (20261222): the office that issued the alert, when the feed
  // gives one. A missing value is null.
  final String? senderName;

  // FB Changed (20261228): the alert area polygons from the feed geometry. A
  // missing shape leaves the list empty, so the alert still shows in the
  // lists while it has no tappable area on the map.
  final List<WeatherAlertArea> areas;

  // FB Changed (20261222): the alert type for the ticker and its count.
  // The event name wins, then the title, so old feeds still classify. It is
  // worked out once per alert and kept, so a rebuild does not repeat it.
  late final WeatherAlertKind kind = alertKindFor(event ?? title);
}

// FB Changed (20261226): one alert with the label of the location it belongs
// to. The dashboard ticker and the alert list dialog use it to name the
// location when alerts come from more than one Alerts tile.
class LocatedAlert {
  const LocatedAlert({required this.alert, required this.locationLabel});

  final WeatherAlert alert;
  final String locationLabel;
}

// FB Changed (20261222): the alert types the ticker counts. Warning, watch
// and advisory are the main weather alert classes; statement and other keep
// alerts that do not use one of those words. Unknown text is other, never an
// error.
enum WeatherAlertKind { warning, watch, advisory, statement, other }

// FB Changed (20261222): reads the alert class from the event or title text.
// A whole word must match, so a place name cannot split a class by accident.
WeatherAlertKind alertKindFor(String value) {
  final lower = value.toLowerCase();
  if (RegExp(r'\bwarning\b').hasMatch(lower)) {
    return WeatherAlertKind.warning;
  }
  if (RegExp(r'\bwatch\b').hasMatch(lower)) {
    return WeatherAlertKind.watch;
  }
  if (RegExp(r'\badvisory\b').hasMatch(lower)) {
    return WeatherAlertKind.advisory;
  }
  if (RegExp(r'\bstatement\b').hasMatch(lower)) {
    return WeatherAlertKind.statement;
  }
  return WeatherAlertKind.other;
}

// FB Changed (20261222): the short label for one alert class. The ticker
// dialog and the type count use the same words.
String alertKindLabel(WeatherAlertKind kind) {
  switch (kind) {
    case WeatherAlertKind.warning:
      return 'Warning';
    case WeatherAlertKind.watch:
      return 'Watch';
    case WeatherAlertKind.advisory:
      return 'Advisory';
    case WeatherAlertKind.statement:
      return 'Statement';
    case WeatherAlertKind.other:
      return 'Other';
  }
}

// FB Changed (20261222): one count phrase for the summary line, with the
// right singular or plural word.
String _alertCountPhrase(WeatherAlertKind kind, int count) {
  switch (kind) {
    case WeatherAlertKind.warning:
      return '$count ${count == 1 ? 'warning' : 'warnings'}';
    case WeatherAlertKind.watch:
      return '$count ${count == 1 ? 'watch' : 'watches'}';
    case WeatherAlertKind.advisory:
      return '$count ${count == 1 ? 'advisory' : 'advisories'}';
    case WeatherAlertKind.statement:
      return '$count ${count == 1 ? 'statement' : 'statements'}';
    case WeatherAlertKind.other:
      return '$count other ${count == 1 ? 'alert' : 'alerts'}';
  }
}

// FB Changed (20261222): the alert list in newest to oldest order. The issue
// time (sent) wins, then onset. An alert without a time goes last. The list
// is new, so the caller's alert list is never changed.
List<WeatherAlert> sortedAlertsNewestFirst(Iterable<WeatherAlert> alerts) {
  final list = alerts.toList(growable: false);
  list.sort((a, b) {
    final aTime = a.sent ?? a.onset;
    final bTime = b.sent ?? b.onset;
    if (aTime == null && bTime == null) {
      return a.id.compareTo(b.id);
    }
    if (aTime == null) {
      return 1;
    }
    if (bTime == null) {
      return -1;
    }
    final byTime = bTime.compareTo(aTime);
    if (byTime != 0) {
      return byTime;
    }
    return a.id.compareTo(b.id);
  });
  return list;
}

// FB Changed (20261228): true when the point lies inside the alert area. The
// even-odd rule counts crossings over all rings of one polygon, so a hole ring
// takes its area out again. An alert without an area polygon never matches.
// The longitude and latitude are used as a flat grid, the same linear box as
// the local radar map drawing.
bool alertContainsPoint(WeatherAlert alert, LatLng point) {
  if (!point.latitude.isFinite || !point.longitude.isFinite) {
    return false;
  }
  for (final area in alert.areas) {
    var inside = false;
    for (final ring in area.rings) {
      if (ring.length < 3) {
        continue;
      }
      for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
        final a = ring[i];
        final b = ring[j];
        if ((a.latitude > point.latitude) != (b.latitude > point.latitude)) {
          final crossing =
              (b.longitude - a.longitude) *
                  (point.latitude - a.latitude) /
                  (b.latitude - a.latitude) +
              a.longitude;
          if (point.longitude < crossing) {
            inside = !inside;
          }
        }
      }
    }
    if (inside) {
      return true;
    }
  }
  return false;
}

// FB Changed (20261228): true when the alert is drawn on the NWS short-fuse
// warnings layer (wwa:warnings): tornado, severe thunderstorm, flash flood and
// special marine warnings. All other alerts are on the watches and advisories
// layer (wwa:hazards), which draws the long-duration hazards.
bool alertIsShortFuseWarning(WeatherAlert alert) {
  if (alert.kind != WeatherAlertKind.warning) {
    return false;
  }
  final name = (alert.event ?? alert.title).toLowerCase();
  return name.contains('tornado warning') ||
      name.contains('severe thunderstorm warning') ||
      name.contains('flash flood warning') ||
      name.contains('special marine warning');
}

// FB Changed (20261222): the number of alerts of each type, in the order the
// summary shows them.
Map<WeatherAlertKind, int> alertKindCounts(Iterable<WeatherAlert> alerts) {
  final counts = <WeatherAlertKind, int>{
    for (final kind in WeatherAlertKind.values) kind: 0,
  };
  for (final alert in alerts) {
    counts[alert.kind] = (counts[alert.kind] ?? 0) + 1;
  }
  return counts;
}

// FB Changed (20261222): the ticker badge text, for example
// "3 alerts · 2 warnings · 1 watch". The total always shows and each type
// with at least one alert shows beside it.
// FB Changed (20261222): the footer count badge now shows only the total
// number of alerts through alertCountLabel below. This full type summary
// stays for the alert dialog subtitle and the ticker tooltip, where it takes
// no footer space.
String alertSummaryLabel(Iterable<WeatherAlert> alerts) {
  final list = alerts.toList(growable: false);
  if (list.isEmpty) {
    return 'No active alerts';
  }
  final counts = alertKindCounts(list);
  final parts = <String>[
    '${list.length} ${list.length == 1 ? 'alert' : 'alerts'}',
  ];
  for (final kind in WeatherAlertKind.values) {
    final count = counts[kind] ?? 0;
    if (count > 0) {
      parts.add(_alertCountPhrase(kind, count));
    }
  }
  return parts.join(' · ');
}

// FB Changed (20261222): the short count for the footer badge, for example
// "4 alerts" or "1 alert". It shows only the size of the alert list, so the
// badge takes little space. An empty list gives the same plain words.
String alertCountLabel(Iterable<WeatherAlert> alerts) {
  final count = alerts.length;
  if (count == 0) {
    return 'No active alerts';
  }
  return '$count ${count == 1 ? 'alert' : 'alerts'}';
}

// FB Changed (20261222): a short area label for the moving ticker and other
// tight spots. NWS lists covered counties with semicolons; the short label
// names the first area and counts the rest. A single area stays whole and an
// empty area gives null.
String? alertAreaShortLabel(String? area) {
  final text = area?.trim() ?? '';
  if (text.isEmpty) {
    return null;
  }
  final parts = text
      .split(';')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList(growable: false);
  if (parts.length <= 1) {
    return text;
  }
  return '${parts.first} +${parts.length - 1} more';
}

// FB Changed (20261222): NWS wraps the warning text at about 65 characters
// with single line breaks. The display joins those lines back into one
// paragraph and keeps blank lines as paragraph breaks, so the text fills the
// dialog width instead of showing short jagged lines. Empty text gives an
// empty string.
String alertParagraphText(String? value) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) {
    return '';
  }
  final lines = text.split(RegExp(r'\r?\n'));
  final paragraphs = <String>[];
  final current = <String>[];
  for (final raw in lines) {
    final line = raw.trim();
    if (line.isEmpty) {
      if (current.isNotEmpty) {
        paragraphs.add(current.join(' '));
        current.clear();
      }
      continue;
    }
    current.add(line);
  }
  if (current.isNotEmpty) {
    paragraphs.add(current.join(' '));
  }
  return paragraphs.join('\n\n');
}

class AlertsClient {
  AlertsClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  // FB Changed (20261215): the user agent uses the Tempest Dashboard name
  // now. The old lines are kept, commented, for history.
  // static const String _userAgent =
  //     'TempestConsole/1.0 (weather dashboard; contact: station owner)';
  static const String _userAgent =
      'TempestDashboard/1.0 (weather dashboard; contact: station owner)';

  Future<List<WeatherAlert>> fetchNws(LatLng point) async {
    final uri = Uri.parse(
      'https://api.weather.gov/alerts/active',
    ).replace(queryParameters: <String, String>{
      'point': '${point.latitude.toStringAsFixed(4)},${point.longitude.toStringAsFixed(4)}',
    });
    final response = await _client.get(uri, headers: const <String, String>{
      'User-Agent': _userAgent,
      'Accept': 'application/geo+json',
    }).timeout(const Duration(seconds: 20));
    // FB Changed (20261212): old line kept for history.
    // if (response.statusCode == 429) {
    //   throw const AlertsException('NWS asked us to slow down');
    // }
    if (response.statusCode == 429) {
      throw RateLimited('NWS asked us to slow down', retryAfterFrom(response));
    }
    if (response.statusCode != 200) {
      throw AlertsException('NWS returned HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const AlertsException('NWS sent an unexpected document');
    }
    return _parseFeatures(decoded, 'NWS', urlKey: 'id');
  }

  Future<List<WeatherAlert>> fetchEccc(LatLngBounds bounds) async {
    final uri = Uri.parse(
      'https://api.weather.gc.ca/collections/weather-alerts/items',
    ).replace(queryParameters: <String, String>{
      'f': 'json',
      'bbox': '${bounds.west},${bounds.south},${bounds.east},${bounds.north}',
      'limit': '50',
    });
    final response = await _client.get(uri, headers: const <String, String>{
      'User-Agent': _userAgent,
      'Accept': 'application/geo+json',
    }).timeout(const Duration(seconds: 20));
    // FB Changed (20261212): old line kept for history.
    // if (response.statusCode == 429) {
    //   throw const AlertsException('ECCC asked us to slow down');
    // }
    if (response.statusCode == 429) {
      throw RateLimited('ECCC asked us to slow down', retryAfterFrom(response));
    }
    if (response.statusCode != 200) {
      throw AlertsException('ECCC returned HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const AlertsException('ECCC sent an unexpected document');
    }
    return _parseFeatures(decoded, 'ECCC');
  }

  List<WeatherAlert> _parseFeatures(
    Map<String, dynamic> document,
    String source, {
    String? urlKey,
  }) {
    final features = document['features'];
    if (features is! List) {
      return const <WeatherAlert>[];
    }
    final result = <WeatherAlert>[];
    for (final feature in features) {
      if (feature is! Map<String, dynamic>) {
        continue;
      }
      final properties = feature['properties'];
      if (properties is! Map<String, dynamic>) {
        continue;
      }
      // FB Changed (20261222): the official event name now comes first, so
      // the short name (for example "Flood Warning") is the title and the
      // long NWS headline stays as a fallback. ECCC alert_name_en is also
      // read. The old lines are kept, commented, for history.
      // final title = _firstString(properties, <String>[
      //   'headline',
      //   'event',
      //   'alert_type',
      //   'title',
      //   'description',
      // ]);
      final title = _firstString(properties, <String>[
        'event',
        'alert_name_en',
        'headline',
        'alert_type',
        'title',
        'description',
      ]);
      if (title == null) {
        continue;
      }
      final id = _firstString(properties, <String>[
            'id',
            'identifier',
            'alert_id',
          ]) ??
          '${source}_${result.length}';
      // FB Changed (20261222): read the official event name for the alert
      // type. NWS sends event; other feeds may send alert_type. The title now
      // prefers the event name, so the Alerts tile shows the short name. The
      // old wording is kept, commented, for history.
      // FB Changed (20261222): read the official event name for the alert
      // type. NWS sends event; other feeds may send alert_type. The title is
      // still used as before, so the Alerts tile keeps its text.
      final event = _firstString(properties, <String>[
        'event',
        'alert_type',
        'alertType',
      ]);
      // FB Changed (20261222): the full warning text and the safety steps. NWS
      // sends description and instruction; ECCC sends alert_text_en. A missing
      // field stays null, so the alert still shows its other details.
      final description = _firstString(properties, <String>[
        'description',
        'alert_text_en',
        'alert_text',
      ]);
      final instruction = _firstString(properties, <String>[
        'instruction',
        'instructions',
      ]);
      // FB Changed (20261222): the NWS office name, such as "NWS State
      // College PA", adds detail to the alert. A missing value stays null.
      final senderName = _firstString(properties, <String>[
        'senderName',
        'sender_name',
      ]);
      result.add(WeatherAlert(
        id: id,
        title: title,
        severity: _firstString(properties, <String>['severity', 'priority']) ??
            'Unknown',
        source: source,
        onset: _parseTime(properties['onset'] ?? properties['validity_datetime']),
        // FB Changed (20261212): read the issue time from the official fields.
        sent: _parseTime(
          properties['sent'] ??
              properties['publication_datetime'] ??
              properties['issue_datetime'],
        ),
        // FB Changed (20261222): ECCC sends its own end and expiry fields.
        // The old line is kept, commented, for history.
        // ends: _parseTime(properties['ends'] ?? properties['expires']),
        ends: _parseTime(
          properties['ends'] ??
              properties['expires'] ??
              properties['event_end_datetime'] ??
              properties['expiration_datetime'],
        ),
        // FB Changed (20261212): also accept a plain url or identifier that
        // starts with https, so ECCC alerts can link to the official page.
        url: _alertUrl(properties, urlKey),
        // FB Changed (20261222): also read the official ECCC area name.
        // The old line is kept, commented, for history.
        // area: _firstString(properties, <String>['areaDesc', 'area_name']),
        area: _firstString(properties, <String>[
          'areaDesc',
          'feature_name_en',
          'area_name',
        ]),
        // FB Changed (20261222): pass the event name so the ticker can count
        // the alert type. A missing event falls back to the title.
        event: event,
        // FB Changed (20261222): pass the full warning text and the safety
        // steps to the alert display.
        description: description,
        instruction: instruction,
        // FB Changed (20261222): pass the issuing office name to the alert
        // display.
        senderName: senderName,
        // FB Changed (20261228): keep the alert area polygons for the local
        // radar alert tap. A feed without a polygon shape gives an empty list.
        areas: _parseAreas(feature['geometry']),
      ));
    }
    return result;
  }

  static String? _alertUrl(Map<String, dynamic> json, String? urlKey) {
    final keys = <String>[
      if (urlKey != null) urlKey,
      // FB Changed (20261222): NWS puts the official https alert record in the
      // @id field, while id holds the urn identifier. Read @id too, so the
      // Open official page button shows for live NWS alerts.
      '@id',
      'url',
      'identifier',
    ];
    for (final key in keys) {
      final value = json[key];
      if (value is String && value.startsWith('https://')) {
        return value;
      }
    }
    return null;
  }

  static String? _firstString(Map<String, dynamic> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }
    return null;
  }

  static DateTime? _parseTime(Object? value) {
    if (value is String) {
      return DateTime.tryParse(value)?.toUtc();
    }
    return null;
  }

  // FB Changed (20261228): reads the alert area polygons from the GeoJSON
  // geometry. A Polygon has one list of rings and a MultiPolygon has a list of
  // polygons. Each point is [longitude, latitude] in degrees. A missing or bad
  // shape gives no area, so the alert still shows in the alert lists. The old
  // parser never read the geometry; the parser now calls this helper.
  static List<WeatherAlertArea> _parseAreas(Object? value) {
    if (value is! Map) {
      return const <WeatherAlertArea>[];
    }
    final type = value['type'];
    final coordinates = value['coordinates'];
    if (coordinates is! List) {
      return const <WeatherAlertArea>[];
    }
    final areas = <WeatherAlertArea>[];
    try {
      if (type == 'Polygon') {
        final rings = _parseRings(coordinates);
        if (rings.isNotEmpty) {
          areas.add(WeatherAlertArea(rings));
        }
      } else if (type == 'MultiPolygon') {
        for (final item in coordinates) {
          if (item is! List) {
            continue;
          }
          final rings = _parseRings(item);
          if (rings.isNotEmpty) {
            areas.add(WeatherAlertArea(rings));
          }
        }
      }
    } catch (error) {
      AppLog.instance.warn('Alert area geometry skipped ($error)');
      return const <WeatherAlertArea>[];
    }
    return areas;
  }

  // FB Changed (20261228): one polygon as a list of rings. A ring needs at
  // least three points with a finite latitude and longitude in range. A point
  // with a bad shape is skipped, and a ring with fewer than three good points
  // is dropped.
  static List<List<LatLng>> _parseRings(List<dynamic> value) {
    final rings = <List<LatLng>>[];
    for (final item in value) {
      if (item is! List) {
        continue;
      }
      final ring = <LatLng>[];
      for (final point in item) {
        if (point is! List || point.length < 2) {
          continue;
        }
        final lon = point[0];
        final lat = point[1];
        if (lon is! num || lat is! num) {
          continue;
        }
        final latitude = lat.toDouble();
        final longitude = lon.toDouble();
        if (!latitude.isFinite ||
            !longitude.isFinite ||
            latitude < -90 ||
            latitude > 90 ||
            longitude < -180 ||
            longitude > 180) {
          continue;
        }
        ring.add(LatLng(latitude, longitude));
      }
      if (ring.length >= 3) {
        rings.add(ring);
      }
    }
    return rings;
  }

  void close() {
    try {
      _client.close();
    } catch (error) {
      AppLog.instance.warn('Alerts client close failed: $error');
    }
  }
}

class AlertsException implements Exception {
  const AlertsException(this.message);

  final String message;

  @override
  String toString() => message;
}
