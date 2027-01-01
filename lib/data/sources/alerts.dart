// Tempest Console
// FB Changed (20261212): created this file. It reads active alerts from NWS in
// the US and from the ECCC GeoMet weather-alerts collection in Canada. Both
// feeds are free and need no key.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
// FB Changed (20261231): the MeteoAlarm feeds are Atom XML documents, so the
// parser uses the xml package. This import line is new.
import 'package:xml/xml.dart';

import '../../core/log.dart';
import '../../core/rate_limit.dart';
import 'meteoalarm_areas.dart';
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
    // FB Changed (20261228): the affected zone keys of an NWS zone based
    // alert, such as 'forecast/PAZ057'. The list is empty when the feed gives
    // no zone, so old alerts still work. The zone shapes are resolved later
    // for the local radar tap.
    this.zones = const <String>[],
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

  // FB Changed (20261228): the official zone keys of an NWS zone based alert,
  // for example 'forecast/PAZ057'. Such an alert has no geometry of its own,
  // so the local radar tap resolves these zones to area shapes.
  final List<String> zones;

  // FB Changed (20261228): a copy of this alert with other area polygons and
  // every other field unchanged. A box area alert and a zone resolved alert
  // use it, so the full alert data stays in one copy place. The old code
  // copied the fields by hand in each place; this helper is new.
  WeatherAlert withAreas(List<WeatherAlertArea> areas) {
    return WeatherAlert(
      id: id,
      title: title,
      severity: severity,
      source: source,
      onset: onset,
      sent: sent,
      ends: ends,
      url: url,
      area: area,
      event: event,
      description: description,
      instruction: instruction,
      senderName: senderName,
      zones: zones,
      areas: areas,
    );
  }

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

// FB Changed (20261230): true when the point is inside the alert area or close
// to an edge, so a thin polygon and a near miss are easier to tap. The slop is
// in latitude and longitude degrees. When both slop values are zero this is
// the same as alertContainsPoint. This helper is new.
bool alertTouchesPoint(
  WeatherAlert alert,
  LatLng point, {
  double slopLat = 0,
  double slopLon = 0,
}) {
  if (alertContainsPoint(alert, point)) {
    return true;
  }
  if (!point.latitude.isFinite || !point.longitude.isFinite) {
    return false;
  }
  final latSlop = slopLat.abs();
  final lonSlop = slopLon.abs();
  final scaleY = latSlop > 0 ? latSlop : lonSlop;
  final scaleX = lonSlop > 0 ? lonSlop : latSlop;
  if (scaleX <= 0 || scaleY <= 0) {
    return false;
  }
  for (final area in alert.areas) {
    for (final ring in area.rings) {
      if (ring.length < 2) {
        continue;
      }
      for (var i = 0; i < ring.length; i++) {
        final a = ring[i];
        final b = ring[(i + 1) % ring.length];
        final ax = (a.longitude - point.longitude) / scaleX;
        final ay = (a.latitude - point.latitude) / scaleY;
        final bx = (b.longitude - point.longitude) / scaleX;
        final by = (b.latitude - point.latitude) / scaleY;
        final dx = bx - ax;
        final dy = by - ay;
        final length2 = dx * dx + dy * dy;
        var t = 0.0;
        if (length2 > 0) {
          t = (-(ax * dx + ay * dy) / length2).clamp(0.0, 1.0);
        }
        final qx = ax + dx * t;
        final qy = ay + dy * t;
        if (qx * qx + qy * qy <= 1.0) {
          return true;
        }
      }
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

// FB Changed (20261228): true when the alert is an event the NWS warnings
// raster layer draws. That layer draws the four short-fuse warnings and Snow
// Squall Warning, so a zone based Snow Squall Warning is also resolved for the
// warnings layer. All other alerts are on the hazards layer. The old short
// fuse rule is unchanged. This helper is new.
bool alertIsNwsWarningsLayerEvent(WeatherAlert alert) {
  if (alertIsShortFuseWarning(alert)) {
    return true;
  }
  return alert.kind == WeatherAlertKind.warning &&
      (alert.event ?? alert.title).toLowerCase().contains('snow squall warning');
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

// FB Changed (20261230): true when the alert has no end time, or its end time
// is later than the given time. An alert at its exact end time is ended, so
// the badge, list, map and tap lookups drop it without a new poll. This helper
// is new.
bool alertIsActiveAt(WeatherAlert alert, DateTime now) {
  final end = alert.ends;
  if (end == null) {
    return true;
  }
  return end.toUtc().isAfter(now.toUtc());
}

// FB Changed (20261230): keeps only the alerts that are active at the given
// time. The Alerts tile, the footer ticker, the footer list and the controller
// lookup call this one helper, so the active-only rule has one owner. This
// helper is new.
List<WeatherAlert> activeAlertsAt(Iterable<WeatherAlert> alerts, DateTime now) {
  return alerts.where((alert) => alertIsActiveAt(alert, now)).toList(
    growable: false,
  );
}

// FB Changed (20261230): keeps only the located alerts that are active at the
// given time, so the footer ticker and the footer list show only live alerts.
// This helper is new.
List<LocatedAlert> activeLocatedAlertsAt(
  Iterable<LocatedAlert> alerts,
  DateTime now,
) {
  return alerts
      .where((entry) => alertIsActiveAt(entry.alert, now))
      .toList(growable: false);
}

// FB Changed (20261230): the short time left text for the alert list and the
// details dialog. It returns an empty string when the alert has no end time.
// This helper is new.
String alertTimeLeftLabel(WeatherAlert alert, DateTime now) {
  final end = alert.ends;
  if (end == null) {
    return '';
  }
  final left = end.toUtc().difference(now.toUtc());
  if (left <= Duration.zero) {
    return 'Ended';
  }
  if (left.inMinutes < 1) {
    return 'Less than 1 min left';
  }
  if (left.inMinutes < 60) {
    return '${left.inMinutes} min left';
  }
  final hours = left.inHours;
  final minutes = left.inMinutes % 60;
  if (minutes == 0) {
    return '$hours hr left';
  }
  return '$hours hr $minutes min left';
}

// FB Changed (20261230): the badge count with its scope, so the owner can tell
// a point count from a radar view count. Equal counts mean every alert is at
// the set point. A different count names both the radar view and the point.
// This helper is new.
String alertScopeCountLabel({required int atPoint, required int inView}) {
  if (inView <= 0) {
    return 'No active alerts';
  }
  final viewText = '$inView ${inView == 1 ? 'alert' : 'alerts'}';
  if (atPoint == inView) {
    return '$viewText at the point';
  }
  return '$inView in radar view · $atPoint at point';
}

// FB Changed (20261230): the alert list in kind order, from warning to other,
// and newest first inside each kind. The local radar list uses it to group by
// type. This helper is new.
List<WeatherAlert> sortedAlertsByKindThenNewest(Iterable<WeatherAlert> alerts) {
  const order = <WeatherAlertKind>[
    WeatherAlertKind.warning,
    WeatherAlertKind.watch,
    WeatherAlertKind.advisory,
    WeatherAlertKind.statement,
    WeatherAlertKind.other,
  ];
  final list = sortedAlertsNewestFirst(alerts);
  list.sort((a, b) {
    final byKind = order.indexOf(a.kind).compareTo(order.indexOf(b.kind));
    if (byKind != 0) {
      return byKind;
    }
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
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  return list;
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

// FB Changed (20261228): turns an alert id from the radar box or an official
// NWS alert link into the plain alert id accepted by GET /alerts/{id} on the
// official api.weather.gov service. Only the urn:oid alert ids the NWS API
// sends are accepted, so a synthetic radar id or another address never starts
// a request. This helper is new.
String? nwsAlertId(String value) {
  final raw = value.trim();
  if (raw.isEmpty || raw.length > 600) {
    return null;
  }
  var id = raw;
  if (raw.contains('://') || raw.toLowerCase().startsWith('http')) {
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'api.weather.gov' ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 443) ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    final segments = uri.pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList(growable: false);
    if (segments.length != 2 || segments[0] != 'alerts') {
      return null;
    }
    id = segments[1];
  }
  if (id.length > 512 || !RegExp(r'^urn:oid:[A-Za-z0-9._-]+$').hasMatch(id)) {
    return null;
  }
  return id;
}

// FB Changed (20261228): the official api.weather.gov address of one alert,
// or null when the value is not an NWS alert id or official alert link. This
// helper is new.
Uri? nwsAlertByIdUri(String value) {
  final id = nwsAlertId(value);
  if (id == null) {
    return null;
  }
  return Uri.https('api.weather.gov', '/alerts/$id');
}

// FB Changed (20261231): the official MeteoAlarm country Atom feed host and
// the public MeteoAlarm website host. A feed address is built only from a
// short country slug on the fixed official host, so a user source file cannot
// point the app at another server. These constants are new.
const String meteoAlarmFeedHost = 'feeds.meteoalarm.org';
const String meteoAlarmSiteHost = 'meteoalarm.org';
const String meteoAlarmSourceName = 'MeteoAlarm';

// FB Changed (20261231): the largest MeteoAlarm country feed the app reads. The
// biggest official feed is about 3 MB, so anything over 8 MB is not a warning
// feed and is refused instead of filling memory. This constant is new.
const int meteoAlarmMaxFeedBytes = 8 * 1024 * 1024;

// FB Changed (20261231): a country feed slug has lower-case letters and single
// hyphens only, such as austria or united-kingdom. This pattern is new.
final RegExp _meteoAlarmFeedSlugPattern = RegExp(r'^[a-z][a-z-]{1,40}$');

// FB Changed (20261231): the official Atom feed address of one country slug,
// or null for a bad slug. The host is fixed, so only official MeteoAlarm feeds
// can be requested. This helper is new.
Uri? meteoAlarmFeedUri(String slug) {
  final value = slug.trim().toLowerCase();
  if (!_meteoAlarmFeedSlugPattern.hasMatch(value) ||
      value.contains('--') ||
      value.endsWith('-')) {
    return null;
  }
  return Uri.https(
    meteoAlarmFeedHost,
    '/feeds/meteoalarm-legacy-atom-$value',
  );
}

// FB Changed (20261231): the country feed addresses from the source options.
// Country codes and slugs are checked here, so a bad row is skipped instead
// of making a bad request. This helper is new.
Map<String, Uri> _meteoAlarmFeedUris(SourceSpec source) {
  final raw = source.options['feedSlugs'];
  if (raw is! Map) {
    return const <String, Uri>{};
  }
  final result = <String, Uri>{};
  for (final entry in raw.entries) {
    final key = entry.key;
    final value = entry.value;
    if (key is! String || value is! String) {
      continue;
    }
    final country = key.trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{2}$').hasMatch(country)) {
      continue;
    }
    final uri = meteoAlarmFeedUri(value);
    if (uri != null) {
      result[country] = uri;
    }
  }
  return result;
}

// FB Changed (20261231): the MeteoAlarm country feeds that can cover a point.
// A point in a country with EMMA_ID areas uses the country of its matched
// areas. A point in a country whose feed sends its own polygons instead, such
// as Switzerland or Norway, falls back to the coarse country box from the
// source options. A point with no matching country gives no feed, so the
// Alerts tile reports that no feed covers the station instead of reporting a
// false empty result. This helper is new.
List<String> meteoAlarmCountryCodesForPoint({
  required LatLng point,
  required SourceSpec source,
  required MeteoAlarmAreaIndex areas,
}) {
  final feeds = _meteoAlarmFeedUris(source);
  if (feeds.isEmpty || !point.latitude.isFinite || !point.longitude.isFinite) {
    return const <String>[];
  }
  final codes = <String>{
    for (final region in areas.regionsAt(point)) region.country,
  };
  if (codes.isEmpty) {
    final rawBounds = source.options['polygonCountryBounds'];
    if (rawBounds is Map) {
      for (final entry in rawBounds.entries) {
        final key = entry.key;
        if (key is! String) {
          continue;
        }
        final country = key.trim().toUpperCase();
        if (!RegExp(r'^[A-Z]{2}$').hasMatch(country)) {
          continue;
        }
        final bounds = LatLngBounds.fromJson(entry.value);
        if (bounds != null && bounds.contains(point)) {
          codes.add(country);
        }
      }
    }
  }
  final result = codes.where(feeds.containsKey).toList(growable: false);
  result.sort();
  return result;
}

// FB Changed (20261231): true when the element is a direct child with this
// local XML name, with or without a prefix. Atom feeds mix default Atom
// namespace elements and cap: elements, so the local name is the safe key.
// This helper is new.
Iterable<XmlElement> _xmlChildren(XmlElement parent, String localName) {
  return parent.childElements.where(
    (element) => element.name.local == localName,
  );
}

// FB Changed (20261231): the trimmed text of the first direct child with this
// local XML name, or null when it is missing or blank. This helper is new.
String? _xmlChildText(XmlElement parent, String localName) {
  for (final child in parent.childElements) {
    if (child.name.local == localName) {
      final text = child.innerText.trim();
      if (text.isNotEmpty) {
        return text;
      }
    }
  }
  return null;
}

// FB Changed (20270101): MeteoAlarm CAP event names can glue "warning" to
// the weather word, for example Stormwarning or Snow-Icewarning. A space is
// added before the trailing warning so the title is readable and the alert
// class matches Warning. This helper is new.
String _meteoAlarmReadableEvent(String value) {
  final cleaned = value.trim().replaceAll(RegExp(r'\s+'), ' ');
  return cleaned.replaceFirstMapped(
    RegExp(r'^(.*[A-Za-z])warning$', caseSensitive: false),
    (match) => '${match.group(1)} warning',
  );
}

// FB Changed (20261231): true when the address is the official MeteoAlarm
// website over https with no login or unusual port. This helper is new.
bool _isMeteoAlarmSiteUri(Uri uri) {
  return uri.scheme == 'https' &&
      (uri.host == meteoAlarmSiteHost || uri.host == 'www.$meteoAlarmSiteHost') &&
      uri.userInfo.isEmpty &&
      (!uri.hasPort || uri.port == 443);
}

// FB Changed (20261231): the official MeteoAlarm website page for one warning
// entry. The feed links to the official map with a geocode or polygon query;
// the country region link is the fallback. A link on another host is ignored,
// so a feed document cannot make the app open an unsafe address. This helper
// is new.
String? _meteoAlarmPageUrl(XmlElement entry) {
  String? fallback;
  for (final link in _xmlChildren(entry, 'link')) {
    final raw = link.getAttribute('href');
    if (raw == null) {
      continue;
    }
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || !_isMeteoAlarmSiteUri(uri)) {
      continue;
    }
    final query = uri.queryParameters;
    if (query.containsKey('geocode') || query.containsKey('polygon')) {
      return uri.toString();
    }
    if (query.containsKey('region')) {
      fallback ??= uri.toString();
    }
  }
  return fallback;
}

// FB Changed (20261231): the EMMA_ID geocodes named by one feed entry, from
// the cap:geocode elements and the official geocode link. The link often
// carries the EMMA_ID even when the cap:geocode says NUTS2 or NUTS3, so both
// are read. Codes are upper-case and checked for a short plain shape. This
// helper is new.
Set<String> _meteoAlarmEmaCodes(XmlElement entry) {
  final codes = <String>{};
  for (final geo in _xmlChildren(entry, 'geocode')) {
    final name = _xmlChildText(geo, 'valueName')?.toUpperCase();
    final value = _xmlChildText(geo, 'value')?.toUpperCase();
    if (value == null || value.isEmpty) {
      continue;
    }
    if ((name == null || name == 'EMMA_ID') &&
        RegExp(r'^[A-Z0-9]{2,16}$').hasMatch(value)) {
      codes.add(value);
    }
  }
  for (final link in _xmlChildren(entry, 'link')) {
    final raw = link.getAttribute('href');
    if (raw == null) {
      continue;
    }
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || !_isMeteoAlarmSiteUri(uri)) {
      continue;
    }
    final geocode = uri.queryParameters['geocode'];
    if (geocode == null) {
      continue;
    }
    final parts = geocode.split(':');
    if (parts.length != 2 || parts[0].trim().toUpperCase() != 'EMMA_ID') {
      continue;
    }
    final value = parts[1].trim().toUpperCase();
    if (RegExp(r'^[A-Z0-9]{2,16}$').hasMatch(value)) {
      codes.add(value);
    }
  }
  return codes;
}

// FB Changed (20261231): the warning polygons of one feed entry. The CAP
// polygon text holds space-separated "latitude,longitude" pairs. Each
// cap:polygon becomes one area ring; bad points are skipped and a ring with
// fewer than three good points is dropped. This helper is new.
List<WeatherAlertArea> _meteoAlarmPolygonAreas(XmlElement entry) {
  final areas = <WeatherAlertArea>[];
  for (final polygon in _xmlChildren(entry, 'polygon')) {
    final text = polygon.innerText.trim();
    if (text.isEmpty) {
      continue;
    }
    final ring = <LatLng>[];
    for (final token in text.split(RegExp(r'\s+'))) {
      final parts = token.split(',');
      if (parts.length < 2) {
        continue;
      }
      final latitude = double.tryParse(parts[0]);
      final longitude = double.tryParse(parts[1]);
      if (latitude == null || longitude == null) {
        continue;
      }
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
      areas.add(WeatherAlertArea(<List<LatLng>>[ring]));
    }
  }
  return areas;
}

// FB Changed (20261231): parses the time text of a MeteoAlarm feed field as
// UTC, or null when it is missing or malformed. This helper is new.
DateTime? _meteoAlarmTime(String? value) {
  if (value == null || value.isEmpty) {
    return null;
  }
  return DateTime.tryParse(value)?.toUtc();
}

// FB Changed (20261231): merges two feed entries with the same CAP identifier
// into one alert. MeteoAlarm sends one entry per warning area, so a warning
// that covers several areas can arrive as several rows; one alert with all
// its areas keeps the Alerts tile and ticker free of repeated warnings. This
// helper is new.
WeatherAlert _mergeMeteoAlarmAlerts(WeatherAlert first, WeatherAlert second) {
  final areas = <WeatherAlertArea>[...first.areas, ...second.areas];
  final areaParts = <String>[];
  for (final raw in <String?>[first.area, second.area]) {
    final text = raw?.trim() ?? '';
    if (text.isEmpty) {
      continue;
    }
    for (final part in text.split(';')) {
      final value = part.trim();
      if (value.isNotEmpty && !areaParts.contains(value)) {
        areaParts.add(value);
      }
    }
  }
  return WeatherAlert(
    id: first.id,
    title: first.title,
    severity: first.severity,
    source: first.source,
    onset: first.onset ?? second.onset,
    sent: first.sent ?? second.sent,
    ends: first.ends ?? second.ends,
    url: first.url ?? second.url,
    area: areaParts.isEmpty ? first.area : areaParts.join('; '),
    event: first.event ?? second.event,
    description: first.description ?? second.description,
    instruction: first.instruction ?? second.instruction,
    senderName: first.senderName ?? second.senderName,
    areas: areas,
    zones: first.zones,
  );
}

// FB Changed (20261231): reads the warnings of one MeteoAlarm country Atom
// feed that cover a point. Entries with cap:polygon are kept when the polygon
// holds the point; entries with an EMMA_ID geocode are kept when the matching
// bundled area holds the point, and the area polygon is attached for the map.
// Entries for other areas are skipped, and repeated CAP identifiers merge into
// one alert. The point test is the same even-odd area test as the other alert
// sources. This function is new.
// FB Changed (20270101): the parser takes an optional now time for the
// expired warning check and skips cancelled or expired rows. The old
// signature is kept, commented, for history.
// List<WeatherAlert> parseMeteoAlarmFeed(
//   String xmlText, {
//   required LatLng point,
//   required MeteoAlarmAreaIndex areas,
// }) {
List<WeatherAlert> parseMeteoAlarmFeed(
  String xmlText, {
  required LatLng point,
  required MeteoAlarmAreaIndex areas,
  DateTime? now,
}) {
  final XmlDocument document;
  try {
    document = XmlDocument.parse(xmlText);
  } catch (error) {
    throw const AlertsException('MeteoAlarm sent an unexpected document');
  }
  final root = document.rootElement;
  // FB Changed (20261231): a valid XML document that is not an Atom feed, such
  // as an HTML error page returned with HTTP 200, is a feed error and not an
  // empty warning list. These lines are new.
  if (root.name.local != 'feed') {
    throw const AlertsException('MeteoAlarm sent an unexpected document');
  }
  // FB Changed (20270101): compare expires against the current UTC time.
  // This line is new.
  final currentTime = (now ?? DateTime.now()).toUtc();
  final regionsByCode = <String, List<MeteoAlarmRegion>>{};
  for (final region in areas.regionsAt(point)) {
    regionsByCode
        .putIfAbsent(region.code.toUpperCase(), () => <MeteoAlarmRegion>[])
        .add(region);
  }
  final result = <String, WeatherAlert>{};
  for (final entry in _xmlChildren(root, 'entry')) {
    var id = _xmlChildText(entry, 'identifier');
    id ??= _xmlChildText(entry, 'id');
    if (id == null || id.isEmpty) {
      continue;
    }
    if (id.length > 512) {
      id = id.substring(0, 512);
    }
    // FB Changed (20270101): cancelled entries are skipped, and so are entries
    // whose expires time is not after the current time. The old lines are kept,
    // commented, for history.
    final messageType = _xmlChildText(entry, 'message_type') ??
        _xmlChildText(entry, 'msgType') ??
        _xmlChildText(entry, 'messageType');
    if (messageType != null && messageType.toLowerCase() == 'cancel') {
      continue;
    }
    final expires = _meteoAlarmTime(
      _xmlChildText(entry, 'expires') ?? _xmlChildText(entry, 'ends'),
    );
    if (expires != null && !expires.isAfter(currentTime)) {
      continue;
    }
    // final event = _xmlChildText(entry, 'event');
    final rawEvent = _xmlChildText(entry, 'event');
    final atomTitle = _xmlChildText(entry, 'title');
    // final title = event ?? atomTitle;
    final event = rawEvent == null ? null : _meteoAlarmReadableEvent(rawEvent);
    final title = event ?? atomTitle;
    if (title == null || title.isEmpty) {
      continue;
    }
    final severity = _xmlChildText(entry, 'severity') ?? 'Unknown';
    final areaDesc = _xmlChildText(entry, 'areaDesc');
    final polygonAreas = _meteoAlarmPolygonAreas(entry);
    final matchedRegions = <MeteoAlarmRegion>[];
    for (final code in _meteoAlarmEmaCodes(entry)) {
      final matched = regionsByCode[code];
      if (matched != null) {
        matchedRegions.addAll(matched);
      }
    }
    final alertAreas = <WeatherAlertArea>[];
    var hit = false;
    if (polygonAreas.isNotEmpty) {
      final probe = WeatherAlert(
        id: id,
        title: title,
        severity: severity,
        source: meteoAlarmSourceName,
        areas: polygonAreas,
      );
      if (alertContainsPoint(probe, point)) {
        hit = true;
        alertAreas.addAll(polygonAreas);
      }
    }
    if (matchedRegions.isNotEmpty) {
      hit = true;
      if (alertAreas.isEmpty) {
        for (final region in matchedRegions) {
          for (final polygon in region.polygons) {
            alertAreas.add(WeatherAlertArea(polygon));
          }
        }
      }
    }
    if (!hit) {
      continue;
    }
    final parsed = WeatherAlert(
      id: id,
      title: title,
      severity: severity,
      source: meteoAlarmSourceName,
      onset: _meteoAlarmTime(
        _xmlChildText(entry, 'onset') ?? _xmlChildText(entry, 'effective'),
      ),
      sent: _meteoAlarmTime(_xmlChildText(entry, 'sent')),
      // FB Changed (20270101): reuse the parsed expires time. The old lines are
      // kept, commented, for history.
      // ends: _meteoAlarmTime(
      //   _xmlChildText(entry, 'expires') ?? _xmlChildText(entry, 'ends'),
      // ),
      ends: expires,
      url: _meteoAlarmPageUrl(entry),
      area: areaDesc,
      event: event ?? atomTitle,
      description: _xmlChildText(entry, 'description'),
      instruction: _xmlChildText(entry, 'instruction'),
      senderName: _xmlChildText(entry, 'senderName'),
      areas: alertAreas,
    );
    final existing = result[parsed.id];
    result[parsed.id] = existing == null
        ? parsed
        : _mergeMeteoAlarmAlerts(existing, parsed);
  }
  return result.values.toList(growable: false);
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

  // FB Changed (20261228): loads the full alert record for one alert id from
  // the official NWS alerts service (GET /alerts/{id}). The response is one
  // GeoJSON Feature, so it goes through the same feature parser as the active
  // alert feed. A bad id, a failed request or a record without an alert gives
  // an error; the caller keeps its area alert as the fallback. This method is
  // new.
  Future<WeatherAlert> fetchNwsAlertById(String id) async {
    final uri = nwsAlertByIdUri(id);
    if (uri == null) {
      throw const AlertsException('Bad NWS alert id');
    }
    final decoded = await nwsGetJsonObject(
      _client,
      uri: uri,
      source: 'NWS alert',
      timeout: const Duration(seconds: 20),
    );
    final alerts = _parseFeatures(<String, dynamic>{
      'features': <Object?>[decoded],
    }, 'NWS', urlKey: 'id');
    if (alerts.isEmpty) {
      throw const AlertsException('NWS sent an unexpected alert document');
    }
    return alerts.first;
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

  // FB Changed (20261231): reads the official MeteoAlarm country Atom feeds
  // that cover a point. It returns null when no country feed covers the point,
  // so the controller can report that no alert feed covers the station. Empty
  // country feeds return an empty list, which is a covered point with no
  // active warning. A rate limit is passed up; a feed error is remembered and
  // failed over to another country feed at a border, and thrown when no feed
  // answered. This method is new.
  Future<List<WeatherAlert>?> fetchMeteoAlarm(
    LatLng point, {
    required SourceSpec source,
    required MeteoAlarmAreaIndex areas,
  }) async {
    final feeds = _meteoAlarmFeedUris(source);
    if (feeds.isEmpty) {
      throw const AlertsException('MeteoAlarm feed list is missing');
    }
    final countries = meteoAlarmCountryCodesForPoint(
      point: point,
      source: source,
      areas: areas,
    );
    if (countries.isEmpty) {
      return null;
    }
    final merged = <String, WeatherAlert>{};
    AlertsException? firstFailure;
    var goodFeeds = 0;
    for (final country in countries) {
      final uri = feeds[country];
      if (uri == null) {
        continue;
      }
      try {
        final body = await _fetchMeteoAlarmText(uri);
        final parsed = parseMeteoAlarmFeed(body, point: point, areas: areas);
        for (final alert in parsed) {
          final existing = merged[alert.id];
          merged[alert.id] = existing == null
              ? alert
              : _mergeMeteoAlarmAlerts(existing, alert);
        }
        goodFeeds++;
      } on RateLimited {
        rethrow;
      } on AlertsException catch (error) {
        firstFailure ??= error;
      } catch (error) {
        firstFailure ??= AlertsException('MeteoAlarm could not be read: $error');
      }
    }
    if (goodFeeds == 0 && firstFailure != null) {
      throw firstFailure;
    }
    return merged.values.toList(growable: false);
  }

  // FB Changed (20270101): redirects are no longer followed, and the size cap
  // is enforced while the body arrives, so a redirect or a very large response
  // cannot send the request to another host or fill memory. The old comments
  // and body are kept, commented, for history.
  // FB Changed (20270101): the old block comment is kept as line comments,
  // because the Accept header text holds a star-slash that ended the block
  // comment early. The old code lines stay, commented, for history.
  // // FB Changed (20261231): one GET to an official MeteoAlarm Atom feed, with
  // // the same timeout, size cap, rate limit and error types as the other alert
  // // feeds. A redirect from the official feed host is followed by the HTTP
  // // client only to its final official feed response; the response body is
  // // checked for size before it is decoded. This helper is new.
  // Future<String> _fetchMeteoAlarmText(Uri uri) async {
  //   final http.Response response;
  //   try {
  //     response = await _client
  //         .get(
  //           uri,
  //           headers: const <String, String>{
  //             'User-Agent': _userAgent,
  //             'Accept': 'application/atom+xml, application/xml;q=0.9, */*;q=0.8',
  //           },
  //         )
  //         .timeout(const Duration(seconds: 30));
  //   } catch (error) {
  //     throw AlertsException('MeteoAlarm could not be reached: $error');
  //   }
  //   if (response.statusCode == 429) {
  //     throw RateLimited(
  //       'MeteoAlarm asked us to slow down',
  //       retryAfterFrom(response),
  //     );
  //   }
  //   if (response.statusCode != 200) {
  //     throw AlertsException('MeteoAlarm returned HTTP ${response.statusCode}');
  //   }
  //   final bytes = response.bodyBytes;
  //   if (bytes.isEmpty) {
  //     throw const AlertsException('MeteoAlarm sent an empty feed');
  //   }
  //   if (bytes.length > meteoAlarmMaxFeedBytes) {
  //     throw const AlertsException('MeteoAlarm feed is too large');
  //   }
  //   try {
  //     return utf8.decode(bytes);
  //   } catch (error) {
  //     throw const AlertsException('MeteoAlarm sent an unexpected document');
  //   }
  // }
  Future<String> _fetchMeteoAlarmText(Uri uri) async {
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers.addAll(const <String, String>{
        'User-Agent': _userAgent,
        'Accept': 'application/atom+xml, application/xml;q=0.9, */*;q=0.8',
      });
    final http.StreamedResponse response;
    try {
      response = await _client
          .send(request)
          .timeout(const Duration(seconds: 30));
    } catch (error) {
      throw AlertsException('MeteoAlarm could not be reached: $error');
    }
    if (response.statusCode == 429) {
      throw RateLimited(
        'MeteoAlarm asked us to slow down',
        retryAfterFrom(response),
      );
    }
    if (response.statusCode >= 300 && response.statusCode < 400) {
      throw const AlertsException('MeteoAlarm redirected the feed');
    }
    if (response.statusCode != 200) {
      throw AlertsException('MeteoAlarm returned HTTP ${response.statusCode}');
    }
    final declaredLength = response.contentLength;
    if (declaredLength != null && declaredLength > meteoAlarmMaxFeedBytes) {
      throw const AlertsException('MeteoAlarm feed is too large');
    }
    final bytes = <int>[];
    try {
      await for (final chunk
          in response.stream.timeout(const Duration(seconds: 30))) {
        if (bytes.length + chunk.length > meteoAlarmMaxFeedBytes) {
          throw const AlertsException('MeteoAlarm feed is too large');
        }
        bytes.addAll(chunk);
      }
    } on AlertsException {
      rethrow;
    } catch (error) {
      throw AlertsException('MeteoAlarm could not be read: $error');
    }
    if (bytes.isEmpty) {
      throw const AlertsException('MeteoAlarm sent an empty feed');
    }
    try {
      return utf8.decode(bytes);
    } catch (error) {
      throw const AlertsException('MeteoAlarm sent an unexpected document');
    }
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
        // FB Changed (20261228): keep the affected zone keys of a zone based
        // NWS alert, so the local radar tap can resolve them to area shapes.
        zones: _parseZones(properties),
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
      // FB Changed (20261228): the warning now starts with the tile name, so a
      // report shows the error belongs to the Alerts tile. The old line is
      // kept, commented, for history.
      // AppLog.instance.warn('Alert area geometry skipped ($error)');
      AppLog.instance.warn('Alerts tile: alert area geometry skipped ($error)');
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

  // FB Changed (20261228): reads the affected zone links of an NWS alert. A
  // link is kept only when it points at the official api.weather.gov zones
  // path with a known zone type and a plain zone id, so the app never fetches
  // any other address. Duplicates are dropped and the list is capped. The old
  // parser never read the zones; this helper is new.
  static List<String> _parseZones(Map<String, dynamic> properties) {
    final raw = properties['affectedZones'];
    if (raw is! List) {
      return const <String>[];
    }
    final zones = <String>[];
    final seen = <String>{};
    try {
      for (final item in raw) {
        if (item is! String) {
          continue;
        }
        final key = nwsZoneKeyFromUrl(item);
        if (key == null || !seen.add(key)) {
          continue;
        }
        zones.add(key);
        if (zones.length >= nwsAlertMaxZonesPerAlert) {
          break;
        }
      }
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('Alert zones skipped ($error)');
      AppLog.instance.warn('Alerts tile: alert zones skipped ($error)');
      return const <String>[];
    }
    return zones;
  }

  void close() {
    try {
      _client.close();
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('Alerts client close failed: $error');
      AppLog.instance.warn('Alerts tile: alerts client close failed: $error');
    }
  }
}

// FB Changed (20261228): the official NOAA event-driven watch, warning and
// advisory map service. Its two polygon layers match the NWS alert overlay
// layers of the local radar: short-fuse warnings and the longer hazards. The
// query returns simplified GeoJSON polygons for the radar box, so every alert
// area drawn across the box can be tapped, not only the areas at the tile
// point. The old code read only the location alert list and is kept, commented,
// for history.
// (no old code here; this box area feature is new)
const String nwsAlertAreasBaseUrl =
    'https://mapservices.weather.noaa.gov/eventdriven/rest/services/WWA/'
    'watch_warn_adv/MapServer';

// FB Changed (20261228): layer 0 holds the current short-fuse warnings and
// layer 1 holds the watches, warnings and advisories with their zone polygons.
const int nwsAlertWarningsAreaLayer = 0;
const int nwsAlertHazardsAreaLayer = 1;
const int nwsAlertAreasPageSize = 4000;
const int nwsAlertAreasMaxPages = 5;

// FB Changed (20261228): the query address of one alert area page for a radar
// box. maxAllowableOffset and geometryPrecision keep the polygons light enough
// for the two-minute refresh; the error is a few pixels at most on the tile.
// (no old code here; this helper is new)
Uri nwsAlertAreasUri(
  LatLngBounds bounds, {
  required bool shortFuse,
  int offset = 0,
}) {
  final layer =
      shortFuse ? nwsAlertWarningsAreaLayer : nwsAlertHazardsAreaLayer;
  return Uri.parse('$nwsAlertAreasBaseUrl/$layer/query').replace(
    queryParameters: <String, String>{
      'where': '1=1',
      'geometry':
          '${bounds.west},${bounds.south},${bounds.east},${bounds.north}',
      'geometryType': 'esriGeometryEnvelope',
      'inSR': '4326',
      'spatialRel': 'esriSpatialRelIntersects',
      'outFields':
          'cap_id,prod_type,url,issuance,onset,ends,expiration,wfo,sig,phenom',
      'returnGeometry': 'true',
      'outSR': '4326',
      'maxAllowableOffset': '0.01',
      'geometryPrecision': '3',
      'f': 'geojson',
      'resultOffset': '$offset',
      'resultRecordCount': '$nwsAlertAreasPageSize',
    },
  );
}

// FB Changed (20261228): the User-Agent sent to the official NOAA alert area
// service and the official NWS zone service, so both new clients share one
// copy. This constant is new.
const String nwsServiceUserAgent =
    'TempestDashboard/1.0 (weather dashboard; contact: station owner)';

// FB Changed (20261228): one GET to an official NWS or NOAA address that
// answers a JSON object. A 429 becomes RateLimited and keeps the layer pause;
// an unreachable host, another status or a broken document becomes an
// AlertsException with the source name. The old code repeated these steps in
// the box area client and the zone client; this shared helper is new.
Future<Map<String, dynamic>> nwsGetJsonObject(
  http.Client client, {
  required Uri uri,
  required String source,
  required Duration timeout,
}) async {
  final http.Response response;
  try {
    response = await client
        .get(
          uri,
          headers: const <String, String>{
            'User-Agent': nwsServiceUserAgent,
            'Accept': 'application/geo+json',
          },
        )
        .timeout(timeout);
  } catch (error) {
    throw AlertsException('$source could not be reached: $error');
  }
  if (response.statusCode == 429) {
    throw RateLimited(
      '$source asked us to slow down',
      retryAfterFrom(response),
    );
  }
  if (response.statusCode != 200) {
    throw AlertsException('$source returned HTTP ${response.statusCode}');
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(response.body);
  } catch (error) {
    throw AlertsException('$source sent an unexpected document');
  }
  if (decoded is! Map<String, dynamic>) {
    throw AlertsException('$source sent an unexpected document');
  }
  return decoded;
}

// FB Changed (20261228): reads the alert area polygons of one radar box from
// the official NOAA watch, warning and advisory service. The service sends the
// zone polygons of one alert as many features with the same cap_id, so the
// parser merges them into one alert with all its areas. A rate limit answers as
// RateLimited, so the layer keeps its pause; any other failure is an
// AlertsException. The old code had no box area call; this class is new.
class NwsAlertAreasClient {
  NwsAlertAreasClient({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  Future<List<WeatherAlert>> fetchAreas(
    LatLngBounds bounds, {
    required bool shortFuse,
  }) async {
    final features = <Object?>[];
    for (var page = 0; page < nwsAlertAreasMaxPages; page++) {
      final uri = nwsAlertAreasUri(
        bounds,
        shortFuse: shortFuse,
        offset: features.length,
      );
      // FB Changed (20261228): the get, the rate limit, the status check and
      // the JSON decode now use the shared nwsGetJsonObject helper, so the box
      // area client and the zone client keep one copy of those steps. The old
      // inline lines were new in this change and are replaced.
      final decoded = await nwsGetJsonObject(
        _client,
        uri: uri,
        source: 'NOAA alert areas',
        timeout: const Duration(seconds: 20),
      );
      final pageFeatures = decoded['features'];
      // FB Changed (20261228): a document without a feature list is malformed,
      // so the layer fails instead of reporting an empty success. The old
      // guard skipped a missing list and is kept, commented, for history.
      // var added = 0;
      // if (pageFeatures is List) {
      //   for (final feature in pageFeatures) {
      //     features.add(feature);
      //     added++;
      //   }
      // }
      if (pageFeatures is! List) {
        throw const AlertsException('NOAA sent an unexpected alert document');
      }
      final added = pageFeatures.length;
      features.addAll(pageFeatures);
      // FB Changed (20261228): a short page is the last page. A page that says
      // more features exist asks for the next offset, up to the page limit. A
      // page that claims more features but carries none is a failure too.
      if (decoded['exceededTransferLimit'] != true) {
        return mergeNwsAlertAreas(features);
      }
      if (added == 0 || page == nwsAlertAreasMaxPages - 1) {
        throw const AlertsException('NOAA sent too many alert areas');
      }
    }
    return mergeNwsAlertAreas(features);
  }

  void close() {
    try {
      _client.close();
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('Alert areas client close failed: $error');
      AppLog.instance.warn(
        'Alerts tile: alert areas client close failed: $error',
      );
    }
  }
}

// FB Changed (20261228): turns the GeoJSON features of one alert area layer
// into alerts. The fetched layer already holds the events that layer draws, so
// every feature of the page stays. Features with the same cap_id merge into
// one alert with every polygon. A feature without a name or without a polygon
// is skipped. A blank or broken time stays null, so a bad field never stops
// the load. The old parser never read these features; this function is new.
// FB Changed (20261228): the short-fuse name filter was removed, because the
// hazards layer draws the short-fuse warnings too and the warnings layer also
// draws Snow Squall warnings. Layer membership follows the fetched layer list.
List<WeatherAlert> mergeNwsAlertAreas(Iterable<Object?> features) {
  final order = <String>[];
  // FB Changed (20261228): the polygons of one alert id gather in one list, so
  // the alert is built once at the end instead of copying its area list for
  // every zone feature. The old map of built alerts is kept, commented, for
  // history.
  // final byId = <String, WeatherAlert>{};
  final firstById = <String, WeatherAlert>{};
  final areasById = <String, List<WeatherAlertArea>>{};
  for (final feature in features) {
    if (feature is! Map<String, dynamic>) {
      continue;
    }
    final properties = feature['properties'];
    if (properties is! Map<String, dynamic>) {
      continue;
    }
    // FB Changed (20261228): some service names wrap onto a second line inside
    // the field. One space keeps the name readable.
    final rawTitle = AlertsClient._firstString(properties, <String>[
      'prod_type',
    ]);
    final title = rawTitle?.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (title == null || title.isEmpty) {
      continue;
    }
    final areas = AlertsClient._parseAreas(feature['geometry']);
    if (areas.isEmpty) {
      continue;
    }
    final url = AlertsClient._alertUrl(properties, null);
    final capId = AlertsClient._firstString(properties, <String>['cap_id']);
    final onset = AlertsClient._parseTime(properties['onset']);
    final sent = AlertsClient._parseTime(properties['issuance']) ?? onset;
    final wfo = AlertsClient._firstString(properties, <String>['wfo']);
    final id =
        capId ??
        url ??
        'nws_area_${title}_${wfo ?? ''}_'
            '${sent?.toIso8601String() ?? ''}';
    // FB Changed (20261228): the old filter dropped events that did not match
    // the short-fuse name rule, but each fetched layer list is the event set
    // the map draws, so no event is dropped here. The old filter is kept,
    // commented, for history.
    // if (alertIsShortFuseWarning(alert) != shortFuse) {
    //   continue;
    // }
    if (firstById.containsKey(id)) {
      areasById[id]!.addAll(areas);
      continue;
    }
    final alert = WeatherAlert(
      id: id,
      title: title,
      // FB Changed (20261228): the service gives the VTEC signature code, not
      // an NWS severity word, so the severity stays Unknown.
      severity: 'Unknown',
      source: 'NWS',
      onset: onset,
      sent: sent,
      ends:
          AlertsClient._parseTime(properties['ends']) ??
          AlertsClient._parseTime(properties['expiration']),
      url: url,
      event: title,
      // FB Changed (20261228): the issuing office code adds a sender name like
      // "NWS KPHI" to the details of a box area alert.
      senderName: wfo == null ? null : 'NWS $wfo',
      areas: const <WeatherAlertArea>[],
    );
    firstById[id] = alert;
    areasById[id] = <WeatherAlertArea>[...areas];
    order.add(id);
  }
  // FB Changed (20261228): one alert is built per id with all its zone
  // polygons. The old loop that copied the alert on every zone feature is
  // kept, commented, for history.
  // return <WeatherAlert>[for (final id in order) byId[id]!];
  // FB Changed (20261228): the copy build now comes from WeatherAlert.withAreas,
  // so the box area merge, the zone shape copy and the tests share one copy
  // place. The old field-by-field copy lines were new in this change and are
  // replaced.
  final result = <WeatherAlert>[];
  for (final id in order) {
    result.add(firstById[id]!.withAreas(areasById[id]!));
  }
  return result;
}

// FB Changed (20261228): the official NWS zone types from the API schema. A
// zone link or key with any other type is ignored. This list is new.
const Set<String> nwsZoneTypes = <String>{
  'land',
  'marine',
  'forecast',
  'public',
  'coastal',
  'offshore',
  'fire',
  'county',
};

// FB Changed (20261228): limits for zone resolution: the zone count kept per
// alert, the new zones fetched in one pass, the failures in a row that stop a
// pass, and the cache lifetimes. These constants are new.
const int nwsAlertMaxZonesPerAlert = 100;
const int nwsZoneMaxFetchPerCall = 40;
const int nwsZoneMaxFailuresPerCall = 3;
const Duration nwsZoneCacheTtl = Duration(hours: 12);
const Duration nwsZoneRetryAfterFailure = Duration(minutes: 5);

// FB Changed (20261228): turns a plain 'type/zoneId' zone key into the same
// key with a lower case type. Only a known official zone type and a plain zone
// id of letters and digits are accepted; any other text gives null. This helper
// is new.
String? nwsZoneKey(String value) {
  final parts = value.trim().split('/');
  if (parts.length != 2) {
    return null;
  }
  final type = parts[0].toLowerCase();
  final zoneId = parts[1];
  if (!nwsZoneTypes.contains(type)) {
    return null;
  }
  if (!RegExp(r'^[A-Za-z0-9]{1,16}$').hasMatch(zoneId)) {
    return null;
  }
  return '$type/$zoneId';
}

// FB Changed (20261228): turns an affected zone link of an NWS alert into a
// plain zone key. Only an https link on api.weather.gov with the zones path
// is accepted, so no other host is ever queried. This helper is new.
String? nwsZoneKeyFromUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null || uri.scheme != 'https' || uri.host != 'api.weather.gov') {
    return null;
  }
  final segments = uri.pathSegments
      .where((segment) => segment.isNotEmpty)
      .toList(growable: false);
  if (segments.length != 3 || segments[0] != 'zones') {
    return null;
  }
  return nwsZoneKey('${segments[1]}/${segments[2]}');
}

// FB Changed (20261228): the official api.weather.gov address of one zone, or
// null when the key is not a valid zone key. The check keeps a bad key from
// building any other address. This helper is new.
Uri? nwsZoneUri(String zone) {
  final key = nwsZoneKey(zone);
  if (key == null) {
    return null;
  }
  return Uri.parse('https://api.weather.gov/zones/$key');
}

// FB Changed (20261228): resolves the affected zones of a zone based NWS alert
// to area shapes for the local radar tap. It uses the official
// api.weather.gov zone endpoint, keeps each zone shape in memory for a while
// because zone lines rarely change, keeps a failed zone out for a short hold,
// stops a pass after a few failures in a row, and pauses the caller on a rate
// limit. The old code had no zone resolver; this class is new.
class NwsZonesClient {
  NwsZonesClient({http.Client? client, DateTime Function()? now})
    : _client = client ?? http.Client(),
      _now = now ?? DateTime.now;

  final http.Client _client;
  final DateTime Function() _now;
  final Map<String, _NwsZoneCacheEntry> _cache =
      <String, _NwsZoneCacheEntry>{};
  final Map<String, DateTime> _failedAt = <String, DateTime>{};
  // FB Changed (20261228): the zone requests in flight, shared by all radar
  // locations, so one zone is never asked twice at the same time. This map is
  // new.
  final Map<String, Future<List<WeatherAlertArea>>> _inFlight =
      <String, Future<List<WeatherAlertArea>>>{};

  Future<Map<String, List<WeatherAlertArea>>> resolveZones(
    Iterable<String> zones, {
    int maxNewZones = nwsZoneMaxFetchPerCall,
  }) async {
    final result = <String, List<WeatherAlertArea>>{};
    final keys = <String>[];
    for (final zone in zones) {
      final key = nwsZoneKey(zone);
      if (key != null && !keys.contains(key)) {
        keys.add(key);
      }
    }
    final now = _now().toUtc();
    // FB Changed (20261228): old cache entries and old failure holds are
    // dropped on each pass, so the two maps stay small for the life of the
    // process. This cleanup is new.
    _cache.removeWhere(
      (key, entry) => now.difference(entry.at) >= nwsZoneCacheTtl,
    );
    _failedAt.removeWhere(
      (key, at) => now.difference(at) >= nwsZoneRetryAfterFailure,
    );
    var fetched = 0;
    var failures = 0;
    for (final key in keys) {
      final cached = _cache[key];
      if (cached != null) {
        result[key] = cached.areas;
        continue;
      }
      if (_failedAt.containsKey(key)) {
        continue;
      }
      // FB Changed (20261228): a zone already loading for another radar
      // location is shared, so two tiles never fetch the same zone twice.
      final shared = _inFlight[key];
      if (shared == null) {
        if (fetched >= maxNewZones) {
          // FB Changed (20261228): the warning now starts with the tile name.
          // The old line is kept, commented, for history.
          // AppLog.instance.warn('NWS zone lookup reached its fetch limit');
          AppLog.instance.warn(
            'Alerts tile: NWS zone lookup reached its fetch limit',
          );
          // FB Changed (20261228): a full budget skips a new zone instead of
          // ending the pass, so a cached zone later in the list still joins
          // the result. The old break line is kept, commented, for history.
          // break;
          continue;
        }
        fetched++;
      }
      try {
        // FB Changed (20261228): the fetch is shared through _zoneFetch, so a
        // second caller waits on the same request. The old direct fetch line
        // is kept, commented, for history.
        // final areas = await _fetchZone(key);
        // FB Changed (20261228): the good fetch now clears the failed hold
        // only inside _zoneFetch, so the duplicate remove line here was cut.
        // It was new in this change.
        // _failedAt.remove(key);
        final areas = await _zoneFetch(key, now);
        result[key] = areas;
        failures = 0;
      } on RateLimited {
        rethrow;
      } catch (error) {
        _failedAt[key] = now;
        failures++;
        // FB Changed (20261228): the warning now starts with the tile name.
        // The old line is kept, commented, for history.
        // AppLog.instance.warn('NWS zone $key failed ($error)');
        AppLog.instance.warn('Alerts tile: NWS zone $key failed ($error)');
        if (failures >= nwsZoneMaxFailuresPerCall) {
          // FB Changed (20261228): the warning now starts with the tile name.
          // The old line is kept, commented, for history.
          // AppLog.instance.warn('NWS zone lookup stopped after failures');
          AppLog.instance.warn(
            'Alerts tile: NWS zone lookup stopped after failures',
          );
          break;
        }
      }
    }
    return result;
  }

  // FB Changed (20261228): starts or reuses one official zone request. A
  // second caller for the same zone waits on the same future. A good answer is
  // cached and a good zone leaves the failed hold; the future is dropped from
  // the map when it ends. This helper is new.
  Future<List<WeatherAlertArea>> _zoneFetch(String key, DateTime now) {
    final running = _inFlight[key];
    if (running != null) {
      return running;
    }
    final future = _fetchZone(key)
        .then((areas) {
          _cache[key] = _NwsZoneCacheEntry(areas: areas, at: now);
          _failedAt.remove(key);
          return areas;
        })
        .whenComplete(() {
          _inFlight.remove(key);
        });
    _inFlight[key] = future;
    return future;
  }

  Future<List<WeatherAlertArea>> _fetchZone(String key) async {
    final uri = nwsZoneUri(key);
    if (uri == null) {
      throw AlertsException('Bad zone key $key');
    }
    // FB Changed (20261228): the get, the rate limit, the status check and
    // the JSON decode now use the shared nwsGetJsonObject helper, so the zone
    // client and the box area client keep one copy of those steps. The old
    // inline lines were new in this change and are replaced.
    final decoded = await nwsGetJsonObject(
      _client,
      uri: uri,
      source: 'NWS zone',
      timeout: const Duration(seconds: 15),
    );
    final areas = AlertsClient._parseAreas(decoded['geometry']);
    if (areas.isEmpty) {
      throw const AlertsException('NWS zone has no area shape');
    }
    return areas;
  }

  void close() {
    try {
      _client.close();
    } catch (error) {
      // FB Changed (20261228): the warning now starts with the tile name. The
      // old line is kept, commented, for history.
      // AppLog.instance.warn('Zones client close failed: $error');
      AppLog.instance.warn('Alerts tile: zones client close failed: $error');
    }
  }
}

// FB Changed (20261228): one cached zone shape and the time it was read. This
// class is new.
class _NwsZoneCacheEntry {
  const _NwsZoneCacheEntry({required this.areas, required this.at});

  final List<WeatherAlertArea> areas;
  final DateTime at;
}

class AlertsException implements Exception {
  const AlertsException(this.message);

  final String message;

  @override
  String toString() => message;
}
