// Tempest Console
// FB Changed (20261212): created this file. It reads JSON fields with a clear
// message when a file is wrong, instead of throwing a cast error.

class JsonRead {
  JsonRead(this.map, [this.where = 'document']);

  final Map<String, dynamic> map;
  final String where;

  Object? operator [](String key) => map[key];

  Map<String, dynamic> requireMap(String key) {
    final value = map[key];
    if (value is Map<String, dynamic>) {
      return value;
    }
    throw FormatException('$where: "$key" must be an object');
  }

  Map<String, dynamic>? optionalMap(String key) {
    final value = map[key];
    return value is Map<String, dynamic> ? value : null;
  }

  List<dynamic> requireList(String key) {
    final value = map[key];
    if (value is List) {
      return value;
    }
    throw FormatException('$where: "$key" must be a list');
  }

  List<dynamic> listOrEmpty(String key) {
    final value = map[key];
    return value is List ? value : const <dynamic>[];
  }

  String requireString(String key) {
    final value = map[key];
    if (value is String && value.isNotEmpty) {
      return value;
    }
    throw FormatException('$where: "$key" must be a non-empty string');
  }

  String stringOr(String key, String fallback) {
    final value = map[key];
    return value is String ? value : fallback;
  }

  String? optionalString(String key) {
    final value = map[key];
    return value is String && value.isNotEmpty ? value : null;
  }

  int requireInt(String key) {
    final value = map[key];
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.round();
    }
    throw FormatException('$where: "$key" must be a number');
  }

  int intOr(String key, int fallback) {
    final value = map[key];
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.round();
    }
    return fallback;
  }

  double requireDouble(String key) {
    final value = map[key];
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      final parsed = double.tryParse(value);
      if (parsed != null) {
        return parsed;
      }
    }
    throw FormatException('$where: "$key" must be a number');
  }

  double doubleOr(String key, double fallback) {
    final value = map[key];
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      return double.tryParse(value) ?? fallback;
    }
    return fallback;
  }

  bool boolOr(String key, bool fallback) {
    final value = map[key];
    return value is bool ? value : fallback;
  }
}
