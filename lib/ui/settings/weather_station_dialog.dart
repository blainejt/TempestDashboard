// Tempest Console
// FB Changed (20261226): created this dialog. It adds or edits a weather station
// account: brand, model, name and the credential fields the model needs. The
// credential is a secret field with show/hide and copy; it is never logged.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/weather_station_source.dart';
import '../../state/app_controller.dart';

/// Opens the add or edit weather station dialog. Returns true when the account
/// was saved. [existing] null adds a new account; a value edits that account.
Future<bool?> showWeatherStationDialog(
  BuildContext context,
  AppController controller, {
  WeatherStationSource? existing,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _WeatherStationDialog(
      controller: controller,
      existing: existing,
    ),
  );
}

class _WeatherStationDialog extends StatefulWidget {
  const _WeatherStationDialog({required this.controller, this.existing});

  final AppController controller;
  final WeatherStationSource? existing;

  @override
  State<_WeatherStationDialog> createState() => _WeatherStationDialogState();
}

class _WeatherStationDialogState extends State<_WeatherStationDialog> {
  final TextEditingController _label = TextEditingController();
  final Map<String, TextEditingController> _credentials =
      <String, TextEditingController>{};
  final Map<String, bool> _obscured = <String, bool>{};
  late String _brand;
  late String _model;
  bool _saving = false;
  String? _error;

  List<String> get _brands {
    final result = <String>[];
    for (final spec in weatherStationModels) {
      if (!result.contains(spec.brand)) {
        result.add(spec.brand);
      }
    }
    return result;
  }

  String _brandLabel(String brand) {
    for (final spec in weatherStationModels) {
      if (spec.brand == brand) {
        return spec.brandLabel;
      }
    }
    return brand;
  }

  List<WeatherStationModelSpec> _modelsFor(String brand) {
    return weatherStationModels
        .where((spec) => spec.brand == brand)
        .toList(growable: false);
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _brand = existing?.brand ?? weatherStationModels.first.brand;
    final models = _modelsFor(_brand);
    _model = existing?.model ??
        (models.isEmpty ? weatherStationModels.first.model : models.first.model);
    _label.text = existing?.label ?? '';
    _syncCredentialControllers();
  }

  void _syncCredentialControllers() {
    final spec = weatherStationModelFor(_brand, _model);
    final wanted = <String>{
      if (spec != null) ...spec.credentials.map((field) => field.id),
    };
    final remove = _credentials.keys
        .where((id) => !wanted.contains(id))
        .toList();
    for (final id in remove) {
      _credentials.remove(id)?.dispose();
      _obscured.remove(id);
    }
    if (spec == null) {
      return;
    }
    for (final field in spec.credentials) {
      _credentials.putIfAbsent(field.id, TextEditingController.new);
      _obscured.putIfAbsent(field.id, () => field.secret);
    }
  }

  @override
  void dispose() {
    _label.dispose();
    for (final controller in _credentials.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final spec = weatherStationModelFor(_brand, _model);
    if (spec == null) {
      setState(() => _error = 'Choose a supported weather station model.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final label = _label.text.trim();
      final existing = widget.existing;
      if (existing == null) {
        final credentials = <String, String>{
          for (final field in spec.credentials)
            field.id: (_credentials[field.id]?.text ?? '').trim(),
        };
        await widget.controller.addWeatherStation(
          brand: _brand,
          model: _model,
          label: label,
          credentials: credentials,
        );
      } else {
        final credentials = <String, String>{};
        var anyCredential = false;
        for (final field in spec.credentials) {
          final value = (_credentials[field.id]?.text ?? '').trim();
          if (value.isNotEmpty) {
            credentials[field.id] = value;
            anyCredential = true;
          }
        }
        await widget.controller.updateWeatherStation(
          existing.id,
          label: label,
          credentials: anyCredential ? credentials : null,
        );
      }
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on WeatherStationSourceException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _error = error.message;
      });
    } on FormatException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _error = 'The weather station did not save.';
      });
    }
  }

  Future<void> _copyValue(String value) async {
    if (value.trim().isEmpty) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: value.trim()));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Value copied')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final spec = weatherStationModelFor(_brand, _model);
    final models = _modelsFor(_brand);
    final existing = widget.existing;
    return AlertDialog(
      title: Text(existing == null ? 'Add weather station' : 'Edit weather station'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DropdownButtonFormField<String>(
                key: const Key('weather-station-brand'),
                initialValue: _brand,
                decoration: const InputDecoration(
                  labelText: 'Brand',
                  isDense: true,
                ),
                items: <DropdownMenuItem<String>>[
                  for (final brand in _brands)
                    DropdownMenuItem<String>(
                      value: brand,
                      child: Text(_brandLabel(brand)),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value == null) {
                          return;
                        }
                        setState(() {
                          _brand = value;
                          final next = _modelsFor(value);
                          _model = next.isEmpty
                              ? weatherStationModels.first.model
                              : next.first.model;
                          _syncCredentialControllers();
                          _error = null;
                        });
                      },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: const Key('weather-station-model'),
                initialValue: _model,
                decoration: const InputDecoration(
                  labelText: 'Model',
                  isDense: true,
                ),
                items: <DropdownMenuItem<String>>[
                  for (final item in models)
                    DropdownMenuItem<String>(
                      value: item.model,
                      child: Text(item.modelLabel),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value == null) {
                          return;
                        }
                        setState(() {
                          _model = value;
                          _syncCredentialControllers();
                          _error = null;
                        });
                      },
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('weather-station-name'),
                controller: _label,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  hintText: 'Home',
                  isDense: true,
                ),
              ),
              if (spec != null)
                for (final field in spec.credentials) ...<Widget>[
                  const SizedBox(height: 8),
                  TextField(
                    key: Key('weather-station-field-${field.id}'),
                    controller: _credentials[field.id],
                    enabled: !_saving,
                    obscureText: field.secret && (_obscured[field.id] ?? true),
                    decoration: InputDecoration(
                      labelText: field.label,
                      hintText: existing == null
                          ? field.hint
                          : 'Leave empty to keep the saved value',
                      isDense: true,
                      suffixIcon: field.secret
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                IconButton(
                                  key: Key(
                                    'weather-station-toggle-${field.id}',
                                  ),
                                  tooltip: (_obscured[field.id] ?? true)
                                      ? 'Show'
                                      : 'Hide',
                                  onPressed: () => setState(() {
                                    _obscured[field.id] =
                                        !(_obscured[field.id] ?? true);
                                  }),
                                  icon: Icon(
                                    (_obscured[field.id] ?? true)
                                        ? Icons.visibility
                                        : Icons.visibility_off,
                                    size: 18,
                                  ),
                                ),
                                IconButton(
                                  key: Key('weather-station-copy-${field.id}'),
                                  tooltip: 'Copy',
                                  onPressed: () => _copyValue(
                                    _credentials[field.id]?.text ?? '',
                                  ),
                                  icon: const Icon(Icons.copy, size: 18),
                                ),
                              ],
                            )
                          : null,
                    ),
                  ),
                ],
              if (_error != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  key: const Key('weather-station-error'),
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
              if (_saving) ...<Widget>[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('weather-station-cancel'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('weather-station-submit'),
          onPressed: _saving ? null : _save,
          child: Text(existing == null ? 'Add' : 'Save'),
        ),
      ],
    );
  }
}
