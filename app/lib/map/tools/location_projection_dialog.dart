import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import '../../app/landmark_services_provider.dart';
import '../../l10n/app_localizations.dart';
import '../../settings/settings_model.dart';
import '../../settings/settings_service.dart';
import '../map_crosshair.dart';
import '../map_focus.dart';
import 'location_projection.dart';
import 'map_tool.dart';
import 'map_tool_dialog.dart';
import 'map_tool_icon.dart';

Future<void> showLocationProjection(BuildContext context, ProviderContainer container) async {
  final origin = container.read(mapCrosshairProvider);
  final labels = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  if (origin == null) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(labels.projectionMapNotReady)));
    return;
  }
  final services = container.read(landmarkServicesProvider);
  final folder = container.read(markerGroupFoldersProvider).unsorted;
  final focus = container.read(mapFocusProvider.notifier);
  final unit = switch (container.read(settingsServiceProvider).value.units.distance) {
    DistanceUnit.feet ||
    DistanceUnit.imperial ||
    DistanceUnit.englishFeetMiles ||
    DistanceUnit.englishDecimalMiles ||
    DistanceUnit.englishFeetYardsMiles ||
    DistanceUnit.englishChains ||
    DistanceUnit.nauticalFeet => ProjectionDistanceUnit.feet,
    DistanceUnit.miles => ProjectionDistanceUnit.miles,
    DistanceUnit.kilometers => ProjectionDistanceUnit.kilometers,
    DistanceUnit.nautical || DistanceUnit.nauticalMeters => ProjectionDistanceUnit.nauticalMiles,
    _ => ProjectionDistanceUnit.meters,
  };
  await showMapToolDialog<void>(
    context,
    barrierDismissible: false,
    builder: (_) => LocationProjectionDialog(
      origin: origin,
      unit: unit,
      onSubmit: (projection, name) async {
        await saveLocationProjection(services, projection, origin, folder: folder, name: name);
        if (projection.mode.hasDistance && projection.mode.hasBearing) {
          focus.focus(projection.endpoint(origin));
        }
      },
    ),
  );
}

class LocationProjectionDialog extends StatefulWidget {
  const LocationProjectionDialog({
    super.key,
    required this.origin,
    required this.onSubmit,
    this.unit = ProjectionDistanceUnit.meters,
  });

  final LatLng origin;
  final ProjectionDistanceUnit unit;
  final Future<void> Function(LocationProjection projection, String name) onSubmit;

  @override
  State<LocationProjectionDialog> createState() => _LocationProjectionDialogState();
}

class _LocationProjectionDialogState extends State<LocationProjectionDialog> {
  var _mode = ProjectionMode.distance;
  final _inputFocus = FocusNode();
  late var _unit = widget.unit;
  late final _distance = TextEditingController(text: _number(100 / _unit.factor));
  final _bearing = TextEditingController(text: '0');
  final _combined = TextEditingController();
  bool _single = false;
  bool _busy = false;
  bool _invalid = false;
  bool _saveFailed = false;

  static String _number(double value) => value.toStringAsFixed(8).replaceFirst(RegExp(r'\.?0+$'), '');

  @override
  void dispose() {
    _inputFocus.dispose();
    _distance.dispose();
    _bearing.dispose();
    _combined.dispose();
    super.dispose();
  }

  LocationProjection? _request() {
    if (_single) return parseProjectionText(_combined.text, _mode, _unit);
    final request = LocationProjection(
      mode: _mode,
      distanceMeters: (projectionNumber(_distance.text) ?? double.nan) * _unit.factor,
      bearingDegrees: projectionNumber(_bearing.text) ?? double.nan,
    );
    return request.valid ? request : null;
  }

  String _text(LocationProjection request, String language) => [
    if (_mode.hasDistance) '${_number(request.distanceMeters / _unit.factor)} ${_unit.label(language)}',
    if (_mode.hasBearing) '${_number(request.bearingDegrees)}°',
  ].join(' / ');

  void _edit(VoidCallback change) => setState(() {
    change();
    _invalid = false;
    _saveFailed = false;
  });

  Future<void> _submit() async {
    if (_busy) return;
    final request = _request();
    if (request == null) {
      setState(() => _invalid = true);
      return;
    }
    setState(() {
      _busy = true;
      _saveFailed = false;
    });
    try {
      final labels = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
      final suffix = _mode.reversed ? ' (${labels.projectionReverseBearing})' : '';
      await widget.onSubmit(request, '${_text(request, labels.localeName)}$suffix');
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _saveFailed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    final titles = {
      ProjectionMode.distance: t.projectionDistance,
      ProjectionMode.bearing: t.projectionBearing,
      ProjectionMode.reverseBearing: t.projectionReverseBearing,
      ProjectionMode.distanceBearing: '${t.projectionDistance} / ${t.projectionBearing}',
      ProjectionMode.distanceReverseBearing: '${t.projectionDistance} / ${t.projectionReverseBearing}',
    };
    Widget input(String key, TextEditingController controller, String label, {bool first = false}) => TextField(
      key: Key(key),
      controller: controller,
      enabled: !_busy,
      autofocus: first,
      focusNode: first ? _inputFocus : null,
      style: MapToolDialog.bodyText,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submit(),
      onChanged: (_) => _edit(() {}),
      decoration: InputDecoration(
        isDense: true,
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.never,
        border: const UnderlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      ),
    );
    return PopScope(
      canPop: !_busy,
      child: MapToolDialog(
        key: const Key('location_projection_dialog'),
        onLayout: () {
          if (mounted) MapToolDialog.revealFocusedInput(_inputFocus);
        },
        title: Row(
          children: [
            const MapToolIcon(tool: MapTool.projectLocation, color: MapToolDialog.ink),
            const SizedBox(width: 16),
            Flexible(child: Text(t.mapToolProjectLocation)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 21.6,
              child: Text(t.projectionCriteria, style: MapToolDialog.bodyText.copyWith(color: MapToolDialog.accent)),
            ),
            RadioGroup<ProjectionMode>(
              groupValue: _mode,
              onChanged: (mode) {
                if (_busy || mode == null) return;
                final request = _request();
                if (_single && request == null) {
                  setState(() => _invalid = true);
                  return;
                }
                _edit(() {
                  if (_single && request != null) {
                    if (_mode.hasDistance) _distance.text = _number(request.distanceMeters / _unit.factor);
                    if (_mode.hasBearing) _bearing.text = _number(request.bearingDegrees);
                  }
                  _mode = mode;
                  if (_single) {
                    _combined.text = [
                      if (_mode.hasDistance) '${_distance.text} ${_unit.label(t.localeName)}',
                      if (_mode.hasBearing) '${_bearing.text}°',
                    ].join(' / ');
                  }
                });
              },
              child: Column(
                children: [
                  for (final mode in ProjectionMode.values)
                    RadioListTile<ProjectionMode>(
                      key: Key('projection_mode_${mode.name}'),
                      value: mode,
                      enabled: !_busy,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      title: Text(titles[mode]!, style: MapToolDialog.bodyText),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (_single)
              input('projection_combined', _combined, titles[_mode]!, first: true)
            else ...[
              if (_mode.hasDistance)
                Row(
                  children: [
                    Expanded(child: input('projection_distance', _distance, t.projectionDistance, first: true)),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 60,
                      child: DropdownButton<ProjectionDistanceUnit>(
                        key: const Key('projection_unit'),
                        isExpanded: true,
                        value: _unit,
                        items: [
                          for (final unit in ProjectionDistanceUnit.values)
                            DropdownMenuItem(value: unit, child: Text(unit.label(t.localeName))),
                        ],
                        onChanged: _busy
                            ? null
                            : (unit) {
                                if (unit == null) return;
                                _edit(() {
                                  final value = projectionNumber(_distance.text);
                                  if (value != null && value.isFinite) {
                                    _distance.text = _number(value * _unit.factor / unit.factor);
                                  }
                                  _unit = unit;
                                });
                              },
                      ),
                    ),
                  ],
                ),
              if (_mode.hasBearing)
                Row(
                  children: [
                    Expanded(
                      child: input(
                        'projection_bearing',
                        _bearing,
                        _mode.reversed ? t.projectionReverseBearing : t.projectionBearing,
                        first: !_mode.hasDistance,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text('°', style: MapToolDialog.bodyText),
                    ),
                  ],
                ),
            ],
            const SizedBox(height: 16),
            CheckboxListTile(
              key: const Key('projection_single'),
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(t.projectionSingleField, style: MapToolDialog.bodyText),
              value: _single,
              onChanged: _busy
                  ? null
                  : (value) {
                      final request = _request();
                      if (request == null) {
                        if (value == false) {
                          _edit(() => _single = false);
                        } else {
                          setState(() => _invalid = true);
                        }
                        return;
                      }
                      _edit(() {
                        if (value == true) {
                          _combined.text = _text(request, t.localeName);
                        } else {
                          if (_mode.hasDistance) _distance.text = _number(request.distanceMeters / _unit.factor);
                          if (_mode.hasBearing) _bearing.text = _number(request.bearingDegrees);
                        }
                        _single = value!;
                      });
                    },
            ),
            if (_mode.hasBearing) Text(t.projectionNorthHint, style: Theme.of(context).textTheme.bodySmall),
            if (!_mode.hasDistance) Text(t.projectionGuideHint, style: Theme.of(context).textTheme.bodySmall),
            if (_invalid)
              Text(
                t.projectionInvalid,
                key: const Key('projection_error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (_saveFailed) Text(t.projectionSaveFailed, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
        actions: [
          MapToolDialog.action(t.cancel, _busy ? null : () => Navigator.of(context).pop()),
          MapToolDialog.action(
            _busy ? t.projectionSaving : t.projectionGo,
            _busy ? null : _submit,
            key: const Key('projection_go'),
          ),
        ],
      ),
    );
  }
}
