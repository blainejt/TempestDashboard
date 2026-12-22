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

// FB Changed (20261221): the owner asked for smaller sizes too. The list now
// runs from Tiny (8 px) to Extra large (24 px). The old label and size maps
// are kept, commented, for history.
/*
// FB Changed (20261221): the title clock and date size choices. The key is
// stored in profile.json. The date and the time sit on one row and share one
// size. The default is 16 px.
const Map<String, String> titleClockSizeLabels = <String, String>{
  'normal': 'Normal (16 px)',
  'large': 'Large (20 px)',
  'extraLarge': 'Extra large (24 px)',
};

// FB Changed (20261221): the font size in pixels for each title clock size
// key.
const Map<String, double> _titleClockSizes = <String, double>{
  'normal': 16,
  'large': 20,
  'extraLarge': 24,
};
*/
// FB Changed (20261221): the title clock and date size choices, smallest
// first. The key is stored in profile.json. The date and the time sit on one
// row and share one size. The default is still 16 px.
const Map<String, String> titleClockSizeLabels = <String, String>{
  'tiny': 'Tiny (8 px)',
  'small': 'Small (10 px)',
  'compact': 'Compact (12 px)',
  'medium': 'Medium (14 px)',
  'normal': 'Normal (16 px)',
  'large': 'Large (20 px)',
  'extraLarge': 'Extra large (24 px)',
};

// FB Changed (20261221): the font size in pixels for each title clock size
// key, including the new smaller sizes.
const Map<String, double> _titleClockSizes = <String, double>{
  'tiny': 8,
  'small': 10,
  'compact': 12,
  'medium': 14,
  'normal': 16,
  'large': 20,
  'extraLarge': 24,
};

/// FB Changed (20261221): the title clock and date font size in pixels. An
/// unknown key gives 16 px, so a damaged profile never breaks the top bar.
double titleClockFontSize(String style) => _titleClockSizes[style] ?? 16;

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

/// FB Changed (20261221): the countdown to the next visible ISS pass. Over
/// 24 hours it shows days, hours and minutes. Under 24 hours it shows hours,
/// minutes and seconds. A zero or past time gives "0h 0m 0s". Seconds round
/// up, so the timer never reads zero before the pass starts.
String issCountdownLabel(Duration remaining) {
  final milliseconds = remaining.inMilliseconds;
  var seconds = milliseconds <= 0 ? 0 : (milliseconds / 1000).ceil();
  // FB Changed (20261221): exactly 24 hours is not over 24 hours, so it keeps
  // the hours, minutes and seconds form.
  if (seconds > 86400) {
    final days = seconds ~/ 86400;
    final hours = (seconds % 86400) ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    return '${days}d ${hours}h ${minutes}m';
  }
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final secs = seconds % 60;
  return '${hours}h ${minutes}m ${secs}s';
}

/// FB Changed (20261221): the time since the visible ISS pass started. The
/// tile counts up with this while the station can be seen. Hours appear only
/// when needed. A negative time gives "0s".
String issSinceLabel(Duration elapsed) {
  var seconds = elapsed.inSeconds;
  if (seconds < 0) {
    seconds = 0;
  }
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final secs = seconds % 60;
  if (hours > 0) {
    return '${hours}h ${minutes}m ${secs}s';
  }
  if (minutes > 0) {
    return '${minutes}m ${secs}s';
  }
  return '${secs}s';
}
