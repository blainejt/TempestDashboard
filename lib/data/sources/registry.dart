// Tempest Console
// FB Changed (20261212): created this file. It reads the JSON source
// registries. Adapter names are checked against a fixed list, so a user file
// cannot ask the app to run an unknown kind of code.

import '../../core/json_read.dart';
import '../../core/validate.dart';

class LatLng {
  const LatLng(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

class LatLngBounds {
  const LatLngBounds({
    required this.south,
    required this.west,
    required this.north,
    required this.east,
  });

  final double south;
  final double west;
  final double north;
  final double east;

  bool contains(LatLng point) =>
      point.latitude >= south &&
      point.latitude <= north &&
      point.longitude >= west &&
      point.longitude <= east;

  static LatLngBounds? fromJson(Object? value) {
    if (value is! List || value.length != 4) {
      return null;
    }
    final numbers = value.whereType<num>().map((value) => value.toDouble()).toList();
    if (numbers.length != 4) {
      return null;
    }
    return LatLngBounds(
      west: numbers[0],
      south: numbers[1],
      east: numbers[2],
      north: numbers[3],
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'west': west,
        'south': south,
        'east': east,
        'north': north,
      };
}

class SourceSpec {
  SourceSpec({
    required this.id,
    required this.kind,
    required this.name,
    required this.adapter,
    required this.enabled,
    this.requiresKey = false,
    this.disabledReason,
    this.urlTemplate = '',
    this.layer,
    this.matrixSet,
    this.attribution = '',
    this.licence = '',
    this.licenceUrl = '',
    this.refreshSeconds = 300,
    this.frames = 1,
    this.frameStepMinutes = 5,
    this.bounds,
    this.options = const <String, dynamic>{},
  });

  final String id;
  final String kind;
  final String name;
  final String adapter;
  final bool enabled;
  final bool requiresKey;
  final String? disabledReason;
  final String urlTemplate;
  final String? layer;
  final String? matrixSet;
  final String attribution;
  final String licence;
  final String licenceUrl;
  final int refreshSeconds;
  final int frames;
  final int frameStepMinutes;
  final LatLngBounds? bounds;
  final Map<String, dynamic> options;

  static SourceSpec fromJson(Map<String, dynamic> json, String kind) {
    final read = JsonRead(json, 'source');
    final bounds = LatLngBounds.fromJson(json['bounds']);
    final options = json['options'];
    return SourceSpec(
      id: read.requireString('id'),
      kind: kind,
      name: read.stringOr('name', read.requireString('id')),
      adapter: read.requireString('adapter'),
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
      requiresKey: json['requiresKey'] is bool ? json['requiresKey'] as bool : false,
      disabledReason: read.optionalString('disabledReason'),
      urlTemplate: read.stringOr('urlTemplate', ''),
      layer: read.optionalString('layer'),
      matrixSet: read.optionalString('matrixSet'),
      attribution: read.stringOr('attribution', ''),
      licence: read.stringOr('licence', ''),
      licenceUrl: read.stringOr('licenceUrl', ''),
      refreshSeconds: read.intOr('refreshSeconds', 300),
      frames: read.intOr('frames', 1).clamp(1, 12),
      frameStepMinutes: read.intOr('frameStepMinutes', 5).clamp(1, 60),
      bounds: bounds,
      options: options is Map<String, dynamic> ? options : const <String, dynamic>{},
    );
  }
}

class SourceRegistry {
  SourceRegistry({required this.kind, required this.sources});

  final String kind;
  final List<SourceSpec> sources;

  List<SourceSpec> get enabled =>
      sources.where((source) => source.enabled).toList(growable: false);

  static SourceRegistry fromJson(Map<String, dynamic> json) {
    final errors = validateSources(json);
    if (errors.isNotEmpty) {
      throw FormatException(errors.join('; '));
    }
    final kind = json['kind'] as String;
    final list = <SourceSpec>[];
    final raw = json['sources'];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map<String, dynamic>) {
          list.add(SourceSpec.fromJson(item, kind));
        }
      }
    }
    return SourceRegistry(kind: kind, sources: list);
  }

  SourceSpec? byId(String id) {
    for (final source in sources) {
      if (source.id == id) {
        return source;
      }
    }
    return null;
  }
}
