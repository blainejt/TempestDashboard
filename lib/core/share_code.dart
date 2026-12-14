// Tempest Console
// FB Changed (20261212): created this file. It packs a theme or layout into a
// WX1 code and unpacks it again. Size and shape are checked before use.

import 'dart:convert';
import 'dart:io';

class ShareCodeException implements Exception {
  ShareCodeException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ShareCode {
  static const String prefix = 'WX1.';
  static const int maxJsonBytes = 16 * 1024;
  static const int maxCodeBytes = 32 * 1024;

  static String encode(Map<String, dynamic> document) {
    final json = jsonEncode(document);
    final bytes = utf8.encode(json);
    if (bytes.length > maxJsonBytes) {
      throw ShareCodeException('Document is too large to share.');
    }
    final packed = zlib.encode(bytes);
    return '$prefix${base64Url.encode(packed).replaceAll('=', '')}';
  }

  static Map<String, dynamic> decode(String code) {
    final trimmed = code.trim();
    if (!trimmed.startsWith(prefix)) {
      throw ShareCodeException('This is not a WX1 code.');
    }
    if (trimmed.length > maxCodeBytes) {
      throw ShareCodeException('The code is too long.');
    }
    final payload = trimmed.substring(prefix.length);
    try {
      final padded = payload.padRight((payload.length + 3) ~/ 4 * 4, '=');
      final packed = base64Url.decode(padded);
      final bytes = zlib.decode(packed);
      if (bytes.length > maxJsonBytes) {
        throw ShareCodeException('The decoded document is too large.');
      }
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw ShareCodeException('The code does not hold an object.');
      }
      return decoded;
    } on FormatException {
      throw ShareCodeException('The code is damaged.');
    } on ShareCodeException {
      rethrow;
    } catch (_) {
      throw ShareCodeException('The code could not be read.');
    }
  }
}
