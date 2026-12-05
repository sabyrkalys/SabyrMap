import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng, LatLngBounds;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../app_icons.dart';
import '../../app/landmark_services_provider.dart';
import '../../explorer/landmark_file_dialog.dart';
import '../../explorer/local_landmarks_screen.dart';
import '../../format_bytes.dart';
import '../../home/home_nav_scope.dart';
import '../../landmarks/explorer/places/place_root.dart';
import '../../landmarks/settings/settings_keys.dart';
import '../../mediafile/mediafile_subfolders.dart';
import '../../share/document_import_classifier.dart';
import '../../share/landmark_documents.dart';
import '../../settings/settings_screen.dart';
import '../../widgets/app_icon.dart';
import '../catalog/catalog_repository.dart';
import '../map_focus.dart';
import '../models/map_models.dart';
import '../regions/region_downloads.dart';
import '../regions/server_region_dialog.dart';
import '../regions/server_region_service.dart';
import '../services/layer_manager.dart';
import '../services/map_previews.dart';
import 'layer_details/layer_details_screen.dart';
import 'on_screen/favorite_set_save_dialog.dart';
import '../services/offline_service.dart';
import '../services/tile_cache_stats.dart';
import '../state/map_layers_controller.dart';
import '../state/map_viewport.dart';
import '../transfer/map_file_transfer.dart';
import '../transfer/map_file_transfer_flow.dart';

import 'available_maps/available_maps_models.dart';
import 'available_maps/device_storage.dart';
import 'available_maps/dropdown_menu.dart';
import 'available_maps/downloads_browser.dart';
import 'available_maps/map_card.dart';
import 'available_maps/map_card_menu.dart';
import 'available_maps/replace_screen_dialog.dart';
import 'available_maps/map_source_accordion.dart';
import 'available_maps/maps_app_bar.dart';
import 'available_maps/maps_dialogs.dart';
import 'available_maps/side_drawer.dart';
import 'available_maps/storage_bar.dart';

export '../../format_bytes.dart' show formatBytes;

/// 🌐 online only / 💾 cache / 📦 offline file.
String storageModeLabel(StorageMode mode) => switch (mode) {
      StorageMode.onlineOnly => '🌐 Онлайн',
      StorageMode.onlineCache => '💾 Кэш',
      StorageMode.offlineRegion => '📦 Офлайн',
    };

/// Map catalog as groups of map cards: OpenStreetMap, our server's maps
/// (under «GOOGLE MAPS» for now), installed maps and saved areas. With
/// [pickOverlay] it only picks a source to lay over the map; with
/// [saveBaseRegion] it opens «Сохранить участок карты» for the map on screen
/// (the maps menu item).
class AvailableMapsScreen extends ConsumerStatefulWidget {
  const AvailableMapsScreen({super.key, this.pickOverlay = false, this.saveBaseRegion = false});

  final bool pickOverlay;
  final bool saveBaseRegion;

  @override
  ConsumerState<AvailableMapsScreen> createState() => _AvailableMapsScreenState();
}

class _AvailableMapsScreenState extends ConsumerState<AvailableMapsScreen> {
  List<OfflineRegionInfo> _regions = const [];
  Map<String, bool> _openGroups = const {'google': true};
  bool _isDrawerOpen = false;
  bool _isDropdownOpen = false;
  MapsSection _section = MapsSection.available;
  MapsFilter _filter = const MapsFilter();
  bool _isSearchActive = false;
  final _search = TextEditingController();
  final _scroll = ScrollController();
  bool _importing = false;
  bool _showOwnMapsFirst = false;
  String? _downloadsRoot;
  String? _downloadsPath;

  bool get _insideDownloads => _downloadsPath != _downloadsRoot;

  /// Lower-cased; maps and groups are matched by name against it.
  String get _searchQuery => _isSearchActive ? _search.text.trim().toLowerCase() : '';

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    _reloadRegions();
    if (widget.saveBaseRegion) WidgetsBinding.instance.addPostFrameCallback((_) => _saveBaseRegion());
  }

  Future<void> _saveBaseRegion() async {
    final baseId = ref.read(mapLayersProvider).baseSourceId;
    final providers = await ref.read(catalogProvider.future);
    final base = providers.expand((p) => p.sources).firstWhereOrNull((s) => s.id == baseId);
    if (!mounted) return;
    if (base == null || !(ServerRegionService.canDownload(base) || OfflineService.canSaveRegion(base))) {
      _message('Для карты на экране сохранение участка недоступно — выберите карту «Сервер карт»');
      return;
    }
    await _saveRegion(base);
  }

  Future<void> _reloadRegions() async {
    List<OfflineRegionInfo> regions;
    try {
      regions = await ref.read(offlineServiceProvider).listRegions();
    } catch (_) {
      regions = const [];
    }
    if (mounted) setState(() => _regions = regions);
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } on LayerException catch (e) {
      _message(e.message);
    } on OfflineException catch (e) {
      _message(e.message);
    } on CatalogException catch (e) {
      _message(e.message);
    }
  }

  /// «Показать»: карта заменяет всё на экране, кроме базовой карты мира —
  /// слои убираются. Если слои были, сначала предлагает сохранить их
  /// избранным набором.
  Future<void> _show(MapSource source, {List<double>? bounds, bool fromImport = false, bool focus = true}) async {
    if (!await _offerSaveScreen()) return;
    await _run(() async {
      final notifier = ref.read(mapLayersProvider.notifier);
      for (final layer in ref.read(mapLayersProvider).overlays) {
        await notifier.removeOverlay(layer.sourceId);
      }
      final result = await notifier.setBase(source);
      if (!ref.read(mapLayersProvider).mapVisible) await notifier.setMapVisible(true);
      if (!result.ok) _message(result.problems.join('\n'));
      if (focus && mounted && bounds != null) {
        _focusBounds(bounds);
      } else if (focus) {
        _focusFile(source);
      }
      if (fromImport) HomeNavScope.current?.closeMenu?.call();
      if (mounted) Navigator.of(context).pop();
    });
  }

  /// Вопрос «Сохранить её в избранном наборе карт?» перед заменой экрана,
  /// когда на нём есть слои. «Не задавать этот вопрос» запоминает ответ.
  /// False — «Отмена» (в вопросе или в имени набора).
  Future<bool> _offerSaveScreen() async {
    if (ref.read(mapLayersProvider).overlays.isEmpty) return true;
    final prefs = await SharedPreferences.getInstance();
    var save = prefs.getBool(SettingsKeys.mapsSaveScreenOnShow);
    if (save == null) {
      if (!mounted) return false;
      final answer = await ReplaceScreenDialog.show(context);
      if (answer == null) return false;
      save = answer.save;
      if (answer.remember) await prefs.setBool(SettingsKeys.mapsSaveScreenOnShow, save);
    }
    if (!save) return true;
    if (!mounted) return false;
    final name = await FavoriteSetNameDialog.ask(context, title: 'Сохранить в избранные', optionalName: true);
    if (name == null) return false;
    await ref.read(mapLayersProvider.notifier).savePreset(name);
    return true;
  }

  Future<void> _addOverlay(MapSource source) => _run(() async {
        await ref.read(mapLayersProvider.notifier).addOverlay(source);
        _focusFile(source);
        if (widget.pickOverlay && mounted) Navigator.of(context).pop(true);
      });

  void _focusFile(MapSource source) {
    if (!mounted || !source.id.startsWith('local-${MapFileTransfer.installedPrefix}')) return;
    final bounds = ref.read(localMapInfoProvider).value?[source.id]?.bbox;
    if (bounds == null || bounds.length != 4 || bounds[0] >= bounds[2] || bounds[1] >= bounds[3]) return;
    _focusBounds(bounds);
  }

  void _focusBounds(List<double> bounds) => ref.read(mapFocusProvider.notifier).fit(LatLngBounds(
    southwest: LatLng(bounds[1], bounds[0]),
    northeast: LatLng(bounds[3], bounds[2]),
  ));

  /// An online map's cache: its saved areas and the tiles MapLibre kept
  /// while it was viewed ([templates]).
  Future<void> _clearCache(MapSource source, List<OfflineRegionInfo> regions, Set<String> templates) =>
      _run(() async {
        final own = regions.where((r) => r.sourceId == source.id).toList();
        for (final region in own) {
          await ref.read(offlineServiceProvider).deleteRegion(region.id);
        }
        if (templates.isNotEmpty) {
          try {
            await ref.read(tileCacheReaderProvider).deleteTemplates(templates);
          } on PlatformException catch (e) {
            _message('Кэш не очищен: ${e.message}');
            return;
          }
          ref.invalidate(tileCacheStatsProvider);
        }
        if (own.isNotEmpty) await _reloadRegions();
        _message('Кэш очищен');
      });

  Future<void> _saveRegion(MapSource source) async {
    final viewport = await ref.read(mapViewportProvider.notifier).read();
    if (!mounted) return;
    if (viewport == null) {
      _message('Карта ещё не готова');
      return;
    }
    if (ServerRegionService.canDownload(source)) {
      await _saveServerRegion(source, viewport.bounds);
      return;
    }
    final request = await showDialog<_SaveRegionRequest>(
      context: context,
      builder: (_) => _SaveRegionDialog(source: source, currentZoom: viewport.zoom),
    );
    if (request == null) return;
    await _run(() async {
      await ref.read(offlineServiceProvider).createRegion(
            source: source,
            bounds: viewport.bounds,
            minZoom: request.minZoom,
            maxZoom: request.maxZoom,
            name: request.name,
            onError: _message,
          );
      _message('Участок «${request.name}» сохраняется');
      await _reloadRegions();
    });
  }

  /// Our server cuts the area; it is downloaded in the background and
  /// shows up under «Установленные карты».
  Future<void> _saveServerRegion(MapSource source, LatLngBounds bounds) async {
    final request = await showDialog<ServerRegionRequest>(
      context: context,
      builder: (_) => ServerRegionDialog(source: source, bounds: bounds),
    );
    if (request == null) return;
    ref.read(regionDownloadsProvider.notifier).start(
          source: source,
          bounds: bounds,
          maxZoom: request.maxZoom,
          name: request.name,
          wifiOnly: request.wifiOnly,
        );
    _message('Участок «${request.name}» скачивается — ход загрузки в «Установленные карты»');
  }

  Future<void> _deleteLocalRegion(MapSource source) => _run(() async {
        if (ref.read(mapLayersProvider).baseSourceId == source.id) {
          _message('Эта карта сейчас на экране — сначала выберите другую');
          return;
        }
        await ref.read(catalogRepositoryProvider).deleteLocalRegion(source.id);
        await ref.read(catalogProvider.notifier).reload();
      });

  Future<void> _openFolder(DeviceFolder folder) async {
    setState(() {
      _isDrawerOpen = false;
      _isDropdownOpen = false;
      _downloadsPath = null;
    });
    final myMaps = folder == myMapsDeviceFolder;
    if (!folder.sharedMedia && !myMaps) {
      await _openDownloads();
      return;
    }
    final services = ref.read(landmarkServicesProvider);
    final places = await services.placesProvider.listPlaces();
    if (!mounted) return;
    final place = places.firstWhereOrNull((place) => place.kind == PlaceRootKind.mediaFiles);
    if (place == null && !myMaps) {
      _message('Папка «Медиафайлы» недоступна');
      return;
    }
    final root = myMaps ? (place == null ? services.paths.maps : p.join(place.path, kMapsSubfolder)) : place!.path;
    final destination = await Navigator.of(context).push<Future<void> Function()>(
      MaterialPageRoute(
        builder: (mediaContext) {
          void leave(Future<void> Function() next) => Navigator.of(mediaContext).pop(next);
          return LocalLandmarksScreen(
            initialFolder: root,
            myMaps: myMaps,
            onCloseBrowser: myMaps
                ? () => leave(() async {
                    HomeNavScope.current?.closeMenu?.call();
                    if (mounted) Navigator.of(context).pop();
                  })
                : null,
            onShowDeviceMaps: (sources, {bounds, required asOverlay}) async {
              leave(() => _showDeviceMaps(sources, bounds: bounds, asOverlay: asOverlay || widget.pickOverlay));
            },
            drawerBuilder: (mediaContext, isOpen, onClose, onOpenRoot) => _buildDrawer(
              isOpen: isOpen,
              activeFolder: folder,
              onSectionSelected: (section) => leave(() async => _selectSection(section)),
              onFolderSelected: (selected) {
                if (identical(selected, folder)) {
                  onOpenRoot();
                } else {
                  leave(() => _openFolder(selected));
                }
              },
              onClose: onClose,
            ),
          );
        },
      ),
    );
    if (!mounted) return;
    if (destination != null) await destination();
    if (mounted) await ref.read(catalogProvider.notifier).reload();
  }

  Future<void> _showDeviceMaps(List<MapSource> sources, {List<double>? bounds, required bool asOverlay}) async {
    if (sources.length == 1 && !asOverlay) {
      await _show(sources.single, bounds: bounds, focus: bounds != null);
      return;
    }
    if (!asOverlay && !await _offerSaveScreen()) return;
    if (!mounted) return;
    await _run(() async {
      final layers = ref.read(mapLayersProvider.notifier);
      MapSource? base;
      if (!asOverlay) {
        base = sources.firstWhereOrNull((source) => !source.isOverlayOnly);
        final result = await layers.setBase(base ?? LayerManager.noMap);
        if (!result.ok) _message(result.problems.join('\n'));
        for (final layer in ref.read(mapLayersProvider).overlays) {
          await layers.removeOverlay(layer.sourceId);
        }
        if (!ref.read(mapLayersProvider).mapVisible) await layers.setMapVisible(true);
      }
      var skipped = 0;
      for (final source in sources) {
        final current = ref.read(mapLayersProvider);
        if (source.id == base?.id ||
            source.id == current.baseSourceId ||
            current.overlays.any((layer) => layer.sourceId == source.id)) {
          continue;
        }
        if (current.overlays.length >= layers.maxOverlays) {
          skipped++;
          continue;
        }
        try {
          await layers.addOverlay(source);
        } on LayerException catch (error) {
          if (sources.length == 1) rethrow;
          debugPrint(error.message);
          skipped++;
        }
      }
      if (!mounted) return;
      if (skipped > 0) _message('Не удалось добавить слоёв: $skipped из ${sources.length}');
      if (bounds != null) _focusBounds(bounds);
      HomeNavScope.current?.closeMenu?.call();
      if (mounted) Navigator.of(context).pop(widget.pickOverlay ? true : null);
    });
  }

  Future<void> _openDownloads() async {
    final root = await ref.read(mapDownloadsDirectoryProvider.future);
    if (!mounted) return;
    if (root == null) {
      await _importFromPicker();
      return;
    }
    setState(() => _downloadsRoot = _downloadsPath = root);
  }

  Future<void> _importFromPicker({String? folder, String? path}) async {
    if (_importing) return;
    _importing = true;
    try {
      final installed = await MapFileTransferFlow.importFile(context, folder: folder, path: path);
      if (!mounted || installed.isEmpty) return;
      if (_downloadsPath != null) setState(() => _downloadsPath = null);
      await _previewImport(installed);
    } finally {
      _importing = false;
    }
  }

  Future<void> _openDownloadsInFiles() async {
    final path = _downloadsPath;
    if (path == null) return;
    try {
      await LandmarkDocuments.openFolderInFiles(path);
    } on PlatformException {
      _message('Не удалось открыть папку в приложении «Файлы»');
    }
  }

  Future<void> _showDownloadsHelp() => showLandmarkFileDialog<void>(
    context,
    (dialog) => LandmarkFileDialog(
      title: 'Файлы в папке',
      content: const Text(
        'Android может скрывать документы других приложений. '
        'Нажмите «Импортировать…», чтобы выбрать карту в системном окне.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Закрыть')),
      ],
    ),
  );

  Future<void> _previewImport(List<InstalledMapFile> installed) async {
    if (installed.isEmpty) return;
    await ref.read(catalogProvider.notifier).reload();
    if (!mounted) return;
    // Bounds are available immediately, including before localMapInfoProvider's reload.
    final one = installed.length == 1 ? installed.single : null;
    final canShowAll = installed.length > 1 &&
        installed.every((e) => e.source.isOverlayOnly) &&
        installed.length + ref.read(mapLayersProvider).overlays.length <= ref.read(mapLayersProvider.notifier).maxOverlays;
    final selection = await showLandmarkFileDialog<List<InstalledMapFile>>(
      context,
      (dialog) => LandmarkFileDialog(
        key: const Key('map_import_result'),
        title: 'Импорт завершён',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final file in installed)
              if (one != null)
                Text(file.source.name)
              else
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(file.source.isOverlayOnly ? Icons.layers_outlined : Icons.map_outlined),
                  title: Text(file.source.name),
                  enabled: !widget.pickOverlay || file.source.canBeOverlay,
                  onTap: () => Navigator.pop(dialog, [file]),
                ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Обзор')),
          if (canShowAll)
            TextButton(onPressed: () => Navigator.pop(dialog, installed), child: const Text('Добавить все')),
          if (one != null && (!widget.pickOverlay || one.source.canBeOverlay))
            TextButton(
              key: const Key('map_import_show'),
              onPressed: () => Navigator.pop(dialog, [one]),
              child: Text(widget.pickOverlay || one.source.isOverlayOnly ? 'Добавить как слой' : 'Показать'),
            ),
        ],
      ),
    );
    if (!mounted) return;
    if (selection == null) {
      setState(() {
        _section = MapsSection.available;
        _filter = const MapsFilter();
        _isSearchActive = false;
        _openGroups = {..._openGroups, ownGroupId: true};
        _showOwnMapsFirst = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
      });
      return;
    }
    final file = selection.first;
    if (selection.length == 1 && !widget.pickOverlay && !file.source.isOverlayOnly) {
      return _show(file.source, bounds: file.bounds, fromImport: true);
    }
    await _run(() async {
      final notifier = ref.read(mapLayersProvider.notifier);
      for (final file in selection) {
        await notifier.addOverlay(file.source);
      }
      if (!mounted) return;
      final bounds = selection.map((file) => file.bounds).whereType<List<double>>();
      if (bounds.isNotEmpty) {
        _focusBounds(bounds.reduce((a, b) => [
          math.min(a[0], b[0]), math.min(a[1], b[1]), math.max(a[2], b[2]), math.max(a[3], b[3]),
        ]));
      }
      HomeNavScope.current?.closeMenu?.call();
      Navigator.of(context).pop(true);
    });
  }

  void _toggleGroup(String id) => setState(() => _openGroups = {..._openGroups, id: !(_openGroups[id] ?? false)});

  void _toggleDrawer() => setState(() {
    _isDrawerOpen = !_isDrawerOpen;
    _isDropdownOpen = false;
  });

  void _toggleDropdown() => setState(() {
    _isDropdownOpen = !_isDropdownOpen;
    _isDrawerOpen = false;
  });

  void _selectSection(MapsSection section) => setState(() {
    _section = section;
    _downloadsPath = null;
    _isDrawerOpen = false;
  });

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _onMenuAction(MapsMenuAction action) async {
    setState(() => _isDropdownOpen = false);
    switch (action) {
      case MapsMenuAction.filter:
        final filter = await showDialog<MapsFilter>(
          context: context,
          builder: (_) => MapsFilterDialog(initial: _filter),
        );
        if (filter != null && mounted) setState(() => _filter = filter);
      case MapsMenuAction.search:
        setState(() {
          _isSearchActive = true;
          _isDrawerOpen = false;
        });
      case MapsMenuAction.settings:
        await HomeNavScope.showSheet(
          context,
          (sheetContext) => SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * .8,
            child: SettingsScreen(onClose: () => Navigator.of(sheetContext).pop()),
          ),
        );
      case MapsMenuAction.fileHelp:
        await _showDownloadsHelp();
      case MapsMenuAction.openFiles:
        await _openDownloadsInFiles();
    }
  }

  /// Back to the title bar; the list is no longer filtered by name.
  void _exitSearch() => setState(() {
    _search.clear();
    _isSearchActive = false;
  });

  void _onBack(bool didPop, Object? result) {
    final downloadsPath = _downloadsPath;
    if (didPop) {
      if (downloadsPath != null && !widget.pickOverlay) HomeNavScope.current?.closeMenu?.call();
    } else if (_isSearchActive) {
      _exitSearch();
    } else if (downloadsPath != null) {
      setState(() {
        if (_isDrawerOpen || _isDropdownOpen) {
          _isDrawerOpen = _isDropdownOpen = false;
        } else if (_insideDownloads) {
          _downloadsPath = p.dirname(downloadsPath);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final downloadsPath = _downloadsPath;
    final browsingDownloads = downloadsPath != null;
    return PopScope(
      canPop: !_isSearchActive && (!browsingDownloads || !(_insideDownloads || _isDrawerOpen || _isDropdownOpen)),
      onPopInvokedWithResult: _onBack,
      child: Scaffold(
        body: Column(
          children: [
            MapsAppBar(
              title: browsingDownloads ? 'Карты на устройстве' : (widget.pickOverlay ? 'Добавить слой' : 'Онлайн-карты'),
              subtitle: browsingDownloads ? p.basename(downloadsPath) : _section.label,
              onMenu: _toggleDrawer,
              onClose: () {
                if (browsingDownloads) {
                  Navigator.of(context).pop();
                } else {
                  Navigator.of(context).maybePop();
                }
              },
              onMore: _toggleDropdown,
              search: _isSearchActive ? MapsSearch(controller: _search, onExit: _exitSearch) : null,
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: browsingDownloads
                        ? DownloadsBrowser(
                            path: downloadsPath,
                            classifier: DocumentImportClassifier(ref.watch(landmarkServicesProvider).formatRegistry),
                            folders: ref.watch(landmarkServicesProvider).folders,
                            onFolder: (path) => setState(() => _downloadsPath = path),
                            onImport: () => _importFromPicker(folder: downloadsPath),
                            onFile: (path) => _importFromPicker(path: path),
                            onHelp: _showDownloadsHelp,
                            onOpenFiles: _openDownloadsInFiles,
                          )
                        : _section == MapsSection.available
                        ? _mapList(bottomInset: MediaQuery.viewPaddingOf(context).bottom + 16)
                        : const Center(
                            child: Card(
                              child: Padding(padding: EdgeInsets.all(24), child: Text('Раздел в разработке')),
                            ),
                          ),
                  ),
                  Positioned.fill(
                    child: _buildDrawer(
                      isOpen: _isDrawerOpen,
                      activeSection: browsingDownloads ? null : _section,
                      activeFolder: browsingDownloads ? downloadsDeviceFolder : null,
                      onSectionSelected: _selectSection,
                      onFolderSelected: _openFolder,
                      onClose: () => setState(() => _isDrawerOpen = false),
                    ),
                  ),
                  Positioned.fill(
                    child: MapsDropdownMenu(
                      isOpen: _isDropdownOpen,
                      actions: browsingDownloads
                          ? const [MapsMenuAction.settings, MapsMenuAction.fileHelp, MapsMenuAction.openFiles]
                          : MapsDropdownMenu.catalogActions,
                      onSelected: _onMenuAction,
                      onDismiss: () => setState(() => _isDropdownOpen = false),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawer({
    required bool isOpen,
    MapsSection? activeSection,
    DeviceFolder? activeFolder,
    required ValueChanged<MapsSection> onSectionSelected,
    required ValueChanged<DeviceFolder> onFolderSelected,
    required VoidCallback onClose,
  }) => Consumer(
    builder: (context, ref, _) => SideDrawer(
      isOpen: isOpen,
      activeSection: activeSection,
      activeFolder: activeFolder,
      storage: ref.watch(deviceStorageProvider).value,
      folders: deviceFolders,
      onSectionSelected: onSectionSelected,
      onFolderSelected: onFolderSelected,
      onClose: onClose,
    ),
  );

  Future<void> _openCardMenu(
    MapSource source, {
    required bool active,
    required bool canOverlay,
    required bool canClearCache,
    required int sizeBytes,
    required Set<String> cachedTemplates,
    required String sourceName,
    required String? exchangePath,
  }) async {
    final action = await showMapCardMenu(
      context,
      mapName: source.name,
      active: active,
      canOverlay: canOverlay,
      canClearCache: canClearCache,
      canShow: !source.isOverlayOnly,
      canExport: exchangePath != null,
    );
    if (action == null || !mounted) return;
    switch (action) {
      case MapCardAction.remove:
        await _remove(source);
      case MapCardAction.show:
        await _show(source);
      case MapCardAction.addOverlay:
        await _addOverlay(source);
      case MapCardAction.details:
        await LayerDetailsScreen.show(context, source.id, groupTitle: sourceName);
      case MapCardAction.clearCache:
        await _confirmClearCache(source, sizeBytes, cachedTemplates);
      case MapCardAction.exportFile:
        await MapFileTransferFlow.exportFile(context, source, exchangePath!);
    }
  }

  /// «Убрать»: takes an overlay off the map. The base map stays until
  /// another one is shown, so the screen is never left without a map.
  Future<void> _remove(MapSource source) => _run(() async {
        if (ref.read(mapLayersProvider).baseSourceId == source.id) {
          _message('Это основная карта на экране — сначала покажите другую');
          return;
        }
        await ref.read(mapLayersProvider.notifier).removeOverlay(source.id);
        _message('«${source.name}» убрана с экрана');
      });

  /// «Очистить кэш»: deletes a downloaded region, or the saved areas of an
  /// online map, after a confirmation.
  Future<void> _confirmClearCache(MapSource source, int sizeBytes, Set<String> templates) async {
    final downloaded = source.id.startsWith(CatalogRepository.localRegionPrefix);
    if (downloaded && ref.read(mapLayersProvider).baseSourceId == source.id) {
      _message('Эта карта сейчас на экране — сначала выберите другую');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Очистить кэш'),
        content: Text(
          downloaded
              ? 'Удалить скачанную карту «${source.name}» (${formatBytes(sizeBytes)}) с телефона?'
              : 'Очистить кэш карты «${source.name}» (${formatBytes(sizeBytes)}): просмотренные фрагменты '
                  'и сохранённые участки?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Отмена')),
          TextButton(
            key: const Key('clear_cache_confirm'),
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Очистить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (downloaded) {
      await _deleteLocalRegion(source);
      _message('Кэш очищен');
    } else {
      await _clearCache(source, _regions, templates);
    }
  }

  Widget _mapList({required double bottomInset}) {
    final catalog = ref.watch(catalogProvider);
    final mapState = ref.watch(mapLayersProvider);
    final downloads = ref.watch(regionDownloadsProvider);
    final localInfo = ref.watch(localMapInfoProvider).value ?? const <String, LocalMapInfo>{};
    final providers = catalog.value ?? const <MapProvider>[];
    final installed = providers.firstWhereOrNull((p) => p.id == CatalogRepository.localProviderId);
    final sourcesById = {for (final p in providers) ...{for (final s in p.sources) s.id: s}};
    final isolatedIds = {
      for (final p in providers)
        if (p.isolated) ...p.sources.map((s) => s.id),
    };
    final baseIsolated = isolatedIds.contains(mapState.baseSourceId);
    final regions = _regions;
    final tileCache = ref.watch(tileCacheStatsProvider).value ?? TileCacheStats.empty;
    int cacheOf(MapSource source) =>
        regions.where((r) => r.sourceId == source.id).fold(0, (sum, r) => sum + r.sizeBytes);

    // Online maps by group, then everything installed goes to the group of
    // the map it came from (or «Свои карты» when that is unknown).
    final online = groupProviders(providers);
    final groupOfSource = {
      for (final g in online)
        for (final s in g.sources) s.id: g.id,
    };
    String groupFor(String? sourceId) => groupOfSource[sourceId] ?? ownGroupId;
    final titles = {for (final g in online) g.id: g.title, ownGroupId: ownGroupTitle};

    /// [sizeBytes]: disk size of an installed map; online maps show what
    /// MapLibre's tile cache holds for them.
    Widget card(MapSource source, {int? sizeBytes, MapSource? origin}) {
      final cached = sizeBytes == null ? tileCache.bytesOf([source.id]) : 0;
      // Ортофотопланы — только кнопкой ортофотопланов, не слоями.
      final canOverlay = source.canBeOverlay &&
          !source.id.startsWith(CatalogRepository.orthophotoPrefix) &&
          !isolatedIds.contains(source.id) &&
          !baseIsolated;
      return _SourceCard(
        source: source,
        sizeBytes: sizeBytes ?? cached,
        cached: sizeBytes == null,
        kind: mapKindOf(origin ?? source),
        canOverlay: canOverlay,
        selected: mapState.baseSourceId == source.id,
        pickOverlay: widget.pickOverlay,
        onTap: widget.pickOverlay || source.isOverlayOnly ? () => _addOverlay(source) : () => _show(source),
        onMenu: () => _openCardMenu(
          source,
          active: mapState.baseSourceId == source.id || mapState.overlays.any((o) => o.sourceId == source.id),
          canOverlay: canOverlay,
          // Downloaded regions, saved areas and viewed tiles; never the
          // user's own files.
          canClearCache: source.id.startsWith(CatalogRepository.localRegionPrefix) ||
              (!source.id.startsWith('local-') && cacheOf(source) + tileCache.bytesOf([source.id]) > 0),
          sizeBytes: sizeBytes ?? cacheOf(source) + tileCache.bytesOf([source.id]),
          cachedTemplates: sizeBytes == null ? tileCache.templatesOf(source.id) : const {},
          sourceName: titles[groupFor((origin ?? source).id)]!,
          exchangePath: localInfo[source.id]?.exchangePath,
        ),
      );
    }

    Widget regionTile(OfflineRegionInfo region) => ListTile(
          key: Key('region_${region.id}'),
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: const AppIcon(AppIcons.download),
          title: Text(region.name),
          subtitle: Text(
            region.isComplete
                ? formatBytes(region.sizeBytes)
                : '${formatBytes(region.sizeBytes)} · ${region.progress.toStringAsFixed(0)}%',
          ),
          trailing: IconButton(
            key: Key('region_delete_${region.id}'),
            icon: const AppIcon(AppIcons.trash),
            onPressed: () => _run(() async {
              await ref.read(offlineServiceProvider).deleteRegion(region.id);
              await _reloadRegions();
            }),
          ),
        );

    // Search: a group whose title matches keeps all its maps, otherwise
    // only the maps (regions, downloads) whose name matches.
    final query = _searchQuery;
    bool named(String groupId, String name) =>
        query.isEmpty || titles[groupId]!.toLowerCase().contains(query) || name.toLowerCase().contains(query);

    final onlineCards = <String, List<Widget>>{};
    for (final g in online) {
      for (final s in g.sources) {
        if (_filter.accepts(s, cacheOf(s)) && named(g.id, s.name)) (onlineCards[g.id] ??= []).add(card(s));
      }
    }
    final downloaded = <String, List<Widget>>{};
    final downloadedBytes = <String, int>{};
    void addDownloaded(String groupId, Widget child, int bytes) {
      (downloaded[groupId] ??= []).add(child);
      downloadedBytes[groupId] = (downloadedBytes[groupId] ?? 0) + bytes;
    }

    if (!widget.pickOverlay) {
      for (final download in downloads) {
        if (!named(groupFor(download.sourceId), download.name)) continue;
        addDownloaded(
          groupFor(download.sourceId),
          _RegionDownloadTile(
            download: download,
            onCancel: () => ref.read(regionDownloadsProvider.notifier).cancel(download.key),
            onDismiss: () => ref.read(regionDownloadsProvider.notifier).dismiss(download.key),
          ),
          0,
        );
      }
    }
    for (final source in installed?.sources ?? const <MapSource>[]) {
      final info = localInfo[source.id];
      final origin = sourcesById[info?.originSourceId];
      if (!_filter.accepts(origin ?? source, 1) || !named(groupFor(origin?.id), source.name)) continue;
      final bytes = info?.sizeBytes ?? 0;
      addDownloaded(groupFor(origin?.id), card(source, sizeBytes: bytes, origin: origin), bytes);
    }
    if (!widget.pickOverlay) {
      for (final region in regions) {
        final source = sourcesById[region.sourceId];
        if (_filter.onlySatellite && (source == null || !_filter.accepts(source, 1))) continue;
        if (!named(groupFor(region.sourceId), region.name)) continue;
        addDownloaded(groupFor(region.sourceId), regionTile(region), region.sizeBytes);
      }
    }

    final groupIds = [
      if (_showOwnMapsFirst) ownGroupId,
      ...online.map((g) => g.id),
      if (!_showOwnMapsFirst) ownGroupId,
    ];
    final groups = [
      for (final id in groupIds)
        if ((onlineCards[id] ?? const []).isNotEmpty || (downloaded[id] ?? const []).isNotEmpty)
          MapSourceAccordion(
            key: Key('group_$id'),
            id: id,
            title: titles[id]!,
            subtitle: [
              if (tileCache.bytesOf([...?online.firstWhereOrNull((g) => g.id == id)?.sources.map((s) => s.id)])
                  case final bytes when bytes > 0)
                'кэш ≈ ${formatBytes(bytes)}',
              if ((downloadedBytes[id] ?? 0) > 0) 'скачано ${formatBytes(downloadedBytes[id]!)}',
              for (final g in online.where((g) => g.id == id))
                for (final p in g.providers)
                  if (p.attribution case final attribution?) attribution,
              if (downloaded[id] == null &&
                  online.where((g) => g.id == id).expand((g) => g.sources).every(
                        (s) => s.storageMode == StorageMode.onlineOnly,
                      ))
                'Только онлайн',
            ].join(' · '),
            // Found maps are shown, not hidden in a closed group.
            isOpen: query.isNotEmpty || (_openGroups[id] ?? false),
            onToggle: () => _toggleGroup(id),
            children: [
              ...?onlineCards[id],
              if (downloaded[id] case final items?) ...[
                _SectionLabel(key: Key('downloaded_label_$id'), text: id == ownGroupId ? 'Установленные' : 'Скачанные'),
                ...items,
              ],
            ],
          ),
    ];

    final cacheTotal = tileCache.bytesByTemplate.values.fold(0, (sum, b) => sum + b);
    final total = cacheTotal > 0 ? cacheTotal : regions.fold(0, (sum, r) => sum + r.sizeBytes);
    final downloading = regions.where((r) => !r.isComplete).toList();
    final progress = downloading.isEmpty
        ? null
        : downloading.fold(0.0, (sum, r) => sum + r.progress) / downloading.length / 100;

    return Column(
      children: [
        StorageBar(
          key: const Key('cache_indicator'),
          usage: ref.watch(deviceStorageProvider).value,
          caption: 'Кэш: ${formatBytes(total)}',
          onSettings: () => showDialog<void>(context: context, builder: (_) => const MapsSettingsDialog()),
        ),
        if (progress != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: LinearProgressIndicator(value: progress.clamp(0.0, 1.0)),
          ),
        const Divider(height: 1),
        Expanded(
          child: groups.isEmpty && query.isNotEmpty
              ? const Center(key: Key('maps_search_empty'), child: Text('Ничего не найдено'))
              : groups.isEmpty && _filter.isActive
              ? const Center(child: Text('Нет карт, подходящих под фильтр'))
              : ListView(controller: _scroll, padding: EdgeInsets.only(bottom: bottomInset), children: groups),
        ),
      ],
    );
  }
}

/// «Скачанные» above a group's installed maps.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
      child: Text(
        text.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// A catalog map as a [MapCard]: tap shows it (or adds it as a layer when
/// picking an overlay), ⋮ opens [onMenu].
class _SourceCard extends ConsumerWidget {
  const _SourceCard({
    required this.source,
    required this.sizeBytes,
    required this.cached,
    required this.kind,
    required this.canOverlay,
    required this.selected,
    required this.pickOverlay,
    required this.onTap,
    required this.onMenu,
  });

  final MapSource source;

  /// What MapLibre's cache holds for an online map ([cached]), or the disk
  /// size of an installed one.
  final int sizeBytes;
  final bool cached;
  final MapKind kind;
  final bool canOverlay;
  final bool selected;
  final bool pickOverlay;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preview = ref.watch(mapPreviewProvider(source)).value;
    final asset = source.thumbnailAsset;
    return MapCard(
      key: Key('source_${source.id}'),
      name: source.name,
      caption: sizeBytes <= 0 ? 'Нет' : (cached ? '≈ ${formatBytes(sizeBytes)} в кэше' : formatBytes(sizeBytes)),
      kind: kind,
      thumbnail: preview != null ? FileImage(preview) : (asset != null ? AssetImage(asset) : null),
      selected: selected,
      enabled: !pickOverlay || canOverlay,
      onTap: onTap,
      onLongPress: pickOverlay ? null : onMenu,
      menu: pickOverlay
          ? null
          : IconButton(
              key: Key('source_menu_${source.id}'),
              icon: const AppIcon(AppIcons.dotsVertical, color: Colors.white),
              onPressed: onMenu,
            ),
    );
  }
}

/// A server region on its way: stage, progress, cancel / dismiss.
class _RegionDownloadTile extends StatelessWidget {
  const _RegionDownloadTile({required this.download, required this.onCancel, required this.onDismiss});

  final RegionDownload download;
  final VoidCallback onCancel;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final running = download.state == RegionDownloadState.running;
    final fraction = download.fraction;
    return ListTile(
      key: Key('region_download_${download.key}'),
      leading: const AppIcon(AppIcons.download),
      title: Text(download.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text([
            download.label,
            if (running && fraction != null) '${(fraction * 100).toStringAsFixed(0)}%',
          ].join(' · ')),
          if (download.error != null)
            Text(download.error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (running) ...[
            const SizedBox(height: 4),
            LinearProgressIndicator(value: fraction?.clamp(0.0, 1.0)),
          ],
        ],
      ),
      trailing: IconButton(
        key: Key('region_download_action_${download.key}'),
        tooltip: running ? 'Отменить' : 'Убрать из списка',
        icon: Icon(running ? Icons.close : Icons.check),
        onPressed: running ? onCancel : onDismiss,
      ),
    );
  }
}

/// «Детали»: source, size, date, coverage and tile format of a map. Server
/// addresses are deliberately left out.
class _SaveRegionRequest {
  const _SaveRegionRequest(this.name, this.minZoom, this.maxZoom);

  final String name;
  final double minZoom;
  final double maxZoom;
}

/// Saves the area visible on the map; the user names it and picks zooms.
class _SaveRegionDialog extends StatefulWidget {
  const _SaveRegionDialog({required this.source, required this.currentZoom});

  final MapSource source;
  final double currentZoom;

  @override
  State<_SaveRegionDialog> createState() => _SaveRegionDialogState();
}

class _SaveRegionDialogState extends State<_SaveRegionDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.source.name);
  late RangeValues _zooms;

  double get _max => widget.source.maxZoom.toDouble();
  double get _min => widget.source.minZoom.toDouble();

  @override
  void initState() {
    super.initState();
    final start = widget.currentZoom.floorToDouble().clamp(_min, _max);
    _zooms = RangeValues(start, _max);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Сохранить участок карты'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(key: const Key('save_region_name'), controller: _name, decoration: const InputDecoration(labelText: 'Название')),
          const SizedBox(height: 16),
          Text('Масштаб: ${_zooms.start.round()}–${_zooms.end.round()}'),
          RangeSlider(
            min: _min,
            max: _max,
            divisions: (_max - _min).round().clamp(1, 30),
            values: _zooms,
            onChanged: (v) => setState(() => _zooms = v),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Отмена')),
        TextButton(
          key: const Key('save_region_confirm'),
          onPressed: () => Navigator.of(context).pop(_SaveRegionRequest(_name.text.trim(), _zooms.start, _zooms.end)),
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}
