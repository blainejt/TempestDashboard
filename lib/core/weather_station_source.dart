// Tempest Console
// FB Changed (20261226): created this file. It holds the weather station brand
// and model list, the credential fields each model needs, and the saved
// weather station account record. No secret value is stored here.

/// One field the user must fill to add a station account of a model.
class WeatherStationCredentialField {
  const WeatherStationCredentialField({
    required this.id,
    required this.label,
    this.hint = '',
    this.secret = false,
  });

  final String id;
  final String label;
  final String hint;
  final bool secret;
}

/// One weather station brand and model choice shown when adding an account.
class WeatherStationModelSpec {
  const WeatherStationModelSpec({
    required this.brand,
    required this.brandLabel,
    required this.model,
    required this.modelLabel,
    required this.credentials,
  });

  final String brand;
  final String brandLabel;
  final String model;
  final String modelLabel;
  final List<WeatherStationCredentialField> credentials;
}

// FB Changed (20261226): model ids shared by the client and the catalog. The
// official Tempest API v1.0 reference lists two model API groups, Tempest Home
// and TempestOne. Official docs do not give a device type value that tells one
// model from the other, so each model is its own entry here and uses its own
// station list endpoint.
const String tempestHomeModel = 'tempest_home';
const String tempestOneModel = 'tempest_one';

const List<WeatherStationModelSpec> weatherStationModels =
    <WeatherStationModelSpec>[
  WeatherStationModelSpec(
    brand: 'weatherflow',
    brandLabel: 'WeatherFlow',
    model: tempestHomeModel,
    modelLabel: 'Tempest Home',
    credentials: <WeatherStationCredentialField>[
      WeatherStationCredentialField(
        id: 'token',
        label: 'WeatherFlow token',
        hint: 'Tempest Web App: Settings > Data Authorizations > Create Token',
        secret: true,
      ),
    ],
  ),
  WeatherStationModelSpec(
    brand: 'weatherflow',
    brandLabel: 'WeatherFlow',
    model: tempestOneModel,
    modelLabel: 'Tempest One',
    credentials: <WeatherStationCredentialField>[
      WeatherStationCredentialField(
        id: 'token',
        label: 'TempestOne API key',
        hint: 'TempestOne API access key',
        secret: true,
      ),
    ],
  ),
];

/// The model entry for [brand] and [model], or null when unknown.
WeatherStationModelSpec? weatherStationModelFor(String brand, String model) {
  for (final spec in weatherStationModels) {
    if (spec.brand == brand && spec.model == model) {
      return spec;
    }
  }
  return null;
}

/// True for a safe account id. The id becomes part of a secret file name, so
/// paths, spaces and other unsafe characters are refused.
bool isValidStationSourceId(String value) {
  return RegExp(r'^[a-z0-9][a-z0-9_-]{0,31}$').hasMatch(value);
}

/// True for a safe credential field id, which also becomes part of a file name.
bool isValidCredentialFieldId(String value) {
  return RegExp(r'^[a-z][a-z0-9_]{0,23}$').hasMatch(value);
}

/// A saved weather station account. The credentials live in secret files.
class WeatherStationSource {
  const WeatherStationSource({
    required this.id,
    required this.brand,
    required this.model,
    required this.label,
  });

  final String id;
  final String brand;
  final String model;
  final String label;

  WeatherStationSource copyWith({String? label}) {
    return WeatherStationSource(
      id: id,
      brand: brand,
      model: model,
      label: label ?? this.label,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'brand': brand,
        'model': model,
        'label': label,
      };

  /// Reads a saved account. A bad entry returns null so the profile loader can
  /// drop it without losing the other accounts.
  static WeatherStationSource? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      return null;
    }
    final id = raw['id'];
    final brand = raw['brand'];
    final model = raw['model'];
    final label = raw['label'];
    if (id is! String || !isValidStationSourceId(id)) {
      return null;
    }
    if (brand is! String || model is! String) {
      return null;
    }
    if (weatherStationModelFor(brand, model) == null) {
      return null;
    }
    final trimmed = label is String ? label.trim() : '';
    if (trimmed.isEmpty || trimmed.length > 60) {
      return null;
    }
    return WeatherStationSource(
      id: id,
      brand: brand,
      model: model,
      label: trimmed,
    );
  }
}

/// A problem adding, changing or refreshing a weather station account. The
/// message is plain text and never holds a token or key.
class WeatherStationSourceException implements Exception {
  const WeatherStationSourceException(this.message);

  final String message;

  @override
  String toString() => message;
}
