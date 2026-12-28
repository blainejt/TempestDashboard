// Tempest Dashboard
// FB Changed (20261228): created this helper. It holds the next patch version
// helpers for the tests, so the update tests do not need fixed version numbers
// and a release bump does not need test edits.

import 'package:tempest_dashboard/core/app_info.dart';

/// FB Changed (20261228): returns the next patch version after [version], for
/// example "0.8.3" for "0.8.2". A value that is not three whole numbers is
/// returned unchanged, so the version guard test can show the bad value.
String nextPatchVersion([String version = appVersion]) {
  final parts = version.split('.');
  if (parts.length != 3) {
    return version;
  }
  final numbers = <int>[];
  for (final part in parts) {
    // FB Changed (20261228): accept only digits in each part, so a sign or a
    // space does not pass as a whole number. The old line is kept, commented,
    // for history.
    // final number = int.tryParse(part);
    if (!RegExp(r'^\d+$').hasMatch(part)) {
      return version;
    }
    final number = int.tryParse(part);
    if (number == null || number < 0) {
      return version;
    }
    numbers.add(number);
  }
  return '${numbers[0]}.${numbers[1]}.${numbers[2] + 1}';
}

/// FB Changed (20261228): returns the version text with its release stage, for
/// example "v0.8.3 Beta". A version from 1.0.0 up has no stage.
// FB Changed (20261228): one stage formatter now feeds the label and the
// title, so the rule lives in one place. The old lines are kept, commented,
// for history.
// String versionStageLabel(String version) {
//   final stage = versionStage(version);
//   return stage.isEmpty ? 'v$version' : 'v$version $stage';
// }
String versionStageLabel(String version) {
  return 'v${_versionText(version)}';
}

// FB Changed (20261228): adds the release stage to a version when there is one.
String _versionText(String version) {
  final stage = versionStage(version);
  return stage.isEmpty ? version : '$version $stage';
}

// FB Changed (20261228): callers use versionStageLabel with the next version
// directly, so this extra wrapper is kept, commented, for history.
/*
/// FB Changed (20261228): returns the label for the next patch version, for
/// example "v0.8.3 Beta".
String nextVersionLabel([String version = appVersion]) {
  return versionStageLabel(nextPatchVersion(version));
}
*/

/// FB Changed (20261228): returns the release title for the next patch
/// version, for example "Tempest Dashboard 0.8.3 Beta".
String nextVersionTitle([String version = appVersion]) {
  final next = nextPatchVersion(version);
  // FB Changed (20261228): build the title from the shared stage formatter,
  // without string slicing. The old lines are kept, commented, for history.
  // final stage = versionStage(next);
  // final title = 'Tempest Dashboard $next';
  // return stage.isEmpty ? title : '$title $stage';
  // final label = versionStageLabel(next);
  // return 'Tempest Dashboard ${label.substring(1)}';
  return 'Tempest Dashboard ${_versionText(next)}';
}
