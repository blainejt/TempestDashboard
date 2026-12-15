// Tempest Dashboard
// FB Changed (20261215): created this file. It holds the app name and the app
// version in one place. The window caption and the top bar show them, and a
// later update check compares appVersion with the newest version it finds.
// Keep appVersion and appBuild equal to the version in pubspec.yaml; a test
// checks that they match.

import 'dart:math' as math;

// FB Changed (20261215): the app is called Tempest Dashboard now. The old name
// is kept, commented, for history.
// const String appName = 'Tempest Console';
const String appName = 'Tempest Dashboard';

// FB Changed (20261215): the first version number of the app.
const String appVersion = '1.0.0';

/// FB Changed (20261215): the build number, the part after "+" in pubspec.yaml.
const String appBuild = '1';

/// FB Changed (20261215): the version in short form, for example "v1.0.0".
const String appVersionLabel = 'v$appVersion';

/// FB Changed (20261215): the window caption text: the app name and version.
const String appCaption = '$appName $appVersionLabel';

/// FB Changed (20261215): reads the whole number parts of a version string.
/// A leading "v" and a "+build" part are allowed. Returns null for a bad
/// value, so a wrong answer from a server never looks like a newer version.
List<int>? _versionParts(String value) {
  final clean = value.trim().replaceFirst(RegExp('^[vV]'), '').split('+').first;
  final parts = clean.split('.');
  if (parts.isEmpty || parts.length > 4) {
    return null;
  }
  final result = <int>[];
  for (final part in parts) {
    final number = int.tryParse(part.trim());
    if (number == null || number < 0) {
      return null;
    }
    result.add(number);
  }
  return result;
}

/// FB Changed (20261215): true when [other] is a newer version than [current].
/// A missing part counts as zero, so 1.0 and 1.0.0 are the same version. A
/// bad value counts as not newer. An update check uses this to know when to
/// get an update.
bool isNewerVersion(String other, {String current = appVersion}) {
  final next = _versionParts(other);
  final mine = _versionParts(current);
  if (next == null || mine == null) {
    return false;
  }
  final length = math.max(next.length, mine.length);
  for (var i = 0; i < length; i++) {
    final a = i < next.length ? next[i] : 0;
    final b = i < mine.length ? mine[i] : 0;
    if (a != b) {
      return a > b;
    }
  }
  return false;
}
