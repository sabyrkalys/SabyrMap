import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import '../../app/landmark_services_provider.dart';
import '../../l10n/app_localizations.dart';
import '../../landmarks/models/landmark_file.dart';
import '../../navigation/measure/measure_controller.dart';
import '../../navigation/measure/measure_segment.dart';
import '../../navigation/measure/measure_state.dart';
import '../../navigation/measure/measurement_object.dart';
import '../../settings/settings_service.dart';
import '../geo_utils.dart';
import '../map_crosshair.dart';
import '../map_focus.dart';
import '../map_target.dart';
import 'map_tool_dialog.dart';

Future<void> openMeasurement(
  BuildContext context,
  ProviderContainer container,
  MeasureMode mode, {
  VoidCallback? onStarted,
  LatLng? initialCenter,
}) async {
  final services = container.read(landmarkServicesProvider);
  final controller = services.measureController;
  if (controller.state.saving) return;
  final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  final origin = initialCenter ?? container.read(mapCrosshairProvider);
  if (origin == null) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t.projectionMapNotReady)));
    return;
  }
  if (mode == MeasureMode.slope) services.demManager.invalidate();
  container.read(crosshairMenuOpenProvider.notifier).close();
  onStarted?.call();
  final base = mode == MeasureMode.distance ? t.mapToolMeasure : t.mapToolSlope;
  final names = services.index.items.map((item) => item.name).toSet();
  var number = 1;
  while (names.contains('$base $number')) {
    number++;
  }
  if (controller.state.hasMeasurement) {
    if (controller.state.mode == mode) {
      controller.reopen();
      if (mode == MeasureMode.slope && controller.state.points.any((p) => elevationMeters(p) == null)) {
        await controller.changeMode(mode, name: controller.state.name);
      }
    } else {
      await controller.changeMode(mode, name: '$base $number');
    }
  } else {
    await controller.start(
      mode,
      LandmarkLocation(latitude: origin.latitude, longitude: origin.longitude),
      name: '$base $number',
    );
  }
}

Future<void> saveMeasurement(BuildContext context, ProviderContainer container) async {
  final services = container.read(landmarkServicesProvider);
  final controller = services.measureController;
  if (controller.state.saving || controller.state.busy || controller.state.points.length < 2) return;
  final before = controller.state;
  final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  final messenger = ScaffoldMessenger.maybeOf(context);
  final name = before.mode == MeasureMode.distance
      ? before.name
      : await showDialog<String>(
          context: context,
          builder: (_) => _MeasurementName(initial: before.name),
        );
  if (name == null || !identical(controller.state, before)) return;
  if (name != before.name) controller.rename(name);
  final folder = container.read(markerGroupFoldersProvider).unsorted;
  try {
    await controller.save((snapshot) async {
      final object = snapshot.toTrackObject();
      final path = await services.compositeCreation.createObject(
        object.withUserMetadata(object.userMetadata.withEntries({'name': name})),
        targetFolder: folder,
      );
      services.onScreen.show(path);
      return path;
    });
  } catch (_) {
    if (messenger case final state? when state.mounted) {
      state.showSnackBar(SnackBar(content: Text(t.measurementSaveFailed)));
    }
  }
}

Future<void> showMeasurementHelp(BuildContext context) => showMapToolDialog<void>(
  context,
  builder: (context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    return MapToolDialog(
      title: Text(t.measurementHelpTitle),
      content: Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text(t.measurementHelpContent)),
      actions: [MapToolDialog.action(t.close, () => Navigator.pop(context))],
    );
  },
);

Future<void> clearMeasurement(BuildContext context, MeasureController controller) async {
  if (controller.state.saving) return;
  final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(t.measurementClearQuestion),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancel)),
        TextButton(
          key: const Key('measurement_clear_confirm'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(t.measurementClear),
        ),
      ],
    ),
  );
  if (confirmed == true) controller.clear();
}

Future<void> showMeasurementPositions(BuildContext context, ProviderContainer container) async {
  final controller = container.read(landmarkServicesProvider).measureController;
  final focus = container.read(mapFocusProvider.notifier);
  await showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
        final state = controller.state;
        final units = container.read(settingsServiceProvider).value.units;
        String heightText(int i, LandmarkLocation point) {
          final height = elevationMeters(point);
          if (height == null) return t.measurementNoElevation;
          return '${formatElevation(height, units, languageCode: t.localeName)} · ${state.manualHeights.contains(i) ? t.measurementHeightManual : t.measurementHeightDem}';
        }

        return AlertDialog(
          scrollable: true,
          title: Text(t.measurementPositions),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, point) in state.points.indexed)
                  ListTile(
                    key: Key('measurement_point_$i'),
                    title: Text('${t.routingPosition} ${i + 1}'),
                    subtitle: Text(
                      '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}'
                      '${state.mode == MeasureMode.slope ? '\n${heightText(i, point)}' : ''}',
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      focus.focus(LatLng(point.latitude, point.longitude));
                    },
                    trailing: state.mode == MeasureMode.slope
                        ? IconButton(
                            key: Key('measurement_height_$i'),
                            tooltip: t.measurementEditHeight,
                            onPressed: state.busy || state.saving
                                ? null
                                : () async {
                                    final original = controller.state;
                                    final edit = await showDialog<({double? meters})>(
                                      context: context,
                                      builder: (_) => _MeasurementHeight(initial: elevationMeters(point)),
                                    );
                                    if (edit != null && identical(controller.state, original)) {
                                      controller.setElevation(i, edit.meters);
                                    }
                                  },
                            icon: const Icon(Icons.height),
                          )
                        : null,
                  ),
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t.close))],
        );
      },
    ),
  );
}

class _MeasurementName extends StatefulWidget {
  const _MeasurementName({required this.initial});
  final String initial;
  @override
  State<_MeasurementName> createState() => _MeasurementNameState();
}

class _MeasurementNameState extends State<_MeasurementName> {
  late final _name = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    void submit() {
      final name = _name.text.trim();
      Navigator.pop(context, name.isEmpty ? widget.initial : name);
    }

    return AlertDialog(
      scrollable: true,
      title: Text(t.measurementSave),
      content: TextField(
        key: const Key('measurement_name'),
        controller: _name,
        maxLength: 255,
        onSubmitted: (_) => submit(),
        decoration: InputDecoration(labelText: t.mapSearchName),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        TextButton(key: const Key('measurement_save_confirm'), onPressed: submit, child: Text(t.measurementSave)),
      ],
    );
  }
}

class _MeasurementHeight extends StatefulWidget {
  const _MeasurementHeight({this.initial});
  final double? initial;
  @override
  State<_MeasurementHeight> createState() => _MeasurementHeightState();
}

class _MeasurementHeightState extends State<_MeasurementHeight> {
  late final _height = TextEditingController(text: widget.initial?.toStringAsFixed(3) ?? '');
  bool _invalid = false;
  @override
  void dispose() {
    _height.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    void submit() {
      final height = parseMeasurementElevation(_height.text);
      if (height == null) {
        setState(() => _invalid = true);
        return;
      }
      Navigator.pop(context, (meters: height));
    }

    return AlertDialog(
      scrollable: true,
      title: Text(t.measurementEditHeight),
      content: TextField(
        key: const Key('measurement_height_input'),
        controller: _height,
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        onSubmitted: (_) => submit(),
        decoration: InputDecoration(
          labelText: t.measurementHeightMeters,
          errorText: _invalid ? t.measurementHeightInvalid : null,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, (meters: null)), child: Text(t.measurementClear)),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancel)),
        TextButton(key: const Key('measurement_height_confirm'), onPressed: submit, child: Text(t.measurementApply)),
      ],
    );
  }
}
