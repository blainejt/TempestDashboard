// Tempest Console
// FB Changed (20261226): created this file. It holds a named latitude and
// longitude the user can pick on location tiles, with range and name checks.

/// True when [value] is a finite latitude from -90 to 90.
bool isValidLatitude(double value) {
  return value.isFinite && value >= -90 && value <= 90;
}

/// True when [value] is a finite longitude from -180 to 180.
bool isValidLongitude(double value) {
  return value.isFinite && value >= -180 && value <= 180;
}

/// True for a safe saved location id, which becomes part of a tile option.
bool isValidSavedLocationId(String value) {
  return RegExp(r'^[a-z0-9][a-z0-9_-]{0,31}$').hasMatch(value);
}

/// The name check for a saved location. Returns a plain message, or null when
/// the name is 1 to 40 characters and no other saved location has that name
/// ignoring case. [ignoreId] lets an entry keep its own name when edited.
String? savedLocationNameError(
  String name,
  Iterable<SavedLocation> existing, {
  String? ignoreId,
}) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) {
    return 'Enter a location name.';
  }
  if (trimmed.length > 40) {
    return 'The location name must be 40 characters or less.';
  }
  final folded = trimmed.toLowerCase();
  for (final location in existing) {
    if (ignoreId != null && location.id == ignoreId) {
      continue;
    }
    if (location.name.trim().toLowerCase() == folded) {
      return 'A saved location already has that name.';
    }
  }
  return null;
}

/// A named latitude and longitude saved in the profile.
class SavedLocation {
  const SavedLocation({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
  });

  final String id;
  final String name;
  final double latitude;
  final double longitude;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
      };

  /// Reads a saved location. A bad entry returns null so the profile loader can
  /// drop it without losing the other entries.
  static SavedLocation? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      return null;
    }
    final id = raw['id'];
    final name = raw['name'];
    final latitude = raw['latitude'];
    final longitude = raw['longitude'];
    if (id is! String || !isValidSavedLocationId(id)) {
      return null;
    }
    if (name is! String) {
      return null;
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 40) {
      return null;
    }
    if (latitude is! num || longitude is! num) {
      return null;
    }
    final lat = latitude.toDouble();
    final lon = longitude.toDouble();
    if (!isValidLatitude(lat) || !isValidLongitude(lon)) {
      return null;
    }
    return SavedLocation(
      id: id,
      name: trimmed,
      latitude: lat,
      longitude: lon,
    );
  }
}
