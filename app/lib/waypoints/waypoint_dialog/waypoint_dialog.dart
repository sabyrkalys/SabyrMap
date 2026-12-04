import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as image;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import '../../app/landmark_services_provider.dart';
import '../../icons/icon_library_scanner.dart';
import '../../l10n/app_localizations.dart';
import '../../landmarks/models/landmark_file.dart';
import '../../landmarks/models/shape_style.dart';
import '../../landmarks/services/shape_defaults.dart';
import '../../landmarks/validation/waypoint_validator.dart';
import '../../map/drawing/shape_style_dialog.dart';
import '../../theme/app_text_scaler.dart';
import '../../map/coordinate_format.dart';
import '../../map/map_crosshair.dart';
import '../../settings/settings_service.dart';
import '../waypoint_color.dart';
import '../waypoint_color_picker.dart';
import '../waypoint_media.dart';
import '../waypoint_types.dart';
import '../icon_picker/icon_item.dart';
import '../icon_picker/icon_picker_sheet.dart';
import '../icon_picker/marker_icon.dart';
import 'action_button.dart';
import 'coordinates_dialog.dart';
import 'coords_system.dart';
import 'fixed_size_modal.dart';
import 'marker_group.dart';
import 'more_properties_sheet.dart';
import 'waypoint_property.dart';
import 'waypoint_data.dart';

const Color _accent = Color(0xFF00A38E);
const Color _textColor = Color(0xFF212121);
const Color _iconColor = Color(0xFF333333);

/// Opens the «Путевая точка» dialog. Completes with what was entered on
/// «ОК», or null on «ОТМЕНА». The waypoint goes to [fixedPoint] (the
/// «Задать цель» target, named by [pointLabel]) or, without one, to the
/// map's crosshair, followed live while the dialog is open.
Future<WaypointData?> showWaypointDialog(
  BuildContext context, {
  IconLibraryScanner? iconScanner,
  String pointLabel = 'Координаты центра экрана',
  LatLng? fixedPoint,
}) {
  return showDialog<WaypointData>(
    context: context,
    builder: (_) => WaypointDialog(iconScanner: iconScanner, pointLabel: pointLabel, fixedPoint: fixedPoint),
  );
}

Future<WaypointData?> showMediaWaypointEditor(BuildContext context, WaypointObject point) {
  final labels = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
  return showDialog<WaypointData>(
    context: context,
    builder: (_) => WaypointDialog(
      title: labels.waypointEditParameters,
      titleIcon: point.userMetadata.waypointPhoto?.isNotEmpty == true
          ? Icons.camera_alt_outlined
          : Icons.mic_none_outlined,
      fixedPoint: LatLng(point.location.latitude, point.location.longitude),
      properties: mediaEditProperties,
      existingMediaPoint: point,
    ),
  );
}

Uint8List? _jpegFromGallery(Uint8List bytes) {
  final decoded = image.decodeImage(bytes);
  return decoded == null ? null : image.encodeJpg(image.bakeOrientation(decoded), quality: 94);
}

/// Opens «Набор точек»: the waypoint dialog without coordinates (the
/// points are drawn on the map afterwards), with the set's «Ещё...».
Future<WaypointData?> showSetDialog(BuildContext context, {IconLibraryScanner? iconScanner}) =>
    _showPointsDialog(context, 'Набор точек', Icons.share_location_sharp, iconScanner);

/// Opens «Маршрут»: the same dialog as [showSetDialog], titled for a route.
Future<WaypointData?> showRouteDialog(BuildContext context, {IconLibraryScanner? iconScanner}) =>
    _showPointsDialog(context, 'Маршрут', Icons.route_sharp, iconScanner);

Future<WaypointData?> showAutoRoutingDialog(BuildContext context) => _showPointsDialog(
  context,
  (AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'))).mapToolAutoRouting,
  Icons.directions_outlined,
  null,
  properties: trackProperties,
  showIcon: false,
);

/// Opens «Путь»: as [showRouteDialog], but a path has no icon — no flag
/// button and no «Иконка» in «Ещё...».
Future<WaypointData?> showTrackDialog(BuildContext context) =>
    _showPointsDialog(context, 'Путь', Icons.polyline_sharp, null, properties: trackProperties, showIcon: false);

Future<WaypointData?> showShapePropertiesDialog(
  BuildContext context,
  LandmarkType type, {
  LandmarkObject? existing,
  ValueChanged<double>? onRadius,
  Future<bool> Function(WaypointData)? onSubmit,
}) async {
  final defaults = await ShapeDefaultsStore.load();
  if (!context.mounted) return null;
  final point = switch (existing) {
    CircleObject(:final center) => LatLng(center.latitude, center.longitude),
    TextObject(:final location) => LatLng(location.latitude, location.longitude),
    _ => null,
  };
  return showDialog<WaypointData>(
    context: context,
    builder: (_) => WaypointDialog(
      title: switch (type) {
        LandmarkType.area => 'Область',
        LandmarkType.circle => 'Круг',
        _ => 'Текст',
      },
      titleIcon: switch (type) {
        LandmarkType.area => Icons.pentagon_outlined,
        LandmarkType.circle => Icons.circle_outlined,
        _ => Icons.title,
      },
      showCoordinates: type == LandmarkType.text,
      showIcon: false,
      properties: type == LandmarkType.text ? shapeTextProperties : trackProperties,
      fixedPoint: point,
      shapeType: type,
      existingShape: existing,
      shapeDefaults: defaults,
      onShapeRadius: onRadius,
      onShapeSubmit: onSubmit,
    ),
  );
}

Future<WaypointData?> _showPointsDialog(
  BuildContext context,
  String title,
  IconData icon,
  IconLibraryScanner? iconScanner, {
  List<WaypointProperty> properties = setProperties,
  bool showIcon = true,
}) {
  return showDialog<WaypointData>(
    context: context,
    builder: (_) => WaypointDialog(
      iconScanner: iconScanner,
      title: title,
      titleIcon: icon,
      showCoordinates: false,
      properties: properties,
      showIcon: showIcon,
    ),
  );
}

/// «Путевая точка»: name, where it goes, its group, then icon (flag), colour
/// (palette), description (pencil) and «ЕЩЁ...» for the rest. The same
/// dialog, titled «Набор точек» and without [showCoordinates], creates a
/// set ([showSetDialog]).
class WaypointDialog extends ConsumerStatefulWidget {
  const WaypointDialog({
    super.key,
    this.iconScanner,
    this.pointLabel = 'Координаты центра экрана',
    this.fixedPoint,
    this.title = 'Путевая точка',
    this.titleIcon = Icons.location_on_sharp,
    this.showCoordinates = true,
    this.properties = waypointProperties,
    this.showIcon = true,
    this.existingMediaPoint,
    this.shapeType,
    this.existingShape,
    this.shapeDefaults = const ShapeDefaults(),
    this.onShapeRadius,
    this.onShapeSubmit,
  });

  /// The flag button (the icon); a path has none.
  final bool showIcon;

  final WaypointObject? existingMediaPoint;
  final LandmarkType? shapeType;
  final LandmarkObject? existingShape;
  final ShapeDefaults shapeDefaults;
  final ValueChanged<double>? onShapeRadius;
  final Future<bool> Function(WaypointData)? onShapeSubmit;

  final IconLibraryScanner? iconScanner;
  final String pointLabel;
  final LatLng? fixedPoint;
  final String title;
  final IconData titleIcon;

  /// The «Координаты центра экрана» block; a set has no single point.
  final bool showCoordinates;

  /// The rows of «Ещё...».
  final List<WaypointProperty> properties;

  @override
  ConsumerState<WaypointDialog> createState() => _WaypointDialogState();
}

class _WaypointDialogState extends ConsumerState<WaypointDialog> {
  final _name = TextEditingController();
  final _radius = TextEditingController();
  late bool _kilometres = widget.shapeDefaults.kilometres;
  late ShapeStyle _shapeStyle = widget.existingShape == null
      ? widget.shapeDefaults.style
      : ShapeStyle.fromMetadata(widget.existingShape!.userMetadata);
  bool get _shape => widget.shapeType != null;
  bool _shapeSaving = false;
  double? get _radiusMeters {
    final value = double.tryParse(_radius.text.trim().replaceAll(',', '.'));
    final meters = value == null ? null : value * (_kilometres ? 1000 : 1);
    return meters != null && meters.isFinite && meters > 0 && meters <= WaypointValidator.maxRadiusMeters
        ? meters
        : null;
  }

  final _course = TextEditingController();
  Uint8List? _photo;
  Uint8List? _audio;
  bool _courseVisible = false;
  String? _courseError;

  bool get _editingMedia => widget.existingMediaPoint != null;
  late final bool _audioEditor =
      widget.existingMediaPoint?.userMetadata.waypointPhoto?.isNotEmpty != true &&
      widget.existingMediaPoint?.userMetadata.waypointAudio?.isNotEmpty == true;
  AppLocalizations get _labels => AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));

  // Coordinates typed in «Координаты»; null follows the crosshair (or the target).
  LatLng? _enteredPoint;
  CoordsSystem _system = CoordsSystem.sk42;
  String _groupId = MarkerGroup.unsortedId;
  bool _coordsExpanded = false;
  bool _groupExpanded = false;
  // The icon from «Иконка»; null is the standard marker.
  MarkerIcon? _icon;

  // The chosen icon's caption, «Bunker» until the user rewrites it.
  final _iconLabel = TextEditingController();
  bool _iconLabelTouched = false;

  // ARGB of the chosen colour; null keeps the type's colour.
  int? _colorValue;

  // The chosen colour as #AARRGGBB, editable by hand.
  final _hex = TextEditingController();
  final _hexFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    if ((widget.existingMediaPoint ?? widget.existingShape) case final point?) {
      final metadata = point.userMetadata;
      _name.text = metadata.name ?? '';
      _type = metadata.kind ?? defaultWaypointType;
      _colorValue = metadata.colorValue;
      if (_colorValue case final color?) _hex.text = argbHex(color);
      _system = CoordsSystem.wgs84;
      final file = metadata.userIcon;
      final icon = metadata.iconId;
      if (file != null || icon != null) {
        _icon = MarkerIcon(
          id: file == null ? icon! : '${MarkerIcon.filePrefix}$file',
          label: file ?? icon!,
          fileName: file,
        );
        _iconLabel.text = _icon!.label;
      }
      _comment.text = metadata.comment ?? '';
      _description.text = metadata.description ?? '';
      _website.text = metadata.website ?? '';
      _keywords.text = metadata.keywords ?? '';
      _course.text = metadata.entries[LandmarkMetadata.waypointCourseKey]?.toString() ?? '';
      _commentVisible = _comment.text.isNotEmpty;
      _descriptionVisible = _description.text.isNotEmpty;
      _websiteVisible = _website.text.isNotEmpty;
      _keywordsVisible = _keywords.text.isNotEmpty;
      _courseVisible = _course.text.isNotEmpty;
      _photo = metadata.waypointPhoto;
      _audio = metadata.waypointAudio;
    }
    if (widget.existingShape case TextObject(:final text)) _name.text = text;
    if (widget.shapeType == LandmarkType.circle) {
      final radius = switch (widget.existingShape) {
        CircleObject(:final radiusMeters) => radiusMeters,
        _ => widget.shapeDefaults.radiusMeters,
      };
      _radius.text = _radiusText(radius / (_kilometres ? 1000 : 1));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onShapeRadius?.call(radius);
      });
    }
    // Leaving the field with something that isn't a colour puts the colour back.
    _hexFocus.addListener(() {
      if (!_hexFocus.hasFocus) _restoreHex();
    });
  }

  String _type = defaultWaypointType;

  // «Комментарий» (the pencil) and «Описание» («Ещё...»), each shown on its own.
  bool _commentVisible = false;
  bool _descriptionVisible = false;
  final _comment = TextEditingController();
  final _description = TextEditingController();
  final _commentFocus = FocusNode();
  final _descriptionFocus = FocusNode();

  // «Сайт» and «Ключевые слова» from «Ещё...».
  bool _websiteVisible = false;
  bool _keywordsVisible = false;
  final _website = TextEditingController();
  final _keywords = TextEditingController();
  final _websiteFocus = FocusNode();
  final _keywordsFocus = FocusNode();

  @override
  void dispose() {
    _name.dispose();
    _radius.dispose();
    _course.dispose();
    _iconLabel.dispose();
    _hex.dispose();
    _hexFocus.dispose();
    _comment.dispose();
    _description.dispose();
    _commentFocus.dispose();
    _descriptionFocus.dispose();
    _website.dispose();
    _keywords.dispose();
    _websiteFocus.dispose();
    _keywordsFocus.dispose();
    super.dispose();
  }

  Color _typeColor(String type) {
    final category = waypointCategoryColor(type);
    return category == null
        ? Color(ref.read(settingsServiceProvider).value.display.markerColorArgb)
        : colorFromHex(category);
  }

  Color get _effectiveColor => _colorValue == null ? _typeColor(_type) : Color(_colorValue!);

  Future<void> _pickIcon() async {
    final result = await showMarkerIconSheet(context, currentIconId: _icon?.id, scanner: widget.iconScanner);
    if (result == null || !mounted) return;
    setState(() {
      if (result.id == noneOption.id) {
        _icon = null;
        _iconLabel.clear();
        _iconLabelTouched = false;
      } else {
        _icon = result;
        // A caption the user typed survives choosing another icon.
        if (!_iconLabelTouched) _iconLabel.text = result.label;
      }
    });
  }

  Future<void> _pickColor() async {
    final pick = await showWaypointColorPicker(context, _effectiveColor);
    if (pick == null || !mounted) return;
    setState(() {
      _colorValue = pick.reset ? null : pick.color.toARGB32();
      // The field shows the colour that was just picked.
      _hex.text = _colorValue == null ? '' : argbHex(_colorValue!);
    });
  }

  /// Typing in the HEX field: a whole #AARRGGBB is the new colour,
  /// anything else leaves the colour as it was; an empty field drops it.
  void _onHexChanged(String text) {
    if (text.trim().isEmpty) {
      setState(() => _colorValue = null);
      return;
    }
    final value = parseArgbHex(text);
    if (value != null) setState(() => _colorValue = value);
  }

  void _restoreHex() {
    final value = _colorValue;
    if (value != null && parseArgbHex(_hex.text) != value) _hex.text = argbHex(value);
  }

  Future<void> _pickType() async {
    if (_shape) {
      final selected = await showShapeStyleDialog(
        context,
        _shapeStyle,
        color: _effectiveColor,
        text: widget.shapeType == LandmarkType.text,
      );
      if (mounted && selected != null) setState(() => _shapeStyle = selected);
      return;
    }
    final type = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Стиль'),
        children: [
          for (final type in waypointTypes)
            SimpleDialogOption(
              key: Key('waypoint_dialog_type_$type'),
              onPressed: () => Navigator.of(context).pop(type),
              child: Row(
                children: [
                  CircleAvatar(radius: 8, backgroundColor: _typeColor(type)),
                  const SizedBox(width: 12),
                  Text(waypointTypeLabels[type] ?? type, style: const TextStyle(fontSize: 16)),
                  if (type == _type) ...[const Spacer(), const Icon(Icons.check_sharp, size: 20)],
                ],
              ),
            ),
        ],
      ),
    );
    if (type != null && mounted) setState(() => _type = type);
  }

  /// Shows a field and puts the cursor in it. Autofocus alone won't do:
  /// «Имя» already has the focus when the field appears.
  void _show(VoidCallback reveal, FocusNode focus) {
    setState(reveal);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focus.requestFocus();
    });
  }

  Future<void> _onMoreProperties() async {
    final selected = _shape
        ? await showShapeMoreProperties(context, widget.properties)
        : await showMorePropertiesSheet(context, properties: widget.properties);
    if (selected == null || !mounted) return;
    switch (selected) {
      case WaypointPropertyType.icon:
        await _pickIcon();
      case WaypointPropertyType.color:
        await _pickColor();
      case WaypointPropertyType.website:
        _show(() => _websiteVisible = true, _websiteFocus);
      case WaypointPropertyType.keywords:
        _show(() => _keywordsVisible = true, _keywordsFocus);
      case WaypointPropertyType.style:
        await _pickType();
      case WaypointPropertyType.description:
        _show(() => _descriptionVisible = true, _descriptionFocus);
      case WaypointPropertyType.comment:
        _show(() => _commentVisible = true, _commentFocus);
      case WaypointPropertyType.image:
        if (_editingMedia) await _capture(photo: true);
      case WaypointPropertyType.gallery:
        if (_editingMedia) await _pickGallery();
      case WaypointPropertyType.audio:
        if (_editingMedia) await _capture(photo: false);
      case WaypointPropertyType.course:
        if (_editingMedia) setState(() => _courseVisible = true);
    }
  }

  Future<void> _capture({required bool photo}) async {
    final bytes = await captureWaypointMedia(context, photo: photo);
    if (!mounted || bytes == null || bytes.isEmpty) return;
    setState(() {
      if (photo) {
        _photo = bytes;
      } else {
        _audio = bytes;
      }
    });
  }

  Future<void> _pickGallery() async {
    try {
      final picked = (await FilePicker.pickFiles(type: FileType.image))?.files.singleOrNull;
      if (!mounted || picked == null) return;
      final file = picked.path;
      if (file == null || picked.size > 24 * 1024 * 1024) throw const FormatException();
      final jpeg = await compute(_jpegFromGallery, await File(file).readAsBytes());
      if (jpeg == null) throw const FormatException();
      if (mounted) setState(() => _photo = jpeg);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_labels.waypointPhotoOpenFailed)));
      }
    }
  }

  Widget _editableMedia() => Column(
    children: [
      if (!_audioEditor || _photo != null)
        Row(
          children: [
            Expanded(
              child: TextButton.icon(
                key: const Key('waypoint_editor_open_photo'),
                onPressed: _photo == null ? null : () => openWaypointPhoto(context, _photo!),
                icon: const Icon(Icons.image_outlined),
                label: Text(_labels.waypointPhotoImage, overflow: TextOverflow.ellipsis),
              ),
            ),
            if (_photo != null)
              IconButton(
                tooltip: _labels.waypointDetachPhoto,
                onPressed: () => setState(() => _photo = null),
                icon: const Icon(Icons.clear),
              ),
          ],
        ),
      if (!_audioEditor || _photo != null)
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              key: const Key('waypoint_editor_gallery'),
              tooltip: _labels.waypointPickGallery,
              onPressed: _pickGallery,
              icon: const Icon(Icons.photo_library_outlined),
            ),
            IconButton(
              key: const Key('waypoint_editor_capture'),
              tooltip: _labels.longPressPhoto,
              onPressed: () => _capture(photo: true),
              icon: const Icon(Icons.photo_camera_outlined),
            ),
          ],
        ),
      if (_audioEditor || _audio != null)
        Row(
          children: [
            Expanded(
              child: TextButton.icon(
                key: const Key('waypoint_editor_play_audio'),
                onPressed: _audio == null ? null : () => showWaypointAudio(context, _audio!),
                icon: const Icon(Icons.play_circle_outline),
                label: Text(_labels.waypointEditAudio, overflow: TextOverflow.ellipsis),
              ),
            ),
            IconButton(
              key: const Key('waypoint_editor_record_audio'),
              tooltip: _labels.waypointRecordAgain,
              onPressed: () => _capture(photo: false),
              icon: const Icon(Icons.mic_none_outlined),
            ),
            if (_audio != null)
              IconButton(
                tooltip: _labels.waypointDetachAudio,
                onPressed: () => setState(() => _audio = null),
                icon: const Icon(Icons.clear),
              ),
          ],
        ),
    ],
  );

  /// The point the waypoint goes to; [watch] in build, so the shown
  /// coordinates follow the map.
  LatLng? _pointOf({required bool watch}) =>
      _enteredPoint ?? widget.fixedPoint ?? (watch ? ref.watch(mapCrosshairProvider) : ref.read(mapCrosshairProvider));

  Future<void> _editCoordinates() async {
    final point = _pointOf(watch: false);
    if (point == null) return;
    final result = await showCoordinatesDialog(
      context,
      initial: point,
      system: _system,
      isCenter: _enteredPoint == null,
    );
    if (result == null || !mounted) return;
    setState(() {
      _enteredPoint = result.isCenter ? null : result.point;
      _system = result.system;
    });
  }

  String get _coordsTitle => _enteredPoint != null ? 'Заданные координаты' : widget.pointLabel;

  /// The coordinates row: shows live coordinates and opens the 2-field (X, Y)
  /// modal dialog on tap.
  Widget _coordsSection() {
    final point = _pointOf(watch: true);
    if (_shape) return _shapeCoordsSection(point);
    final subtitle = point == null
        ? null
        : _editingMedia
        ? formatMapCoordinates(
            point.latitude,
            point.longitude,
            ref.read(settingsServiceProvider).value.display.coordinateSystem,
            precision: ref.read(settingsServiceProvider).value.display.coordinatePrecision,
            crs: ref.read(settingsServiceProvider).value.display.coordinateCrs,
          )
        : _system.describe(point);
    return InkWell(
      key: const Key('waypoint_dialog_coords'),
      onTap: _editCoordinates,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            const Icon(Icons.my_location_sharp, size: 20, color: _iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_coordsTitle, style: const TextStyle(fontSize: 16, color: _textColor)),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle,
                        key: const Key('waypoint_dialog_coords_value'),
                        style: const TextStyle(fontSize: 13, color: Color(0xFF757575)),
                      ),
                    ),
                ],
              ),
            ),
            const Icon(Icons.edit_sharp, size: 18, color: Color(0xFF757575)),
          ],
        ),
      ),
    );
  }

  Widget _shapeCoordsSection(LatLng? point) {
    Widget action(Key key, IconData icon, String label, VoidCallback onTap, {Widget? trailing}) => InkWell(
      key: key,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 20, color: _iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label, style: const TextStyle(fontSize: 16, color: _textColor)),
            ),
            ?trailing,
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: const Key('waypoint_dialog_coords'),
          onTap: () => setState(() {
            _coordsExpanded = !_coordsExpanded;
            if (_coordsExpanded) _groupExpanded = false;
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.my_location_sharp, size: 20, color: _iconColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _coordsTitle,
                    style: const TextStyle(fontSize: 18 / AppTextScaler.factor, color: _textColor, height: 1.33),
                  ),
                ),
                AnimatedRotation(
                  key: const Key('waypoint_dialog_coords_chevron'),
                  turns: _coordsExpanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.expand_more_sharp, size: 20, color: Color(0xFF757575)),
                ),
              ],
            ),
          ),
        ),
        if (_coordsExpanded)
          Padding(
            key: const Key('waypoint_dialog_coords_block'),
            padding: const EdgeInsets.only(left: 32, top: 8, bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (point != null)
                  Text(
                    _system.describe(point),
                    key: const Key('waypoint_dialog_coords_value'),
                    style: const TextStyle(fontSize: 13, color: Color(0xFF757575)),
                  ),
                const Divider(height: 16, color: Color(0xFFEEEEEE)),
                action(
                  const Key('waypoint_dialog_coords_edit'),
                  Icons.edit_sharp,
                  'Изменить',
                  _editCoordinates,
                  trailing: const Icon(Icons.expand_more_sharp, size: 20, color: Color(0xFF757575)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _pickGroup() async {
    final groups = builtInMarkerGroups(ref.read(markerGroupFoldersProvider));
    final picked = await showDialog<MarkerGroup>(
      context: context,
      barrierColor: Colors.black54,
      builder: (context) => _GroupPickerDialog(groups: groups, selectedId: _groupId),
    );
    if (picked == null || !mounted) return;
    _applyGroup(picked);
  }

  void _applyGroup(MarkerGroup group) {
    setState(() {
      _groupExpanded = false;
      if (group.id != MarkerGroup.allId) _groupId = group.id;
    });
    if (group.id == MarkerGroup.allId) {
      ref.read(allMarkersOpenerProvider)(context);
    }
  }

  /// The group row: a tap opens a modal menu with a dimmed background to
  /// choose the storage group.
  Widget _groupSection() {
    final groups = builtInMarkerGroups(ref.watch(markerGroupFoldersProvider));
    final selected = groups.firstWhere((g) => g.id == _groupId, orElse: () => groups.first);
    if (_shape) return _shapeGroupSection(groups, selected);
    return InkWell(
      key: const Key('waypoint_dialog_group'),
      onTap: _pickGroup,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            const Icon(Icons.bookmark_sharp, size: 20, color: _iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(selected.title, style: const TextStyle(fontSize: 16, color: _textColor)),
            ),
            const Icon(
              Icons.expand_more_sharp,
              key: Key('waypoint_dialog_group_chevron'),
              size: 20,
              color: Color(0xFF757575),
            ),
          ],
        ),
      ),
    );
  }

  Widget _shapeGroupSection(List<MarkerGroup> groups, MarkerGroup selected) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: const Key('waypoint_dialog_group'),
          onTap: () => setState(() {
            _groupExpanded = !_groupExpanded;
            if (_groupExpanded) _coordsExpanded = false;
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.bookmark_sharp, size: 20, color: _iconColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    selected.title,
                    style: const TextStyle(fontSize: 18 / AppTextScaler.factor, color: _textColor, height: 1.33),
                  ),
                ),
                AnimatedRotation(
                  key: const Key('waypoint_dialog_group_chevron'),
                  turns: _groupExpanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.expand_more_sharp, size: 20, color: Color(0xFF757575)),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: !_groupExpanded
              ? const SizedBox(width: double.infinity)
              : Container(
                  key: const Key('waypoint_dialog_group_panel'),
                  margin: const EdgeInsets.only(top: 4, bottom: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 8)],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, group) in groups.indexed) ...[
                        if (group.sectionLabel case final label?)
                          _GroupSectionLabel(label: label)
                        else if (i > 0)
                          const SizedBox(height: 12),
                        _GroupItem(group: group, selected: group.id == _groupId, onTap: () => _applyGroup(group)),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  /// The chosen icon: its caption to edit, and the icon itself, which
  /// opens «Иконка» again.
  Widget _iconRow(MarkerIcon icon) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            key: const Key('waypoint_dialog_icon_label'),
            controller: _iconLabel,
            onChanged: (_) => _iconLabelTouched = true,
            style: const TextStyle(fontSize: 16, color: _textColor),
            cursorColor: _accent,
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 8),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFBDBDBD))),
              focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: _accent, width: 1.5)),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Material(
          color: const Color(0xFFE4E8ED),
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            key: const Key('waypoint_dialog_icon_preview'),
            onTap: _pickIcon,
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 56,
              height: 44,
              child: Center(child: MarkerIconGlyph(icon: icon, size: 24, dotSize: 14)),
            ),
          ),
        ),
      ],
    );
  }

  /// The chosen colour: its #AARRGGBB to edit, and a swatch that opens
  /// the colour picker again.
  Widget _colorRow(Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            key: const Key('waypoint_dialog_color_hex'),
            controller: _hex,
            focusNode: _hexFocus,
            onChanged: _onHexChanged,
            onSubmitted: (_) => _restoreHex(),
            style: const TextStyle(fontSize: 16, color: _textColor, fontWeight: FontWeight.w400),
            cursorColor: _accent,
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 8),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFBDBDBD))),
              focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: _accent, width: 1.5)),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Material(
          color: const Color(0xFFE4E8ED),
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            key: const Key('waypoint_dialog_color_preview'),
            onTap: _pickColor,
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 56,
              height: 44,
              child: Center(
                child: Container(
                  key: const Key('waypoint_dialog_color_swatch'),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    // A light colour would vanish on the grey.
                    border: color.computeLuminance() > 0.8 ? Border.all(color: const Color(0xFFBDBDBD)) : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// «Комментарий»: one line under a label, an underline below.
  Widget _commentField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Комментарий', style: TextStyle(fontSize: 15, color: _textColor)),
        TextField(
          key: const Key('waypoint_dialog_comment'),
          controller: _comment,
          focusNode: _commentFocus,
          maxLines: 1,
          style: const TextStyle(fontSize: 16, color: _textColor),
          cursorColor: _accent,
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(vertical: 8),
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFBDBDBD))),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: _accent, width: 1.5)),
          ),
        ),
      ],
    );
  }

  /// «Сайт» / «Ключевые слова»: one line under a label, like «Комментарий».
  Widget _lineField(String label, Key key, TextEditingController controller, FocusNode focus, {String? hint}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: const TextStyle(fontSize: 15, color: _textColor)),
        TextField(
          key: key,
          controller: controller,
          focusNode: focus,
          maxLines: 1,
          keyboardType: key == const Key('waypoint_dialog_website') ? TextInputType.url : TextInputType.text,
          style: const TextStyle(fontSize: 16, color: _textColor),
          cursorColor: _accent,
          decoration: InputDecoration(
            isDense: true,
            hintText: hint,
            contentPadding: const EdgeInsets.symmetric(vertical: 8),
            enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFFBDBDBD))),
            focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: _accent, width: 1.5)),
          ),
        ),
      ],
    );
  }

  /// «Описание»: a label over a borderless block of at least five lines,
  /// a thin line under it.
  Widget _descriptionField() {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Описание', style: TextStyle(fontSize: 15, color: _textColor)),
          TextField(
            key: const Key('waypoint_dialog_description'),
            controller: _description,
            focusNode: _descriptionFocus,
            minLines: 5,
            maxLines: null,
            maxLength: 500,
            keyboardType: TextInputType.multiline,
            textAlignVertical: TextAlignVertical.top,
            style: const TextStyle(fontSize: 15, color: _textColor),
            cursorColor: _accent,
            decoration: const InputDecoration(
              isDense: true,
              border: InputBorder.none,
              counterText: '',
              contentPadding: EdgeInsets.symmetric(vertical: 8),
            ),
          ),
          const Divider(color: Color(0xFFBDBDBD), height: 1),
        ],
      ),
    );
  }

  Future<void> _ok() async {
    if (_shapeSaving) return;
    if (widget.shapeType == LandmarkType.circle && _radiusMeters == null) return;
    final text = _course.text.trim().replaceAll(',', '.');
    final course = double.tryParse(text);
    if (_courseVisible && text.isNotEmpty && (course == null || !course.isFinite || course < 0 || course >= 360)) {
      setState(() => _courseError = _labels.waypointInvalidCourse);
      return;
    }
    final data = WaypointData(
      name: _name.text.trim(),
      point: _enteredPoint,
      groupId: _groupId,
      iconId: _icon?.fileName,
      markerIconId: _icon == null || _icon!.isFile ? null : _icon!.id,
      iconLabel: _icon == null ? null : _iconLabel.text.trim(),
      colorValue: _colorValue,
      type: _type,
      // «Описание» is the waypoint's note on the server.
      note: _descriptionVisible ? _description.text.trim() : '',
      comment: _commentVisible ? _comment.text.trim() : null,
      website: _websiteVisible ? _website.text.trim() : null,
      keywords: _keywordsVisible ? _keywords.text.trim() : null,
      photo: _photo,
      audio: _audio,
      course: course,
      radiusMeters: widget.shapeType == LandmarkType.circle ? _radiusMeters : null,
      radiusInKilometres: _kilometres,
      shapeStyle: _shape ? _shapeStyle : null,
    );
    if (widget.onShapeSubmit case final submit?) {
      setState(() => _shapeSaving = true);
      var saved = false;
      try {
        saved = await submit(data);
      } on Exception catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось сохранить: $error')));
        }
      }
      if (!mounted) return;
      setState(() => _shapeSaving = false);
      if (!saved) return;
    }
    if (mounted) Navigator.of(context).pop(data);
  }

  static String _radiusText(double value) => value == value.roundToDouble() ? '${value.toInt()}' : '$value';

  Future<void> _pickRadiusUnit() async {
    final selected = await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).shortestSide * .85625),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
        child: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final km in [false, true])
                ListTile(
                  key: Key(km ? 'circle_unit_km' : 'circle_unit_m'),
                  title: Text(km ? 'км' : 'м', style: const TextStyle(fontSize: 18 / AppTextScaler.factor)),
                  onTap: () => Navigator.pop(context, km),
                ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: () => Navigator.pop(context), child: const Text('ОТМЕНА')),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || selected == null) return;
    final meters = _radiusMeters;
    setState(() {
      _kilometres = selected;
      if (meters != null) _radius.text = _radiusText(meters / (_kilometres ? 1000 : 1));
    });
  }

  Widget _shapeAction(String key, Widget child, VoidCallback onTap) => Material(
    color: const Color(0xFFD8D8D8),
    borderRadius: BorderRadius.circular(2),
    child: InkWell(
      key: Key(key),
      onTap: onTap,
      child: SizedBox(height: 40, child: Center(child: child)),
    ),
  );

  Widget _buildShapeDialog(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = size.shortestSide * .85625;
    final circle = widget.shapeType == LandmarkType.circle;
    final text = widget.shapeType == LandmarkType.text;
    const bodyStyle = TextStyle(fontSize: 18 / AppTextScaler.factor, color: _textColor, letterSpacing: 0);
    const labelStyle = TextStyle(fontSize: 14 / AppTextScaler.factor, color: _accent, letterSpacing: 0);
    const border = UnderlineInputBorder(borderSide: BorderSide(color: _accent, width: 1.5));
    return AlertDialog(
      key: Key('${widget.shapeType!.name}_dialog'),
      insetPadding: EdgeInsets.symmetric(horizontal: (size.width - width) / 2, vertical: 16),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
      contentPadding: const EdgeInsets.fromLTRB(14, 18, 14, 0),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      scrollable: true,
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 10, bottom: 20),
              child: Row(
                children: [
                  Icon(widget.titleIcon, size: 28, color: _iconColor),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(fontSize: 20 / AppTextScaler.factor, color: _textColor, letterSpacing: 0),
                    ),
                  ),
                ],
              ),
            ),
            Text(circle ? 'Расстояние' : 'Имя', style: labelStyle),
            if (circle)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('circle_radius_field'),
                      controller: _radius,
                      style: bodyStyle,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        enabledBorder: border,
                        focusedBorder: border,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        errorText: _radiusMeters == null ? 'Введите положительное расстояние до 20 000 км' : null,
                      ),
                      onChanged: (_) {
                        setState(() {});
                        if (_radiusMeters case final radius?) widget.onShapeRadius?.call(radius);
                      },
                    ),
                  ),
                  TextButton(
                    key: const Key('circle_radius_unit'),
                    onPressed: _pickRadiusUnit,
                    style: TextButton.styleFrom(minimumSize: const Size(60, 44), foregroundColor: _accent),
                    child: Text(_kilometres ? 'КМ' : 'М', style: bodyStyle),
                  ),
                ],
              )
            else
              TextField(
                key: Key(text ? 'text_field' : 'waypoint_dialog_name_field'),
                controller: _name,
                autofocus: true,
                style: bodyStyle,
                maxLength: widget.existingShape is TextObject ? WaypointValidator.maxTextLength : WaypointValidator.maxNameLength,
                cursorColor: _accent,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Необязательно',
                  counterText: '',
                  enabledBorder: border,
                  focusedBorder: border,
                  contentPadding: EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            SizedBox(height: circle ? 6 : 20),
            if (text) ...[_coordsSection(), const SizedBox(height: 14)],
            if (widget.existingShape == null) _groupSection(),
            if (text) ...[
              const SizedBox(height: 14),
              const Text(
                'Стиль',
                style: TextStyle(fontSize: 14 / AppTextScaler.factor, color: Color(0xFF757575)),
              ),
              InkWell(
                key: const Key('shape_text_style'),
                onTap: _pickType,
                child: SizedBox(
                  height: 48,
                  child: Row(
                    mainAxisAlignment: switch (_shapeStyle.placement) {
                      TextPlacement.right => MainAxisAlignment.start,
                      TextPlacement.left => MainAxisAlignment.end,
                      _ => MainAxisAlignment.center,
                    },
                    children: [
                      if (_shapeStyle.showsPoint) ...[const Icon(Icons.circle, size: 12), const SizedBox(width: 8)],
                      if (_shapeStyle.showsName)
                        Flexible(child: Text(_name.text.trim().isEmpty ? 'ИМЯ' : _name.text.trim(), style: bodyStyle)),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 22),
            if (_colorValue case final color?) ...[_colorRow(Color(color)), const SizedBox(height: 16)],
            if (_commentVisible) ...[_commentField(), const SizedBox(height: 16)],
            if (_websiteVisible) ...[
              _lineField('Сайт', const Key('waypoint_dialog_website'), _website, _websiteFocus, hint: 'https://'),
              const SizedBox(height: 16),
            ],
            if (_keywordsVisible) ...[
              _lineField('Ключевые слова', const Key('waypoint_dialog_keywords'), _keywords, _keywordsFocus),
              const SizedBox(height: 16),
            ],
            if (_descriptionVisible) ...[_descriptionField(), const SizedBox(height: 16)],
            SizedBox(
              height: 48,
              child: Row(
                children: [
                  if (_colorValue == null)
                    SizedBox(
                      width: 48,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: _shapeAction(
                          'waypoint_dialog_color',
                          const Icon(Icons.palette, color: _iconColor),
                          _pickColor,
                        ),
                      ),
                    ),
                  if (!_commentVisible)
                    SizedBox(
                      width: 48,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: _shapeAction(
                          'waypoint_dialog_note',
                          const Icon(Icons.edit_note, color: _iconColor),
                          () => _show(() => _commentVisible = true, _commentFocus),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: _shapeAction(
                        'waypoint_dialog_more',
                        const Text(
                          'ЕЩЁ…',
                          style: TextStyle(fontSize: 16 / AppTextScaler.factor, color: _textColor),
                        ),
                        _onMoreProperties,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('waypoint_dialog_cancel'),
          onPressed: _shapeSaving ? null : () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: _accent, minimumSize: const Size(64, 54)),
          child: const Text('ОТМЕНА', style: TextStyle(fontSize: 14 / AppTextScaler.factor)),
        ),
        TextButton(
          key: Key(
            circle
                ? 'circle_ok'
                : text
                ? 'text_ok'
                : 'waypoint_dialog_ok',
          ),
          onPressed: _shapeSaving || circle && _radiusMeters == null ? null : _ok,
          style: TextButton.styleFrom(foregroundColor: _accent, minimumSize: const Size(64, 54)),
          child: const Text('ОК', style: TextStyle(fontSize: 14 / AppTextScaler.factor)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_shape) {
      return PopScope(
        canPop: !_shapeSaving,
        child: AbsorbPointer(absorbing: _shapeSaving, child: _buildShapeDialog(context)),
      );
    }
    final width = MediaQuery.sizeOf(context).width;
    const buttonStyle = TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.5);
    return FixedSizeModal(
      child: AlertDialog(
      key: Key(widget.showCoordinates ? 'waypoint_dialog' : 'set_dialog'),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: Colors.black.withValues(alpha: 0.15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      insetPadding: EdgeInsets.symmetric(horizontal: width * 0.075, vertical: 12),
      contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 12, 6),
      scrollable: true,
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                children: [
                  Icon(widget.titleIcon, size: 24, color: _iconColor),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      widget.title,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w500, color: _textColor),
                    ),
                  ),
                ],
              ),
            ),
            const Text('Имя', style: TextStyle(fontSize: 12, color: _accent, letterSpacing: 0.5)),
            TextField(
              key: const Key('waypoint_dialog_name_field'),
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 16, color: _textColor),
              cursorColor: _accent,
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 8),
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: _accent, width: 1.5)),
                focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: _accent, width: 1.5)),
              ),
            ),
            const SizedBox(height: 12),
            if (widget.showCoordinates) ...[_coordsSection(), const SizedBox(height: 10)],
            if (_editingMedia) _editableMedia() else _groupSection(),
            SizedBox(height: _editingMedia ? 12 : 16),
            if (_courseVisible)
              TextField(
                key: const Key('waypoint_editor_course'),
                controller: _course,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: _labels.waypointEditCourse, errorText: _courseError),
                onChanged: (_) {
                  if (_courseError != null) setState(() => _courseError = null);
                },
              ),
            if (_icon case final icon?) ...[_iconRow(icon), const SizedBox(height: 16)],
            if (_colorValue case final color?) ...[_colorRow(Color(color)), const SizedBox(height: 16)],
            if (_commentVisible) ...[_commentField(), const SizedBox(height: 16)],
            if (_websiteVisible) ...[
              _lineField('Сайт', const Key('waypoint_dialog_website'), _website, _websiteFocus, hint: 'https://'),
              const SizedBox(height: 16),
            ],
            if (_keywordsVisible) ...[
              _lineField(
                'Ключевые слова',
                const Key('waypoint_dialog_keywords'),
                _keywords,
                _keywordsFocus,
                hint: 'через запятую',
              ),
              const SizedBox(height: 16),
            ],
            if (_descriptionVisible) ...[_descriptionField(), const SizedBox(height: 16)],
            Row(
              children: [
                // A chosen icon or colour has its own row above instead of
                // its button here.
                if (_icon == null && widget.showIcon) ...[
                  ActionButton(key: const Key('waypoint_dialog_icon'), icon: Icons.flag_sharp, onTap: _pickIcon),
                  const SizedBox(width: 8),
                ],
                if (_colorValue == null) ...[
                  ActionButton(key: const Key('waypoint_dialog_color'), icon: Icons.palette_sharp, onTap: _pickColor),
                  const SizedBox(width: 8),
                ],
                if (!_commentVisible && !_descriptionVisible) ...[
                  ActionButton(
                    key: const Key('waypoint_dialog_note'),
                    icon: Icons.edit_sharp,
                    onTap: () => _show(() => _commentVisible = true, _commentFocus),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: WideActionButton(
                    key: const Key('waypoint_dialog_more'),
                    label: 'ЕЩЁ...',
                    onTap: _onMoreProperties,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('waypoint_dialog_cancel'),
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: _accent),
          child: const Text('ОТМЕНА', style: buttonStyle),
        ),
        TextButton(
          key: const Key('waypoint_dialog_ok'),
          onPressed: _ok,
          style: TextButton.styleFrom(foregroundColor: _accent),
          child: const Text('ОК', style: buttonStyle),
        ),
      ],
      ),
    );
  }
}

/// Modal menu for choosing which group a waypoint is saved into.
class _GroupPickerDialog extends StatefulWidget {
  const _GroupPickerDialog({required this.groups, required this.selectedId});

  final List<MarkerGroup> groups;
  final String selectedId;

  @override
  State<_GroupPickerDialog> createState() => _GroupPickerDialogState();
}

class _GroupPickerDialogState extends State<_GroupPickerDialog> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<MarkerGroup> get _filteredGroups {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.groups;
    return [
      for (final group in widget.groups)
        if (group.title.toLowerCase().contains(q) || (group.subtitle?.toLowerCase().contains(q) ?? false)) group,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final groups = _filteredGroups;
    return FixedSizeModal(
      child: Dialog(
      key: const Key('waypoint_dialog_group_panel'),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: Colors.black.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      insetPadding: EdgeInsets.symmetric(horizontal: width * 0.08, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Icon(Icons.bookmark_sharp, size: 22, color: _iconColor),
                    SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        'Группа меток',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: _textColor),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F6F8),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: TextField(
                  key: const Key('waypoint_dialog_group_search'),
                  controller: _search,
                  onChanged: (value) => setState(() => _query = value),
                  style: const TextStyle(fontSize: 15, color: _textColor),
                  cursorColor: _accent,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'Поиск...',
                    hintStyle: const TextStyle(color: Color(0xFF9E9E9E)),
                    prefixIcon: const Icon(Icons.search_sharp, size: 20, color: Color(0xFF757575)),
                    prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            key: const Key('waypoint_dialog_group_search_clear'),
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_sharp, size: 18, color: Color(0xFF757575)),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                          ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                  ),
                ),
              ),
              Flexible(
                child: groups.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          'Ничего не найдено',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14, color: Color(0xFF757575)),
                        ),
                      )
                    : SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, group) in groups.indexed) ...[
                              if (group.sectionLabel case final label?)
                                _GroupSectionLabel(label: label)
                              else if (i > 0)
                                const SizedBox(height: 12),
                              _GroupItem(
                                group: group,
                                selected: group.id == widget.selectedId,
                                onTap: () => Navigator.of(context).pop(group),
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const Key('waypoint_dialog_group_cancel'),
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(foregroundColor: _accent),
                  child: const Text('ОТМЕНА', style: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.5)),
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

/// «— МОИ МЕТКИ»: a line, then the section's name, above its first group.
class _GroupSectionLabel extends StatelessWidget {
  const _GroupSectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Row(
        children: [
          const SizedBox(width: 16, child: Divider(height: 1, color: Color(0xFFBDBDBD))),
          const SizedBox(width: 8),
          Text(label.toUpperCase(), style: const TextStyle(fontSize: 12, color: Color(0xFF757575), letterSpacing: 0.5)),
          const SizedBox(width: 8),
          const Expanded(child: Divider(height: 1, color: Color(0xFFBDBDBD))),
        ],
      ),
    );
  }
}

/// One group in the panel: a bullet when it is the chosen one (a folder
/// for «Все метки»), its title and, under it, where it is stored.
class _GroupItem extends StatelessWidget {
  const _GroupItem({required this.group, required this.selected, required this.onTap});

  final MarkerGroup group;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = group.subtitle;
    return InkWell(
      key: Key('waypoint_dialog_group_${group.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 20,
            height: 22,
            child: group.id == MarkerGroup.allId
                ? const Icon(Icons.folder_sharp, size: 20, color: _iconColor)
                : selected
                ? const Center(
                    key: Key('waypoint_dialog_group_bullet'),
                    child: CircleAvatar(radius: 3.5, backgroundColor: _textColor),
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.title,
                  style: const TextStyle(fontSize: 16, color: _textColor, fontWeight: FontWeight.w400),
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    softWrap: true,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF757575), height: 1.3),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
