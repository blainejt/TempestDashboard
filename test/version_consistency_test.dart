// Tempest Dashboard - version consistency checks.
// FB Changed (20261226): added this test to check that every release version
// source and the hard-coded version expectations in the tests agree with
// lib/core/app_info.dart.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tempest_dashboard/core/app_info.dart';
import 'package:tempest_dashboard/core/changelog.dart';

String _read(String path) => File(path).readAsStringSync();

String _labelFor(String version) {
  final stage = versionStage(version);
  return stage.isEmpty ? 'v$version' : 'v$version $stage';
}

String _nextPatch(String version) {
  final parts = version.split('.').map(int.parse).toList();
  return '${parts[0]}.${parts[1]}.${parts[2] + 1}';
}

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

List<String> _activeDartFileLines(String path) {
  return _read(path)
      .split('\n')
      .where((line) => !line.trimLeft().startsWith('//'))
      .toList();
}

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

void main() {
  final current = appVersion;
  final next = _nextPatch(current);
  final currentLabel = _labelFor(current);
  final nextLabel = _labelFor(next);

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
  });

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
}
