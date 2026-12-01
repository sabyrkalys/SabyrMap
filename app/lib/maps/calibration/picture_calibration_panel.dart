import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:path/path.dart' as p;

import '../../app/landmark_services_provider.dart';
import '../../explorer/landmark_file_dialog.dart';
import '../../map/catalog/catalog_repository.dart';
import '../../map/map_focus.dart';
import '../../map/geo_utils.dart';
import '../../settings/settings_service.dart';
import '../../map/state/map_layers_controller.dart';
import '../../map/transfer/map_file_transfer.dart';
import '../../widgets/quick_entrance.dart';
import '../overlays/kml_overlay_parser.dart';
import 'calibration_point.dart';
import 'picture_calibration_request.dart';
import 'picture_corners.dart';

class PictureCalibrationPanel extends ConsumerStatefulWidget {
  const PictureCalibrationPanel({
    super.key,
    required this.path,
    required this.controller,
    required this.styleGeneration,
    required this.viewport,
  });

  final String path;
  final MapLibreMapController? controller;
  final int styleGeneration;
  final Size viewport;

  @override
  ConsumerState<PictureCalibrationPanel> createState() => _PictureCalibrationPanelState();
}

class _PictureCalibrationPanelState extends ConsumerState<PictureCalibrationPanel> {
  late final _services = ref.read(landmarkServicesProvider);
  late final String _source = 'picture-calibration-${identityHashCode(this)}';
  late final String _layer = '$_source-preview';
  final _points = List<LatLng?>.filled(4, null);
  List<LatLng> _initial = const [];
  List<LatLng> _displayed = const [];
  Future<void> _previewQueue = Future.value();
  int _previewVersion = 0;
  List<LatLng>? _previewCorners;
  ({MapLibreMapController controller, int generation})? _attached;
  ui.Image? _image;
  var _opacity = 0.6;
  bool _saving = false;
  bool _preparing = false;
  String? _error;

  String get _name => p.basenameWithoutExtension(widget.path);
  String get _pictureKey => p.relative(widget.path, from: _services.paths.appRoot);
  bool get _active => mounted && _initial.length == 4;
  bool get _allPointsSet => _points.every((point) => point != null);
  bool get _ready => _allPointsSet && validPictureCorners(_points.cast<LatLng>());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepare());
  }

  @override
  void didUpdateWidget(PictureCalibrationPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller == oldWidget.controller && widget.styleGeneration == oldWidget.styleGeneration) return;
    if (_initial.isEmpty) {
      if (!_preparing) unawaited(_prepare());
    } else {
      _queuePreview();
    }
  }

  Future<void> _prepare() async {
    final controller = widget.controller;
    if (controller == null || !mounted || _preparing) return;
    _preparing = true;
    try {
      final file = File(widget.path);
      final length = await file.length();
      if (length <= 0 || length > KmlOverlayParser.maxImageBytes) {
        throw const FormatException('Пустой файл или размер снимка превышает 32 МБ');
      }
      final buffer = await ui.ImmutableBuffer.fromFilePath(widget.path);
      try {
        await _decodeImage(buffer);
      } finally {
        buffer.dispose();
      }
      if (!mounted) return;

      final ratio = Platform.isAndroid || Platform.isIOS ? MediaQuery.devicePixelRatioOf(context) : 1.0;
      final center = widget.viewport.center(Offset.zero);
      final image = _image!;
      final scale = math.min(widget.viewport.width * .28 / image.width, widget.viewport.height * .28 / image.height);
      final x = image.width * scale / 2;
      final y = image.height * scale / 2;
      _initial = await Future.wait([
        for (final offset in [Offset(-x, -y), Offset(x, -y), Offset(x, y), Offset(-x, y)])
          controller.toLatLng(math.Point((center.dx + offset.dx) * ratio, (center.dy + offset.dy) * ratio)),
      ]);
      if (!mounted) return;
      final calibration = _services.calibrationController;
      final relative = calibration.savedPoints(_pictureKey);
      final saved = relative.isEmpty ? calibration.savedPoints(widget.path) : relative;
      if (saved.length == 4) {
        final corners = [for (final point in saved) LatLng(point.worldLat, point.worldLon)];
        if (validPictureCorners(corners)) _points.setAll(0, corners);
      }
      _displayed = _ready ? _points.cast<LatLng>().toList() : _initial;
      setState(() {});
      _queuePreview();
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error is FormatException ? error.message : 'Не удалось прочитать снимок');
    } finally {
      _preparing = false;
    }
  }

  Future<void> _decodeImage(ui.ImmutableBuffer buffer) async {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      // Keep the RGBA buffer comfortably below the KMZ input size limit.
      final divisor = math.max(1.0, math.max(descriptor.width, descriptor.height) / 2560);
      final codec = await descriptor.instantiateCodec(
        targetWidth: math.max(1, (descriptor.width / divisor).round()),
        targetHeight: math.max(1, (descriptor.height / divisor).round()),
      );
      try {
        final frame = await codec.getNextFrame();
        if (mounted) {
          _image?.dispose();
          _image = frame.image;
        } else {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  }

  void _queuePreview() {
    final controller = widget.controller;
    final image = _image;
    if (controller == null || image == null || !validPictureCorners(_displayed)) return;
    final generation = widget.styleGeneration;
    final corners = _displayed;
    final opacity = _opacity;
    final version = ++_previewVersion;
    final quad = LatLngQuad(topLeft: corners[0], topRight: corners[1], bottomRight: corners[2], bottomLeft: corners[3]);
    _previewQueue = _previewQueue.then((_) async {
      if (!mounted || version != _previewVersion || generation != widget.styleGeneration) return;
      try {
        if (_attached != (controller: controller, generation: generation)) {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
          if (!mounted || version != _previewVersion || generation != widget.styleGeneration) return;
          await controller.addImageSource(_source, png, quad);
          try {
            await controller.addRasterLayer(_source, _layer, RasterLayerProperties(rasterOpacity: opacity));
            _attached = (controller: controller, generation: generation);
          } on Exception {
            if (mounted && generation == widget.styleGeneration) await controller.removeSource(_source);
            rethrow;
          }
        } else {
          if (!identical(corners, _previewCorners)) await controller.updateImageSource(_source, null, quad);
          await controller.setLayerProperties(_layer, RasterLayerProperties(rasterOpacity: opacity));
        }
        _previewCorners = corners;
      } on Exception catch (error) {
        debugPrint('Picture calibration preview: $error');
      }
    });
  }

  void _putPoint(int index, LatLng point) {
    setState(() {
      _points[index] = point;
      final candidates = [for (var i = 0; i < 4; i++) _points[i] ?? _initial[i]];
      if (validPictureCorners(candidates)) _displayed = candidates;
    });
    _queuePreview();
  }

  void _pointAtCrosshair(int index) {
    final center = widget.controller?.cameraPosition?.target;
    if (center != null && _initial.length == 4) _putPoint(index, center);
  }

  Future<void> _tools() => showLandmarkFileDialog<void>(
    context,
    (dialog) => LandmarkFileDialog(
      title: 'Привязка изображения',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _points.length; i++)
            ListTile(
              leading: CircleAvatar(child: Text('${i + 1}')),
              title: Text('Местоположение ${i + 1}'),
              subtitle: Text(switch (_points[i]) {
                final point? => formatLocation(
                  point,
                  ref.read(settingsServiceProvider).value.display.locationFormat,
                  precision: ref.read(settingsServiceProvider).value.display.coordinatePrecision,
                ).copyText,
                null => 'Не задано',
              }),
              trailing: IconButton(
                tooltip: 'Изменить точку ${i + 1}',
                icon: const Icon(Icons.edit_outlined),
                onPressed: !_active
                    ? null
                    : () {
                        Navigator.pop(dialog);
                        unawaited(_editPoint(i));
                      },
              ),
              onTap: _points[i] == null
                  ? null
                  : () {
                      Navigator.pop(dialog);
                      ref.read(mapFocusProvider.notifier).focus(_points[i]!);
                    },
            ),
          const ListTile(title: Text('Проекция'), subtitle: Text('Web Mercator')),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Закрыть'))],
    ),
  );

  Future<void> _editPoint(int index) async {
    final point = _points[index] ?? widget.controller?.cameraPosition?.target;
    var latitude = point?.latitude.toStringAsFixed(6) ?? '';
    var longitude = point?.longitude.toStringAsFixed(6) ?? '';
    final key = GlobalKey<FormState>();
    double? parse(String? value) => double.tryParse((value ?? '').trim().replaceAll(',', '.'));
    Widget field(String label, String value, double limit, ValueChanged<String> onChanged) => TextFormField(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      onChanged: onChanged,
      validator: (input) {
        final number = parse(input);
        return number == null || !number.isFinite || number.abs() > limit ? 'Недопустимая координата' : null;
      },
    );
    final result = await showLandmarkFileDialog<LatLng>(
      context,
      (dialog) => LandmarkFileDialog(
        title: 'Местоположение ${index + 1}',
        content: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              field('Широта, °', latitude, 85.051129, (value) => latitude = value),
              field('Долгота, °', longitude, 180, (value) => longitude = value),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Отмена')),
          TextButton(
            onPressed: () {
              if (key.currentState!.validate()) Navigator.pop(dialog, LatLng(parse(latitude)!, parse(longitude)!));
            },
            child: const Text('Применить'),
          ),
        ],
      ),
    );
    if (_active && result != null) _putPoint(index, result);
  }

  Future<void> _help() => showLandmarkFileDialog<void>(
    context,
    (dialog) => LandmarkFileDialog(
      title: 'Привязать изображение',
      content: const Text(
        'Наведите прицел на место, соответствующее углу снимка, и нажмите его номер. '
        'Задайте углы по часовой стрелке, начиная с верхнего левого. '
        'В «Инструментах» можно вернуться к заданным точкам.',
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Закрыть'))],
    ),
  );

  void _close() => ref.read(pictureCalibrationProvider.notifier).set(null);

  Future<void> _save() async {
    if (!_ready || _image == null || _saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final calibration = _services.calibrationController;
    try {
      final corners = _points.cast<LatLng>().toList();
      final png = (await _image!.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      final installed = await MapFileTransfer.installPicture(
        mapsDirectory: _services.paths.maps,
        name: _name,
        png: png,
        corners: [
          for (final point in corners) [point.longitude, point.latitude],
        ],
      );
      try {
        await calibration.savePoints(_pictureKey, [
          for (var i = 0; i < corners.length; i++)
            CalibrationPoint(
              imageX: (i == 1 || i == 2) ? 1 : 0,
              imageY: (i == 2 || i == 3) ? 1 : 0,
              worldLon: corners[i].longitude,
              worldLat: corners[i].latitude,
            ),
        ]);
      } on Exception catch (error) {
        debugPrint('Could not retain picture control points: $error');
      }
      if (!mounted) return;
      try {
        await ref.read(catalogProvider.notifier).reload();
        if (!mounted) return;
        await ref.read(mapLayersProvider.notifier).addOverlay(installed.source, opacity: _opacity);
        messenger.showSnackBar(const SnackBar(content: Text('Изображение добавлено как слой')));
      } on Exception catch (error) {
        debugPrint('Could not activate calibrated picture: $error');
        messenger.showSnackBar(
          const SnackBar(content: Text('Снимок сохранён в «Мои карты». Слой не удалось включить.')),
        );
      }
      if (mounted) _close();
    } on Exception catch (error) {
      debugPrint('Could not save calibrated picture: $error');
      if (mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Не удалось сохранить привязку')));
        setState(() => _saving = false);
      }
    }
  }

  @override
  void dispose() {
    unawaited(
      _previewQueue.then((_) async {
        final attached = _attached;
        try {
          if (attached != null) {
            final controller = attached.controller;
            if ((await controller.getLayerIds()).contains(_layer)) await controller.removeLayer(_layer);
            if ((await controller.getSourceIds()).contains(_source)) await controller.removeSource(_source);
          }
        } on Exception catch (error) {
          debugPrint('Could not clear picture preview: $error');
        } finally {
          _image?.dispose();
        }
      }),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget corner(int index) => IconButton.filledTonal(
      key: ValueKey('picture_corner_$index'),
      tooltip: 'Местоположение ${index + 1}',
      onPressed: _saving || _initial.isEmpty ? null : () => _pointAtCrosshair(index),
      style: _points[index] == null
          ? null
          : IconButton.styleFrom(backgroundColor: scheme.primary, foregroundColor: scheme.onPrimary),
      icon: Text('${index + 1}'),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_saving) _close();
      },
      child: QuickEntrance(
        child: Material(
          color: scheme.surface,
          elevation: 8,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const SizedBox(width: 12),
                    Expanded(child: Text('Привязать · $_name', maxLines: 1, overflow: TextOverflow.ellipsis)),
                    IconButton(
                      tooltip: 'Инструменты',
                      onPressed: _saving ? null : _tools,
                      icon: const Icon(Icons.tune),
                    ),
                    IconButton(
                      tooltip: 'Помощь',
                      onPressed: _saving ? null : _help,
                      icon: const Icon(Icons.help_outline),
                    ),
                    IconButton(tooltip: 'Отмена', onPressed: _saving ? null : _close, icon: const Icon(Icons.close)),
                  ],
                ),
                if (_error case final error?)
                  Padding(padding: const EdgeInsets.all(16), child: Text(error))
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Непрозрачность · ${(_opacity * 100).round()}%'),
                              Slider(
                                value: _opacity,
                                onChanged: _saving || _initial.isEmpty
                                    ? null
                                    : (value) {
                                        setState(() => _opacity = value);
                                        _queuePreview();
                                      },
                              ),
                              if (_allPointsSet && !_ready)
                                Text('Проверьте порядок углов', style: TextStyle(color: scheme.error)),
                              TextButton(
                                key: const Key('picture_calibration_save'),
                                onPressed: _ready && !_saving ? _save : null,
                                child: Text(_saving ? 'Сохранение…' : 'Сохранить слой'),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(children: [corner(0), corner(1)]),
                            Row(children: [corner(3), corner(2)]),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
