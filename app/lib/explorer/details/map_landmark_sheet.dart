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
import 'landmark_previews.dart';
import 'map_landmark_preview.dart';

enum _SheetAction { center, target, share, open, export, details, remove, edit, delete }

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
  bool _more = false;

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
    color: color ?? Theme.of(context).colorScheme.primary,
    onPressed: enabled ? () => _pick(action) : null,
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
        color: Theme.of(context).colorScheme.surface,
        elevation: 6,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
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
              final profile = track && data != null ? descriptor.buildDetailsHeader?.call(context, data) : null;
              return ListView(
                padding: const EdgeInsets.only(bottom: 18),
                controller: scroll,
                children: [
                  Center(
                    child: Container(
                      width: 32,
                      height: 4,
                      margin: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: Icon(
                      object?.userMetadata.waypointPhoto?.isNotEmpty == true
                          ? Icons.camera_alt_outlined
                          : object?.userMetadata.waypointAudio?.isNotEmpty == true
                          ? Icons.mic_none_outlined
                          : ItemRow.iconFor(_item.type),
                      color: Color(_item.colorValue ?? settings.display.markerColorArgb),
                    ),
                    title: Text(_item.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(data?.folder ?? 'Локальные метки', maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (mediaPoint != null)
                          IconButton(
                            key: const Key('map_landmark_edit'),
                            tooltip: 'Редактировать',
                            icon: const Icon(Icons.edit_outlined),
                            color: Theme.of(context).colorScheme.primary,
                            onPressed: () => _editMedia(mediaPoint),
                          )
                        else if (!_item.isNested)
                          _action(
                            'edit',
                            'Редактировать',
                            Icons.edit_outlined,
                            _SheetAction.edit,
                            enabled: data != null,
                          ),
                        IconButton(
                          key: const Key('map_landmark_close'),
                          tooltip: 'Закрыть',
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                  if (data == null) const SizedBox(height: 124) else _previewStrip(data),
                  Center(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _action(
                            'center',
                            track ? 'Показать весь трек' : 'Показать',
                            Icons.my_location,
                            _SheetAction.center,
                          ),
                          if (_item.type == LandmarkType.waypoint)
                            _action('target', 'Задать цель', Icons.flag_outlined, _SheetAction.target),
                          if (track)
                            IconButton(
                              key: const Key('map_landmark_profile'),
                              tooltip: 'Профиль высоты',
                              icon: const Icon(Icons.area_chart_outlined),
                              color: Theme.of(context).colorScheme.primary,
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
                          if (!track) _action('share', 'Поделиться…', Icons.share_outlined, _SheetAction.share),
                          if (_item.type == LandmarkType.waypoint || (!track && !_item.isNested))
                            _action('open', 'Открыть с помощью…', Icons.open_in_new, _SheetAction.open),
                          _action('export', 'Экспортировать как…', Icons.ios_share, _SheetAction.export),
                          _action('details', 'Детали', Icons.find_in_page_outlined, _SheetAction.details),
                          _action('remove', 'Убрать с экрана', Icons.visibility_off_outlined, _SheetAction.remove),
                          if (!_item.isNested)
                            _action(
                              'delete',
                              'Удалить',
                              Icons.delete_outline,
                              _SheetAction.delete,
                              color: Theme.of(context).colorScheme.error,
                            ),
                        ],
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
                      const ListTile(dense: true, title: Text('ИНФОРМАЦИЯ')),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(note)),
                    ],
                  ],
                  if (data != null) ...[
                    TextButton(
                      key: const Key('map_landmark_more'),
                      onPressed: () => setState(() => _more = !_more),
                      child: Text(_more ? 'СВЕРНУТЬ' : 'ЕЩЁ'),
                    ),
                    if (_more)
                      for (final section in descriptor.buildDetailsSections(context, data))
                        LandmarkDetailsSection(
                          key: ValueKey(section.title),
                          section: section,
                          data: data,
                          onMore: () => _pick(_SheetAction.details),
                        ),
                  ],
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
    final size = MediaQuery.sizeOf(context);
    final width = size.shortestSide;
    const height = 124.0;
    return Center(
      child: SizedBox(
        width: width,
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
            child: SizedBox(
              width: 160,
              height: 164,
              child: Image.memory(
                photo,
                fit: BoxFit.contain,
                cacheWidth: 640,
                errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _locationSection(LandmarkLocation at, LandmarkDetailsData data, SettingsConfig settings) {
    final display = settings.display;
    String coordinatesOf(String format) =>
        formatMapCoordinates(at.latitude, at.longitude, format, precision: display.coordinatePrecision);
    final primary = coordinatesOf(display.coordinateSystem);
    final secondary = display.secondaryLocationFormat == null
        ? null
        : coordinatesOf(display.additionalCoordinateSystem);
    return Column(
      children: [
        ListTile(
          dense: true,
          title: const Text('МЕСТОПОЛОЖЕНИЕ'),
          trailing: IconButton(
            key: const Key('map_landmark_copy_coords'),
            tooltip: 'Копировать координаты',
            icon: const Icon(Icons.content_copy_outlined),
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
