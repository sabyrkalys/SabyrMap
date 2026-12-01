import 'dart:math' as math;
import 'dart:io' as io;

import 'package:app/landmarks/explorer/explorer_controller.dart';
import 'package:app/landmarks/explorer/explorer_state.dart';
import 'package:app/landmarks/explorer/explorer_node.dart';
import 'package:app/landmarks/explorer/explorer_view_mode.dart';
import 'package:app/landmarks/explorer/listing/filter_options.dart';
import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/landmarks/explorer/listing/sort_options.dart';
import 'package:app/landmarks/explorer/places/place_root.dart';
import 'package:app/landmarks/explorer/places/places_provider.dart';
import 'package:app/landmarks/composite/drafts/area_draft.dart';
import 'package:app/landmarks/composite/drafts/route_draft.dart';
import 'package:app/landmarks/composite/drafts/set_draft.dart';
import 'package:app/landmarks/composite/drafts/track_draft.dart';
import 'package:app/landmarks/explorer/statistics/statistics_calculator.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/services/landmark_services.dart';
import 'package:app/landmarks/settings/settings_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../app/landmark_services_provider.dart';
import '../dialogs/confirm_dialog.dart';
import '../map/catalog/catalog_repository.dart';
import '../map/drawing/shape_dialogs.dart';
import '../map/map_crosshair.dart';
import '../map/geo_utils.dart';
import '../map/transfer/map_file_transfer_flow.dart';
import '../mediafile/mediafile_subfolders.dart';
import '../mediafile/media_entry_menu.dart';
import '../mediafile/workspace_pictures.dart';
import '../maps/calibration/picture_calibration_request.dart';
import '../mediafile/workspace_file_operations.dart';
import '../format_bytes.dart';
import '../map/models/map_models.dart';
import '../map/state/map_viewport.dart';
import '../map/map_focus.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng, LatLngBounds;
import '../map/screens/available_maps/device_map_section.dart';
import '../map/screens/layer_details/device_map_file_metadata.dart';
import '../map/screens/available_maps/map_card.dart';
import '../map/screens/available_maps/dropdown_menu.dart';
import '../map/screens/layer_details/layer_details_screen.dart';
import '../map/state/map_layers_controller.dart';
import '../map/services/map_previews.dart';
import '../map/transfer/map_file_transfer.dart';
import '../home/home_nav_scope.dart';
import 'landmark_file_dialog.dart';
import 'dialogs/rename_folder_dialog.dart';
import '../settings/settings_service.dart';
import '../share/landmark_documents.dart';
import '../share/document_import_classifier.dart';
import '../map/screens/available_maps/available_maps_models.dart';
import '../map/screens/available_maps/maps_app_bar.dart';
import '../map/screens/available_maps/storage_bar.dart';
import '../waypoints/new_marker/marker_type.dart';
import '../waypoints/new_marker/new_marker_sheet.dart';
import '../waypoints/waypoint_create_action.dart';
import 'explorer_breadcrumbs.dart';
import 'explorer_create_sheet.dart';
import 'explorer_dropdown_menu.dart';
import 'explorer_providers.dart';
import 'explorer_view_mode_switch.dart';
import 'folder_count_badge.dart';
import 'export/landmark_export_flow.dart';
import 'folder_context_actions.dart';
import 'folder_context_menu.dart';
import 'descriptors/descriptor_registry.dart';
import 'descriptors/landmark_type_descriptor.dart';
import 'details/landmark_details_screen.dart';
import 'item_menu/item_context_menu.dart';
import 'item_menu/item_hooks.dart';
import 'landmark_type_section.dart';
import 'section_menu/section_actions.dart';
import 'section_menu/section_context_menu.dart';
import 'ldk/ldk_create_dialog.dart';
import 'local_landmarks_drawer.dart';
import 'local_landmarks_folder_list.dart';
import 'permission_banner.dart';

/// «Локальные метки»: папки и файлы меток на устройстве, разделы в боковом
/// меню, создание, импорт, выбор и удаление.
class LocalLandmarksScreen extends ConsumerStatefulWidget {
  const LocalLandmarksScreen({
    super.key,
    this.initialFolder,
    this.drawerBuilder,
    this.myMaps = false,
    this.onCloseBrowser,
    this.onShowDeviceMaps,
  });

  /// Папка, открытая при входе; null — корень «Мои метки».
  final String? initialFolder;
  final bool myMaps;
  final VoidCallback? onCloseBrowser;
  final Future<void> Function(List<MapSource>, {List<double>? bounds, required bool asOverlay})? onShowDeviceMaps;

  /// Lets the caller keep its navigation menu while browsing the media files.
  final Widget Function(BuildContext context, bool isOpen, VoidCallback onClose, VoidCallback onOpenRoot)?
      drawerBuilder;

  @override
  ConsumerState<LocalLandmarksScreen> createState() => _LocalLandmarksScreenState();
}

class _LocalLandmarksScreenState extends ConsumerState<LocalLandmarksScreen> {
  late final LandmarkServices _services = ref.read(landmarkServicesProvider);
  ExplorerController get _explorer => _services.explorerController;

  List<PlaceRoot> _places = const [];
  StorageUsage? _deviceUsage;

  /// Память раздела с текущей папкой.
  StorageUsage? _folderUsage;
  bool _drawerOpen = false;
  bool _menuOpen = false;
  String? _shownError;
  String? _accessFolder;
  bool _hasAccess = true;
  bool _importing = false;
  MapViewport? _mediaViewport;
  final _mediaScrollController = ScrollController();
  bool get _fastMediaScroll => _services.settings.getString(SettingsKeys.mediaFastScroll) == 'true';
  bool get _collapsibleMediaSections => _services.settings.getString(SettingsKeys.mediaCollapsibleSections) != 'false';
  late final _mediaOperations = WorkspaceFileOperations(_services.paths.appRoot, protectedPaths: [
    p.join(_services.paths.maps, kOrthophotoSubfolder),
    p.join(_services.paths.maps, 'regions'),
    _services.paths.importDefault,
    _services.paths.recordedTracks,
    _services.paths.exportedLandmarks,
    p.join(_services.paths.landmarks, '.unsaved_tracks'),
  ]);

  /// Контекст под [ItemHooks] — для меню элементов и секций.
  BuildContext? _hooksContext;

  @override
  void initState() {
    super.initState();
    _explorer.addListener(_onExplorer);
    _explorer.selection.addListener(_onExplorer);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openInitial());
  }

  @override
  void dispose() {
    _explorer.removeListener(_onExplorer);
    _explorer.selection.removeListener(_onExplorer);
    _explorer.selection.deactivate();
    _mediaScrollController.dispose();
    super.dispose();
  }

  /// «Назад» снимает выбор или поднимается на папку выше; в корне места
  /// закрывает экран.
  bool get _canPop {
    final state = _explorer.state;
    final folder = state.currentFolder;
    final root = widget.myMaps ? widget.initialFolder : state.currentPlace?.path;
    if (_drawerOpen || _menuOpen || _explorer.selection.state.isActive) return false;
    return folder == null || root == null || !p.isWithin(root, folder);
  }

  void _onBack(bool didPop, Object? _) {
    if (didPop) return;
    if (_drawerOpen || _menuOpen) {
      setState(() => _drawerOpen = _menuOpen = false);
    } else if (_explorer.selection.state.isActive) {
      _explorer.selection.deactivate();
    } else {
      _explorer.goUp();
    }
  }

  Future<void> _openInitial() async {
    _places = await _services.placesProvider.listPlaces();
    final device = _places.where((pl) => pl.kind == PlaceRootKind.deviceFolder).firstOrNull;
    if (device != null) _deviceUsage = await _usageOf(device.path);
    if (!mounted) return;
    if (widget.myMaps) {
      final viewport = await ref.read(mapViewportProvider.notifier).read();
      if (!mounted) return;
      _mediaViewport = viewport;
    }
    final landmarks = _places.where((pl) => pl.kind == PlaceRootKind.landmarks).firstOrNull;
    final initial = widget.initialFolder;
    final media = _places.where((pl) => pl.kind == PlaceRootKind.mediaFiles).firstOrNull ??
        (widget.myMaps && initial != null
          ? PlaceRoot(id: 'mediafiles', title: 'Медиафайлы', path: p.dirname(initial), kind: PlaceRootKind.mediaFiles)
          : null);
    if (initial != null && media != null && (p.equals(initial, media.path) || p.isWithin(media.path, initial))) {
      await _explorer.openPlace(media);
      if (!p.equals(initial, media.path)) await _explorer.openFolder(initial);
      if (mounted && widget.myMaps) await _reloadMediaCatalog();
      return;
    }
    if (landmarks != null) {
      await _explorer.openPlace(landmarks);
      if (initial != null && !p.equals(initial, landmarks.path)) await _explorer.openFolder(initial);
    } else if (initial != null) {
      await _explorer.openFolder(initial);
    }
  }

  Future<StorageUsage?> _usageOf(String path) async {
    final info = ref.read(storageInfoProvider);
    final total = await info.totalBytes(path);
    final free = await info.freeBytes(path);
    if (total == null || free == null || total <= 0) return null;
    return StorageUsage(path: path, usedBytes: total - free, totalBytes: total);
  }

  void _onExplorer() {
    if (!mounted) return;
    final state = _explorer.state;
    final error = state.errorMessage;
    if (error != null && error != _shownError) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
    _shownError = error;
    final folder = state.currentFolder;
    if (folder != null && folder != _accessFolder && !state.isLoading) {
      _accessFolder = folder;
      ref.read(mapViewportProvider.notifier).read().then((viewport) {
        if (mounted) setState(() => _mediaViewport = viewport);
      });
      _services.permissionService.hasAccess(folder).then((ok) {
        if (mounted && _accessFolder == folder) setState(() => _hasAccess = ok);
      });
      _usageOf(folder).then((usage) {
        if (mounted && _accessFolder == folder) setState(() => _folderUsage = usage);
      });
    }
    setState(() {});
  }

  /// Файлы на диске изменились — обновить список (карта узнаёт об этом
  /// из индекса меток сама).
  Future<void> _changed() => _explorer.refresh();

  Future<void> _activate() async {
    final granted = await _services.permissionService.request();
    if (!mounted) return;
    if (granted) {
      await _explorer.refresh();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Доступ не предоставлен')));
    }
  }

  /// Открывает папку закладки внутри её раздела (чтобы «Назад» и путь в
  /// шапке шли от раздела).
  Future<void> _openBookmark(String path) async {
    setState(() => _drawerOpen = false);
    final place = _places.where((pl) => p.equals(pl.path, path) || p.isWithin(pl.path, path)).firstOrNull;
    if (place != null && _explorer.state.currentPlace?.id != place.id) await _explorer.openPlace(place);
    await _explorer.openFolder(path);
  }

  Future<void> _onPlace(PlaceRoot place) async {
    setState(() => _drawerOpen = false);
    await _explorer.openPlace(place);
  }

  /// Короткое нажатие: в режиме выбора — отметка, иначе — детализация.
  Future<void> _onItemTap(LandmarkItem item) async {
    final selection = _explorer.selection;
    if (selection.state.isActive) {
      selection.toggle(item.path);
      return;
    }
    await _openDetails(item.path);
  }

  /// Долгое нажатие: в режиме выбора — отметка, иначе — меню элемента.
  Future<void> _onItemLongPress(LandmarkItem item) async {
    final selection = _explorer.selection;
    if (selection.state.isActive) return selection.toggle(item.path);
    await ItemContextMenu.show(_hooksContext ?? context, item);
  }

  /// Детализация метки; ☰ в ней открывает боковую панель здесь.
  Future<void> _openDetails(String path) async {
    final openDrawer = await LandmarkDetailsScreen.open(context, path);
    if (!mounted) return;
    if (openDrawer) setState(() => _drawerOpen = true);
    await _changed();
  }

  Future<void> _deleteSelected() async {
    final paths = _explorer.selection.snapshot();
    if (paths.isEmpty) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Удалить ${paths.length} файл.?',
      message: 'Файлы будут удалены с устройства без возможности восстановления.',
      confirmLabel: 'УДАЛИТЬ',
    );
    if (!ok) return;
    final result = await _services.explorerOperations.deleteSelected(paths);
    _explorer.selection.deactivate();
    await _changed();
    if (!mounted || result.success) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.errorMessage ?? 'Не всё удалено')));
  }

  Future<void> _create() async {
    final type = await showExplorerCreateSheet(context);
    if (type == null || !mounted) return;
    final folder = _explorer.state.currentFolder;
    if (folder == null) return;
    switch (type.id) {
      case ExplorerCreateIds.folder:
        await _createFolder(folder, folderAlreadySelected: true);
      case ExplorerCreateIds.landmarkFile:
        await _createLdk(folder);
      case ExplorerCreateIds.import:
        await _import();
      case MarkerTypeIds.waypoint:
        await createWaypointAtCrosshair(context, ref, folder: folder);
        await _changed();
      case 'waypoint_set' || 'route' || 'path' || 'area':
        await _createComposite(type, folder);
      // Круг и текст — в прицеле карты, в открытую папку.
      case MarkerTypeIds.circle:
        await createCircleAtCrosshair(context, ProviderScope.containerOf(context, listen: false), folder: folder);
        await _changed();
      case MarkerTypeIds.text:
        await createTextAtCrosshair(context, ProviderScope.containerOf(context, listen: false), folder: folder);
        await _changed();
      default:
        _snack('«${type.title}» пока нельзя создать: формат меток этого не поддерживает');
    }
  }

  /// Набор, маршрут, путь или область с первой точкой у прицела карты.
  Future<void> _createComposite(MarkerType type, String folder) async {
    final at = ref.read(mapCrosshairProvider);
    if (at == null) return _snack('Карта ещё не готова');
    final name = await _askName(type.title);
    if (name == null) return;
    final anchor = LandmarkLocation(latitude: at.latitude, longitude: at.longitude);
    final creation = _services.compositeCreation;
    await _guard(() async {
      switch (type.id) {
        case 'waypoint_set':
          await creation.createSet(SetDraft(name: name, targetFolder: folder), anchor);
        case 'route':
          await creation.createRoute(RouteDraft(name: name, targetFolder: folder), anchor);
        case 'path':
          await creation.createTrack(TrackDraft(name: name, targetFolder: folder, initialLocations: [anchor]), anchor);
        case 'area':
          await creation.createArea(AreaDraft(name: name, targetFolder: folder, isClosed: false), anchor);
      }
    });
    await _explorer.refresh();
  }

  Future<void> _import() async {
    if (_importing) return;
    _importing = true;
    final folder = _explorer.state.currentFolder;
    final place = _explorer.state.currentPlace;
    final localFolder = folder == null || p.equals(folder, _services.paths.landmarks) ||
        p.isWithin(_services.paths.landmarks, folder);
    try {
      if (place?.kind == PlaceRootKind.mediaFiles && folder != null &&
          p.equals(p.join(place!.path, kSharedOrthophotoSubfolder), folder)) {
        final catalog = ref.read(catalogProvider.notifier);
        if (await MapFileTransferFlow.importOrthophoto(context, folder) && mounted) {
          await catalog.reload();
          await _changed();
          if (mounted) _snack('Ортофотоплан добавлен в «Карты на экране»');
        }
        return;
      }
      final imported = await MapFileTransferFlow.importFile(
        context,
        folder: localFolder ? PlacesProvider.androidDownloads : folder,
        onBrowseLandmark: _openDetails,
      );
      if (imported.isNotEmpty && mounted) {
        await ref.read(catalogProvider.notifier).reload();
        if (mounted) _snack(widget.myMaps ? 'Карта добавлена в «Мои карты»' : 'Карта добавлена в «Свои карты»');
      }
    } finally {
      _importing = false;
    }
  }

  /// Новый файл меток (`.ldk`) в [folder].
  Future<void> _createLdk(String folder) async {
    final at = ref.read(mapCrosshairProvider);
    await LdkCreateDialog.createIn(
      context,
      _services,
      folder,
      at: at == null ? null : LandmarkLocation(latitude: at.latitude, longitude: at.longitude),
    );
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on Exception catch (e) {
      _snack('Не удалось создать: $e');
    }
  }

  void _snack(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<String?> _askName(String title) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(title: title),
    );
    final trimmed = name?.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '');
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _onMenu(ExplorerMenuAction action) async {
    setState(() => _menuOpen = false);
    switch (action) {
      case ExplorerMenuAction.sort:
        final sort = await _pickSort(_explorer.state.sort);
        if (sort != null) await _explorer.setSort(sort);
      case ExplorerMenuAction.filter:
        final filter = await _pickFilter(_explorer.state.filter);
        if (filter != null) await _explorer.setFilter(filter);
      case ExplorerMenuAction.statistics:
        await _showStatistics();
      case ExplorerMenuAction.selectAll:
        _explorer.selection
          ..activate()
          ..selectAll([for (final n in _explorer.state.nodes.whereType<ExplorerItemNode>()) n.path]);
      case ExplorerMenuAction.viewMode:
        await _explorer.setViewMode(ExplorerViewModeSwitch.next(_explorer.state.viewMode));
      case ExplorerMenuAction.importFile:
        await _import();
    }
  }

  Future<SortOptions?> _pickSort(SortOptions current) => showModalBottomSheet<SortOptions>(
    context: context,
    backgroundColor: NewMarkerSheet.background,
    builder: (context) {
      const labels = {
        SortField.name: 'По имени',
        SortField.date: 'По дате',
        SortField.distanceFromScreenCenter: 'По расстоянию от центра',
        SortField.length: 'По длине',
        SortField.duration: 'По длительности',
        SortField.elevationGain: 'По набору высоты',
        SortField.area: 'По площади',
        SortField.maxElevation: 'По высоте',
        SortField.slope: 'По среднему уклону',
        SortField.speed: 'По скорости',
        SortField.calories: 'По калориям',
      };
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final field in SortField.values)
              ListTile(
                key: Key('sort_${field.name}'),
                title: Text(labels[field]!),
                trailing: field == current.field
                    ? Icon(
                        current.direction == SortDirection.ascending ? Icons.arrow_upward : Icons.arrow_downward,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.pop(
                  context,
                  field == current.field
                      ? current.copyWith(
                          direction: current.direction == SortDirection.ascending
                              ? SortDirection.descending
                              : SortDirection.ascending,
                        )
                      : SortOptions(field: field),
                ),
              ),
          ],
        ),
      );
    },
  );

  Future<ItemFilter?> _pickFilter(ItemFilter current) => showModalBottomSheet<ItemFilter>(
    context: context,
    backgroundColor: NewMarkerSheet.background,
    builder: (context) {
      const labels = {
        null: 'Все типы',
        LandmarkType.waypoint: 'Путевые точки',
        LandmarkType.set: 'Наборы точек',
        LandmarkType.route: 'Маршруты',
        LandmarkType.track: 'Треки',
        LandmarkType.area: 'Области',
        LandmarkType.circle: 'Круги',
        LandmarkType.text: 'Тексты',
        LandmarkType.ldkFile: 'Файлы меток',
      };
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final MapEntry(key: type, value: label) in labels.entries)
              ListTile(
                key: Key('filter_${type?.extension ?? 'all'}'),
                title: Text(label),
                trailing: current.onlyType == type
                    ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                    : null,
                onTap: () => Navigator.pop(context, current.copyWith(onlyType: type)),
              ),
          ],
        ),
      );
    },
  );

  Future<void> _showStatistics() {
    final stats = const StatisticsCalculator().calculate(_explorer.allItems);
    String km(double m) => '${(m / 1000).toStringAsFixed(2)} км';
    final d = Duration(milliseconds: stats.totalDurationMs);
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Статистика'),
        content: Column(
          key: const Key('explorer_statistics'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Файлов: ${stats.itemCount}'),
            Text('Длина: ${km(stats.totalLengthMeters)}'),
            Text('Время в пути: ${d.inHours} ч ${d.inMinutes % 60} мин'),
            Text('Набор высоты: ${stats.totalElevationGainMeters.round()} м'),
            ListenableBuilder(
              listenable: ref.read(settingsServiceProvider),
              builder: (context, _) => Text('Площадь: ${formatArea(stats.totalAreaSquareMeters, ref.read(settingsServiceProvider).value.units.area)}'),
            ),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('ЗАКРЫТЬ'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _explorer.state;
    final selection = _explorer.selection.state;
    final place = state.currentPlace;
    final sharedMedia = place?.kind == PlaceRootKind.mediaFiles;
    final folder = state.currentFolder;
    final picturesFolder = sharedMedia && folder != null && _isPicturesFolder(folder);
    final fileBrowser = widget.myMaps || sharedMedia;
    final addButtonKey = switch ((widget.myMaps, picturesFolder, sharedMedia)) {
      (true, _, _) => const Key('my_maps_create'),
      (_, true, _) => const Key('pictures_create'),
      (_, _, true) => const Key('media_create_folder'),
      _ => const Key('explorer_fab'),
    };
    final allowImport = !sharedMedia ||
        (folder != null &&
            (p.equals(folder, place!.path) ||
                [kMapsSubfolder, 'landmarks'].any((name) {
                  final category = p.join(place.path, name);
                  return p.equals(folder, category) || p.isWithin(category, folder);
                })));
    final folders = [
      for (final folder in state.nodes.whereType<ExplorerFolderNode>())
        ExplorerFolderNode(
          path: folder.path,
          name: place?.folderTitle(folder.name, parentPath: p.dirname(folder.path)) ?? folder.name,
        ),
    ];
    final items = state.nodes.whereType<ExplorerItemNode>().toList();
    final theme = Theme.of(context);
    final subtitle = widget.myMaps
        ? _myMapsSubtitle(folder)
        : ExplorerBreadcrumbs.of(
            place == null
                ? null
                : PlaceRoot(
                    id: place.id,
                    title: LocalLandmarksDrawer.titleOf(place, _deviceUsage),
                    path: place.path,
                    kind: place.kind,
                  ),
            state.currentFolder,
          );
    return PopScope(
      canPop: _canPop,
      onPopInvokedWithResult: _onBack,
      child: ItemHooks(
        onOpen: _openDetails,
        child: Builder(
          builder: (hooksContext) {
            // Меню открываются от контекста под хуками: действия находят их.
            _hooksContext = hooksContext;
            return Scaffold(
              floatingActionButton: selection.isActive || fileBrowser && (_drawerOpen || _menuOpen)
                  ? null
                  : FloatingActionButton(
                      key: addButtonKey,
                      tooltip: fileBrowser ? 'Создать папку' : null,
                      onPressed: !fileBrowser
                          ? _create
                          : folder == null || state.isLoading
                          ? null
                          : () => _createFolder(folder),
                      child: const Icon(Icons.add),
                    ),
              bottomNavigationBar: selection.isActive
                  ? _selectionBar(theme, selection.count)
                  : (_mediaOperations.clipboardPath != null
                        ? _mediaClipboardBar()
                        : (_explorer.clipboard.isEmpty ? null : _clipboardBar(theme))),
              body: Column(
                children: [
                  MapsAppBar(
                    title: widget.myMaps
                        ? 'Карты на устройстве'
                        : sharedMedia
                        ? (widget.drawerBuilder != null ? 'Карты на устройстве' : place!.title)
                        : 'Локальные метки',
                    subtitle: sharedMedia && subtitle == place!.title ? null : subtitle,
                    onMenu: () => setState(() {
                      _menuOpen = false;
                      _drawerOpen = !_drawerOpen;
                    }),
                    onClose: widget.onCloseBrowser ?? () => Navigator.of(context).maybePop(),
                    onMore: () => setState(() {
                      _drawerOpen = false;
                      _menuOpen = !_menuOpen;
                    }),
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Column(
                            children: [
                              if (!widget.myMaps)
                                StorageBar(
                                  key: const Key('explorer_storage'),
                                  usage: _folderUsage,
                                  caption: sharedMedia
                                      ? foldersCaption(folders.length)
                                      : '${_explorer.allItems.length} файл. · ${foldersCaption(folders.length)}',
                                ),
                              const Divider(height: 1),
                              if (!_hasAccess && !sharedMedia) PermissionBanner(onActivate: _activate),
                              if (place?.kind == PlaceRootKind.downloads ||
                                  place?.kind == PlaceRootKind.deviceFolder ||
                                  (sharedMedia && allowImport))
                                Center(
                                  child: TextButton.icon(
                                    key: const Key('explorer_import_files'),
                                    onPressed: _import,
                                    icon: const Icon(Icons.file_open_outlined),
                                    label: const Text('Импортировать…'),
                                  ),
                                ),
                              Expanded(child: _list(state, selection.isActive, folders, items)),
                            ],
                          ),
                        ),
                        Positioned.fill(child: _buildDrawer(place)),
                        Positioned.fill(
                          child: sharedMedia && widget.drawerBuilder != null
                              ? MapsDropdownMenu(
                                  isOpen: _menuOpen,
                                  actions: const [
                                    MapsMenuAction.settings,
                                    MapsMenuAction.fileHelp,
                                    MapsMenuAction.openFiles,
                                  ],
                                  onSelected: _onMediaMenu,
                                  onDismiss: () => setState(() => _menuOpen = false),
                                )
                              : ExplorerDropdownMenu(
                                  isOpen: _menuOpen,
                                  viewMode: state.viewMode,
                                  allowImport: allowImport,
                                  onSelected: _onMenu,
                                  onDismiss: () => setState(() => _menuOpen = false),
                                ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildDrawer(PlaceRoot? place) {
    void close() => setState(() => _drawerOpen = false);
    final drawerBuilder = widget.drawerBuilder;
    if (drawerBuilder != null) {
      return drawerBuilder(context, _drawerOpen, close, () {
        if (widget.myMaps && widget.initialFolder != null) {
          close();
          _explorer.openFolder(widget.initialFolder!);
        } else if (place?.kind == PlaceRootKind.mediaFiles) {
          _onPlace(place!);
        } else {
          close();
        }
      });
    }
    return LocalLandmarksDrawer(
      bookmarkController: _services.bookmarkController,
      onBookmark: _openBookmark,
      isOpen: _drawerOpen,
      places: _places,
      currentPlace: place,
      deviceUsage: _deviceUsage,
      onPlace: _onPlace,
      onClose: close,
    );
  }

  /// «1 папка», «3 папки», «5 папок».
  static String foldersCaption(int n) {
    final mod10 = n % 10;
    final mod100 = n % 100;
    final word = mod10 == 1 && mod100 != 11
        ? 'папка'
        : (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14) ? 'папки' : 'папок');
    return '$n $word';
  }

  Widget _list(ExplorerState state, bool selecting, List<ExplorerFolderNode> folders, List<ExplorerItemNode> items) {
    if (state.isLoading || state.currentFolder == null) {
      return const Center(child: CircularProgressIndicator(key: Key('explorer_loading')));
    }
    if (state.currentPlace?.kind == PlaceRootKind.mediaFiles) {
      return _sharedMediaList(state.currentFolder!, folders);
    }
    if (state.nodes.isEmpty) {
      final theme = Theme.of(context);
      return Center(
        key: const Key('explorer_empty'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_open, size: 48, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 8),
            Text('Папка пуста', style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _explorer.refresh,
      child: ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom + 88),
        children: [
          LocalLandmarksFolderList(
            folders: folders,
            onOpen: _explorer.openFolder,
            onMenu: (f) => FolderContextMenu.show(context, f),
          ),
          for (final d in ref.read(descriptorRegistryProvider).all)
            ListenableBuilder(
              listenable: ref.read(settingsServiceProvider),
              builder: (context, _) => LandmarkTypeSection(
              units: ref.read(settingsServiceProvider).value.units,
              descriptor: d,
              items: _sectionItems(d, items),
              viewMode: SectionActions.viewModeOf(_services, d),
              groupName: _groupName(state),
              dense: state.viewMode == ExplorerViewMode.list,
              selecting: selecting,
              isSelected: _explorer.selection.contains,
              onTap: _onItemTap,
              onLongPress: _onItemLongPress,
              onSectionMenu: () => SectionContextMenu.show(_hooksContext ?? context, d.type),
              ),
            ),
        ],
      ),
    );
  }

  String _myMapsSubtitle(String? path) {
    final root = widget.initialFolder!;
    if (path == null || !p.isWithin(root, path)) return myMapsDeviceFolder.name;
    return '${myMapsDeviceFolder.name} / ${p.split(p.relative(path, from: root)).join(' / ')}';
  }

  Future<void> _createFolder(String parent, {bool folderAlreadySelected = false}) async {
    final name = folderAlreadySelected ? await showFolderNameDialog(context) : await showFolderCreation(context);
    if (name == null || !mounted || parent != _explorer.state.currentFolder) return;
    await _guard(() async {
      final path = await _services.folders.createSubfolder(parent, name, allowAutomaticName: true);
      if (mounted && parent == _explorer.state.currentFolder) await _explorer.openFolder(path);
    });
  }

  Future<void> _reloadMediaCatalog() async {
    try {
      await ref.read(catalogProvider.notifier).reload();
    } on Exception {
      _snack('Не удалось обновить список карт');
    }
  }

  bool _isPicturesFolder(String folder) {
    final pictures = p.join(_explorer.state.currentPlace!.path, p.basename(_services.paths.pictures));
    return p.equals(folder, pictures) || p.isWithin(pictures, folder);
  }

  void _calibratePicture(String path) {
    HomeNavScope.current?.closeMenu?.call();
    ref.read(pictureCalibrationProvider.notifier).set(path);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<List<String>> _mediaFilePaths(String folder) async {
    final root = _explorer.state.currentPlace!.path;
    if (p.equals(folder, p.join(root, kSharedOrthophotoSubfolder))) {
      final files = await ref.read(catalogRepositoryProvider).orthophotoFiles();
      return files.values.map((file) => file.path).toList();
    }
    return (await _services.storage.listFiles(folder)).map((file) => file.path).toList();
  }

  Future<({List<String> files, List<WorkspacePicture> pictures})> _mediaContents(String folder) async {
    final picturesFolder = _isPicturesFolder(folder);
    final files = await _mediaFilePaths(folder);
    if (!picturesFolder) return (files: files, pictures: const <WorkspacePicture>[]);
    final pictures = await WorkspacePicture.readAll(files.where(isWorkspacePicture));
    return (files: files.where((file) => !isWorkspacePicture(file)).toList(), pictures: pictures);
  }

  Widget _sharedMediaList(String folder, List<ExplorerFolderNode> folders) => FutureBuilder(
    key: ValueKey(folder),
    future: _mediaContents(folder),
    builder: (context, snapshot) {
      final files = snapshot.data?.files;
      final pictures = snapshot.data?.pictures ?? const [];
      final maps = _mapEntriesIn(folder)
          .where((map) => !widget.myMaps || !folders.any((entry) => p.equals(entry.path, map.info.path!)))
          .toList();
      final visibleFolders = widget.myMaps
          ? folders.where((entry) => !maps.any((map) => p.equals(entry.path, _packageIn(folder, map.info)))).toList()
          : folders;
      final list = RefreshIndicator(
        onRefresh: () async {
          await _explorer.refresh();
          if (mounted && widget.myMaps) await _reloadMediaCatalog();
        },
        child: ListView(
          controller: _mediaScrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom + 88),
          children: [
            LocalLandmarksFolderList(
              folders: visibleFolders,
              onOpen: _explorer.openFolder,
              onMenu: (folder) => _mediaEntryMenu(folder.path, folder.name, folder: true),
              countAllFiles: true,
              countsFor: (path) {
                final root = _explorer.state.currentPlace!.path;
                if (!p.equals(path, p.join(root, kSharedOrthophotoSubfolder))) return null;
                return _mediaFilePaths(path).then((files) => FolderCounts(folders: 0, files: files.length));
              },
            ),
            if (files != null || maps.isNotEmpty) _mediaFiles(folder, files ?? const [], maps),
            if (pictures.isNotEmpty)
              WorkspacePictures(
                pictures: pictures,
                collapsible: _collapsibleMediaSections,
                sort: PictureSort.values.where((option) =>
                  option.name == _services.settings.getString(SettingsKeys.mediaPictureSort)).firstOrNull ?? PictureSort.name,
                onSort: (option) async {
                  await _services.settings.setString(SettingsKeys.mediaPictureSort, option.name);
                  if (mounted) setState(() {});
                },
                onOpen: _calibratePicture,
                onMenu: (path) => _mediaEntryMenu(path, p.basename(path), folder: false, picture: true),
              ),
            if (files?.isEmpty == true && pictures.isEmpty && visibleFolders.isEmpty && maps.isEmpty)
              const ListTile(title: Text('Папка пуста')),
            if (snapshot.hasError) const ListTile(title: Text('Не удалось прочитать файлы в папке')),
          ],
        ),
      );

      return widget.drawerBuilder != null && _fastMediaScroll
          ? Scrollbar(controller: _mediaScrollController, interactive: true, thumbVisibility: true, child: list)
          : list;
    },
  );

  Future<void> _onMediaMenu(MapsMenuAction action) async {
    setState(() => _menuOpen = false);
    switch (action) {
      case MapsMenuAction.settings:
        await _showMediaSettings();
      case MapsMenuAction.fileHelp:
        await showLandmarkFileDialog<void>(
          context,
          (_) => LandmarkFileDialog(
            title: 'Медиафайлы',
            content: const Text(
              'Тап по папке открывает её. Удержание открывает действия. Карты можно показать на экране, а поддерживаемые файлы импортировать в соответствующий раздел.',
            ),
          ),
        );
      case MapsMenuAction.openFiles:
        try {
          await LandmarkDocuments.openFolderInFiles(_explorer.state.currentFolder!);
        } on Exception {
          _snack('Не удалось открыть системный проводник');
        }
      case MapsMenuAction.filter:
      case MapsMenuAction.search:
        break;
    }
  }

  Future<void> _showMediaSettings() async {
    var fastScroll = _fastMediaScroll;
    var collapsible = _collapsibleMediaSections;
    final apply = await showLandmarkFileDialog<bool>(
      context,
      (dialog) => StatefulBuilder(
        builder: (context, update) => LandmarkFileDialog(
          title: 'Настройки',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CheckboxListTile(
                key: const Key('media_fast_scroll'),
                title: const Text('Включить быструю прокрутку'),
                value: fastScroll,
                onChanged: (value) => update(() => fastScroll = value!),
              ),
              CheckboxListTile(
                key: const Key('media_collapsible_sections'),
                title: const Text('Использовать сворачиваемые разделы'),
                value: collapsible,
                onChanged: (value) => update(() => collapsible = value!),
              ),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('ОК'))],
        ),
      ),
    );
    if (!mounted || apply != true) return;
    await _services.settings.setString(SettingsKeys.mediaFastScroll, '$fastScroll');
    await _services.settings.setString(SettingsKeys.mediaCollapsibleSections, '$collapsible');
    if (mounted) setState(() {});
  }

  Widget _mediaClipboardBar() => Material(
    elevation: 8,
    child: SafeArea(
      top: false,
      child: Row(
        children: [
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              '${_mediaOperations.cut ? 'Вырезано' : 'Скопировано'}: ${p.basename(_mediaOperations.clipboardPath!)}',
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: Size.zero),
            onPressed: () => _mediaOperation(() async {
              final source = _mediaOperations.clipboardPath!;
              if (_mediaOperations.cut && !await _canChangeMedia(source)) return;
              final target = await _mediaOperations.paste(_explorer.state.currentFolder!);
              if (target != null && target != source && _mediaOperations.cut) {
                await _services.bookmarkController.updatePath(source, target);
              }
            }),
            child: const Text('ВСТАВИТЬ'),
          ),
          IconButton(
            tooltip: 'Очистить',
            onPressed: () => setState(() => _mediaOperations.clipboardPath = null),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    ),
  );

  Future<void> _mediaOperation(Future<void> Function() action, {bool reloadMaps = true}) async {
    try {
      await action();
      if (!mounted) return;
      await _explorer.refresh();
      if (!mounted) return;
      if (reloadMaps) {
        await ref.read(catalogProvider.notifier).reload();
        if (mounted) ref.invalidate(localMapInfoProvider);
      }
    } on Exception catch (error) {
      _snack(error is io.FileSystemException ? error.message : 'Не удалось выполнить действие');
    }
    if (mounted) setState(() {});
  }

  Future<bool> _canChangeMedia(String path) async {
    final info = await ref.read(localMapInfoProvider.future);
    final layers = ref.read(mapLayersProvider);
    final active = {layers.baseSourceId, ...layers.overlays.map((layer) => layer.sourceId)};
    final inUse = info.entries.any(
      (entry) =>
          active.contains(entry.key) &&
          entry.value.path != null &&
          (p.equals(path, entry.value.path!) || p.isWithin(path, entry.value.path!)),
    );
    if (inUse) _snack('Сначала уберите эту карту с экрана');
    return !inUse;
  }

  Future<void> _mediaEntryMenu(
    String path,
    String name, {
    required bool folder,
    bool picture = false,
    MapSource? map,
    List<double>? bounds,
  }) async {
    final layers = ref.read(mapLayersProvider);
    final active =
        map != null && (layers.baseSourceId == map.id || layers.overlays.any((layer) => layer.sourceId == map.id));
    final isolated = (ref.read(catalogProvider).value ?? const <MapProvider>[])
        .where((provider) => provider.isolated)
        .expand((provider) => provider.sources)
        .map((source) => source.id)
        .toSet();
    final filename = p.basename(path);
    final isInstalledImage = map != null && {'.kml', '.kmz'}.contains(p.extension(filename).toLowerCase());
    final canAddOverlay =
        map != null &&
        map.canBeOverlay &&
        !map.id.startsWith(CatalogRepository.orthophotoPrefix) &&
        !isolated.contains(map.id) &&
        !isolated.contains(layers.baseSourceId);
    final action = await showMediaEntryMenu(
      context,
      name: name,
      folder: folder,
      editable: _mediaOperations.canModify(path),
      map: map != null,
      picture: picture,
      active: active,
      canAddOverlay: canAddOverlay,
      canImport:
          !folder &&
          !isInstalledImage &&
          DocumentImportClassifier(_services.formatRegistry).supportsFilename(filename),
    );
    if (!mounted || action == null) return;
    if (action == MediaEntryAction.calibrate) {
      _calibratePicture(path);
      return;
    }
    if (action == MediaEntryAction.openWith) {
      try {
        await LandmarkDocuments.open(path, chooser: true);
      } on Exception {
        if (mounted) _snack('Не удалось открыть снимок');
      }
      return;
    }
    if (picture && action == MediaEntryAction.details) {
      try {
        final stat = await io.File(path).stat();
        if (!mounted) return;
        if (stat.type != io.FileSystemEntityType.file) throw const io.FileSystemException('Снимок не найден');
        await showWorkspacePictureDetails(context, WorkspacePicture(path, stat));
      } on io.FileSystemException {
        if (mounted) _snack('Не удалось прочитать данные снимка');
      }
      return;
    }
    if (map != null && (action == MediaEntryAction.show || action == MediaEntryAction.addOverlay)) {
      await _showMediaMap(map, asOverlay: action == MediaEntryAction.addOverlay, bounds: bounds);
      return;
    }
    await _mediaOperation(
      () async {
        switch (action) {
          case MediaEntryAction.browse:
            await _explorer.openFolder(path);
          case MediaEntryAction.bookmark:
            _snack(await FolderContextActions.bookmark(_services, ExplorerFolderNode(path: path, name: name)));
          case MediaEntryAction.details:
            if (folder) {
              await FolderDetailsSheet.show(context, path, _services.folders);
            } else if (map != null) {
              await LayerDetailsScreen.show(
                context,
                map.id,
                groupTitle: 'Карты на устройстве',
                fromDevice: true,
                onBrowse: () => setState(() => _drawerOpen = true),
                onSettings: _showMediaSettings,
              );
            } else {
              final stat = await io.File(path).stat();
              if (!mounted) return;
              await showLandmarkFileDialog<void>(
                context,
                (_) => LandmarkFileDialog(title: name, content: SelectableText('$path\n${formatBytes(stat.size)}')),
              );
            }
          case MediaEntryAction.copy:
          case MediaEntryAction.cut:
            await _mediaOperations.remember(path, move: action == MediaEntryAction.cut);
          case MediaEntryAction.rename:
            if (!await _canChangeMedia(path) || !mounted) return;
            final next = await RenameFolderDialog.show(context, name);
            if (next == null) return;
            final target = await _mediaOperations.rename(path, next);
            await _services.bookmarkController.updatePath(path, target);
          case MediaEntryAction.delete:
            if (!await _canChangeMedia(path) || !mounted) return;
            final yes = await showConfirmDialog(
              context,
              title: 'Удалить «$name»?',
              message: 'Содержимое будет удалено с устройства.',
              confirmLabel: 'Удалить',
            );
            if (!yes) return;
            await _mediaOperations.delete(path);
            await _services.bookmarkController.removeByPathPrefix(path);
          case MediaEntryAction.importFile:
            await MapFileTransferFlow.importFile(context, path: path);
          case MediaEntryAction.openWith:
          case MediaEntryAction.calibrate:
          case MediaEntryAction.show:
          case MediaEntryAction.addOverlay:
            return;
          case MediaEntryAction.remove:
            if (map == null) return;
            if (layers.baseSourceId == map.id) {
              final result = await ref.read(mapLayersProvider.notifier).removeMap();
              if (!result.ok) _snack(result.problems.join('\n'));
            } else {
              await ref.read(mapLayersProvider.notifier).removeOverlay(map.id);
            }
        }
      },
      reloadMaps: const {
        MediaEntryAction.rename,
        MediaEntryAction.delete,
        MediaEntryAction.importFile,
      }.contains(action),
    );
  }

  bool _mapInView(List<double>? bounds) {
    final viewport = _mediaViewport?.bounds;
    if (bounds == null || bounds.length != 4 || viewport == null) return true;
    return bounds[0] <= viewport.northeast.longitude &&
        bounds[2] >= viewport.southwest.longitude &&
        bounds[1] <= viewport.northeast.latitude &&
        bounds[3] >= viewport.southwest.latitude;
  }

  Future<void> _showMediaMap(MapSource source, {bool? asOverlay, List<double>? bounds}) async {
    final addOverlay = asOverlay ?? source.isOverlayOnly;
    bounds ??= ref.read(localMapInfoProvider).value?[source.id]?.bbox;
    var focus = true;
    if (!_mapInView(bounds)) {
      final answer = await showLandmarkFileDialog<bool>(
        context,
        (dialog) => LandmarkFileDialog(
          title: 'Карта за пределами экрана',
          content: const Text('Перейти к области покрытия выбранной карты?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Отмена')),
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Нет')),
            TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Да')),
          ],
        ),
      );
      if (!mounted || answer == null) return;
      focus = answer;
    }
    if (widget.onShowDeviceMaps case final show?) {
      await show([source], bounds: focus ? bounds : null, asOverlay: addOverlay);
      return;
    }
    final layers = ref.read(mapLayersProvider.notifier);
    if (addOverlay) {
      await layers.addOverlay(source);
    } else {
      final result = await layers.setBase(source);
      if (!mounted) return;
      if (!result.ok) {
        _snack(result.problems.join('\n'));
        return;
      }
    }
    if (!mounted) return;
    if (bounds case final bounds? when focus && bounds.length == 4) {
      ref
          .read(mapFocusProvider.notifier)
          .fit(LatLngBounds(southwest: LatLng(bounds[1], bounds[0]), northeast: LatLng(bounds[3], bounds[2])));
    }
    Navigator.of(context).pop();
    HomeNavScope.current?.closeMenu?.call();
  }

  Widget _mediaMapCard(DeviceMapCardData card) {
    final DeviceMapCardData(:source, :info, :name, :bounds) = card;
    final path = info.path!;
    final filename = p.basename(path);
    final preview = ref.watch(mapPreviewProvider(source)).value;

    void openMenu() => _mediaEntryMenu(path, name, folder: false, map: source, bounds: bounds);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: MapCard(
        key: ValueKey('media_map_${source.id}'),
        name: name,
        caption: '${formatBytes(info.sizeBytes)} · $filename',
        kind: mapKindOf(source),
        thumbnail: preview == null ? null : FileImage(preview),
        selected: ref.watch(mapLayersProvider).baseSourceId == source.id,
        onTap: () => _showMediaMap(source, bounds: bounds),
        onLongPress: openMenu,
        menu: IconButton(
          icon: const Icon(Icons.more_vert, color: Colors.white),
          onPressed: openMenu,
        ),
      ),
    );
  }

  String _packageIn(String folder, LocalMapInfo info) {
    final file = info.path;
    if (file == null || !p.isWithin(folder, file)) return '';
    final relative = p.split(p.relative(file, from: folder));
    if (relative.length == 3 && relative.first.startsWith(MapFileTransfer.installedPrefix)) {
      return p.join(folder, relative.first);
    }
    return '';
  }

  List<DeviceMapCardData> _mapEntriesIn(String folder) {
    final info = ref.watch(localMapInfoProvider).value ?? const <String, LocalMapInfo>{};
    final providers = ref.watch(catalogProvider).value ?? const <MapProvider>[];
    return [
      for (final provider in providers)
        for (final source in provider.sources)
          if (info[source.id] case final file?
              when file.path != null &&
                  (p.equals(folder, file.path!) ||
                      p.equals(folder, p.dirname(file.path!)) ||
                      (widget.myMaps && _packageIn(folder, file).isNotEmpty)))
            _deviceMapData(source, file),
    ];
  }

  DeviceMapCardData _deviceMapData(MapSource source, LocalMapInfo info) {
    final path = info.path!;
    final extension = p.extension(path).toLowerCase();
    final mbtiles = widget.myMaps && extension == '.mbtiles'
        ? ref.watch(deviceMapFileMetadataProvider((path: path, sourceId: source.id))).value
        : null;
    final extent = mbtiles?.extent;
    final bounds = extent == null ? info.bbox : [extent.west, extent.south, extent.east, extent.north];
    final viewport = _mediaViewport?.bounds;
    final validBounds = bounds != null && bounds.length == 4;
    final validViewport = viewport != null && viewport.southwest.longitude <= viewport.northeast.longitude;
    final group = widget.myMaps && (!validBounds || !validViewport)
        ? DeviceMapGroup.unknown
        : _mapInView(bounds)
        ? DeviceMapGroup.visible
        : DeviceMapGroup.outside;
    final name = source.name.trim();
    return DeviceMapCardData(
      source: source,
      info: info,
      name: name.isEmpty ? p.basenameWithoutExtension(path) : name,
      group: group,
      bounds: validBounds ? bounds : null,
      zoom: extent?.maxZoom ?? info.maxZoom,
      modified:
          mbtiles?.modified ??
          (widget.myMaps && extension != '.mbtiles' ? ref.watch(deviceMapDateProvider(path)).value : null) ??
          info.createdAt,
      distance: validBounds && validViewport
          ? math
                    .pow((bounds[0] + bounds[2]) - (viewport.southwest.longitude + viewport.northeast.longitude), 2)
                    .toDouble() +
                math
                    .pow((bounds[1] + bounds[3]) - (viewport.southwest.latitude + viewport.northeast.latitude), 2)
                    .toDouble()
          : double.infinity,
    );
  }

  DeviceMapSort _deviceSort(DeviceMapGroup group) {
    final saved = _services.settings.getString('${SettingsKeys.myMapsSortPrefix}${group.name}');
    return DeviceMapSort.values.where((value) => value.name == saved).firstOrNull ?? DeviceMapSort.coverage;
  }

  Future<void> _chooseDeviceSort(DeviceMapGroup group, List<DeviceMapCardData> cards, {bool onlySort = false}) async {
    final result = await showDeviceMapSectionMenu(
      context,
      selected: _deviceSort(group),
      group: onlySort ? null : group,
      canAddLayers: cards.any(
        (card) => card.source.canBeOverlay && !card.source.id.startsWith(CatalogRepository.orthophotoPrefix),
      ),
    );
    if (!mounted || result == null) return;
    if (result case final DeviceMapSort sort) {
      await _services.settings.setString('${SettingsKeys.myMapsSortPrefix}${group.name}', sort.name);
      if (mounted) setState(() {});
    } else if (result case final DeviceMapBatchAction action) {
      final asOverlay = action == DeviceMapBatchAction.overlay;
      List<double>? bounds;
      for (final card in cards) {
        final next = card.bounds;
        if (next == null) continue;
        final current = bounds;
        bounds = current == null
            ? next
            : [
                math.min(current[0], next[0]),
                math.min(current[1], next[1]),
                math.max(current[2], next[2]),
                math.max(current[3], next[3]),
              ];
      }
      await widget.onShowDeviceMaps?.call(
        cards.map((card) => card.source).toList(),
        bounds: bounds,
        asOverlay: asOverlay,
      );
    }
  }

  Widget _deviceMapGroup(String folder, DeviceMapGroup group, List<DeviceMapCardData> cards) {
    if (!widget.myMaps) {
      return _mediaMapSection(
        folder: folder,
        visible: group == DeviceMapGroup.visible,
        cards: cards.map(_mediaMapCard).toList(),
      );
    }
    cards.sort(_deviceSort(group).compare);
    return DeviceMapSection(
      folder: folder,
      group: group,
      cards: cards.map(_mediaMapCard).toList(),
      collapsible: _collapsibleMediaSections,
      onSort: () => _chooseDeviceSort(group, cards, onlySort: true),
      onMenu: () => _chooseDeviceSort(group, cards),
    );
  }

  Widget _mediaFiles(String folder, List<String> files, List<DeviceMapCardData> maps) {
    final represented = <String>{
      for (final map in maps) ...[
        map.info.path!,
        if (p.equals(map.info.path!, folder)) ...map.info.files.map((name) => p.join(folder, name)),
      ],
      p.join(folder, MapFileTransfer.manifestFilename),
    };
    return Column(
      children: [
        for (final group in DeviceMapGroup.values)
          if (maps.any((map) => map.group == group))
            _deviceMapGroup(folder, group, maps.where((map) => map.group == group).toList()),
        for (final file in files.where((file) => !represented.contains(file)))
          ListTile(
            leading: const Icon(Icons.insert_drive_file_outlined),
            title: Text(p.basename(file)),
            onLongPress: () => _mediaEntryMenu(file, p.basename(file), folder: false),
            trailing: IconButton(
              icon: const Icon(Icons.more_vert),
              onPressed: () => _mediaEntryMenu(file, p.basename(file), folder: false),
            ),
            onTap: () async {
              if (DocumentImportClassifier(_services.formatRegistry).supportsFilename(p.basename(file))) {
                await _mediaOperation(() async {
                  await MapFileTransferFlow.importFile(context, path: file);
                });
              } else {
                try {
                  await LandmarkDocuments.open(file);
                } on Exception {
                  _snack('Не удалось открыть файл');
                }
              }
            },
          ),
      ],
    );
  }

  Widget _mediaMapSection({required String folder, required bool visible, required List<Widget> cards}) {
    final title = Text(visible ? 'КАРТЫ НА ЭКРАНЕ' : 'КАРТЫ ЗА ПРЕДЕЛАМИ ЭКРАНА');
    final count = Text('${cards.length} элем.');
    if (widget.drawerBuilder != null && _collapsibleMediaSections) {
      return ExpansionTile(
        key: PageStorageKey((folder, visible)),
        initiallyExpanded: true,
        title: title,
        subtitle: count,
        children: cards,
      );
    }
    return Column(
      children: [
        ListTile(dense: true, title: title, subtitle: count),
        ...cards,
      ],
    );
  }

  /// Элементы секции [d] в её сортировке (не задана — порядок списка).
  List<LandmarkItem> _sectionItems(LandmarkTypeDescriptor d, List<ExplorerItemNode> items) {
    final list = [
      for (final n in items)
        if (n.item.type == d.type) n.item,
    ];
    final sort = SectionActions.sortOf(_services, d.type);
    if (sort == null) return list;
    final at = ref.read(mapCrosshairProvider);
    return sort.apply(list, center: at == null ? null : (latitude: at.latitude, longitude: at.longitude));
  }

  /// Имя открытой папки для карточек: название места в его корне.
  String _groupName(ExplorerState state) {
    final folder = state.currentFolder ?? '';
    final place = state.currentPlace;
    if (place != null && p.equals(place.path, folder)) return LocalLandmarksDrawer.titleOf(place, _deviceUsage);
    return p.basename(folder);
  }

  Future<void> _toClipboard({required bool cut}) async {
    final paths = _explorer.selection.snapshot();
    final ops = _services.explorerOperations;
    final result = cut ? await ops.cutSelected(paths) : await ops.copySelected(paths);
    _explorer.selection.deactivate();
    _snack('${cut ? 'Вырезано' : 'Скопировано'}: ${result.affectedCount}');
  }

  /// Вставка буфера в открытую папку (только внутри «Мои метки»).
  Future<void> _paste() async {
    final folder = _explorer.state.currentFolder;
    if (folder == null) return;
    final root = _services.paths.landmarks;
    if (!p.equals(root, folder) && !p.isWithin(root, folder)) return _snack(FolderContextActions.unavailable);
    final result = await _services.explorerOperations.pasteAll(folder);
    await _changed();
    _snack(result.success ? 'Вставлено: ${result.affectedCount}' : (result.errorMessage ?? 'Не всё вставлено'));
  }

  Widget _clipboardBar(ThemeData theme) {
    final clipboard = _explorer.clipboard;
    final entries = clipboard.entries;
    final what = entries.length == 1 ? '«${entries.single.originalName}»' : '${entries.length} шт.';
    return Material(
      key: const Key('explorer_clipboard_bar'),
      elevation: 8,
      color: theme.colorScheme.surface,
      child: SafeArea(
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              const SizedBox(width: 16),
              Icon(clipboard.isCut ? Icons.content_cut : Icons.content_copy, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${clipboard.isCut ? 'Вырезано' : 'Скопировано'}: $what',
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(key: const Key('clipboard_paste'), onPressed: _paste, child: const Text('ВСТАВИТЬ')),
              TextButton(
                key: const Key('clipboard_empty'),
                onPressed: () => setState(clipboard.empty),
                child: const Text('ОЧИСТИТЬ'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _selectionBar(ThemeData theme, int count) => Material(
    key: const Key('explorer_selection_bar'),
    elevation: 8,
    color: theme.colorScheme.surface,
    child: SafeArea(
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            const SizedBox(width: 16),
            Expanded(child: Text('Выбрано: $count', style: theme.textTheme.titleSmall)),
            IconButton(
              key: const Key('selection_copy'),
              tooltip: 'Копировать',
              icon: const Icon(Icons.content_copy),
              onPressed: count == 0 ? null : () => _toClipboard(cut: false),
            ),
            IconButton(
              key: const Key('selection_cut'),
              tooltip: 'Вырезать',
              icon: const Icon(Icons.content_cut),
              onPressed: count == 0 ? null : () => _toClipboard(cut: true),
            ),
            IconButton(
              key: const Key('selection_delete'),
              tooltip: 'Удалить',
              icon: const Icon(Icons.delete_outline),
              onPressed: count == 0 ? null : _deleteSelected,
            ),
            IconButton(
              key: const Key('selection_export'),
              tooltip: 'Экспортировать как…',
              icon: const Icon(Icons.file_upload_outlined),
              onPressed: count == 0
                  ? null
                  : () => LandmarkExportFlow.startMany(context, _explorer.selection.snapshot().toList()),
            ),
            TextButton(
              key: const Key('selection_cancel'),
              onPressed: _explorer.selection.deactivate,
              child: const Text('ОТМЕНА'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Имя новой папки или файла; поле живёт столько же, сколько диалог.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title});

  final String title;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final TextEditingController _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      key: const Key('new_folder_name'),
      controller: _name,
      autofocus: true,
      decoration: const InputDecoration(hintText: 'Название'),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('ОТМЕНА')),
      TextButton(
        key: const Key('new_folder_ok'),
        onPressed: () => Navigator.pop(context, _name.text),
        child: const Text('ОК'),
      ),
    ],
  );
}
