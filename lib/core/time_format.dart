// Tempest Console
// FB Changed (20261212): created this file. It formats times and ages without
// a locale package, so every tile shows the same short form.
// FB Changed (20261213): added the owner's 12/24 hour choice, four date styles
// and a readable day length. The old clock() default still gives 24-hour time.

String twoDigits(int value) => value.toString().padLeft(2, '0');

/// The four date styles the owner can pick. The key is stored in profile.json.
const Map<String, String> dateStyleLabels = <String, String>{
  'weekday': 'Weekday (Mon 13 Dec)',
  'iso': 'ISO (2026-12-13)',
  'monthDay': 'Month day (Dec 13, 2026)',
  'dayMonth': 'Day month (13 Dec 2026)',
};

/// 2026-12-12T18:40:00Z, the form GIBS expects.
String isoSeconds(DateTime time) {
  final utc = time.toUtc();
  return '${utc.year.toString().padLeft(4, '0')}-'
      '${twoDigits(utc.month)}-${twoDigits(utc.day)}T'
      '${twoDigits(utc.hour)}:${twoDigits(utc.minute)}:'
      '${twoDigits(utc.second)}Z';
}

String clock(DateTime time, {bool seconds = false, bool hour12 = false}) {
  final local = time.toLocal();
  var hour = local.hour;
  var suffix = '';
  if (hour12) {
    suffix = hour < 12 ? ' AM' : ' PM';
    hour = hour % 12;
    if (hour == 0) {
      hour = 12;
    }
  }
  // 12-hour time reads better without a leading zero: 1:05 PM.
  final base = hour12
      ? '$hour:${twoDigits(local.minute)}'
      : '${twoDigits(hour)}:${twoDigits(local.minute)}';
  return seconds ? '$base:${twoDigits(local.second)}$suffix' : '$base$suffix';
}

String dayShort(DateTime time) {
  const names = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final local = time.toLocal();
  return '${names[local.weekday - 1]} ${local.day} ${months[local.month - 1]}';
}

/// FB Changed (20261213): compact date for the moon tile. It keeps the day
/// and month but leaves out the year, so the next phase fits a small tile.
String dayMonth(DateTime time) {
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final local = time.toLocal();
  return '${local.day} ${months[local.month - 1]}';
}

/// The owner can pick one of [dateStyleLabels]. An unknown style falls back to
/// the short weekday form, so a damaged profile never breaks a tile.
String dateLabel(DateTime time, String style) {
  final local = time.toLocal();
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final month = months[local.month - 1];
  switch (style) {
    case 'iso':
      return '${local.year.toString().padLeft(4, '0')}-'
          '${twoDigits(local.month)}-${twoDigits(local.day)}';
    case 'monthDay':
      return '$month ${local.day}, ${local.year}';
    case 'dayMonth':
      return '${local.day} $month ${local.year}';
    case 'weekday':
    default:
      return dayShort(local);
  }
}

/// 8h 12m from two times. Used by the sun tile.
String durationLabel(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60);
  return minutes == 0 ? '${hours}h' : '${hours}h ${minutes}m';
}

String age(DateTime? time) {
  if (time == null) {
    return 'no data';
  }
  final diff = DateTime.now().toUtc().difference(time.toUtc());
  if (diff.inSeconds < 60) {
    return '${diff.inSeconds}s ago';
  }
  if (diff.inMinutes < 60) {
    return '${diff.inMinutes}m ago';
  }
  if (diff.inHours < 24) {
    return '${diff.inHours}h ago';
  }
  return '${diff.inDays}d ago';
}

String temperature(double value, String unit) =>
    '${value.toStringAsFixed(1)}°${unit == 'c' ? 'C' : 'F'}';
