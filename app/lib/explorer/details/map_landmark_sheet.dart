import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng, LatLngBounds;
import 'package:path/path.dart' as p;

import '../../app/landmark_services_provider.dart';
import '../../l10n/app_localizations.dart';
import '../../landmarks/explorer/listing/landmark_item.dart';
import '../../landmarks/composite/statistics/elevation_profile.dart';
import '../../landmarks/models/landmark_file.dart';
import '../../map/coordinate_format.dart';
import '../../map/map_focus.dart';
import '../../map/map_target.dart';
import '../../settings/settings_model.dart';
import '../../settings/settings_service.dart';
import '../../share/landmark_documents.dart';
import '../../waypoints/waypoint_actions.dart';
import '../../waypoints/waypoint_color.dart';
import '../../waypoints/waypoint_color_picker.dart';
import '../../waypoints/waypoint_dialog/waypoint_dialog.dart';
import '../../waypoints/waypoint_edits.dart';
import '../../waypoints/waypoint_media.dart';
import '../descriptors/detail_data.dart';
import '../descriptors/descriptor_registry.dart';
import '../export/landmark_export_flow.dart';
import '../item_menu/item_actions.dart';
import '../item_menu/item_menu_entries.dart';
import '../item_row.dart';
import 'landmark_details_field_row.dart';
import 'landmark_details_format.dart';
import 'landmark_details_screen.dart';
import 'landmark_details_section.dart';
import 'landmark_geometry.dart';
import 'landmark_photo.dart';
import 'landmark_previews.dart';
import 'map_landmark_preview.dart';

enum _SheetAction { center, target, share, open, export, details, remove, editColor, edit, delete }

const Color _sheetTeal = Color(0xFF00796B);
const Color _sheetDangerDark = Color(0xFF8E2424);
const Color _sheetDanger = Color(0xFFD32F2F);

/// Short tap on a selection row opens the map card. The full details screen
/// remains available separately, including from the selection's long tap.
Future<void> showMapLandmarkSheet(BuildContext context, WidgetRef ref, LandmarkItem selectedItem) async {
  final services = ref.read(landmarkServicesProvider);
  final selection = await showModalBottomSheet<_SheetAction>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: double.infinity),
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x60000000),
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(duration: Duration(milliseconds: 300), reverseDuration: Duration(milliseconds: 200)),
    builder: (_) => MapLandmarkSheet(item: selectedItem),
  );
  if (!context.mounted || selection == null) return;
  final item = services.index.byPath(selectedItem.path) ?? selectedItem;
  switch (selection) {
    case _SheetAction.center:
    case _SheetAction.target:
      final object = await services.geometry.objectFor(item);
      if (!context.mounted) return;
      if (selection == _SheetAction.target && object is WaypointObject) {
        final at = object.location;
        unawaited(services.targetController.setTarget(at));
        ref.read(mapTargetProvider.notifier).setAt(LatLng(at.latitude, at.longitude));
      } else if (LandmarkGeometry.boundsOf(object) case (final south, final west, final north, final east)) {
        final focus = ref.read(mapFocusProvider.notifier);
        final southwest = LatLng(south, west);
        final northeast = LatLng(north, east);
        if (southwest == northeast) {
          focus.focus(southwest);
        } else {
          focus.fit(LatLngBounds(southwest: southwest, northeast: northeast));
        }
      }
    case _SheetAction.share:
      if (item.isNested) {
        final object = await services.geometry.objectFor(item);
        if (!context.mounted) return;
        if (object is WaypointObject) {
          final at = object.location;
          final display = ref.read(settingsServiceProvider).value.display;
          final coordinates = formatMapCoordinates(
            at.latitude,
            at.longitude,
            display.coordinateSystem,
            precision: display.coordinatePrecision,
            crs: display.coordinateCrs,
          );
          try {
            await services.shareService.shareText('${item.name}\n$coordinates');
          } on Object catch (error) {
            if (context.mounted) ItemMenuEntries.say(context, 'Не удалось поделиться: $error');
          }
        } else {
          await LandmarkExportFlow.start(context, item.path);
        }
      } else {
        final message = await ItemActions.share(services, item.path);
        if (context.mounted) ItemMenuEntries.say(context, message);
      }
    case _SheetAction.open:
      if (item.type == LandmarkType.waypoint) {
        final object = await services.geometry.objectFor(item);
        if (!context.mounted) return;
        if (object is WaypointObject) {
          await _openWaypointLocation(context, item.name, object.location);
        } else {
          ItemMenuEntries.say(context, 'Не удалось получить координаты метки');
        }
      } else {
        try {
          await LandmarkDocuments.open(item.path, chooser: true);
        } on PlatformException catch (error) {
          if (context.mounted) ItemMenuEntries.say(context, error.message ?? 'Не удалось открыть файл');
        }
      }
    case _SheetAction.export:
      await LandmarkExportFlow.start(context, item.path);
    case _SheetAction.details:
      await LandmarkDetailsScreen.open(context, item.path);
    case _SheetAction.remove:
      services.onScreen.removeAll([item.path]);
    case _SheetAction.editColor:
      if (item.type == LandmarkType.waypoint) {
        final object = await services.geometry.objectFor(item);
        if (!context.mounted) return;
        final initial = Color(item.colorValue ?? ref.read(settingsServiceProvider).value.display.markerColorArgb);
        final pick = await showWaypointColorPicker(context, initial);
        if (!context.mounted || pick == null) return;
        final colorHex = pick.reset ? null : colorToHex(pick.color);
        try {
          await ref.read(waypointEditsProvider).update(
                item.path,
                name: item.name,
                type: object is WaypointObject ? (object.userMetadata.kind ?? 'generic') : 'generic',
                note: object is WaypointObject ? (object.userMetadata.description ?? '') : '',
                color: colorHex,
                iconFileName: object is WaypointObject ? object.userMetadata.userIcon : null,
              );
        } on WaypointException catch (error) {
          if (context.mounted) ItemMenuEntries.say(context, error.message);
        }
      }
    case _SheetAction.edit:
      if (item.type == LandmarkType.waypoint) {
        await editWaypoint(context, ref, item);
      } else {
        await ItemMenuEntries.properties(item).onTap(context);
      }
    case _SheetAction.delete:
      await ItemMenuEntries.delete(item).onTap(context);
  }
}

Future<void> _openWaypointLocation(BuildContext context, String name, LandmarkLocation location) async {
  final coordinates = '${location.latitude},${location.longitude}';
  final choices = [
    (
      'Проложить маршрут',
      Icons.directions_outlined,
      Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': coordinates}),
    ),
    (
      'Просмотр улиц (Google)',
      Icons.streetview_outlined,
      Uri.https('www.google.com', '/maps/@', {'api': '1', 'map_action': 'pano', 'viewpoint': coordinates}),
    ),
    (
      'Другое приложение…',
      Icons.open_in_new,
      Uri(scheme: 'geo', path: coordinates, queryParameters: {'q': '$coordinates($name)'}),
    ),
    (
      'Google Карты',
      Icons.map_outlined,
      Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': coordinates}),
    ),
  ];
  final link = await showDialog<Uri>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      title: const Text('Открыть с помощью…'),
      children: [
        for (final (label, icon, uri) in choices)
          ListTile(leading: Icon(icon), title: Text(label), onTap: () => Navigator.pop(dialogContext, uri)),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Отмена')),
        ),
      ],
    ),
  );
  if (!context.mounted || link == null) return;
  try {
    await LandmarkDocuments.openMapLink(link, chooser: link.scheme == 'geo');
  } on PlatformException catch (error) {
    if (context.mounted) ItemMenuEntries.say(context, error.message ?? 'Не удалось открыть местоположение');
  }
}

class MapLandmarkSheet extends ConsumerStatefulWidget {
  const MapLandmarkSheet({super.key, required this.item});

  final LandmarkItem item;

  @override
  ConsumerState<MapLandmarkSheet> createState() => _MapLandmarkSheetState();
}

class _MapLandmarkSheetState extends ConsumerState<MapLandmarkSheet> {
  final _drag = DraggableScrollableController();
  final _profileKey = GlobalKey();
  late final _services = ref.read(landmarkServicesProvider);
  LandmarkDetailsData? _data;
  Future<MapLandmarkPreview?>? _preview;

  LandmarkItem get _item => _data?.item ?? widget.item;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _drag.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final item = _services.index.byPath(widget.item.path) ?? widget.item;
    final object = await _services.geometry.objectFor(item);
    if (!mounted) return;
    final display = ref.read(settingsServiceProvider).value.display;
    final container = ProviderScope.containerOf(context, listen: false);
    final data = LandmarkDetailsData(
      item: item,
      folder: ref.read(markerGroupFoldersProvider).display(p.dirname(item.filePath)),
      object: object,
      stats: object == null ? null : _services.calculator.forObject(object),
      sizeBytes: item.isNested ? null : item.fileSizeBytes,
      modified: item.fileModifiedAt,
    );
    setState(() {
      _data = data;
      if (object != null) {
        _preview = renderLandmarkPreview(container, object, _item.colorValue ?? display.markerColorArgb);
      }
    });
  }

  Future<void> _editMedia(WaypointObject point) async {
    final path = _item.path;
    final result = await showMediaWaypointEditor(context, point);
    if (!mounted || result == null) return;
    try {
      await ref.read(waypointEditsProvider).updateMediaParameters(path, point, result);
    } on WaypointMediaWriteException catch (error) {
      if (!mounted) return;
      final labels = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
      ItemMenuEntries.say(
        context,
        [
          if (error.pictureFailed) labels.waypointPictureWriteFailed,
          if (error.audioFailed) labels.waypointAudioWriteFailed,
        ].join('\n'),
      );
    } on WaypointException catch (error) {
      if (mounted) ItemMenuEntries.say(context, error.message);
      return;
    }
    if (mounted) await _load();
  }

  void _pick(_SheetAction action) => Navigator.of(context).pop(action);

  IconButton _action(
    String id,
    String label,
    IconData icon,
    _SheetAction action, {
    bool enabled = true,
    Color? color,
  }) => IconButton(
    key: Key('map_landmark_$id'),
    tooltip: label,
    icon: Icon(icon),
    color: color ?? _sheetTeal,
    onPressed: enabled ? () => _pick(action) : null,
  );

  Widget _sectionHeader(String title, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Row(
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 13, color: Color(0xFF757575), letterSpacing: 0.4),
        ),
        const SizedBox(width: 8),
        const Expanded(child: Divider(height: 1, color: Color(0xFFE0E0E0))),
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
      ],
    ),
  );

  Widget _menuRow(IconData icon, String label, {Color color = _sheetTeal, VoidCallback? onTap}) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
      child: Row(
        children: [
          Icon(icon, size: 22, color: onTap == null ? const Color(0xFFBDBDBD) : color),
          const SizedBox(width: 20),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 16, color: onTap == null ? const Color(0xFF9E9E9E) : const Color(0xFF212121)),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    final size = MediaQuery.sizeOf(context);
    final initial = (.8 * size.shortestSide / size.height).clamp(.33, .8).toDouble();
    final settingsService = ref.watch(settingsServiceProvider);
    final descriptor = ref.watch(descriptorRegistryProvider).of(_item.type);
    return DraggableScrollableSheet(
      controller: _drag,
      expand: false,
      minChildSize: .23,
      initialChildSize: initial,
      maxChildSize: .94,
      snap: true,
      snapSizes: [initial],
      builder: (context, scroll) => Material(
        key: const Key('map_landmark_sheet'),
        color: Colors.white,
        elevation: 6,
        borderRadius: BorderRadius.zero,
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: settingsService,
            builder: (context, _) {
              final settings = settingsService.value;
              final data = _data?.withUnits(settings.units, coordinateSystem: settings.display.coordinateSystem);
              final object = data?.object;
              final mediaPoint =
                  object is WaypointObject &&
                      (object.userMetadata.waypointPhoto?.isNotEmpty == true ||
                          object.userMetadata.waypointAudio?.isNotEmpty == true)
                  ? object
                  : null;
              final track = _item.type == LandmarkType.track;
              final isWaypoint = _item.type == LandmarkType.waypoint;
              final isSet = _item.type == LandmarkType.set || _item.type == LandmarkType.ldkFile;
              final profile = track && data != null ? descriptor.buildDetailsHeader?.call(context, data) : null;
              final iconColor = Color(_item.colorValue ?? settings.display.markerColorArgb);
              return ListView(
                padding: const EdgeInsets.only(bottom: 12),
                controller: scroll,
                children: [
                  Center(
                    child: Container(
                      width: 32,
                      height: 4,
                      margin: const EdgeInsets.only(top: 8, bottom: 4),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
                    child: Row(
                      children: [
                        Icon(
                          object?.userMetadata.waypointPhoto?.isNotEmpty == true
                              ? Icons.camera_alt_outlined
                              : object?.userMetadata.waypointAudio?.isNotEmpty == true
                              ? Icons.mic_none_outlined
                              : ItemRow.iconFor(_item.type),
                          color: iconColor,
                          size: 22,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                data?.folder ?? 'Локальные метки',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontStyle: FontStyle.italic,
                                  color: Color(0xFF757575),
                                ),
                              ),
                              Text(
                                _item.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  fontStyle: FontStyle.italic,
                                  color: Color(0xFF212121),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (mediaPoint != null)
                          IconButton(
                            key: const Key('map_landmark_edit'),
                            tooltip: 'Редактировать',
                            icon: const Icon(Icons.edit),
                            color: const Color(0xFF9E9E9E),
                            onPressed: () => _editMedia(mediaPoint),
                          )
                        else if (!_item.isNested)
                          IconButton(
                            key: const Key('map_landmark_edit'),
                            tooltip: 'Редактировать',
                            icon: const Icon(Icons.edit),
                            color: const Color(0xFF9E9E9E),
                            onPressed: data == null ? null : () => _pick(_SheetAction.edit),
                          ),
                      ],
                    ),
                  ),
                  if (data == null) const SizedBox(height: 124) else _previewStrip(data),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Center(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!isSet)
                              _action(
                                'center',
                                track ? 'Показать весь трек' : 'Центр экрана в точку',
                                Icons.subdirectory_arrow_left,
                                _SheetAction.center,
                              ),
                            if (isWaypoint)
                              _action('target', 'Установить как цель', Icons.arrow_forward, _SheetAction.target),
                            if (track)
                              IconButton(
                                key: const Key('map_landmark_profile'),
                                tooltip: 'Профиль высоты',
                                icon: const Icon(Icons.area_chart_outlined),
                                color: _sheetTeal,
                                onPressed: profile == null
                                    ? null
                                    : () async {
                                        await _drag.animateTo(
                                          .94,
                                          duration: const Duration(milliseconds: 200),
                                          curve: Curves.easeOut,
                                        );
                                        if (_profileKey.currentContext case final context? when context.mounted) {
                                          await Scrollable.ensureVisible(
                                            context,
                                            alignment: .1,
                                            duration: const Duration(milliseconds: 180),
                                          );
                                        }
                                      },
                              ),
                            if (!track) _action('share', 'Поделиться', Icons.share, _SheetAction.share),
                            if (!isSet && (isWaypoint || (!track && !_item.isNested)))
                              _action('open', 'Открыть с помощью...', Icons.open_in_browser, _SheetAction.open),
                            _action('export', 'Экспортировать как...', Icons.exit_to_app, _SheetAction.export),
                            _action('details', 'Детали', Icons.find_in_page_outlined, _SheetAction.details),
                            if (isSet) _action('remove', 'Убрать', Icons.close, _SheetAction.remove),
                            if (!_item.isNested) ...[
                              const SizedBox(
                                height: 22,
                                child: VerticalDivider(width: 12, thickness: 1, color: Color(0xFFE0E0E0)),
                              ),
                              _action(
                                'delete',
                                'Удалить',
                                Icons.delete,
                                _SheetAction.delete,
                                color: _sheetDanger,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (track && data?.stats != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: _summary(
                              'Подъём',
                              '+${DetailsFormat.elevation(data!.stats!.elevationGainMeters, units: data.units)}',
                            ),
                          ),
                          Expanded(
                            child: _summary(
                              'Время',
                              data.stats!.durationMs == null ? '—' : DetailsFormat.duration(data.stats!.durationMs!),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (profile != null) KeyedSubtree(key: _profileKey, child: profile),
                  if (object is WaypointObject) ...[
                    if (object.userMetadata.waypointPhoto case final photo? when photo.isNotEmpty) _photoSection(photo),
                    _locationSection(object.location, data!, settings),
                    if (object.userMetadata.waypointAudio case final audio? when audio.isNotEmpty)
                      ListTile(
                        key: const Key('map_landmark_audio'),
                        leading: const Icon(Icons.mic_none_outlined),
                        title: Text(labels.waypointEditAudio),
                        onTap: () => showWaypointAudio(context, audio),
                      ),
                    if (_item.description?.trim() case final note? when note.isNotEmpty) ...[
                      _sectionHeader('ИНФОРМАЦИЯ'),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: Text(note)),
                    ],
                  ],
                  if (data != null)
                    for (final section in descriptor.buildDetailsSections(context, data))
                      LandmarkDetailsSection(
                        key: ValueKey(section.title),
                        section: section,
                        data: data,
                        onMore: () => _pick(_SheetAction.details),
                      ),
                  _sectionHeader(track ? 'ТРЕК' : isSet ? 'НАБОР ТОЧЕК' : 'ПУТЕВАЯ ТОЧКА'),
                  if (isSet) ...[
                    _menuRow(
                      Icons.arrow_forward,
                      'Автомат. цель - ближ. точка',
                      onTap: () => ItemMenuEntries.say(context, 'Скоро будет доступно'),
                    ),
                    _menuRow(
                      Icons.sensors,
                      'Оповещение о сближении',
                      onTap: () => ItemMenuEntries.say(context, 'Скоро будет доступно'),
                    ),
                    _menuRow(Icons.share, 'Поделиться', onTap: () => _pick(_SheetAction.share)),
                    _menuRow(Icons.exit_to_app, 'Экспортировать как...', onTap: () => _pick(_SheetAction.export)),
                    _menuRow(Icons.find_in_page_outlined, 'Детали', onTap: () => _pick(_SheetAction.details)),
                    _menuRow(Icons.close, 'Убрать', onTap: () => _pick(_SheetAction.remove)),
                  ] else ...[
                    _menuRow(
                      Icons.subdirectory_arrow_left,
                      track ? 'Показать весь трек' : 'Центр экрана в точку',
                      onTap: () => _pick(_SheetAction.center),
                    ),
                    if (isWaypoint)
                      _menuRow(Icons.arrow_forward, 'Установить как цель', onTap: () => _pick(_SheetAction.target)),
                    if (isWaypoint)
                      _menuRow(
                        Icons.sensors,
                        'Оповещение о сближении',
                        onTap: () => ItemMenuEntries.say(context, 'Скоро будет доступно'),
                      ),
                    if (!track) _menuRow(Icons.share, 'Поделиться', onTap: () => _pick(_SheetAction.share)),
                    if (isWaypoint || (!track && !_item.isNested))
                      _menuRow(Icons.open_in_browser, 'Открыть с помощью...', onTap: () => _pick(_SheetAction.open)),
                    _menuRow(Icons.exit_to_app, 'Экспортировать как...', onTap: () => _pick(_SheetAction.export)),
                    _menuRow(Icons.find_in_page_outlined, 'Детали', onTap: () => _pick(_SheetAction.details)),
                    _menuRow(Icons.close, 'Убрать', onTap: () => _pick(_SheetAction.remove)),
                  ],
                  if (!_item.isNested) ...[
                    _sectionHeader('ИЗМЕНИТЬ'),
                    if (isWaypoint || isSet)
                      _menuRow(
                        Icons.palette,
                        'Изменить цвет',
                        color: _sheetDangerDark,
                        onTap: () => _pick(_SheetAction.editColor),
                      ),
                    _menuRow(
                      Icons.edit_outlined,
                      'Изменить свойства',
                      color: _sheetDangerDark,
                      onTap: () => _pick(_SheetAction.edit),
                    ),
                    if (isSet)
                      _menuRow(
                        Icons.timeline,
                        'Изменить точки',
                        color: _sheetDangerDark,
                        onTap: () => ItemMenuEntries.say(context, 'Скоро будет доступно'),
                      ),
                    _menuRow(
                      Icons.delete,
                      'Удалить',
                      color: _sheetDanger,
                      onTap: () => _pick(_SheetAction.delete),
                    ),
                  ],
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12, top: 4),
                      child: TextButton(
                        key: const Key('map_landmark_close'),
                        onPressed: () => Navigator.of(context).pop(),
                        style: TextButton.styleFrom(foregroundColor: _sheetTeal),
                        child: const Text('ЗАКРЫТЬ', style: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.5)),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _summary(String name, String value) => Column(
    children: [
      Text(name.toUpperCase(), style: Theme.of(context).textTheme.labelSmall),
      Text(value, style: Theme.of(context).textTheme.titleLarge),
    ],
  );

  Widget _previewStrip(LandmarkDetailsData data) {
    final object = data.object;
    if (object == null) return const SizedBox.shrink();
    const height = 124.0;
    return SizedBox(
      width: double.infinity,
      height: height,
      child: FutureBuilder<MapLandmarkPreview?>(
          future: _preview,
          builder: (context, snapshot) {
            if (snapshot.data case final preview?) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(preview.image, fit: BoxFit.cover, gaplessPlayback: true),
                  if (preview.attribution case final attribution?)
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Text(attribution, style: const TextStyle(fontSize: 9, backgroundColor: Colors.white70)),
                    ),
                ],
              );
            }
            final points = LandmarkGeometry.pointsOf(object);
            final color = Color(_item.colorValue ?? ref.read(settingsServiceProvider).value.display.markerColorArgb);
            return points.length > 1
                ? GeometryPreview(points: points, color: color, closed: object is AreaObject)
                : ColoredBox(
                    color: Theme.of(context).colorScheme.surfaceContainerLowest,
                    child: Center(child: Icon(ItemRow.iconFor(_item.type), color: color, size: 28)),
                  );
          },
        ),
      );
  }

  Widget _photoSection(Uint8List photo) {
    final labels = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(dense: true, title: Text(labels.waypointPhotoImage.toUpperCase())),
        Center(
          child: InkWell(
            key: const Key('map_landmark_photo'),
            onTap: () => openWaypointPhoto(context, photo),
            child: SizedBox(width: 160, height: 164, child: LandmarkPhoto(bytes: photo)),
          ),
        ),
      ],
    );
  }

  Widget _locationSection(LandmarkLocation at, LandmarkDetailsData data, SettingsConfig settings) {
    final display = settings.display;
    final primary = formatMapCoordinates(
      at.latitude,
      at.longitude,
      display.coordinateSystem,
      precision: display.coordinatePrecision,
      crs: display.coordinateCrs,
    );
    final secondary = display.additionalCoordinateSystem == 'none'
        ? null
        : formatMapCoordinates(
            at.latitude,
            at.longitude,
            display.additionalCoordinateSystem,
            precision: display.coordinatePrecision,
            crs: display.additionalCoordinateCrs,
          );
    return Column(
      children: [
        _sectionHeader(
          'МЕСТОПОЛОЖЕНИЕ',
          trailing: IconButton(
            key: const Key('map_landmark_copy_coords'),
            tooltip: 'Копировать координаты',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            icon: const Icon(Icons.content_paste_outlined, size: 20, color: Color(0xFF757575)),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: primary));
              if (mounted) ItemMenuEntries.say(context, 'Координаты скопированы');
            },
          ),
        ),
        LandmarkDetailsFieldRow(label: 'Координаты', value: [primary, ?secondary].join('\n'), isMultiline: true),
        if (ElevationProfileBuilder.elevationOf(at) case final altitude?)
          LandmarkDetailsFieldRow(
            label: 'Высота',
            value: DetailsFormat.elevation(altitude, units: data.units),
          ),
        LandmarkDetailsFieldRow(label: 'Дата', value: DetailsFormat.dateTimeMs(_item.createdAt)),
      ],
    );
  }
}
