// Tempest Console
// FB Changed (20261212): created this file. It writes a small rotating log and
// masks every secret that passes through it. No token or key reaches the disk.

import 'dart:async';
// FB Changed (20261221): recentLines decodes the tail of the log file.
import 'dart:convert';
import 'dart:io';

// FB Changed (20261228): the tile list at the start of Tempest station data log
// lines. The socket and the controller share it, so a report shows which tiles
// a station fetch or socket error belongs to. This constant is new.
// FB Changed (20261228): the shared tile label is a short plain name now. The
// socket, the client and the controller use this one text, so every station
// log line names the Tempest station tiles. The old lines are kept, commented,
// for history.
// const String tempestStationTilesLogLabel =
//     'Tempest station tiles (Temperature, Wind, Rain, Lightning, Pressure)';
const String tempestStationTilesLogLabel = 'Tempest station tiles';

class AppLog {
  AppLog._();

  static final AppLog instance = AppLog._();

  File? _file;
  int _bytes = 0;
  final List<String> _pending = <String>[];
  bool _writing = false;

  static const int _maxBytes = 1024 * 1024;
  static const int _keepFiles = 3;

  static final RegExp _secret = RegExp(
    r'(token|apikey|api_key|key|password)(=|%3D)([^&\s]+)',
    caseSensitive: false,
  );

  void attach(Directory logsDir) {
    // FB Changed (20261215): the log file uses the Tempest Dashboard name now.
    // The old file name is kept, commented, for history.
    // _file = File('${logsDir.path}/tempest_console.log');
    _file = File('${logsDir.path}/tempest_dashboard.log');
    try {
      if (_file!.existsSync()) {
        _bytes = _file!.lengthSync();
      }
    } on FileSystemException {
      _bytes = 0;
    }
  }

  // FB Changed (20261221): reads a small safe tail of the log for a saved
  // error report. It returns at most [maxLines] lines and [maxBytes] bytes,
  // keeps the newest lines, masks secrets and returns an empty list on any
  // read error, so a missing log never stops a report.
  Future<List<String>> recentLines({
    int maxLines = 50,
    int maxBytes = 8 * 1024,
  }) async {
    final file = _file;
    if (file == null || maxLines <= 0 || maxBytes <= 0) {
      return const <String>[];
    }
    RandomAccessFile? handle;
    try {
      if (!await file.exists()) {
        return const <String>[];
      }
      final length = await file.length();
      if (length <= 0) {
        return const <String>[];
      }
      final start = length > maxBytes ? length - maxBytes : 0;
      handle = await file.open();
      await handle.setPosition(start);
      final bytes = await handle.read(length - start);
      var text = utf8.decode(bytes, allowMalformed: true);
      if (start > 0) {
        final firstBreak = text.indexOf('\n');
        if (firstBreak >= 0) {
          text = text.substring(firstBreak + 1);
        }
      }
      final lines = text
          .split('\n')
          .map((line) => line.replaceAll('\r', ''))
          .where((line) => line.trim().isNotEmpty)
          .map(mask)
          .toList();
      if (lines.length > maxLines) {
        return lines.sublist(lines.length - maxLines);
      }
      return lines;
    } catch (_) {
      return const <String>[];
    } finally {
      try {
        await handle?.close();
      } catch (_) {
        // A log handle that cannot close must not stop the app.
      }
    }
  }

  void info(String message) => _write('INFO', message);

  void warn(String message) => _write('WARN', message);

  void error(String message, [Object? error, StackTrace? stack]) {
    final buffer = StringBuffer(message);
    if (error != null) {
      buffer.write(' | $error');
    }
    if (stack != null) {
      buffer.write('\n$stack');
    }
    _write('ERROR', buffer.toString());
  }

  String mask(String input) =>
      input.replaceAllMapped(_secret, (match) => '${match.group(1)}=***');

  void _write(String level, String message) {
    final now = DateTime.now().toUtc().toIso8601String();
    final line = '$now [$level] ${mask(message)}';
    _pending.add(line);
    if (!_writing) {
      unawaited(_drain());
    }
  }

  Future<void> _drain() async {
    _writing = true;
    try {
      while (_pending.isNotEmpty) {
        final line = _pending.removeAt(0);
        final file = _file;
        if (file == null) {
          continue;
        }
        final data = '$line\n';
        try {
          await file.writeAsString(data, mode: FileMode.append, flush: false);
          _bytes += data.length;
          if (_bytes > _maxBytes) {
            await _rotate(file);
          }
        } on FileSystemException {
          // A log that cannot be written must not stop the app.
        }
      }
    } finally {
      _writing = false;
    }
  }

  Future<void> _rotate(File file) async {
    try {
      for (int i = _keepFiles - 1; i >= 1; i--) {
        final oldFile = File('${file.path}.$i');
        if (await oldFile.exists()) {
          await oldFile.rename('${file.path}.${i + 1}');
        }
      }
      if (await file.exists()) {
        await file.rename('${file.path}.1');
      }
      await file.create();
      _bytes = 0;
    } on FileSystemException {
      _bytes = 0;
    }
  }
}
