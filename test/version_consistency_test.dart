// Tempest Dashboard - version consistency checks.
// FB Changed (20261226): added this test to check that every release version
// source and the hard-coded version expectations in the tests agree with
// lib/core/app_info.dart.
// FB Changed (20261228): the update tests now use appVersion, appVersionWithStage
// and the shared next patch helper, so this guard checks the version files,
// the fixed values in app_info_test and the test use of the helpers.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/app_info.dart';
import 'package:tempest_dashboard/core/changelog.dart';
// FB Changed (20261228): import the shared next patch helper, so this guard
// and the update tests use one rule for the next version.
import 'version_test_support.dart';

String _read(String path) => File(path).readAsStringSync();

// FB Changed (20261228): use the shared label helper, so the version label
// rule lives in one place. The old function is kept, commented, for history.
// String _labelFor(String version) {
//   final stage = versionStage(version);
//   return stage.isEmpty ? 'v$version' : 'v$version $stage';
// }
// FB Changed (20261228): call versionStageLabel directly at each use, so this
// one-line alias is kept, commented, for history.
// String _labelFor(String version) => versionStageLabel(version);

// FB Changed (20261228): the next patch rule lives in the shared test helper
// now, so this local copy is kept, commented, for history.
/*
String _nextPatch(String version) {
  final parts = version.split('.').map(int.parse).toList();
  return '${parts[0]}.${parts[1]}.${parts[2] + 1}';
}
*/

RegExpMatch _singleMatch(String text, RegExp pattern, String what) {
  final matches = pattern.allMatches(text).toList();
  expect(matches, hasLength(1), reason: '$what: expected one active value');
  return matches.single;
}

String _singleValue(String text, RegExp pattern, String what) {
  return _singleMatch(text, pattern, what).group(1)!;
}

void _expectEveryMatch(
  String text,
  RegExp pattern,
  String expected,
  String what,
) {
  final matches = pattern.allMatches(text).toList();
  expect(matches, isNotEmpty, reason: '$what: no active values found');
  for (final match in matches) {
    expect(
      match.group(1),
      expected,
      reason: '$what: "${match.group(0)}" is out of date',
    );
  }
}

// FB Changed (20261228): the update tests no longer hold fixed next version
// values, so this helper has no active caller. It is kept, commented, for
// history.
/*
void _expectFixtureHasNext(
  String text,
  RegExp pattern,
  String current,
  String next,
  String what,
) {
  final versions = pattern
      .allMatches(text)
      .map((match) => match.group(1)!)
      .toList();
  expect(versions, isNotEmpty, reason: '$what: no active values found');
  expect(
    versions,
    contains(next),
    reason: '$what: missing the next version $next',
  );
  expect(
    versions,
    isNot(contains(current)),
    reason: '$what: a stale fixture still equals the current version $current',
  );
}
*/

String _stripHtmlComments(String text) {
  return text.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
}

List<String> _activeReadmeLines() {
  final text = _stripHtmlComments(_read('README.md'));
  return text
      .split('\n')
      .where((line) => !line.trimLeft().startsWith('#'))
      .toList();
}

// FB Changed (20261228): one active-code reader now skips line comments, block
// comments and their nested forms, while keeping string literals, so every
// guard rule checks the same active test code. The old line-prefix filter is
// kept, commented, for history.
List<String> _activeDartLinesFromText(String text) {
  final buffer = StringBuffer();
  var index = 0;
  var blockDepth = 0;
  String? quote;
  var triple = false;
  var raw = false;
  while (index < text.length) {
    final ch = text[index];
    final next = index + 1 < text.length ? text[index + 1] : '';
    if (blockDepth > 0) {
      if (ch == '/' && next == '*') {
        blockDepth += 1;
        index += 2;
      } else if (ch == '*' && next == '/') {
        blockDepth -= 1;
        index += 2;
      } else {
        if (ch == '\n') {
          buffer.write(ch);
        }
        index += 1;
      }
      continue;
    }
    if (quote != null) {
      buffer.write(ch);
      if (!triple && ch == '\n') {
        quote = null;
        raw = false;
        index += 1;
        continue;
      }
      if (!raw && ch == '\\' && index + 1 < text.length) {
        buffer.write(next);
        index += 2;
        continue;
      }
      if (triple) {
        if (ch == quote &&
            next == quote &&
            index + 2 < text.length &&
            text[index + 2] == quote) {
          buffer.write(next);
          buffer.write(text[index + 2]);
          quote = null;
          triple = false;
          raw = false;
          index += 3;
          continue;
        }
      } else if (ch == quote) {
        quote = null;
        raw = false;
      }
      index += 1;
      continue;
    }
    if (ch == '/' && next == '/') {
      while (index < text.length && text[index] != '\n') {
        index += 1;
      }
      continue;
    }
    if (ch == '/' && next == '*') {
      blockDepth = 1;
      index += 2;
      continue;
    }
    if (ch == 'r' && (next == "'" || next == '"')) {
      final before = index > 0 ? text[index - 1] : '';
      if (!RegExp(r'[A-Za-z0-9_$]').hasMatch(before)) {
        quote = next;
        raw = true;
        triple = index + 3 < text.length &&
            text[index + 2] == next &&
            text[index + 3] == next;
        buffer.write(ch);
        buffer.write(next);
        if (triple) {
          buffer.write(next);
          buffer.write(next);
          index += 4;
        } else {
          index += 2;
        }
        continue;
      }
    }
    if (ch == "'" || ch == '"') {
      quote = ch;
      raw = false;
      triple = index + 2 < text.length &&
          text[index + 1] == ch &&
          text[index + 2] == ch;
      buffer.write(ch);
      if (triple) {
        buffer.write(ch);
        buffer.write(ch);
        index += 3;
      } else {
        index += 1;
      }
      continue;
    }
    buffer.write(ch);
    index += 1;
  }
  return buffer
      .toString()
      .split('\n')
      .where((line) => line.trim().isNotEmpty)
      .toList();
}

List<String> _activeDartFileLines(String path) {
  // FB Changed (20261228): use the shared active-code reader, so block comments
  // are skipped and multiline string lines are kept. The old lines are kept,
  // commented, for history.
  // return _read(path)
  //     .split('\n')
  //     .where((line) => !line.trimLeft().startsWith('//'))
  //     .toList();
  return _activeDartLinesFromText(_read(path));
}

// FB Changed (20261228): the update tests use the shared helper now, so this
// fixed-value line reader has no active caller. It is kept, commented, for
// history.
/*
List<String> _allActiveTestLines() {
  final files = Directory('test')
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final lines = <String>[];
  for (final file in files) {
    for (final line in file.readAsLinesSync()) {
      if (!line.trimLeft().startsWith('//')) {
        lines.add(line);
      }
    }
  }
  return lines;
}
*/

void main() {
  final current = appVersion;
  // FB Changed (20261228): get the next patch version from the shared test
  // helper. The old line is kept, commented, for history.
  // final next = _nextPatch(current);
  final next = nextPatchVersion(current);
  // FB Changed (20261228): call the shared label helper directly. The old
  // alias calls are kept, commented, for history.
  // final currentLabel = _labelFor(current);
  // final nextLabel = _labelFor(next);
  final currentLabel = versionStageLabel(current);
  final nextLabel = versionStageLabel(next);

  test('app info constants and stage rule are consistent', () {
    expect(appVersionWithStage, currentLabel);
    expect(appVersionTooltip, 'Tempest Dashboard $currentLabel');
    expect(appBuild, matches(RegExp(r'^\d+$')));
    expect(
      DateTime.tryParse(appReleaseDate)?.toIso8601String().substring(0, 10),
      appReleaseDate,
    );
    expect(appReleases.first.version, current);
    expect(appReleases.first.date, appReleaseDate);
  });

  // FB Changed (20261228): added this test. It checks the shared next patch
  // helper that the update tests use.
  test('next patch helper adds one to the patch number', () {
    expect(nextPatchVersion('0.8.2'), '0.8.3');
    expect(nextPatchVersion('0.0.9'), '0.0.10');
    expect(nextPatchVersion('1.2.3'), '1.2.4');
    expect(nextPatchVersion('bad'), 'bad');
    expect(nextPatchVersion('1.2'), '1.2');
    // FB Changed (20261228): a sign or a space is not a whole number part, and
    // the shared label helper must agree with the guard label.
    expect(nextPatchVersion('0.8.+1'), '0.8.+1');
    expect(nextPatchVersion('0.8. 1'), '0.8. 1');
    // FB Changed (20261228): call the shared stage label helper directly now,
    // and check the release title helper too. The old line is kept, commented,
    // for history.
    // expect(nextVersionLabel(), nextLabel);
    expect(versionStageLabel(next), nextLabel);
    expect(nextVersionTitle(), 'Tempest Dashboard ${nextLabel.substring(1)}');
    // FB Changed (20261228): check the shared stage formatter for Alpha, Beta
    // and the version 1.0.0 rule in labels and titles.
    expect(versionStageLabel('0.4.9'), 'v0.4.9 Alpha');
    expect(versionStageLabel('1.0.0'), 'v1.0.0');
    expect(nextVersionTitle('0.4.9'), 'Tempest Dashboard 0.4.10 Alpha');
    expect(nextVersionTitle('1.0.0'), 'Tempest Dashboard 1.0.1');
  });

  // FB Changed (20261228): added this test. It checks that the shared active
  // code reader skips line and block comments, including nested ones, and keeps
  // string literals, so the fixed-value guard checks the right lines.
  test('active code reader skips comments and keeps strings', () {
    final text = [
      '// line comment 0.8.2',
      '/* block comment 0.8.3',
      '   nested /* still comment */ 0.8.2 */',
      "const safe = ['10.8.2', '0.8.20', '0.8.2.1']; // inline 0.8.3",
      "const tag = 'v0.8.3-beta';",
      "const url = 'https://example.test/v0.8.2/logo.png';",
      "const multi = '''",
      '// inside a string 0.8.2',
      "''';",
      r"const raw = r'for item in $APP_DIR/* glob */; do';",
    ].join('\n');
    final active = _activeDartLinesFromText(text).join('\n');
    expect(active, isNot(contains('line comment')));
    expect(active, isNot(contains('block comment')));
    expect(active, isNot(contains('nested')));
    expect(active, isNot(contains('inline')));
    expect(active, contains("const safe = ['10.8.2', '0.8.20', '0.8.2.1'];"));
    expect(active, contains("const tag = 'v0.8.3-beta';"));
    expect(
      active,
      contains("const url = 'https://example.test/v0.8.2/logo.png';"),
    );
    expect(active, contains('// inside a string 0.8.2'));
    expect(active, contains('/* glob */'));
  });

  test('pubspec, app_info.dart, Runner.rc and changelog agree', () {
    final pubspec = _read('pubspec.yaml');
    final pubspecMatch = _singleMatch(
      pubspec,
      RegExp(r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$', multiLine: true),
      'pubspec.yaml version',
    );
    expect(pubspecMatch.group(1), current);
    expect(pubspecMatch.group(2), appBuild);

    final info = _read('lib/core/app_info.dart');
    expect(
      _singleValue(
        info,
        RegExp(r"^const String appVersion = '([^']+)';", multiLine: true),
        'app_info.dart appVersion',
      ),
      current,
    );
    expect(
      _singleValue(
        info,
        RegExp(r"^const String appReleaseDate = '([^']+)';", multiLine: true),
        'app_info.dart appReleaseDate',
      ),
      appReleaseDate,
    );
    expect(
      _singleValue(
        info,
        RegExp(r"^const String appBuild = '([^']+)';", multiLine: true),
        'app_info.dart appBuild',
      ),
      appBuild,
    );

    final runner = _read('windows/runner/Runner.rc');
    final number = _singleMatch(
      runner,
      RegExp(
        r'^#define VERSION_AS_NUMBER (\d+),(\d+),(\d+),(\d+)\s*$',
        multiLine: true,
      ),
      'Runner.rc VERSION_AS_NUMBER',
    );
    final parts = current.split('.');
    expect(
      [number.group(1), number.group(2), number.group(3), number.group(4)],
      [parts[0], parts[1], parts[2], '0'],
    );
    expect(
      _singleValue(
        runner,
        RegExp(r'^#define VERSION_AS_STRING "([^"]+)"\s*$', multiLine: true),
        'Runner.rc VERSION_AS_STRING',
      ),
      current,
    );

    final changelogLines = _activeDartFileLines('lib/core/changelog.dart');
    final listStart =
        changelogLines.indexWhere((line) => line.contains('appReleases'));
    expect(
      listStart,
      isNonNegative,
      reason: 'changelog.dart has no active appReleases list',
    );
    final firstIndex = changelogLines.indexWhere(
      (line) => line.contains('AppRelease('),
      listStart,
    );
    expect(
      firstIndex,
      isNonNegative,
      reason: 'changelog.dart has no active AppRelease entry',
    );
    // FB Changed (20261227): read the whole first AppRelease entry until the
    // next active entry or the end of the list, instead of a fixed 12-line
    // window, so longer release notes do not break this check. The old fixed
    // window line is kept, commented, for history.
    // final firstEntry = changelogLines.skip(firstIndex).take(12).join('\n');
    var firstEntryEnd = changelogLines.indexWhere(
      (line) =>
          RegExp(r'^\s*(?:const\s+)?AppRelease\s*\(').hasMatch(line) ||
          line.trim() == '];',
      firstIndex + 1,
    );
    if (firstEntryEnd < 0) {
      firstEntryEnd = changelogLines.length;
    }
    final firstEntry = changelogLines
        .sublist(firstIndex, firstEntryEnd)
        .join('\n');
    expect(
      _singleValue(
        firstEntry,
        RegExp(r"^\s*version:\s*'([^']+)'", multiLine: true),
        'changelog first version',
      ),
      current,
    );
    expect(
      _singleValue(
        firstEntry,
        RegExp(r"^\s*date:\s*'([^']+)'", multiLine: true),
        'changelog first date',
      ),
      appReleaseDate,
    );
  });

  test('docs seed version and label agree', () {
    final release = _read('docs/_data/release.yml');
    expect(
      _singleValue(
        release,
        RegExp(r'^version:\s*"([^"]+)"\s*$', multiLine: true),
        'docs release seed version',
      ),
      current,
    );
    expect(
      _singleValue(
        release,
        RegExp(r'^version_label:\s*"([^"]+)"\s*$', multiLine: true),
        'docs release seed version_label',
      ),
      appVersionWithStage,
    );
  });

  test('README current version, files, titles and tags agree', () {
    final readme = _activeReadmeLines().join('\n');
    final currentMatch = _singleMatch(
      readme,
      RegExp(
        r'The current version is \*\*(\d+\.\d+\.\d+)\*\*\. '
        r'The top bar shows it as `([^`]+)`\.',
      ),
      'README current version line',
    );
    expect(currentMatch.group(1), current);
    expect(currentMatch.group(2), appVersionWithStage);

    _expectEveryMatch(
      readme,
      RegExp(r'tempest-dashboard-(\d+\.\d+\.\d+)-'),
      current,
      'README release file names',
    );

    final titleMatches = RegExp(
      r'\*\*Tempest Dashboard (\d+\.\d+\.\d+)(?: (Alpha|Beta))?\*\*',
    ).allMatches(readme).toList();
    expect(
      titleMatches,
      isNotEmpty,
      reason: 'README release title examples: none found',
    );
    final expectedTitle = '$current ${versionStage(current)}'.trim();
    for (final match in titleMatches) {
      final stage = match.group(2) ?? '';
      final title = stage.isEmpty
          ? match.group(1)!
          : '${match.group(1)} $stage';
      expect(
        title,
        expectedTitle,
        reason: 'README release title "${match.group(0)}" is out of date',
      );
    }

    _expectEveryMatch(
      readme,
      RegExp(r'git (?:tag|push)[^\n]*?\bv(\d+\.\d+\.\d+)\b'),
      current,
      'README git tag and push examples',
    );
    _expectEveryMatch(
      readme,
      RegExp(r'new tag name, for example `?v(\d+\.\d+\.\d+)'),
      current,
      'README new tag example',
    );
    _expectEveryMatch(
      readme,
      RegExp(r'release tag, for example `?v(\d+\.\d+\.\d+)'),
      current,
      'README release tag example',
    );
    _expectEveryMatch(
      readme,
      RegExp(r'finish-release\.yml[^\n]*?-f tag=v(\d+\.\d+\.\d+)'),
      current,
      'README recovery workflow example',
    );
  });

  test('current version test expectations agree', () {
    final appInfoTest = _read('test/app_info_test.dart');
    _expectEveryMatch(
      appInfoTest,
      RegExp(r"^\s*expect\(appVersion,\s*'([^']+)'\);", multiLine: true),
      current,
      'app_info_test appVersion',
    );
    _expectEveryMatch(
      appInfoTest,
      RegExp(
        r"^\s*expect\(appVersionWithStage,\s*'([^']+)'\);",
        multiLine: true,
      ),
      appVersionWithStage,
      'app_info_test appVersionWithStage',
    );
    _expectEveryMatch(
      appInfoTest,
      RegExp(
        r"^\s*expect\(appVersionTooltip,\s*'([^']+)'\);",
        multiLine: true,
      ),
      appVersionTooltip,
      'app_info_test appVersionTooltip',
    );
    _expectEveryMatch(
      appInfoTest,
      RegExp(
        r"^\s*expect\(find\.text\('(v\d+\.\d+\.\d+(?: (?:Alpha|Beta))?)'\), "
        r'findsOneWidget\);',
        multiLine: true,
      ),
      appVersionWithStage,
      'app_info_test top bar label',
    );

    final newer = RegExp(
      r"^\s*expect\(isNewerVersion\('(\d+\.\d+\.\d+)'\), (isTrue|isFalse)\);",
      multiLine: true,
    ).allMatches(appInfoTest).toList();
    expect(
      newer.any((m) => m.group(1) == current && m.group(2) == 'isFalse'),
      isTrue,
      reason: 'app_info_test must expect the current version is not newer',
    );
    expect(
      newer.any((m) => m.group(1) == next && m.group(2) == 'isTrue'),
      isTrue,
      reason: 'app_info_test must expect the next patch version is newer',
    );
    expect(
      newer.any((m) => m.group(1) == current && m.group(2) == 'isTrue'),
      isFalse,
      reason: 'app_info_test must not expect the current version is newer',
    );
    expect(
      newer.any((m) => m.group(1) == next && m.group(2) == 'isFalse'),
      isFalse,
      reason:
          'app_info_test must not expect the next patch version is not newer',
    );

    // FB Changed (20261228): report_test and update_ui_test now use
    // appVersionWithStage instead of fixed labels, so these checks look for the
    // dynamic value. The old fixed-label checks are kept, commented, for
    // history.
    /*
    _expectEveryMatch(
      _read('test/report_test.dart'),
      RegExp(
        r"^\s*expect\(piFacts\.appLine, contains\('"
        r"(v\d+\.\d+\.\d+(?: (?:Alpha|Beta))?)'\)\);",
        multiLine: true,
      ),
      appVersionWithStage,
      'report_test app line',
    );
    _expectEveryMatch(
      _read('test/update_ui_test.dart'),
      RegExp(
        r"^\s*expect\(find\.text\('You have "
        r"(v\d+\.\d+\.\d+(?: (?:Alpha|Beta))?)\.'\), findsOneWidget\);",
        multiLine: true,
      ),
      appVersionWithStage,
      'update_ui_test current version banner',
    );
    */

    expect(
      _activeDartFileLines('test/report_test.dart').join('\n'),
      // FB Changed (20261228): check the dynamic value use instead of an exact
      // source line, so formatting changes do not break the guard. The old
      // line is kept, commented, for history.
      // contains('expect(piFacts.appLine, contains(appVersionWithStage));'),
      contains('appVersionWithStage'),
      reason: 'report_test app line must use appVersionWithStage',
    );
    expect(
      _activeDartFileLines('test/update_ui_test.dart').join('\n'),
      // FB Changed (20261228): check the dynamic value use instead of an exact
      // source line, so formatting changes do not break the guard. The old
      // lines are kept, commented, for history.
      // contains(
      //   r"expect(find.text('You have $appVersionWithStage.'), findsOneWidget);",
      // ),
      contains('appVersionWithStage'),
      reason:
          'update_ui_test current version banner must use appVersionWithStage',
    );
  });

  // FB Changed (20261228): the update tests now use the shared next patch
  // helper and the app version constants, so this test checks that dynamic
  // use instead of fixed values. The old fixed-value checks are kept,
  // commented, for history.
  /*
  test('next update test expectations agree', () {
    final activeTests = _allActiveTestLines().join('\n');
    _expectEveryMatch(
      activeTests,
      RegExp(r"'Update available: (v\d+\.\d+\.\d+(?: (?:Alpha|Beta))?)'"),
      nextLabel,
      'test update available labels',
    );
    _expectEveryMatch(
      activeTests,
      RegExp(
        r"'Tempest Dashboard (v\d+\.\d+\.\d+(?: (?:Alpha|Beta))?) "
        r"is ready to download\.'",
      ),
      nextLabel,
      'test update ready banners',
    );

    final updateVersions = RegExp(
      r"availableUpdate\?\.version,\s*'(\d+\.\d+\.\d+)'",
    )
        .allMatches(activeTests)
        .map((m) => m.group(1)!)
        .toList();
    expect(
      updateVersions.contains(next),
      isTrue,
      reason: 'tests must expect the next patch version $next for an update',
    );
    expect(
      updateVersions.contains(current),
      isFalse,
      reason:
          'a stale test update version still equals the current version $current',
    );

    for (final path in [
      'test/alert_ticker_test.dart',
      'test/update_ui_test.dart',
    ]) {
      final versions = <String>[];
      for (final line in _activeDartFileLines(path)) {
        final match =
            RegExp(r"^\s*version:\s*'(\d+\.\d+\.\d+)'").firstMatch(line);
        if (match != null) {
          versions.add(match.group(1)!);
        }
      }
      expect(
        versions,
        isNotEmpty,
        reason: '$path: no active demo update version',
      );
      for (final version in versions) {
        expect(
          version,
          next,
          reason: '$path: demo update version $version must be $next',
        );
      }
    }

    final demoTests = [
      'test/alert_ticker_test.dart',
      'test/update_ui_test.dart',
    ].map(_activeDartFileLines).expand((lines) => lines).join('\n');
    _expectEveryMatch(
      demoTests,
      RegExp(r"^\s*tag:\s*'v(\d+\.\d+\.\d+)-beta'", multiLine: true),
      next,
      'demo update fixture tag',
    );
    _expectEveryMatch(
      demoTests,
      RegExp(r'releases/tag/v(\d+\.\d+\.\d+)-beta'),
      next,
      'demo update fixture release page URL',
    );
    _expectEveryMatch(
      demoTests,
      RegExp(r'releases/download/v(\d+\.\d+\.\d+)-beta'),
      next,
      'demo update fixture download URL tag',
    );
    _expectEveryMatch(
      demoTests,
      RegExp(r'tempest-dashboard-(\d+\.\d+\.\d+)-windows-x64\.zip'),
      next,
      'demo update fixture asset file names',
    );
    _expectEveryMatch(
      demoTests,
      RegExp(r"'tag_name':\s*'v(\d+\.\d+\.\d+)-beta'"),
      next,
      'demo update fixture tag_name',
    );
    final fixtureTitles = RegExp(
      r"'name':\s*'Tempest Dashboard (\d+\.\d+\.\d+)(?: (Alpha|Beta))?'",
    ).allMatches(demoTests).toList();
    expect(
      fixtureTitles,
      isNotEmpty,
      reason: 'demo update fixture release title: none found',
    );
    final expectedFixtureTitle = '$next ${versionStage(next)}'.trim();
    for (final match in fixtureTitles) {
      final stage = match.group(2) ?? '';
      final title = stage.isEmpty
          ? match.group(1)!
          : '${match.group(1)} $stage';
      expect(
        title,
        expectedFixtureTitle,
        reason:
            'demo update fixture release title "${match.group(0)}" is out of date',
      );
    }

    _expectFixtureHasNext(
      _activeDartFileLines('test/update_client_test.dart').join('\n'),
      RegExp(r"_releaseJson\(tag:\s*'v(\d+\.\d+\.\d+)-beta'\)"),
      current,
      next,
      'update_client_test next release tag',
    );

    final installTest =
        _activeDartFileLines('test/update_install_test.dart').join('\n');
    _expectFixtureHasNext(
      installTest,
      RegExp(
        r"jsonEncode\(<String, dynamic>\{'version': '(\d+\.\d+\.\d+)'\}\)",
      ),
      current,
      next,
      'update_install_test pending version JSON',
    );
    _expectFixtureHasNext(
      installTest,
      RegExp(r"\.\.writeAsStringSync\('(\d+\.\d+\.\d+)'\)"),
      current,
      next,
      'update_install_test version marker',
    );
  });
  */

  test('next update test expectations agree', () {
    final updateTests = <String>[
      'test/alert_ticker_test.dart',
      'test/update_ui_test.dart',
      'test/update_client_test.dart',
      'test/update_install_test.dart',
    ];
    for (final path in updateTests) {
      final text = _activeDartFileLines(path).join('\n');
      // FB Changed (20261228): check the assignment in one step, so a separate
      // helper call cannot mask a fixed next version. The old checks are kept,
      // commented, for history.
      /*
      expect(
        text,
        contains('nextPatchVersion()'),
        reason: '$path must use the shared next-patch helper',
      );
      expect(
        text,
        contains('_nextVersion'),
        reason: '$path must build the demo update from the next version',
      );
      */
      // FB Changed (20261228): accept only no argument or appVersion, so a
      // fixed version argument cannot pass the guard. The old pattern is kept,
      // commented, for history.
      // expect(
      //   RegExp(r'_nextVersion\s*=\s*nextPatchVersion\([^)]*\)').hasMatch(text),
      //   isTrue,
      //   reason: '$path must build the demo update from the shared next-patch helper',
      // );
      expect(
        RegExp(
          r'_nextVersion\s*=\s*nextPatchVersion\(\s*(?:appVersion)?\s*\)',
        ).hasMatch(text),
        isTrue,
        reason:
            '$path must build the demo update from the shared next-patch helper',
      );
    }
    final updateUiTest =
        _activeDartFileLines('test/update_ui_test.dart').join('\n');
    expect(
      updateUiTest,
      contains(r"'Update available: $_nextLabel'"),
      reason: 'update_ui_test update labels must use the next version label',
    );
    expect(
      updateUiTest,
      contains(
        r"find.text('Tempest Dashboard $_nextLabel is ready to download.')",
      ),
      reason: 'update_ui_test ready banner must use the next version label',
    );
    // FB Changed (20261228): the broad helper checks above cover these files,
    // so the exact fixture-line checks are brittle and are kept, commented,
    // for history.
    /*
    expect(
      updateUiTest,
      contains('expect(controller.availableUpdate?.version, _nextVersion);'),
      reason: 'update_ui_test must expect the next patch version for an update',
    );
    final updateClientTest =
        _activeDartFileLines('test/update_client_test.dart').join('\n');
    expect(
      updateClientTest,
      contains(r"_releaseJson(tag: 'v$_nextVersion-beta')"),
      reason: 'update_client_test next release tag must use the helper',
    );
    final installTest =
        _activeDartFileLines('test/update_install_test.dart').join('\n');
    expect(
      installTest,
      contains("jsonEncode(<String, dynamic>{'version': _nextVersion})"),
      reason: 'update_install_test pending version must use the helper',
    );
    expect(
      installTest,
      contains('..writeAsStringSync(_nextVersion)'),
      reason: 'update_install_test version marker must use the helper',
    );
    */
  });

  // FB Changed (20261228): added this test. Fixed current and next version
  // values stay only in the version guard tests, so the other tests do not
  // need edits on a release bump.
  test('fixed current and next test values stay in the guard tests', () {
    final guardFiles = <String>{
      'test/app_info_test.dart',
      'test/version_consistency_test.dart',
    };
    final files = Directory('test')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    // FB Changed (20261228): match the current and next version numbers with
    // boundaries, so a longer version number does not match and any context
    // (tags, file names, URLs, double quotes) is covered.
    final currentPattern = RegExp(
      r'(^|[^0-9.])' + RegExp.escape(current) + r'([^0-9.]|$)',
    );
    final nextPattern = RegExp(
      r'(^|[^0-9.])' + RegExp.escape(next) + r'([^0-9.]|$)',
    );
    // FB Changed (20261228): also catch a fixed current build number, for
    // example "build 28", outside the guard tests.
    final buildPattern = RegExp(
      r'\bbuild\s+' + RegExp.escape(appBuild) + r'([^0-9]|$)',
    );
    // FB Changed (20261228): the fixed value set only covered quoted values and
    // labels, so it is kept, commented, for history.
    /*
    final fixedValues = <String>{
      "'$current'",
      "'$next'",
      'v$currentLabel',
      'v$nextLabel',
    };
    */
    for (final file in files) {
      final path = file.path.replaceAll('\\', '/');
      if (guardFiles.contains(path)) {
        continue;
      }
      // FB Changed (20261228): use the shared active-code reader, so block
      // comments are skipped and multiline string lines are checked. The old
      // loop header and comment check are kept, commented, for history.
      // for (final line in file.readAsLinesSync()) {
      //   if (line.trimLeft().startsWith('//')) {
      //     continue;
      //   }
      for (final line in _activeDartLinesFromText(file.readAsStringSync())) {
        // FB Changed (20261228): check the whole line for the current and next
        // version numbers in any context. The old fixed-value loop is kept,
        // commented, for history.
        /*
        for (final value in fixedValues) {
          expect(
            line.contains(value),
            isFalse,
            reason: '$path has a fixed version value "$value": $line',
          );
        }
        */
        expect(
          currentPattern.hasMatch(line),
          isFalse,
          reason: '$path has the fixed current version $current: $line',
        );
        expect(
          nextPattern.hasMatch(line),
          isFalse,
          reason: '$path has the fixed next version $next: $line',
        );
        expect(
          buildPattern.hasMatch(line),
          isFalse,
          reason: '$path has the fixed current build $appBuild: $line',
        );
      }
    }
  });
}
