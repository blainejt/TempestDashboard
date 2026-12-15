// Tempest Console
// FB Changed (20261212): created this file. It writes a small rotating log and
// masks every secret that passes through it. No token or key reaches the disk.

import 'dart:async';
import 'dart:io';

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
