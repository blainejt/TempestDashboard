// Tempest Dashboard
// FB Changed (20261221): created this file. It builds user issue reports for
// GitHub, masks secrets and home folder paths before anything is shown, saved
// or copied, saves local error reports for app errors, limits the saved files
// and builds the fixed GitHub new-issue link.

import 'dart:convert';
import 'dart:io';

// FB Changed (20261228): the Android device channel gives the report the real
// Android release version. This import line is new.
import 'package:flutter/services.dart';
// FB Changed (20261228): defaultTargetPlatform lets the Android version lookup
// also run in Flutter tests with debugDefaultTargetPlatformOverride. This
// import line is new.
import 'package:flutter/foundation.dart';

import 'app_info.dart';
import 'log.dart';
import 'paths.dart';
import 'secrets.dart';

/// FB Changed (20261221): the most saved local error reports the app keeps.
/// When a new report makes more, the oldest files are removed.
const int maxSavedReports = 20;

/// FB Changed (20261221): the largest saved error report file in bytes.
const int maxReportBytes = 32 * 1024;

/// FB Changed (20261221): the most recent log lines added to a saved error.
const int maxReportLogLines = 50;

/// FB Changed (20261221): the largest part of the log in bytes in a report.
const int maxReportLogBytes = 8 * 1024;

/// FB Changed (20261221): the one web page the app opens for a report. The
/// title and body become query values. No labels are added because GitHub
/// needs extra rights to add labels.
const String githubIssueBaseUrl =
    'https://github.com/blainejt/TempestDashboard/issues/new';

/// FB Changed (20261221): a link longer than this is likely to hit GitHub's
/// HTTP 414 error for a too-long address. The app then opens the new issue
/// page, copies the report and asks the user to paste it.
const int maxIssueUrlLength = 7500;

/// FB Changed (20261221): the schema name in a saved error report file.
const String errorReportSchema = 'tempest.error-report/1';

/// FB Changed (20261221): the model file Raspberry Pi OS writes for the board
/// name. The official Raspberry Pi documentation names this file. Linux PCs
/// do not have it, or it names a different board.
const String raspberryPiModelPath = '/sys/firmware/devicetree/base/model';

/// FB Changed (20261221): the three kinds of report the one window handles.
enum ReportKind {
  bug('Bug', 'Bug report'),
  change('Change request', 'Change request'),
  feature('New feature', 'New feature idea');

  const ReportKind(this.label, this.defaultTitle);

  final String label;
  final String defaultTitle;
}

/// FB Changed (20261221): true when [text] is a Raspberry Pi board model.
/// The device tree file ends with a zero byte, so it is cleaned first.
String? raspberryPiModelFrom(String? text) {
  if (text == null) {
    return null;
  }
  final clean = text
      .replaceAll('\u0000', '')
      .replaceAll('\r', ' ')
      .replaceAll('\n', ' ')
      .trim();
  if (clean.isEmpty) {
    return null;
  }
  if (!clean.toLowerCase().contains('raspberry pi')) {
    return null;
  }
  return clean;
}

/// FB Changed (20261221): reads the board model on Linux. A missing file, a
/// read error or a board that is not a Raspberry Pi returns null, so the
/// report says Linux PC and never fails.
String? readRaspberryPiModel({File? file}) {
  try {
    final source = file ?? File(raspberryPiModelPath);
    if (!source.existsSync()) {
      return null;
    }
    return raspberryPiModelFrom(source.readAsStringSync());
  } catch (_) {
    return null;
  }
}

/// FB Changed (20261221): the platform line in a report: Windows, Android,
/// Raspberry Pi or Linux PC. A Linux board counts as Raspberry Pi only when
/// its model text names a Raspberry Pi.
String reportPlatformLabel(String operatingSystem, {String? piModel}) {
  switch (operatingSystem.trim().toLowerCase()) {
    case 'windows':
      return 'Windows';
    case 'android':
      return 'Android';
    case 'linux':
      final model = raspberryPiModelFrom(piModel);
      return model == null ? 'Linux PC' : 'Raspberry Pi';
    default:
      final clean = operatingSystem.trim();
      return clean.isEmpty ? 'Unknown' : clean;
  }
}

/// FB Changed (20261221): a short screen size text for the report, for
/// example "1280 x 800". A bad value shows "unknown".
String reportScreenLabel(double? width, double? height) {
  if (width == null ||
      height == null ||
      width <= 0 ||
      height <= 0 ||
      !width.isFinite ||
      !height.isFinite) {
    return 'unknown';
  }
  return '${width.round()} x ${height.round()}';
}

// FB Changed (20261228): the Android device channel name. This constant is
// new and matches MainActivity.kt.
const MethodChannel reportDeviceChannel = MethodChannel(
  'tempest_dashboard/device',
);

/// FB Changed (20261228): asks Android for the release version and API level.
/// The Dart Platform text can omit the version number on Android, so the app
/// reads Build.VERSION.RELEASE and Build.VERSION.SDK_INT through the device
/// channel. A failure returns null, so the report keeps its old fallback. This
/// function is new.
Future<String?> readAndroidOsVersion({bool? android}) async {
  // FB Changed (20261228): Android is true on a real Android device and when
  // a test sets the target platform to Android. The old line is kept,
  // commented, for history.
  // final onAndroid = android ?? Platform.isAndroid;
  final onAndroid =
      android ??
      (Platform.isAndroid || defaultTargetPlatform == TargetPlatform.android);
  if (!onAndroid) {
    return null;
  }
  try {
    final value = await reportDeviceChannel.invokeMethod<String>('osVersion');
    final clean = value?.trim() ?? '';
    return clean.isEmpty ? null : clean;
  } on MissingPluginException {
    return null;
  } on PlatformException catch (error) {
    AppLog.instance.warn('Android version read failed: ${error.code}');
    return null;
  } catch (error) {
    AppLog.instance.warn(
      'Android version read failed: ${error.runtimeType}',
    );
    return null;
  }
}

/// FB Changed (20261228): formats the OS line value for a report. On Android a
/// value without a version number is not useful, so it becomes "unknown" and
/// the Platform line still names Android. This function is new.
String reportOsVersionLabel(String platform, String versionText) {
  final clean = versionText.trim();
  if (clean.isEmpty) {
    return 'unknown';
  }
  if (platform == 'Android' && !RegExp(r'\d').hasMatch(clean)) {
    return 'unknown';
  }
  return clean;
}

/// FB Changed (20261221): the safe app and machine facts in a report. They
/// never hold a token, key, station number, location or saved layout.
class ReportFacts {
  const ReportFacts({
    required this.appLine,
    required this.releaseDate,
    required this.commit,
    required this.platform,
    this.raspberryPiModel,
    required this.osVersion,
    required this.screen,
  });

  final String appLine;
  final String releaseDate;
  final String commit;
  final String platform;
  final String? raspberryPiModel;
  final String osVersion;
  final String screen;

  /// FB Changed (20261221): captures the safe facts for this device. Tests can
  /// pass [operatingSystem], [piModel], [osVersion] and [screen]. When
  /// [piModel] is not given on Linux, the Raspberry Pi model file is read.
  factory ReportFacts.capture({
    String? screen,
    String? piModel,
    String? operatingSystem,
    String? osVersion,
  }) {
    final os = operatingSystem ?? Platform.operatingSystem;
    final rawModel = os.trim().toLowerCase() == 'linux'
        ? (piModel ?? readRaspberryPiModel())
        : null;
    final model = raspberryPiModelFrom(rawModel);
    final platform = reportPlatformLabel(os, piModel: model);
    // FB Changed (20261228): on Android the version text must hold a version
    // number. A bare platform name becomes "unknown". The old line is kept,
    // commented, for history.
    // final versionText = (osVersion ?? Platform.operatingSystemVersion).trim();
    final rawVersionText = (osVersion ?? Platform.operatingSystemVersion).trim();
    final versionText = reportOsVersionLabel(platform, rawVersionText);
    return ReportFacts(
      appLine: '$appName $appVersionWithStage (build $appBuild)',
      releaseDate: appReleaseDate,
      commit: appCommitLabel,
      platform: platform,
      raspberryPiModel: platform == 'Raspberry Pi' ? model : null,
      // FB Changed (20261228): versionText already has the "unknown" fallback
      // from reportOsVersionLabel. The old line is kept, commented, for history.
      // osVersion: versionText.isEmpty ? 'unknown' : versionText,
      osVersion: versionText,
      screen: (screen ?? 'unknown').trim().isEmpty ? 'unknown' : screen!.trim(),
    );
  }
}

/// FB Changed (20261221): masks text before it is saved, shown in the preview
/// or copied. It hides the saved token and key values, values after token=,
/// key= and apikey= in links, Bearer values, the user home folder part of any
/// path and a station number that stands alone.
String maskReportText(
  String input, {
  Iterable<String> secrets = const <String>[],
  String stationId = '',
  String? homeDir,
}) {
  var text = input;
  final homes = <String>{};
  void addHome(String? value) {
    if (value == null) {
      return;
    }
    var clean = value.trim();
    while (clean.length > 1 &&
        (clean.endsWith(r'\') || clean.endsWith('/'))) {
      clean = clean.substring(0, clean.length - 1);
    }
    if (clean.length < 3) {
      return;
    }
    if (clean == '/' || clean == r'\') {
      return;
    }
    if (RegExp(r'^[A-Za-z]:$').hasMatch(clean)) {
      return;
    }
    homes.add(clean);
    final forward = clean.replaceAll(r'\', '/');
    homes.add(forward);
    homes.add(forward.replaceAll('/', r'\'));
    // FB Changed (20261221): escaped backslash paths (JSON style) and
    // URL-encoded home paths are masked too, so a Windows user name cannot
    // leak in a quoted error or a link.
    homes.add(clean.replaceAll(r'\', r'\\'));
    homes.add(forward.replaceAll(r'\', r'\\'));
    homes.add(Uri.encodeComponent(clean));
    homes.add(Uri.encodeComponent(forward));
  }

  addHome(homeDir);
  addHome(Platform.environment['USERPROFILE']);
  addHome(Platform.environment['HOME']);
  final drive = Platform.environment['HOMEDRIVE'];
  final path = Platform.environment['HOMEPATH'];
  if (drive != null && path != null) {
    addHome('$drive$path');
  }
  final orderedHomes = homes.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  for (final home in orderedHomes) {
    text = text.replaceAll(
      RegExp(RegExp.escape(home), caseSensitive: false),
      '~',
    );
  }

  text = text.replaceAllMapped(
    RegExp(r'\bBearer\s+[^\s,;]+', caseSensitive: false),
    (match) => 'Bearer ***',
  );
  text = text.replaceAllMapped(
    RegExp(
      r'(token|apikey|api_key|key|password)(=|%3D)([^&\s]+)',
      caseSensitive: false,
    ),
    (match) => '${match.group(1)}=***',
  );

  final values = <String>{};
  for (final raw in secrets) {
    final value = raw.trim();
    if (value.isEmpty) {
      continue;
    }
    values.add(value);
    final encoded = Uri.encodeQueryComponent(value);
    if (encoded != value) {
      values.add(encoded);
    }
  }
  final orderedSecrets = values.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  for (final value in orderedSecrets) {
    text = text.replaceAll(value, '***');
  }

  final cleanStation = stationId.trim();
  if (cleanStation.isNotEmpty) {
    if (RegExp(r'^\d+$').hasMatch(cleanStation)) {
      text = text.replaceAllMapped(
        RegExp(r'\d+'),
        (match) => match.group(0) == cleanStation ? '***' : match.group(0)!,
      );
    } else {
      text = text.replaceAll(cleanStation, '***');
    }
  }
  return text;
}

/// FB Changed (20261221): builds the exact report body that goes to GitHub.
/// The type, the user's details and the safe app facts are the only content.
/// The whole body is masked with the same values as the preview and copy.
String buildReportBody({
  required ReportKind kind,
  required String details,
  required ReportFacts facts,
  Iterable<String> secrets = const <String>[],
  String stationId = '',
  String? homeDir,
}) {
  final cleanDetails = details.trim();
  final lines = <String>[
    '## Type',
    kind.label,
    '',
    '## Details',
    cleanDetails.isEmpty ? '(No details added.)' : cleanDetails,
    '',
    '## App facts',
    '- App: ${facts.appLine}',
    '- Release date: ${facts.releaseDate}',
    '- Commit: ${facts.commit}',
    '- Platform: ${facts.platform}',
    if (facts.raspberryPiModel != null &&
        facts.raspberryPiModel!.trim().isNotEmpty)
      '- Raspberry Pi model: ${facts.raspberryPiModel}',
    '- OS: ${facts.osVersion.trim().isEmpty ? 'unknown' : facts.osVersion}',
    '- Screen: ${facts.screen.trim().isEmpty ? 'unknown' : facts.screen}',
  ];
  return maskReportText(
    lines.join('\n'),
    secrets: secrets,
    stationId: stationId,
    homeDir: homeDir,
  );
}

/// FB Changed (20261221): the masked title and report text for the preview.
/// The title line sits above the body. The same text is copied to the
/// clipboard, so the preview shows exactly what the user copies.
String buildReportPreview({required String title, required String body}) {
  return 'Title: ${title.trim()}\n\n$body';
}

/// FB Changed (20261221): the result of building a GitHub new-issue link.
/// [tooLong] is true when the full link is too long and the app should open
/// the issue page with only the title, copy the report and ask for a paste.
class GithubIssueLink {
  const GithubIssueLink({required this.uri, required this.tooLong});

  final Uri uri;
  final bool tooLong;
}

/// FB Changed (20261221): builds the fixed GitHub new-issue link with the
/// masked title and body as Uri-encoded query values. No other web address is
/// built. A too-long link falls back to the issue page with only the title,
/// or the plain issue page when even that is too long.
GithubIssueLink buildGithubIssueLink({
  required String title,
  required String body,
}) {
  // FB Changed (20261221): the fixed address constant is the one source for
  // the link now. The old inline Uri lines are kept, commented, for history.
  // final base = Uri(
  //   scheme: 'https',
  //   host: 'github.com',
  //   path: '/blainejt/TempestDashboard/issues/new',
  // );
  final base = Uri.parse(githubIssueBaseUrl);
  final cleanTitle = title.trim().isEmpty
      ? 'Tempest Dashboard report'
      : title.trim();
  final full = base.replace(
    queryParameters: <String, String>{
      'title': cleanTitle,
      'body': body,
    },
  );
  if (full.toString().length <= maxIssueUrlLength) {
    return GithubIssueLink(uri: full, tooLong: false);
  }
  final titleOnly = base.replace(
    queryParameters: <String, String>{'title': cleanTitle},
  );
  if (titleOnly.toString().length <= maxIssueUrlLength) {
    return GithubIssueLink(uri: titleOnly, tooLong: true);
  }
  return GithubIssueLink(uri: base, tooLong: true);
}

/// FB Changed (20261221): one saved local error report. All text is masked
/// before an object is saved, and the limits keep the file small.
class SavedErrorReport {
  const SavedErrorReport({
    required this.id,
    required this.savedAtUtc,
    required this.title,
    required this.errorText,
    required this.stackTrace,
    required this.logLines,
    required this.facts,
    // FB Changed (20261230): the masked Data status summary saved with the
    // report. An older report with no field reads as an empty string. This
    // parameter is new.
    this.dataStatus = '',
  });

  final String id;
  final DateTime savedAtUtc;
  final String title;
  final String errorText;
  final String stackTrace;
  final List<String> logLines;
  final ReportFacts facts;
  // FB Changed (20261230): the masked Data status summary saved with the
  // report. This field is new.
  final String dataStatus;

  SavedErrorReport copyWith({
    String? id,
    String? title,
    String? errorText,
    String? stackTrace,
    List<String>? logLines,
    // FB Changed (20261230): keeps the summary when a report is trimmed. This
    // parameter is new.
    String? dataStatus,
  }) {
    return SavedErrorReport(
      id: id ?? this.id,
      savedAtUtc: savedAtUtc,
      title: title ?? this.title,
      errorText: errorText ?? this.errorText,
      stackTrace: stackTrace ?? this.stackTrace,
      logLines: logLines ?? this.logLines,
      facts: facts,
      // FB Changed (20261230): copy the summary. This line is new.
      dataStatus: dataStatus ?? this.dataStatus,
    );
  }

  /// FB Changed (20261221): the starter text in the report window Details box
  /// when the report is opened from a saved error. The user can edit it all.
  String starterDetails() {
    final parts = <String>[];
    final error = errorText.trim();
    if (error.isNotEmpty) {
      parts.add('Error:\n$error');
    }
    // FB Changed (20261230): include the Data status summary in the starter
    // text when a saved report has one. This block is new.
    final status = dataStatus.trim();
    if (status.isNotEmpty) {
      parts.add('Data status:\n$status');
    }
    final stack = stackTrace.trim();
    if (stack.isNotEmpty) {
      parts.add('Stack trace:\n$stack');
    }
    if (logLines.isNotEmpty) {
      parts.add('Recent log lines:\n```\n${logLines.join('\n')}\n```');
    }
    return parts.join('\n\n');
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'schema': errorReportSchema,
      'savedAtUtc': savedAtUtc.toUtc().toIso8601String(),
      'title': title,
      'error': errorText,
      'stack': stackTrace,
      'logs': logLines,
      // FB Changed (20261230): save the Data status summary with the report.
      // This entry is new.
      'dataStatus': dataStatus,
      'facts': <String, dynamic>{
        'app': facts.appLine,
        'releaseDate': facts.releaseDate,
        'commit': facts.commit,
        'platform': facts.platform,
        'raspberryPiModel': facts.raspberryPiModel,
        'os': facts.osVersion,
        'screen': facts.screen,
      },
    };
  }

  /// FB Changed (20261221): reads one saved report JSON object. A damaged file
  /// returns null, so one bad file never stops the report list.
  static SavedErrorReport? fromJson(
    Map<String, dynamic> raw, {
    required String id,
  }) {
    try {
      if (raw['schema'] != errorReportSchema) {
        return null;
      }
      final savedAt = DateTime.tryParse('${raw['savedAtUtc']}');
      if (savedAt == null) {
        return null;
      }
      final factsRaw = raw['facts'];
      if (factsRaw is! Map) {
        return null;
      }
      final factsMap = Map<String, dynamic>.from(factsRaw);
      final logsRaw = raw['logs'];
      final logs = <String>[];
      if (logsRaw is List) {
        for (final item in logsRaw) {
          if (item is String) {
            logs.add(item);
          }
        }
      }
      String text(Object? value) => value is String ? value : '';
      final model = text(factsMap['raspberryPiModel']);
      final facts = ReportFacts(
        appLine: text(factsMap['app']),
        releaseDate: text(factsMap['releaseDate']),
        commit: text(factsMap['commit']),
        platform: text(factsMap['platform']).isEmpty
            ? 'Unknown'
            : text(factsMap['platform']),
        raspberryPiModel: model.trim().isEmpty ? null : model,
        osVersion: text(factsMap['os']).isEmpty ? 'unknown' : text(factsMap['os']),
        screen: text(factsMap['screen']).isEmpty
            ? 'unknown'
            : text(factsMap['screen']),
      );
      return SavedErrorReport(
        id: id,
        savedAtUtc: savedAt.toUtc(),
        title: text(raw['title']),
        errorText: text(raw['error']),
        stackTrace: text(raw['stack']),
        logLines: logs,
        facts: facts,
        // FB Changed (20261230): read the saved Data status summary. Older
        // reports without the field get an empty string. This line is new.
        dataStatus: text(raw['dataStatus']),
      );
    } catch (_) {
      return null;
    }
  }
}

/// FB Changed (20261221): the short first line of an error, used as the
/// starter title in a saved report. It is capped so a long error stays short.
String starterReportTitle(String message) {
  final first = message
      .split('\n')
      .map((line) => line.trim())
      .firstWhere((line) => line.isNotEmpty, orElse: () => '');
  if (first.isEmpty) {
    return 'App error';
  }
  if (utf8.encode(first).length <= 80) {
    return first;
  }
  return '${capUtf8(first, 76)}...';
}

/// FB Changed (20261221): a text cut to at most [maxBytes] UTF-8 bytes. It
/// never splits a UTF-8 character, because it works on whole runes.
String capUtf8(String value, int maxBytes) {
  if (maxBytes <= 0) {
    return '';
  }
  if (utf8.encode(value).length <= maxBytes) {
    return value;
  }
  final runes = value.runes.toList();
  var low = 0;
  var high = runes.length;
  while (low < high) {
    final mid = (low + high + 1) ~/ 2;
    final size = utf8.encode(String.fromCharCodes(runes.sublist(0, mid))).length;
    if (size <= maxBytes) {
      low = mid;
    } else {
      high = mid - 1;
    }
  }
  return String.fromCharCodes(runes.sublist(0, low));
}

String _capWithNote(String value, int maxBytes) {
  if (utf8.encode(value).length <= maxBytes) {
    return value;
  }
  const note = '\n[truncated]';
  final noteBytes = utf8.encode(note).length;
  if (maxBytes <= noteBytes) {
    return capUtf8(value, maxBytes);
  }
  return '${capUtf8(value, maxBytes - noteBytes)}$note';
}

/// FB Changed (20261221): keeps the newest [maxLines] lines that fit in
/// [maxBytes] UTF-8 bytes, so the saved log part never fills the disk.
List<String> limitReportLogLines(
  List<String> lines, {
  int maxLines = maxReportLogLines,
  int maxBytes = maxReportLogBytes,
}) {
  if (lines.isEmpty || maxLines <= 0 || maxBytes <= 0) {
    return const <String>[];
  }
  final kept = lines.length > maxLines
      ? lines.sublist(lines.length - maxLines)
      : lines;
  var total = 0;
  final result = <String>[];
  for (var i = kept.length - 1; i >= 0; i--) {
    final line = kept[i];
    final size = utf8.encode(line).length + (result.isEmpty ? 0 : 1);
    if (total + size > maxBytes) {
      break;
    }
    result.add(line);
    total += size;
  }
  if (result.isEmpty) {
    return <String>[_capWithNote(kept.last, maxBytes)];
  }
  return result.reversed.toList();
}

/// FB Changed (20261221): saves and reads local error reports in one folder.
/// Every method catches its own errors and logs a short warning, so report
/// code never stops the app. [reportsDir] is userdata/reports in the app.
class ReportStore {
  ReportStore({required this.reportsDir});

  final Directory reportsDir;

  // FB Changed (20261221): the last plain error from listSync or deleteAllSync,
  // or null when the last call worked. Settings shows a plain line when set.
  String? lastError;

  // FB Changed (20261221): masks, limits and writes one error report file,
  // then removes the oldest files above the count limit.
  Future<SavedErrorReport?> saveError({
    required String title,
    required String errorText,
    required String stackTrace,
    required ReportFacts facts,
    List<String> logLines = const <String>[],
    // FB Changed (20261230): the Data status summary to save with the report.
    // This parameter is new.
    String dataStatus = '',
    Iterable<String> secrets = const <String>[],
    String stationId = '',
    String? homeDir,
    DateTime? now,
  }) async {
    try {
      final time = (now ?? DateTime.now()).toUtc();
      String clean(String value) {
        return maskReportText(
          value,
          secrets: secrets,
          stationId: stationId,
          homeDir: homeDir,
        );
      }

      final safeFacts = ReportFacts(
        appLine: clean(facts.appLine),
        releaseDate: clean(facts.releaseDate),
        commit: clean(facts.commit),
        platform: clean(facts.platform),
        raspberryPiModel: facts.raspberryPiModel == null
            ? null
            : clean(facts.raspberryPiModel!),
        osVersion: clean(facts.osVersion),
        screen: clean(facts.screen),
      );
      final cleanedLogs = <String>[];
      for (final line in logLines) {
        cleanedLogs.add(clean(line));
      }
      final limitedLogs = limitReportLogLines(cleanedLogs);
      final rawTitle = title.trim().isEmpty
          ? starterReportTitle(errorText)
          : title.trim();
      var report = SavedErrorReport(
        id: _nextId(time),
        savedAtUtc: time,
        title: capUtf8(clean(rawTitle), 256),
        errorText: _capWithNote(clean(errorText.trim()), 12 * 1024),
        stackTrace: _capWithNote(clean(stackTrace.trim()), 12 * 1024),
        logLines: limitedLogs,
        facts: safeFacts,
        // FB Changed (20261230): mask and cap the Data status summary. This
        // line is new.
        dataStatus: _capWithNote(clean(dataStatus.trim()), 8 * 1024),
      );
      report = _fitReport(report, maxReportBytes);
      final written = await _writeReport(report);
      if (!written) {
        return null;
      }
      await prune();
      return report;
    } catch (error) {
      AppLog.instance.warn('Local error report was not saved: $error');
      return null;
    }
  }

  // FB Changed (20261221): reads every valid saved report, newest first. A
  // damaged file is skipped. The folder may not exist yet, which is normal.
  Future<List<SavedErrorReport>> list() async {
    try {
      if (!await reportsDir.exists()) {
        return const <SavedErrorReport>[];
      }
      final reports = <SavedErrorReport>[];
      await for (final entity in reportsDir.list(followLinks: false)) {
        if (entity is! File || !_isReportFile(entity.path)) {
          continue;
        }
        final report = await _readReport(entity);
        if (report != null) {
          reports.add(report);
        }
      }
      reports.sort((a, b) => b.savedAtUtc.compareTo(a.savedAtUtc));
      return reports;
    } catch (error) {
      AppLog.instance.warn('Saved error report list failed: $error');
      return const <SavedErrorReport>[];
    }
  }

  // FB Changed (20261221): the sync reader for the Settings screen, so the
  // saved error notice shows as soon as Settings opens. Small files only.
  List<SavedErrorReport> listSync() {
    lastError = null;
    try {
      if (!reportsDir.existsSync()) {
        return const <SavedErrorReport>[];
      }
      final reports = <SavedErrorReport>[];
      for (final entity in reportsDir.listSync(followLinks: false)) {
        if (entity is! File || !_isReportFile(entity.path)) {
          continue;
        }
        final report = _readReportSync(entity);
        if (report != null) {
          reports.add(report);
        }
      }
      reports.sort((a, b) => b.savedAtUtc.compareTo(a.savedAtUtc));
      return reports;
    // FB Changed (20261221): a read failure is logged and remembered so
    // Settings can show a plain line. The old silent catch lines are kept,
    // commented, for history.
    // } catch (_) {
    //   return const <SavedErrorReport>[];
    // }
    } catch (error) {
      lastError = 'Saved error reports could not be read.';
      AppLog.instance.warn('Saved error report list failed: $error');
      return const <SavedErrorReport>[];
    }
  }

  // FB Changed (20261221): deletes every saved error report file. Returns the
  // number of files removed. Other files in the folder are never touched.
  Future<int> deleteAll() async {
    var removed = 0;
    try {
      if (!await reportsDir.exists()) {
        return 0;
      }
      await for (final entity in reportsDir.list(followLinks: false)) {
        if (entity is! File || !_isReportFile(entity.path)) {
          continue;
        }
        try {
          await entity.delete();
          removed++;
        } on FileSystemException catch (error) {
          AppLog.instance.warn('Saved error report delete failed: $error');
        }
      }
    } catch (error) {
      AppLog.instance.warn('Saved error report delete failed: $error');
    }
    return removed;
  }

  // FB Changed (20261221): the sync delete for the Settings block. It removes
  // only report files and returns how many files were removed.
  int deleteAllSync() {
    lastError = null;
    var removed = 0;
    var failed = false;
    try {
      if (!reportsDir.existsSync()) {
        return 0;
      }
      for (final entity in reportsDir.listSync(followLinks: false)) {
        if (entity is! File || !_isReportFile(entity.path)) {
          continue;
        }
        try {
          entity.deleteSync();
          removed++;
        // FB Changed (20261221): a failed delete is remembered so Settings
        // can show a plain line. The old catch lines are kept, commented, for
        // history.
        // } catch (error) {
        //   AppLog.instance.warn('Saved error report delete failed: $error');
        // }
        } catch (error) {
          failed = true;
          AppLog.instance.warn('Saved error report delete failed: $error');
        }
      }
    // FB Changed (20261221): a failed folder list is remembered too. The old
    // catch lines are kept, commented, for history.
    // } catch (error) {
    //   AppLog.instance.warn('Saved error report delete failed: $error');
    // }
    } catch (error) {
      failed = true;
      AppLog.instance.warn('Saved error report delete failed: $error');
    }
    if (failed) {
      lastError = 'Some saved error reports could not be deleted.';
    }
    return removed;
  }

  // FB Changed (20261221): removes the oldest report files above the limit.
  Future<void> prune() async {
    try {
      if (!await reportsDir.exists()) {
        return;
      }
      final files = <File>[];
      await for (final entity in reportsDir.list(followLinks: false)) {
        if (entity is File && _isReportFile(entity.path)) {
          files.add(entity);
        }
      }
      files.sort((a, b) => a.path.compareTo(b.path));
      final extra = files.length - maxSavedReports;
      for (var i = 0; i < extra; i++) {
        try {
          await files[i].delete();
        } on FileSystemException catch (error) {
          AppLog.instance.warn('Old error report delete failed: $error');
        }
      }
    } catch (error) {
      AppLog.instance.warn('Old error report cleanup failed: $error');
    }
  }

  bool _isReportFile(String path) {
    final name = path.replaceAll(r'\', '/').split('/').last;
    return name.startsWith('error-') && name.endsWith('.json');
  }

  String _nextId(DateTime time) {
    final utc = time.toUtc();
    String two(int value) => value.toString().padLeft(2, '0');
    final stamp = '${utc.year.toString().padLeft(4, '0')}'
        '${two(utc.month)}${two(utc.day)}-'
        '${two(utc.hour)}${two(utc.minute)}${two(utc.second)}-'
        '${utc.millisecond.toString().padLeft(3, '0')}';
    var id = 'error-$stamp';
    var suffix = 1;
    try {
      while (File('${reportsDir.path}/$id.json').existsSync()) {
        id = 'error-$stamp-$suffix';
        suffix++;
        if (suffix > 1000) {
          break;
        }
      }
    } catch (_) {
      // A failed check keeps the first name; the write reports any error.
    }
    return id;
  }

  Future<bool> _writeReport(SavedErrorReport report) async {
    try {
      await reportsDir.create(recursive: true);
      final target = File('${reportsDir.path}/${report.id}.json');
      final text = jsonEncode(report.toJson());
      final temp = File('${target.path}.tmp');
      try {
        await temp.writeAsString(text, flush: true);
        await temp.rename(target.path);
        return true;
      } on FileSystemException {
        try {
          if (await temp.exists()) {
            await temp.delete();
          }
        } catch (_) {}
        await target.writeAsString(text, flush: true);
        return true;
      }
    } catch (error) {
      AppLog.instance.warn('Local error report write failed: $error');
      return false;
    }
  }

  Future<SavedErrorReport?> _readReport(File file) async {
    try {
      final text = await file.readAsString();
      final raw = jsonDecode(text);
      if (raw is! Map) {
        return null;
      }
      return SavedErrorReport.fromJson(
        Map<String, dynamic>.from(raw),
        id: _idOf(file.path),
      );
    } catch (_) {
      return null;
    }
  }

  SavedErrorReport? _readReportSync(File file) {
    try {
      final raw = jsonDecode(file.readAsStringSync());
      if (raw is! Map) {
        return null;
      }
      return SavedErrorReport.fromJson(
        Map<String, dynamic>.from(raw),
        id: _idOf(file.path),
      );
    } catch (_) {
      return null;
    }
  }

  String _idOf(String path) {
    final name = path.replaceAll(r'\', '/').split('/').last;
    return name.endsWith('.json')
        ? name.substring(0, name.length - '.json'.length)
        : name;
  }

  // FB Changed (20261221): shrinks a report until its JSON file fits in
  // [maxBytes]. Old log lines go first, then the stack trace, then the error.
  SavedErrorReport _fitReport(SavedErrorReport report, int maxBytes) {
    var current = report;
    var guard = 0;
    while (utf8.encode(jsonEncode(current.toJson())).length > maxBytes &&
        guard < 60) {
      guard++;
      if (current.logLines.length > 1) {
        final keep = current.logLines.length ~/ 2;
        current = current.copyWith(
          logLines: current.logLines.sublist(current.logLines.length - keep),
        );
      } else if (current.logLines.isNotEmpty) {
        current = current.copyWith(logLines: const <String>[]);
      } else if (current.stackTrace.isNotEmpty) {
        final half = utf8.encode(current.stackTrace).length ~/ 2;
        current = current.copyWith(
          stackTrace: _capWithNote(current.stackTrace, half),
        );
      } else if (current.errorText.isNotEmpty) {
        // FB Changed (20261230): trim the Data status summary before the error
        // text when the report is still too large. The old direct error trim
        // is kept, commented, for history.
        // final half = utf8.encode(current.errorText).length ~/ 2;
        // current = current.copyWith(
        //   errorText: _capWithNote(current.errorText, half),
        // );
        // FB Changed (20261230): trim the Data status summary only when it is
        // larger than its share, so every pass makes progress. The old lines
        // are kept, commented, for history.
        // final half = utf8.encode(current.errorText).length ~/ 2;
        // if (current.dataStatus.trim().isNotEmpty) {
        //   current = current.copyWith(
        //     dataStatus: _capWithNote(current.dataStatus, half),
        //   );
        // } else {
        //   current = current.copyWith(
        //     errorText: _capWithNote(current.errorText, half),
        //   );
        // }
        final half = utf8.encode(current.errorText).length ~/ 2;
        if (current.dataStatus.trim().isNotEmpty &&
            utf8.encode(current.dataStatus).length > half) {
          current = current.copyWith(
            dataStatus: _capWithNote(current.dataStatus, half),
          );
        } else {
          current = current.copyWith(
            errorText: _capWithNote(current.errorText, half),
          );
        }
      } else if (current.dataStatus.isNotEmpty) {
        // FB Changed (20261230): trim the Data status summary last. This block
        // is new.
        final half = utf8.encode(current.dataStatus).length ~/ 2;
        current = current.copyWith(
          dataStatus: _capWithNote(current.dataStatus, half),
        );
      } else {
        break;
      }
    }
    return current;
  }
}

/// FB Changed (20261221): the app-wide local error report writer used by the
/// global error handlers. [attach] runs once after the app folders exist. If
/// the folders are not ready, [captureError] does nothing, so a start failure
/// is only logged, as before.
class AppReports {
  AppReports._();

  static final AppReports instance = AppReports._();

  AppPaths? _paths;
  ReportStore? _store;
  // FB Changed (20261230): the callback that builds the current masked Data
  // status summary for a saved report. It is set after the controller exists.
  // This field is new.
  String Function()? _dataStatusSummary;

  void attach(AppPaths paths) {
    _paths = paths;
    _store = ReportStore(reportsDir: paths.reportsDir);
  }

  // FB Changed (20261230): sets or clears the Data status summary builder used
  // when an error report is saved. This method is new.
  void setDataStatusSummary(String Function()? builder) {
    _dataStatusSummary = builder;
  }

  // FB Changed (20261221): clears the attached store. Tests and shutdown can
  // call it so a later error uses no old folder.
  void detach() {
    _paths = null;
    _store = null;
    // FB Changed (20261230): clear the summary builder with the store. This
    // line is new.
    _dataStatusSummary = null;
  }

  bool get isAttached => _store != null;

  // FB Changed (20261221): saves a local error report with the safe facts,
  // the recent log lines and masked secrets. Any failure returns null and
  // never leaves the app.
  Future<SavedErrorReport?> captureError(
    String message, {
    Object? error,
    StackTrace? stack,
    String screen = 'unknown',
  }) async {
    final paths = _paths;
    final store = _store;
    if (paths == null || store == null) {
      return null;
    }
    try {
      final secretStore = SecretStore();
      final token = await secretStore.read(paths.tokenFile);
      final key = await secretStore.read(paths.openAqKeyFile);
      final stationId = await _readStationId(paths);
      final logs = await AppLog.instance.recentLines(
        maxLines: maxReportLogLines,
        maxBytes: maxReportLogBytes,
      );
      // FB Changed (20261228): read the Android release version before the
      // report facts are built, so the OS line has the version number. The old
      // line is kept, commented, for history.
      // final facts = ReportFacts.capture(screen: screen);
      final androidVersion = await readAndroidOsVersion();
      final facts = ReportFacts.capture(
        screen: screen,
        osVersion: androidVersion,
      );
      final exception = error?.toString() ?? '';
      final errorText = exception.isEmpty ? message : '$message\n$exception';
      final titleSource = exception.isEmpty ? message : exception;
      final secrets = <String>[
        if (token != null && token.trim().isNotEmpty) token,
        if (key != null && key.trim().isNotEmpty) key,
      ];
      // FB Changed (20261230): build the current masked Data status summary.
      // A builder failure never stops the report. This block is new.
      var dataStatus = '';
      final summaryBuilder = _dataStatusSummary;
      if (summaryBuilder != null) {
        try {
          dataStatus = summaryBuilder();
        } catch (_) {
          dataStatus = '';
        }
      }
      final rawTitle = starterReportTitle(titleSource);
      final maskedTitle = maskReportText(
        rawTitle,
        secrets: secrets,
        stationId: stationId,
      );
      return await store.saveError(
        title: maskedTitle,
        errorText: errorText,
        stackTrace: stack?.toString() ?? '',
        facts: facts,
        logLines: logs,
        // FB Changed (20261230): save the Data status summary with the report.
        // This line is new.
        dataStatus: dataStatus,
        secrets: secrets,
        stationId: stationId,
      );
    // FB Changed (20261221): a failed capture is logged with a short plain
    // warning too. The old silent catch is kept, commented, for history.
    // } catch (_) {
    //   return null;
    // }
    } catch (_) {
      AppLog.instance.warn('Local error report capture skipped');
      return null;
    }
  }

  Future<String> _readStationId(AppPaths paths) async {
    try {
      final file = File('${paths.supportDir.path}/profile.json');
      if (!await file.exists()) {
        return '';
      }
      final raw = jsonDecode(await file.readAsString());
      if (raw is Map && raw['stationId'] is String) {
        return raw['stationId'] as String;
      }
    } catch (_) {
      // A missing or damaged profile simply has no station number to mask.
    }
    return '';
  }
}
