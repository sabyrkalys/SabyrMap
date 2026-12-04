import 'dart:async';
import '../auth/sign_in_sheet.dart';
import 'dart:io' show Platform;
import 'dart:math' show Point, cos, ln2, log, pi, pow;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show MethodChannel, EventChannel, MissingPluginException, PlatformException, Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../app/landmark_services_provider.dart';
import '../explorer/details/landmark_details_screen.dart';
import '../explorer/details/map_landmark_sheet.dart';
import '../explorer/item_row.dart';
import '../landmarks/index/landmark_index.dart';
import '../landmarks/explorer/listing/landmark_item.dart';
import '../landmarks/composite/distance/haversine.dart';
import '../landmarks/composite/edit_mode/edit_commands.dart';
import '../landmarks/composite/edit_mode/edit_mode_controller.dart';
import '../landmarks/models/landmark_file.dart';
import '../landmarks/on_screen/on_screen_registry.dart';
import '../config.dart';
import '../settings/settings_model.dart';
import '../settings/settings_service.dart';
import '../l10n/app_localizations.dart';
import '../maps/calibration/picture_calibration_panel.dart';
import '../maps/calibration/picture_calibration_request.dart';
import '../settings/target_line_style_bridge.dart';
import '../settings/settings_screen.dart';
import '../widgets/quick_entrance.dart';
import '../icons/icon_image_cache.dart';
import '../icons/icon_library_scanner.dart';
import 'attribution_bar.dart';
import 'models/map_models.dart';
import 'catalog/catalog_repository.dart';
import 'crosshair_menu.dart';
import 'circular_scale.dart';
import '../home/home_nav_scope.dart';
import 'drawing/drawing_actions.dart';
import 'drawing/area_panel.dart';
import '../landmarks/composite/statistics/composite_calculator.dart';
import 'drawing/drawing_bar.dart';
import 'drawing/set_panel.dart';
import 'drawing/shape_dialogs.dart';
import 'info_panel.dart';
import 'geo_utils.dart';
import 'tools/copy_coordinates_dialog.dart';
import 'coordinate_grid.dart';
import 'landmark_layer.dart';
import 'map_bearing.dart';
import 'map_landmark_picker.dart';
import 'map_touch_transform.dart';
import 'target_menu_positioner.dart';
import 'tools/map_search_dialog.dart';
import 'tools/map_search_results.dart';
import 'tools/location_projection_dialog.dart';
import '../navigation/measure/measure_controller.dart';
import '../navigation/measure/measure_state.dart';
import '../navigation/measure/measurement_object.dart';
import '../landmarks/map_data/landmark_features.dart';
import 'tools/measurement_actions.dart';
import 'tools/measurement_panel.dart';
import 'routing/auto_routing_controller.dart';
import 'routing/auto_routing_actions.dart';
import 'routing/auto_routing_panel.dart';
import 'tools/map_tool.dart';
import 'tools/map_tools_sheet.dart';
import 'map_camera_store.dart';
import 'map_crosshair.dart';
import 'map_overlays.dart';
import 'map_scale.dart';
import '../icons/icon_renderer.dart';
import 'map_focus.dart';
import 'orthophoto/orthophoto_extent.dart';
import 'map_target.dart';
import 'point_info_sheet.dart';
import 'services/weather_tile_mask_proxy.dart';
import 'prefetch/neighbor_prefetcher.dart';
import 'services/google_tiles_service.dart';
import 'services/layer_manager.dart';
import 'services/style_cache.dart';
import 'services/maplibre_layer_host.dart';
import 'services/yandex_tiles_service.dart';
import 'state/map_layers_controller.dart';
import 'state/map_viewport.dart';
import '../menu/menu_toggles.dart';
import '../tracks/track_models.dart';
import '../tracks/track_recording_controller.dart';
import '../tracks/trip_computer.dart';
import '../waypoints/waypoint_create_action.dart';
import '../waypoints/waypoint_media.dart';
import '../waypoints/waypoint_dialog/waypoint_data.dart';

const String _recordingLineKey = '__recording__';

/// Как укоротить линию [points] с конца на [meters]: оставить первые
/// [keep] точек и последней из них поставить [end] (null — не сдвигать).
/// Короче [meters] — остаётся одна первая точка.
({int keep, LandmarkLocation? end}) trimTrackEnd(List<LandmarkLocation> points, double meters) {
  var left = meters;
  for (var i = points.length - 1; i > 0; i--) {
    final a = points[i - 1];
    final b = points[i];
    final length = Haversine.distance(a, b);
    if (length > left) {
      final t = (length - left) / length;
      return (
        keep: i + 1,
        end: LandmarkLocation(
          latitude: a.latitude + (b.latitude - a.latitude) * t,
          longitude: a.longitude + (b.longitude - a.longitude) * t,
        ),
      );
    }
    left -= length;
  }
  return (keep: 1, end: null);
}

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  MapLibreMapController? _controller;
  bool _gridReady = false;
  bool _gridRunning = false;
  bool _gridDirty = false;
  int _gridGeneration = 0;
  Future<void> _gridAttachQueue = Future.value();
  Future<void> _gridVisibilityQueue = Future.value();
  static const _gridPrimary = 'sabyr-coordinate-grid-primary';
  static const _gridSecondary = 'sabyr-coordinate-grid-secondary';
  static const _gridLayerSuffixes = ['axis-label', 'square-label', 'label', 'line', 'outline'];
  static const _emptyGrid = <String, dynamic>{'type': 'FeatureCollection', 'features': <dynamic>[]};

  void _queueCoordinateGridAttach(MapLibreMapController controller, int generation) {
    _gridAttachQueue = _gridAttachQueue.catchError((Object _) {}).then((_) async {
      if (!mounted || generation != _gridGeneration) return;
      await _attachCoordinateGrid(controller, generation);
    });
  }

  Future<void> _attachCoordinateGrid(MapLibreMapController controller, int generation) async {
    try {
      final existingLayers = await controller.getLayerIds();
      for (final source in [_gridSecondary, _gridPrimary]) {
        for (final suffix in _gridLayerSuffixes) {
          final id = '$source-$suffix';
          if (existingLayers.contains(id)) await controller.removeLayer(id);
        }
      }
      final sources = await controller.getSourceIds();
      for (final source in [_gridPrimary, _gridSecondary]) {
        if (sources.contains(source)) await controller.removeSource(source);
      }
      if (!mounted || generation != _gridGeneration) return;
      await controller.addGeoJsonSource(_gridPrimary, _emptyGrid);
      await controller.addGeoJsonSource(_gridSecondary, _emptyGrid);
      await controller.addLineLayer(
        _gridPrimary,
        '$_gridPrimary-outline',
        const LineLayerProperties(lineColor: '#202020', lineWidth: 0.6, lineOpacity: 0.42),
        filter: const [
          '==',
          ['get', 'major'],
          false,
        ],
        enableInteraction: false,
      );
      await controller.addLineLayer(
        _gridPrimary,
        '$_gridPrimary-line',
        const LineLayerProperties(lineColor: '#202020', lineWidth: 1.0, lineOpacity: 0.75),
        filter: const [
          '==',
          ['get', 'major'],
          true,
        ],
        enableInteraction: false,
      );
      await controller.addLineLayer(
        _gridSecondary,
        '$_gridSecondary-outline',
        const LineLayerProperties(lineColor: '#202020', lineWidth: 0.6, lineOpacity: 0.42),
        filter: const [
          '==',
          ['get', 'major'],
          false,
        ],
        enableInteraction: false,
      );
      await controller.addLineLayer(
        _gridSecondary,
        '$_gridSecondary-line',
        const LineLayerProperties(lineColor: '#202020', lineWidth: 1.0, lineOpacity: 0.75),
        filter: const [
          '==',
          ['get', 'major'],
          true,
        ],
        enableInteraction: false,
      );
      for (final source in [_gridPrimary, _gridSecondary]) {
        const color = '#202020';
        await controller.addSymbolLayer(
          source,
          '$source-label',
          SymbolLayerProperties(
            symbolPlacement: 'line',
            textField: const ['get', 'label'],
            textFont: const ['Noto Sans Regular'],
            textSize: 6,
            textColor: color,
            textIgnorePlacement: true,
            textHaloColor: '#FFFFFF',
            textHaloWidth: 0.7,
          ),
          filter: const [
            'all',
            [
              '==',
              ['geometry-type'],
              'LineString',
            ],
            [
              '!=',
              ['get', 'axisLabel'],
              true,
            ],
          ],
          enableInteraction: false,
        );
        await controller.addSymbolLayer(
          source,
          '$source-axis-label',
          SymbolLayerProperties(
            textField: const ['get', 'label'],
            textFont: const ['Noto Sans Regular'],
            textSize: 6,
            textColor: color,
            textIgnorePlacement: true,
            textHaloColor: '#FFFFFF',
            textHaloWidth: 0.7,
            textRotate: const ['get', 'rotation'],
            textRotationAlignment: 'map',
            textOffset: const [0, -0.6],
          ),
          filter: const [
            'all',
            [
              '==',
              ['geometry-type'],
              'Point',
            ],
            [
              '==',
              ['get', 'axisLabel'],
              true,
            ],
          ],
          enableInteraction: false,
        );
        await controller.addSymbolLayer(
          source,
          '$source-square-label',
          SymbolLayerProperties(
            textField: const ['get', 'label'],
            textFont: const ['Noto Sans Regular'],
            textSize: 7,
            textColor: color,
            textIgnorePlacement: true,
            textHaloColor: '#FFFFFF',
            textHaloWidth: 1.2,
          ),
          filter: const [
            'all',
            [
              '==',
              ['geometry-type'],
              'Point',
            ],
            [
              '!=',
              ['get', 'axisLabel'],
              true,
            ],
          ],
          enableInteraction: false,
        );
      }
      if (!mounted || generation != _gridGeneration) return;
      _gridReady = true;
      if (_hideDuringPress) _syncGridVisibility();
      _requestCoordinateGrid();
    } catch (error) {
      debugPrint('Coordinate grid could not be attached: $error');
    }
  }

  void _syncGridVisibility() {
    final controller = _controller;
    if (controller == null || !_gridReady) return;
    final generation = _gridGeneration;
    _gridVisibilityQueue = _gridVisibilityQueue.then((_) async {
      if (!mounted || generation != _gridGeneration) return;
      final visible = !_hideDuringPress;
      try {
        await Future.wait([
          for (final source in [_gridPrimary, _gridSecondary])
            for (final suffix in _gridLayerSuffixes) controller.setLayerVisibility('$source-$suffix', visible),
        ]);
      } catch (error) {
        debugPrint('Coordinate grid visibility could not be updated: $error');
      }
    });
  }

  void _requestCoordinateGrid() {
    _gridDirty = true;
    if (!_gridReady || _gridRunning || !mounted) return;
    _gridRunning = true;
    unawaited(_updateCoordinateGrid());
  }

  Future<void> _updateCoordinateGrid() async {
    try {
      while (_gridDirty && mounted && _gridReady) {
        _gridDirty = false;
        final controller = _controller;
        if (controller == null) break;
        final generation = _gridGeneration;
        final settings = _settings.value.display;
        final showPrimary = settings.coordinateGridVisible;
        final showSecondary = settings.secondaryCoordinateGridVisible && settings.additionalCoordinateSystem != 'none';
        var primary = _emptyGrid;
        var secondary = _emptyGrid;
        if (showPrimary || showSecondary) {
          final bounds = await controller.getVisibleRegion();
          final center = controller.cameraPosition?.target;
          if (center == null || generation != _gridGeneration || !mounted) continue;
          if (showPrimary) {
            primary = coordinateGrid(
              bounds,
              center,
              settings.coordinateSystem,
              crs: settings.coordinateCrs,
              density: settings.gridDensity,
              showAuxiliaryLabels: settings.gridAuxiliaryLabels,
            );
          }
          if (showSecondary) {
            secondary = coordinateGrid(
              bounds,
              center,
              settings.additionalCoordinateSystem,
              crs: settings.additionalCoordinateCrs,
              density: settings.gridDensity,
              showAuxiliaryLabels: settings.gridAuxiliaryLabels,
            );
          }
        }
        await controller.setGeoJsonSource(_gridPrimary, primary);
        if (generation != _gridGeneration || !mounted) continue;
        await controller.setGeoJsonSource(_gridSecondary, secondary);
      }
    } catch (error) {
      debugPrint('Coordinate grid could not be updated: $error');
    } finally {
      _gridRunning = false;
      if (_gridDirty && _gridReady && mounted) _requestCoordinateGrid();
    }
  }

  VoidCallback? _settingsEditorBack;

  // Loading bar: on from a camera move or style load until MapLibre reports
  // the map idle (everything visible is drawn).
  bool _mapBusy = false;
  bool _prefetchConfigured = false;
  MapDetailLevel? _requestedDetailLevel;
  MapDetailLevel? _temporaryDetailLevel;
  late MapDetailLevel _permanentDetailLevel;
  static const _mapChannel = MethodChannel('sabyrmap/map');
  static const _targetGeometryChannel = EventChannel('app/target_line/geometry');
  late final SettingsService _settings;
  StreamSubscription<dynamic>? _geometrySubscription;
  final ValueNotifier<Map<dynamic, dynamic>?> _targetGeometry = ValueNotifier(null);
  // Метки из индекса — слоем стиля карты (LandmarkLayer). Перерисовка —
  // только когда метки или их видимость менялись: запись трека тоже идёт
  // через общий _requestSync, и без флага каждая точка GPS заново
  // отправляла бы на карту все метки.
  LandmarkLayer? _landmarkLayer;
  late DisplaySettings _landmarkDisplay;
  late UnitSettings _landmarkUnits;
  bool _landmarksDirty = true;
  late final LandmarkIndex _landmarkIndex;

  // Рисование нового маршрута или области: панель над картой, точки — в
  // прицел, черновик — своим источником LandmarkLayer.
  late final EditModeController _editMode;

  // Путь: «Начертить» включён — точки пути ставятся сами, пока карта
  // движется под прицелом (каждые [_drawStepDp] сдвига).
  bool _autoDraw = false;
  bool _savingDrawing = false;
  static const double _drawStepDp = 8;

  /// «Удалить» у пути укорачивает его с конца на столько dp на экране —
  /// немного в любом масштабе.
  static const double _trackDeleteDp = 12;

  /// Метров в одном dp карты на широте [latitude] при масштабе [zoom].
  static double _metersPerDp(double latitude, double zoom) =>
      40075016.686 * cos(latitude * pi / 180) / (512 * pow(2, zoom));

  // Поворот карты от севера — для компаса с замком в нижнем меню.
  late final MapBearing _mapBearing;

  final Map<String, Line> _linesByTrackId = {};
  // A cheap "did this actually change" key per line id, so _syncLines only
  // issues an updateLine platform call when the geometry differs from what
  // is already applied (the recording stream requests a sync on every
  // recorded GPS point).
  final Map<String, String> _appliedLineKeys = {};

  late final IconImageCache _iconImageCache = IconImageCache(
    addImage: (name, bytes) async {
      final controller = _controller;
      if (controller == null) return;
      await controller.addImage(name, bytes);
    },
    // Rendered in physical pixels for this screen (see kIconLogicalSize).
    render: (icon, colorHex, {effects}) =>
        renderIconBytes(icon, colorHex, size: iconCanvasPixels(View.of(context).devicePixelRatio), effects: effects),
  );
  final IconLibraryScanner _iconLibraryScanner = IconLibraryScanner();
  // Cached so a landmark sync doesn't rescan the device folder for every
  // icon. A file name that isn't in the map triggers exactly
  // one rescan (the user may have dropped a new file in while the app was
  // running); if it's still missing afterwards it's recorded in
  // _unresolvableIconFileNames so a file that was deleted from the device
  // doesn't cause a folder listing on every subsequent sync.
  final Map<String, IconFile> _iconFilesByFileName = {};
  final Set<String> _unresolvableIconFileNames = {};
  bool _iconFilesLoaded = false;

  // One-shot "my location" state: fetched once on screen open, not a live
  // feed. _hasCenteredCamera guards animateCamera so a later style reload
  // (which re-runs _onStyleLoaded) never re-centers the map out from under
  // the user after they've since panned away.
  TrackPoint? _myLocation;
  Circle? _myLocationCircle;
  bool _hasCenteredCamera = false;

  // The last view saved on the device. When present the map reopens there
  // instead of centering on GPS; _savedCameraLoaded holds back any
  // centering until the read has finished, so GPS can't win the race.
  CameraPosition? _savedCamera;
  bool _savedCameraLoaded = false;

  // Crosshair coordinate readout: refreshed whenever the camera settles
  // (not on every drag frame, to avoid rebuilding the HUD on each pixel of
  // a pan gesture).
  LatLng? _crosshairPosition;
  double _cameraZoom = initialMapCamera.zoom;

  /// Тесты: масштаб без настоящей карты.
  @visibleForTesting
  set debugZoom(double zoom) => _cameraZoom = zoom;

  // Live camera for the drawing leg's distance and bearing.
  final ValueNotifier<CameraPosition?> _liveCamera = ValueNotifier(null);
  // Crosshair position for the info panel's X/Y, every camera frame. A
  // notifier, so only the panel rebuilds while the map moves.
  final ValueNotifier<LatLng?> _panelCenter = ValueNotifier(null);

  // Serializes map syncs: at most one runs at a time, and any state change
  // that arrives while a run is in flight is coalesced into a single
  // trailing re-run (rather than racing concurrently against the in-flight
  // one, which could orphan or duplicate lines).
  bool _isSyncing = false;
  bool _syncPending = false;

  // Captured in initState rather than read directly inside dispose(): by the
  // time State.dispose() runs, the widget's element is already deactivated
  // and using `ref` throws ("Using ref when a widget is about to or has
  // been unmounted is unsafe"). The notifier instance itself is stable for
  // the lifetime of the (root-scope, non-autoDispose) provider, so grabbing
  // it once up front and calling stop() on it later is safe.
  late final TrackRecordingController _recordingController;
  late final AutoRoutingController _autoRouting;
  late final MeasureController _measure;

  // «Метки на экране»: скрытая глазом или убранная метка не рисуется.
  late final OnScreenRegistry _onScreen;

  @override
  void initState() {
    super.initState();
    _settings = ref.read(settingsServiceProvider)..addListener(_onTargetSettingsChanged);
    _permanentDetailLevel = _settings.value.display.mapDetailLevel;
    _landmarkDisplay = _settings.value.display;
    _landmarkUnits = _settings.value.units;
    ref.read(targetLineStyleBridgeProvider);
    if (Platform.isAndroid) {
      _geometrySubscription = _targetGeometryChannel.receiveBroadcastStream().listen((event) {
        if (event is Map && mounted) _targetGeometry.value = event;
      }, onError: (Object _) {});
    }
    _recordingController = ref.read(trackRecordingControllerProvider.notifier);
    _onScreen = ref.read(onScreenRegistryProvider)..addListener(_onLandmarksChanged);
    _landmarkIndex = ref.read(landmarkServicesProvider).index..addListener(_onLandmarksChanged);
    _editMode = ref.read(landmarkServicesProvider).editMode..addListener(_onEditModeChanged);
    _measure = ref.read(landmarkServicesProvider).measureController..addListener(_onMeasurementChanged);
    _autoRouting = ref.read(autoRoutingProvider)..addListener(_onAutoRoutingChanged);
    _mapBearing = ref.read(mapBearingProvider.notifier);
    // Кнопки карты над шторками (HomeNavScope.showSheet).
    MapSideButtons.builder = (_) => _mapButtons();
    _loadSavedCamera();
    _loadMyLocation();
  }

  // A failed read is a soft failure: the map just falls back to GPS
  // centering, same as on a first launch.
  Future<void> _loadSavedCamera() async {
    try {
      _savedCamera = await ref.read(mapCameraStoreProvider).load();
    } catch (_) {}
    if (!mounted) return;
    _savedCameraLoaded = true;
    _maybeCenterCamera();
  }

  // Fetches the device's current position once, for centering the map and
  // showing a "my location" dot. GPS being unavailable or permission being
  // denied is a normal, silent outcome here (the map just stays as-is) --
  // any exception from the platform channel (e.g. no location plugin
  // registered, as in widget tests) is swallowed for the same reason.
  Future<void> _loadMyLocation() async {
    try {
      final position = await ref.read(locationSourceProvider).getCurrentPosition();
      if (!mounted || position == null) return;
      _myLocation = position;
      _maybeCenterCamera();
      _requestSync();
    } catch (_) {
      // No GPS available -- leave the map exactly as it is.
    }
  }

  void _maybeCenterCamera() {
    if (_hasCenteredCamera || !_savedCameraLoaded) return;
    final controller = _controller;
    if (controller == null) return;
    final saved = _savedCamera;
    if (saved != null) {
      _hasCenteredCamera = true;
      controller.moveCamera(CameraUpdate.newCameraPosition(saved));
      return;
    }
    final location = _myLocation;
    if (location == null) return;
    _hasCenteredCamera = true;
    controller.animateCamera(CameraUpdate.newLatLngZoom(LatLng(location.lat, location.lng), 15));
  }

  @override
  void dispose() {
    unawaited(_weatherMask.dispose());
    _onScreen.removeListener(_onLandmarksChanged);
    _landmarkIndex.removeListener(_onLandmarksChanged);
    _editMode.removeListener(_onEditModeChanged);
    _measure.removeListener(_onMeasurementChanged);
    _autoRouting.removeListener(_onAutoRoutingChanged);
    MapSideButtons.builder = null;
    _mapBearing.detach();
    // trackRecordingControllerProvider is a root-scope, non-autoDispose
    // provider: it survives MapScreen being swapped out (e.g. on logout),
    // so without this the geolocator stream would keep appending points in
    // the background and a subsequent user could pick up and save the
    // previous user's still-in-progress recording. stop() is synchronous
    // and a no-op when already idle.
    //
    // Riverpod forbids modifying provider state synchronously from within a
    // widget's dispose() (the element tree is locked while unmounting), so
    // the call is deferred to a microtask, which runs immediately after
    // this frame finishes finalizing. If the whole provider container is
    // also being torn down around the same time (e.g. app shutdown, test
    // teardown), the notifier's Ref may already be disposed by the time the
    // microtask runs; that's fine since there's no container left in which
    // a leaked recording could resurface, so the resulting exception is
    // swallowed.
    Future.microtask(() {
      try {
        _recordingController.stop();
      } catch (_) {}
    });
    _settings.removeListener(_onTargetSettingsChanged);
    unawaited(_geometrySubscription?.cancel());
    _targetGeometry.dispose();
    _panelCenter.dispose();
    _liveCamera.dispose();
    super.dispose();
  }

  void _onMapCreated(MapLibreMapController controller) {
    _controller = controller;
    _requestedDetailLevel = null;
    unawaited(_syncMapDetailLevel());
    _mapBearing.attach(() => _controller?.animateCamera(CameraUpdate.bearingTo(0)));
    _landmarkLayer = LandmarkLayer(controller);
    ref.read(mapViewportProvider.notifier).register(() async {
      final c = _controller;
      if (c == null) return null;
      return (bounds: await c.getVisibleRegion(), zoom: c.cameraPosition?.zoom ?? _cameraZoom);
    });
  }

  // Base maps and overlays («Доступные карты», «Карты на экране»). The
  // manager is attached once the first style has loaded (annotation layers
  // exist then); the host is told about every later style load so a base
  // change can wait for it.
  final WeatherTileMaskProxy _weatherMask = WeatherTileMaskProxy();
  MapLibreLayerHost? _layerHost;
  bool _layersAttached = false;

  void _syncWeatherMask({bool refresh = true}) {
    if (!mounted) return;
    final centers = <LatLng>[];
    final crosshair = _controller?.cameraPosition?.target ?? ref.read(mapCrosshairProvider);
    if (crosshair != null) centers.add(crosshair);
    final target = ref.read(mapTargetProvider).point;
    if (target != null) centers.add(target);
    for (final item in _landmarkIndex.items) {
      if (!_onScreen.isVisible(item.filePath) || !_onScreen.isVisible(item.path)) continue;
      final lat = item.latitude;
      final lng = item.longitude;
      if (lat != null && lng != null) centers.add(LatLng(lat, lng));
    }
    final zoom = _controller?.cameraPosition?.zoom ?? _cameraZoom;
    final changed = _weatherMask.updateMask(centers, zoom);
    if (refresh &&
        changed &&
        ref.read(mapLayersProvider).overlays.any((layer) => layer.sourceId.startsWith('weather-'))) {
      unawaited(ref.read(mapLayersProvider.notifier).refreshWeatherOverlays());
    }
  }

  Future<void> _attachLayers(MapLibreMapController controller) async {
    final host = _layerHost = MapLibreLayerHost(controller);
    final List<MapProvider> providers;
    try {
      providers = await ref.read(catalogProvider.future);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    _syncWeatherMask(refresh: false);
    final manager = LayerManager(
      host: host,
      catalog: LayerCatalog(providers),
      google: ref.read(googleTilesServiceProvider),
      yandex: ref.read(yandexTilesServiceProvider),
      weatherMask: _weatherMask,
      fetchText: ref.read(styleCacheProvider).fetch,
    );
    final result = await ref.read(mapLayersProvider.notifier).attach(manager);
    if (!result.ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.problems.join('\n'))));
    }
    await _updateOrthophotos();
  }

  /// Ортофотопланы вокруг экрана (видимая область и соседние участки) — на
  /// карту, остальные — с карты. Вызывается после каждой остановки камеры.
  Future<void> _updateOrthophotos() async {
    final controller = _controller;
    final zoom = controller?.cameraPosition?.zoom;
    if (controller == null || zoom == null || !ref.read(mapLayersProvider).orthophotosOn) return;
    try {
      final visible = await controller.getVisibleRegion();
      final result = await ref
          .read(mapLayersProvider.notifier)
          .updateOrthophotos(
            GeoBox(
              west: visible.southwest.longitude,
              south: visible.southwest.latitude,
              east: visible.northeast.longitude,
              north: visible.northeast.latitude,
            ),
            zoom,
          );
      if (!result.ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.problems.join('\n'))));
      }
    } catch (_) {
      // Карта ещё не готова или уже закрыта: следующая остановка повторит.
    }
  }

  // Driven by MapLibreMap.onCameraMove, not a controller listener: the
  // controller also notifies its listeners after every add/update/removeLine,
  // so listening there made each line update trigger the next one forever.
  //
  // The zoom feeds the info panel's scale readout during a pinch; to avoid a
  // rebuild on every frame it is only applied once it moved by 0.1 or more.
  void _onCameraMove(CameraPosition position) {
    ref.read(mapBearingProvider.notifier).update(position.bearing);
    if (_autoDraw && !_movingToTrackEnd) _drawTrackTo(position);
    _panelCenter.value = position.target;
    _liveCamera.value = position;
    if (!_mapBusy) {
      if (mounted) setState(() => _mapBusy = true);
      ref.read(neighborPrefetcherProvider).cancel();
    }
    final zoomChanged = (position.zoom - _cameraZoom).abs() >= 0.1;
    if (zoomChanged && mounted) setState(() => _cameraZoom = position.zoom);
  }

  // The crosshair watches raw pointers without taking part in gestures, so
  // drags and pinches that start on it still reach the map. A short,
  // single-finger tap that doesn't move opens or closes the card; this works
  // even when the map style (and with it MapLibre's own tap handling) has
  // not loaded.
  Offset? _targetMenuAnchor;
  bool _hideDuringPress = false;
  bool _detailDuringPress = false;
  MapDetailLevel? _detailBeforePress;
  bool _longPressActionRunning = false;
  Offset? _longPressAnchor;
  LatLng? _longPressPoint;
  bool _longPressMenu = false;
  bool _measuring = false;
  int _measurementRevision = 0;
  int _measurementSession = 0;
  bool _projectionBusy = false;
  (Offset, bool)? _pendingProjection;
  Offset? _pendingMeasurement;
  bool _measurementPending = false;
  bool _measurementSending = false;

  void _sendMeasurement(Offset? position) {
    _pendingMeasurement = position;
    _measurementPending = true;
    if (_measurementSending) return;
    unawaited(_drainMeasurement());
  }

  Future<void> _drainMeasurement() async {
    _measurementSending = true;
    try {
      while (_measurementPending) {
        final position = _pendingMeasurement;
        _measurementPending = false;
        await _mapChannel.invokeMethod<void>(
          'setMeasurement',
          position == null ? null : {'x': position.dx, 'y': position.dy},
        );
      }
    } on MissingPluginException {
      // The map is unavailable on this platform.
    } on PlatformException catch (error) {
      debugPrint('Measurement line: $error');
    } finally {
      _measurementSending = false;
    }
  }

  void _clearLongPress() {
    _measurementRevision++;
    _measurementSession++;
    _pendingProjection = null;
    _sendMeasurement(null);
    if (!mounted) return;
    setState(() {
      _longPressAnchor = null;
      _longPressPoint = null;
      _longPressMenu = false;
      _measuring = false;
    });
  }

  Future<void> _updateLongPress(Offset position, {bool measuring = false, bool finish = false}) async {
    if (_controller == null || !mounted) return;
    final revision = ++_measurementRevision;
    if (measuring) {
      _sendMeasurement(position);
    }
    setState(() {
      _longPressAnchor = position;
      _measuring = measuring && !finish;
      _longPressMenu = false;
    });
    _pendingProjection = (position, finish);
    if (_projectionBusy) return;
    _projectionBusy = true;
    try {
      while (mounted && _pendingProjection != null) {
        final (nextPosition, nextFinish) = _pendingProjection!;
        final requestedRevision = _measurementRevision;
        final session = _measurementSession;
        _pendingProjection = null;
        final ratio = MediaQuery.devicePixelRatioOf(context);
        final point = await _controller!.toLatLng(Point(nextPosition.dx * ratio, nextPosition.dy * ratio));
        if (!mounted || session != _measurementSession || _longPressAnchor == null) continue;
        if (nextFinish && requestedRevision != _measurementRevision) continue;
        setState(() {
          _longPressPoint = point;
          _longPressMenu = nextFinish;
        });
        if (nextFinish) {
          _sendMeasurement(null);
        }
      }
    } on PlatformException catch (error) {
      debugPrint('Long press projection failed: $error');
    } on MissingPluginException {
      // The map is unavailable on this platform.
    } finally {
      _projectionBusy = false;
    }
    // Invalidating a request also prevents a late result reopening a closed menu.
    if (revision != _measurementRevision) return;
  }

  bool _landmarkPickerOpen = false;
  List<LandmarkItem> _crosshairLandmarks = const [];
  int _landmarkTapRevision = 0;

  Future<List<LandmarkItem>> _landmarksAt(Offset position) async {
    final controller = _controller;
    if (controller == null || !(_landmarkLayer?.isAttached ?? false)) return const [];
    final ratio = MediaQuery.devicePixelRatioOf(context);
    try {
      final features = await controller.queryRenderedFeaturesInRect(
        Rect.fromCircle(center: position * ratio, radius: const GestureConfig().targetHitRadius * ratio),
        LandmarkLayer.tappableLayerIds.toList(growable: false),
        null,
      );
      if (!mounted) return const [];
      return [
        for (final path in tappedLandmarkPaths(features))
          if (_landmarkIndex.byPath(path) case final item?
              when _onScreen.isVisible(item.path) && _onScreen.isVisible(item.filePath))
            item,
      ];
    } on PlatformException catch (error) {
      debugPrint('Landmark hit test failed: $error');
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  Future<void> _onMapTap(PointerUpEvent event) async {
    if (!mounted || MapTouchGuard.isConsumed(event.pointer) || _landmarkPickerOpen) return;
    final revision = ++_landmarkTapRevision;
    if (_longPressAnchor != null) {
      _clearLongPress();
      return;
    }
    final renderBox = context.findRenderObject();
    final size = renderBox is RenderBox ? renderBox.size : MediaQuery.sizeOf(context);
    final center = Offset(size.width / 2, size.height / 2);
    if ((event.localPosition - center).distance <= 24) {
      if (_drawing && !_bottomPanelVisible) {
        _addDrawingPoint();
      } else {
        setState(() {
          _targetMenuAnchor = null;
          _crosshairLandmarks = const [];
        });
        ref.read(crosshairMenuOpenProvider.notifier).toggle();
        if (ref.read(crosshairMenuOpenProvider)) {
          final hits = await _landmarksAt(center);
          if (mounted && revision == _landmarkTapRevision && ref.read(crosshairMenuOpenProvider) && hits.isNotEmpty) {
            setState(() => _crosshairLandmarks = hits);
          }
        }
      }
      return;
    }
    final target = ref.read(mapTargetProvider).point;
    final controller = _controller;
    if (target != null && controller != null && !(_drawing && !_bottomPanelVisible)) {
      final pixelRatio = MediaQuery.devicePixelRatioOf(context);
      try {
        final point = await controller.toScreenLocation(target);
        if (!mounted ||
            revision != _landmarkTapRevision ||
            MapTouchGuard.isConsumed(event.pointer) ||
            ref.read(mapTargetProvider).point != target) {
          return;
        }
        final targetPosition = Offset(point.x.toDouble() / pixelRatio, point.y.toDouble() / pixelRatio);
        if ((event.localPosition - targetPosition).distance <= const GestureConfig().targetHitRadius) {
          setState(() => _targetMenuAnchor = targetPosition);
          ref.read(crosshairMenuOpenProvider.notifier).open();
          return;
        }
      } on PlatformException catch (error) {
        debugPrint('Target hit test failed: $error');
      } on MissingPluginException {
        // Map is not available on this platform.
      }
    }
    final items = await _landmarksAt(event.localPosition);
    if (!mounted || revision != _landmarkTapRevision || MapTouchGuard.isConsumed(event.pointer) || items.isEmpty) {
      return;
    }
    final crosshair = renderBox is RenderBox ? renderBox.localToGlobal(center) : center;
    await _openLandmarks(items, event.position, crosshair);
  }

  void _onMapLongPress(Offset position) {
    final display = _settings.value.display;
    _hideDuringPress = display.longPressMapOnly;
    if (_hideDuringPress) {
      ref.read(mapTemporaryHudHiddenProvider.notifier).set(true);
      _syncGridVisibility();
    }
    if (display.longPressChangesDetail) {
      _detailDuringPress = true;
      _detailBeforePress = _temporaryDetailLevel;
      _stepMapDetail(display.longPressDetailUp ? 1 : -1);
    }
    if (_hideDuringPress || _detailDuringPress || display.hasLongPressReleaseAction) return;
    _measurementSession++;
    ref.read(crosshairMenuOpenProvider.notifier).close();
    unawaited(_updateLongPress(position));
  }

  void _restoreMapAfterLongPress() {
    if (_hideDuringPress) {
      _hideDuringPress = false;
      ref.read(mapTemporaryHudHiddenProvider.notifier).set(false);
      _syncGridVisibility();
    }
    if (_detailDuringPress) {
      _detailDuringPress = false;
      _temporaryDetailLevel = _detailBeforePress;
      _detailBeforePress = null;
      unawaited(_syncMapDetailLevel());
    }
  }

  void _onMapLongPressEnd(Offset position) {
    final display = _settings.value.display;
    final hudWasHidden = _hideDuringPress;
    final wasHeldAction = hudWasHidden || _detailDuringPress;
    _restoreMapAfterLongPress();
    if (display.hasLongPressReleaseAction) {
      if (!_longPressActionRunning) unawaited(_runMapLongPressActions(display, hudWasHidden: hudWasHidden));
    } else if (!wasHeldAction) {
      unawaited(_updateLongPress(position, finish: true));
    }
  }

  Future<void> _runMapLongPressActions(DisplaySettings display, {required bool hudWasHidden}) async {
    _longPressActionRunning = true;
    try {
      final point = _controller?.cameraPosition?.target ?? ref.read(mapCrosshairProvider);
      // Paint the restored controls before a capture can take the app offscreen.
      if (hudWasHidden) await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      if (point != null) {
        if (display.longPressTarget) {
          final target = ref.read(mapTargetProvider);
          if (target.point == null) {
            ref.read(mapTargetProvider.notifier).setAt(point);
          } else {
            ref.read(mapTargetProvider.notifier).clear();
          }
        }
        final container = ProviderScope.containerOf(context, listen: false);
        final messenger = ScaffoldMessenger.of(context);
        if (display.longPressWaypoint) {
          await saveWaypoint(container, messenger, const WaypointData(), point);
        }
        if (mounted && (display.longPressPhoto || display.longPressAudio)) {
          await createMediaWaypoint(context, photo: display.longPressPhoto, at: point);
        }
      }
      if (mounted && display.longPressScreensaver) {
        final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
        await showGeneralDialog<void>(
          context: context,
          barrierColor: Colors.black,
          transitionDuration: Duration.zero,
          pageBuilder: (context, _, _) => Semantics(
            button: true,
            label: t.screensaverExit,
            child: GestureDetector(
              key: const Key('map_screensaver'),
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              child: const ColoredBox(color: Colors.black, child: SizedBox.expand()),
            ),
          ),
        );
      }
    } finally {
      _longPressActionRunning = false;
    }
  }

  void _resetPerspective() {
    final controller = _controller;
    if (controller != null && (controller.cameraPosition?.tilt ?? 0) > 0) {
      unawaited(controller.moveCamera(CameraUpdate.tiltTo(0)));
    }
  }

  void _onTargetSettingsChanged() {
    final display = _settings.value.display;
    if (!display.perspectiveEnabled) _resetPerspective();
    if (display.mapDetailLevel != _permanentDetailLevel || !display.zoomControls.holdDetail) {
      _permanentDetailLevel = display.mapDetailLevel;
      _temporaryDetailLevel = null;
    }
    final units = _settings.value.units;
    final sizeChanged = _landmarkDisplay.markerSize != display.markerSize;
    final paintChanged =
        _landmarkDisplay.markerColorArgb != display.markerColorArgb ||
        _landmarkDisplay.trackTimeBounds != display.trackTimeBounds ||
        _landmarkDisplay.trackEvents != display.trackEvents ||
        _landmarkDisplay.markerOutlines != display.markerOutlines ||
        _landmarkDisplay.markerShadows != display.markerShadows ||
        _landmarkUnits.distance != units.distance ||
        _landmarkUnits.shortPrecision != units.shortPrecision ||
        _landmarkUnits.bearing != units.bearing || _landmarkUnits.bearingPrecision != units.bearingPrecision ||
        _landmarkUnits.slope != units.slope || _landmarkUnits.northReference != units.northReference ||
        _landmarkDisplay.coordinateSystem != display.coordinateSystem;
    _landmarkDisplay = display;
    _landmarkUnits = units;
    if (paintChanged) {
      _onLandmarksChanged();
    } else if (sizeChanged) {
      _requestSync();
    }
    unawaited(_syncMapDetailLevel());
    if (mounted) {
      unawaited(_syncTarget());
      _requestCoordinateGrid();
    }
  }

  /// Keep the native line and projected label in sync with the current target.
  Future<void> _syncTarget() async {
    if (!mounted) return;
    _syncWeatherMask();
    final target = ref.read(mapTargetProvider).point;
    final settings = _settings.value;
    try {
      await _mapChannel.invokeMethod<int>('setTarget', {
        if (target != null) 'lat': target.latitude,
        if (target != null) 'lng': target.longitude,
        'showLine': settings.line.visible,
        'showLabel': settings.display.targetStatus,
      });
    } catch (_) {
      // Not on Android (tests, other platforms).
    }
  }

  void _onMapIdle() {
    if (_mapBusy && mounted) setState(() => _mapBusy = false);
  }

  /// Loads the neighbourhood of what is on screen into the tile cache.
  Future<void> _prefetchAround(double zoom) async {
    final controller = _controller;
    if (controller == null) return;
    final LatLngBounds visible;
    try {
      visible = await controller.getVisibleRegion();
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final baseId = ref.read(mapLayersProvider).baseSourceId ?? CatalogRepository.defaultBaseSourceId;
    MapSource? base;
    for (final provider in ref.read(catalogProvider).value ?? const <MapProvider>[]) {
      for (final source in provider.sources) {
        if (source.id == baseId) base = source;
      }
    }
    await ref
        .read(neighborPrefetcherProvider)
        .onIdle(
          source: base,
          visible: visible,
          zoom: zoom,
          recording: ref.read(trackRecordingControllerProvider) is TrackRecordingActive,
        );
  }

  /// Tiles 4 zooms below the current one load first, so a zoom-out or a
  /// fast pan shows a coarse map instead of blank squares.
  Future<void> _configurePrefetch() async {
    if (_prefetchConfigured) return;
    _prefetchConfigured = true;
    try {
      await _mapChannel.invokeMethod<int>('setPrefetchZoomDelta', {'delta': 4});
    } catch (_) {
      // Not on Android (tests, other platforms): MapLibre's default stays.
    }
    await ref.read(neighborPrefetcherProvider).cleanUpLeftovers();
  }

  static double _detailShift(MapDetailLevel level) => log(MapDetailLevel.high.imageScale / level.imageScale) / ln2;

  // Reverse the camera offset when showing the tile level. The scale bar
  // still reflects the ground distance on screen at the actual camera zoom.
  double _zoomForTileLevel(double zoom) => zoom + _detailShift(_requestedDetailLevel ?? _permanentDetailLevel);

  double _zoomWithoutTemporaryDetail(double zoom) {
    final applied = _requestedDetailLevel;
    if (_temporaryDetailLevel == null || applied == null) return zoom;
    return (zoom + _detailShift(applied) - _detailShift(_permanentDetailLevel)).clamp(0.0, mapMaxZoom);
  }

  Future<void> _syncMapDetailLevel({bool refreshLabels = false}) async {
    final controller = _controller;
    if (!Platform.isAndroid || !mounted || controller == null) return;
    final level = _temporaryDetailLevel ?? _permanentDetailLevel;
    final previous = _requestedDetailLevel;
    if (level == previous && !refreshLabels) return;
    _requestedDetailLevel = level;
    // Opposite shifts to camera zoom and tile selection resize the map imagery
    // around the current center. The saved camera already includes its zoom.
    final shift = _detailShift(level);
    try {
      final maps = await _mapChannel.invokeMethod<int>('setMapDetailLevel', {
        'shift': shift,
        'resize': previous != null && previous != level,
      });
      if (maps != null && maps > 0) return;
    } on PlatformException catch (error) {
      debugPrint('Map detail level configuration failed: $error');
    } on MissingPluginException {
      // Android bridge unavailable.
    }
    if (mounted && identical(controller, _controller) && _requestedDetailLevel == level) {
      _requestedDetailLevel = previous;
    }
  }

  Future<void> _configureMapGestures() async {
    try {
      await _mapChannel.invokeMethod<int>('configureMapGestures');
    } on MissingPluginException {
      // Android-only gesture configuration.
    } on PlatformException catch (error) {
      debugPrint('Map gesture configuration failed: $error');
    }
  }

  void _onCameraIdle() {
    _movingToTrackEnd = false;
    final position = _controller?.cameraPosition;
    if (position == null) return;
    _prefetchAround(position.zoom);
    _panelCenter.value = position.target;
    _liveCamera.value = position;
    setState(() {
      _crosshairPosition = position.target;
      _cameraZoom = position.zoom;
    });
    ref.read(mapCrosshairProvider.notifier).set(position.target);
    _requestCoordinateGrid();
    _syncWeatherMask();
    unawaited(_updateOrthophotos());
    if (_savedCameraLoaded && shouldPersistCamera(position, cameraRestored: _hasCenteredCamera)) {
      final restoredZoom = _zoomWithoutTemporaryDetail(position.zoom);
      final saved = restoredZoom == position.zoom
          ? position
          : CameraPosition(target: position.target, bearing: position.bearing, tilt: position.tilt, zoom: restoredZoom);
      ref.read(mapCameraStoreProvider).save(saved).catchError((_) {});
    }
  }

  Future<void> _onStyleLoaded() async {
    _gridReady = false;
    final gridGeneration = ++_gridGeneration;
    _layerHost?.notifyStyleLoaded();
    if (mounted && !_mapBusy) setState(() => _mapBusy = true);
    _configurePrefetch();
    // Prepare the Android camera bridge; reattaching on style reload is safe.
    unawaited(_configureMapGestures());
    unawaited(_syncMapDetailLevel(refreshLabels: true));
    final controller = _controller;
    if (!_layersAttached && controller != null) {
      _layersAttached = true;
      _attachLayers(controller);
    }
    // Every style (re)load disposes and re-creates maplibre_gl's annotation
    // managers, which wipes their internal id tracking. Drop our own
    // tracking too so the next sync re-adds every line from scratch instead
    // of trying to update ids the new manager doesn't know about. Images
    // registered against the old style, and the landmark source and layers,
    // are gone as well.
    _linesByTrackId.clear();
    _appliedLineKeys.clear();
    _iconImageCache.clear();
    _myLocationCircle = null;
    _landmarkLayer?.detach();
    _landmarksDirty = true;
    // Wrapped in try/catch since this callback is invoked fire-and-forget by
    // maplibre_gl (no await, no error handler upstream): an unguarded throw
    // here (e.g. a style-reload/dispose race) would both surface as an
    // unhandled async error and skip _maybeCenterCamera()/_requestSync()
    // below, silently leaving the map empty.
    try {
      await _landmarkLayer?.attach(display: _landmarkDisplay);
    } catch (_) {}
    if (controller != null) _queueCoordinateGridAttach(controller, gridGeneration);
    unawaited(_syncDraft());
    _maybeCenterCamera();
    _requestSync();
    _syncTarget();
  }

  /// Рисуется новый маршрут или область (не правка существующего).
  bool get _drawing => _editMode.state.target != null;

  bool get _bottomPanelVisible => SetPanel.isActive(_editMode) || _measure.state.panelVisible;

  bool get _drawingTrack {
    final target = _editMode.state.target;
    return !_measure.state.panelVisible && !_autoRouting.active && target != null && target.isNew && target.type == LandmarkType.track;
  }

  bool get _drawingArea => _editMode.state.target?.type == LandmarkType.area;

  /// Точки пути из шторки (без путевых точек на нём).
  List<LandmarkLocation> get _trackLocations => switch (_editMode.state.target?.object) {
    TrackObject(:final segments) => [for (final s in segments) ...s.locations],
    _ => const [],
  };

  /// «Начертить»: путь продолжается до [position], если прицел ушёл от
  /// последней точки дальше [_drawStepDp] (на экране, в этом масштабе).
  void _drawTrackTo(CameraPosition position) {
    if (_measure.state.panelVisible) return;
    if (!_drawingTrack && !_drawingArea) return;
    final at = position.target;
    final points = _drawingArea ? LandmarkLayer.drawnPoints(_editMode.state.target?.object) : _trackLocations;
    if (points.isNotEmpty) {
      final last = points.last;
      final meters = Haversine.distance(last, LandmarkLocation(latitude: at.latitude, longitude: at.longitude));
      if (meters < _drawStepDp * _metersPerDp(at.latitude, position.zoom)) return;
    }
    _editMode.addPoint(LandmarkLocation(latitude: at.latitude, longitude: at.longitude));
  }

  void _setAutoDraw(bool on) {
    setState(() => _autoDraw = on);
    // Включили — путь начинается (или продолжается) с точки под прицелом.
    final camera = _controller?.cameraPosition;
    if (on) {
      final at = ref.read(mapCrosshairProvider);
      if (camera != null) {
        _drawTrackTo(camera);
      } else if (at != null) {
        _drawTrackTo(CameraPosition(target: at, zoom: _cameraZoom));
      }
    }
  }

  /// «Путевая точка» у пути: точка на путь, в прицел.
  void _addTrackWaypoint() {
    final center = _controller?.cameraPosition?.target ?? ref.read(mapCrosshairProvider);
    if (center == null) return;
    final at = LandmarkLocation(latitude: center.latitude, longitude: center.longitude);
    _editMode.execute(AddWaypointCommand(waypoint: WaypointObject(location: at)));
  }

  /// «Удалить» у пути: путь укорачивается с конца ровно на
  /// [_trackDeleteDp] на экране — последний отрезок обрезается (его конец
  /// сдвигается назад по линии), а не снимается целыми точками.
  void _removeTrackTail() {
    final object = _editMode.state.target?.object;
    if (object is! TrackObject || object.segments.isEmpty) return;
    final segment = object.segments.length - 1;
    final points = object.segments[segment].locations;
    if (points.isEmpty) return;
    final zoom = _controller?.cameraPosition?.zoom ?? _cameraZoom;
    final cut = trimTrackEnd(points, _trackDeleteDp * _metersPerDp(points.last.latitude, zoom));
    for (var i = points.length - 1; i >= cut.keep; i--) {
      _editMode.execute(RemoveTrackLocationCommand(segmentIndex: segment, index: i));
    }
    if (cut.end case final end?) {
      _editMode.execute(MoveTrackLocationCommand(segmentIndex: segment, index: cut.keep - 1, newLocation: end));
    }
    // Прицел — на новый конец пути: продолжать можно сразу оттуда.
    final last = _trackLocations.lastOrNull;
    if (last != null) {
      _movingToTrackEnd = true;
      // Плавно, без скачка; пока карта едет, путь не чертится. Снимает
      // запрет остановка карты (_onCameraIdle), а не конец этой анимации:
      // при быстрых нажатиях анимации идут одна за другой.
      _controller?.animateCamera(
        CameraUpdate.newLatLng(LatLng(last.latitude, last.longitude)),
        duration: const Duration(milliseconds: 250),
      );
    }
  }

  // Карту ведёт «Удалить», а не палец: путь за прицелом не чертится.
  bool _movingToTrackEnd = false;

  void _onMeasurementChanged() {
    if (_measure.state.panelVisible) _autoDraw = false;
    if (!_bottomPanelVisible) ref.read(setPanelHeightProvider.notifier).set(0);
    _landmarksDirty = true;
    _requestSync();
    unawaited(_syncDrawingLeg());
    if (mounted) setState(() {});
  }

  LatLng? get _measurementCenter =>
      _liveCamera.value?.target ?? _controller?.cameraPosition?.target ?? ref.read(mapCrosshairProvider);

  void _addMeasurementPosition() {
    final point = _measurementCenter;
    if (point != null) unawaited(_measure.addPosition(LandmarkLocation(latitude: point.latitude, longitude: point.longitude)));
  }

  void _onAutoRoutingChanged() {
    if (mounted) setState(() {});
  }

  void _addRoutingPosition() {
    final point = _controller?.cameraPosition?.target ?? ref.read(mapCrosshairProvider);
    if (point != null) unawaited(_autoRouting.add(LandmarkLocation(latitude: point.latitude, longitude: point.longitude)));
  }

  Future<void> _cancelCurrentDrawing() async {
    if (_autoRouting.active) _autoRouting.pause();
    await cancelDrawing(context, ref.read(landmarkServicesProvider));
  }

  Future<void> _finishRouting() async {
    if (_autoRouting.canSave) await _finishArea();
  }

  void _onEditModeChanged() {
    if (!_drawingTrack && !_drawingArea && _autoDraw) _autoDraw = false;
    if (!_bottomPanelVisible) ref.read(setPanelHeightProvider.notifier).set(0);
    if (mounted) setState(() {});
    unawaited(_syncDraft());
  }

  /// Anchor of the native preview line that extends to the fixed crosshair.
  LandmarkLocation? get _legStart {
    final measure = _measure.state;
    if (measure.panelVisible) return measure.mode == MeasureMode.distance ? measure.points.lastOrNull : null;
    final target = _editMode.state.target;
    if (target == null || !target.isNew && target.type != LandmarkType.area) return null;
    final points = LandmarkLayer.drawnPoints(target.object);
    // У набора отрезков нет; путь чертится за прицелом сам.
    if (target.type == LandmarkType.set || target.type == LandmarkType.track) return null;
    return points.isEmpty ? null : points.last;
  }

  Future<void> _syncDrawingLeg() async {
    final from = _legStart;
    try {
      await _mapChannel.invokeMethod<int>('setDrawingLeg', {
        if (from != null) 'lat': from.latitude,
        if (from != null) 'lng': from.longitude,
      });
    } catch (_) {
      // Not on Android (tests, other platforms).
    }
  }

  Future<void> _syncDraft() async {
    unawaited(_syncDrawingLeg());
    try {
      await _landmarkLayer?.updateDraft(_drawing ? _editMode.state.target!.object : ref.read(drawingPreviewProvider), markerColorArgb: _settings.value.display.markerColorArgb);
    } catch (_) {
      // Карта ещё не готова: черновик поставит следующая загрузка стиля.
    }
  }

  /// «Удалить» в «Управлении метками»: последняя точка набора или маршрута.
  void _removeLastDrawingPoint() {
    final n = _drawingArea ? LandmarkLayer.drawnPoints(_editMode.state.target?.object).length : _editMode.pointCount;
    if (n > 0) {
      _editMode.execute(_drawingArea
          ? RemoveAreaOutlinePointCommand(polygonIndex: 0, index: n - 1)
          : RemoveWaypointCommand(index: n - 1));
    }
  }

  /// Точка в прицел — та, что под ним сейчас, а не при последней остановке.
  void _addDrawingPoint() {
    final center = _controller?.cameraPosition?.target ?? ref.read(mapCrosshairProvider);
    if (center == null) return;
    _editMode.addPoint(LandmarkLocation(latitude: center.latitude, longitude: center.longitude));
  }

  Future<void> _finishArea() async {
    if (_savingDrawing) return;
    if (_editMode.pointCount == 0 && _editMode.state.target?.isNew == true) {
      _editMode.close();
      return;
    }
    if (!_editMode.canFinish) return;
    setState(() => _savingDrawing = true);
    try {
      await finishDrawing(context, ref.read(landmarkServicesProvider));
    } finally {
      if (mounted) setState(() => _savingDrawing = false);
    }
  }

  void _onLandmarksChanged() {
    _landmarksDirty = true;
    _requestSync();
  }

  /// Entry point for requesting a combined landmarks+line sync. Coalesces
  /// concurrent requests so only one sync run is ever in flight; [_runSync]
  /// reads fresh state via `ref.read` when it actually runs, rather than
  /// being handed a snapshot up front.
  void _requestSync() {
    if (_isSyncing) {
      _syncPending = true;
      return;
    }
    _runSync();
  }

  Future<void> _runSync() async {
    _isSyncing = true;
    try {
      await _landmarkLayer?.applyAppearance(_landmarkDisplay);
      if (!mounted) return;
      await _syncLandmarks();
      await _syncLines();
      await _syncMyLocationCircle();
      if (mounted) await _landmarkLayer?.updateSearchResults(ref.read(mapSearchHighlightsProvider));
    } catch (_) {
      // Swallow sync failures (e.g. a manager wasn't ready yet, or a style
      // reload raced with an in-flight call): the next state change or
      // style-loaded event will retry from a clean slate.
    } finally {
      _isSyncing = false;
    }
    if (_syncPending) {
      _syncPending = false;
      _requestSync();
    }
  }

  /// Метки из индекса — на карту. Скрытые и убранные в «Метках на экране»
  /// не рисуются: скрыт файл — скрыты и объекты внутри него.
  Future<void> _syncLandmarks() async {
    final layer = _landmarkLayer;
    if (!_landmarksDirty || layer == null || !layer.isAttached) return;
    _landmarksDirty = false;
    final services = ref.read(landmarkServicesProvider);
    final items = [
      for (final item in services.index.items)
        if (_onScreen.isVisible(item.filePath) && _onScreen.isVisible(item.path)) item,
    ];
    try {
      final features = [...await services.geometry.featuresOf(items)];
      if (_measure.state.hasMeasurement) features.addAll(LandmarkFeatures.of('__measurement_preview__', _measure.state.toTrackObject()));
      services.geometry.retainOnly(services.index.items.map((i) => i.filePath));
      if (!mounted) return;
      final labels = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
      final display = _landmarkDisplay;
      await layer.update(
        features,
        (fileName, colorHex) => _landmarkIconImage(fileName, colorHex, display),
        display: display,
        units: _landmarkUnits,
        labels: labels,
        devicePixelRatio: View.of(context).devicePixelRatio,
        showNames: ref.read(menuTogglesProvider)[MenuToggle.waypointsNames]!,
      );
      _syncWeatherMask();
    } catch (_) {
      _landmarksDirty = true;
      rethrow;
    }
  }

  /// Картинка значка [fileName] цвета [colorHex] в стиле карты; null —
  /// файла значка на устройстве нет.
  Future<String?> _landmarkIconImage(String fileName, String colorHex, DisplaySettings display) async {
    final iconFile = await _resolveIconFile(fileName);
    if (iconFile == null) return null;
    return _iconImageCache.resolve(
      iconFile,
      colorHex,
      effects: (outline: display.markerOutlines, shadow: display.markerShadows),
    );
  }

  /// Resolves an assigned icon file name  /// Resolves an assigned icon file name to the [IconFile] describing it,
  /// scanning the device folder at most once per unresolvable name (see
  /// [_iconFilesByFileName]). Returns null when no such file exists.
  Future<IconFile?> _resolveIconFile(String fileName) async {
    final cached = _iconFilesByFileName[fileName];
    if (cached != null) return cached;
    if (_iconFilesLoaded && _unresolvableIconFileNames.contains(fileName)) return null;

    final files = await _iconLibraryScanner.scan();
    _iconFilesByFileName
      ..clear()
      ..addEntries(files.map((f) => MapEntry(f.fileName, f)));
    _iconFilesLoaded = true;
    final resolved = _iconFilesByFileName[fileName];
    if (resolved == null) _unresolvableIconFileNames.add(fileName);
    return resolved;
  }

  Future<void> _syncLines() async {
    final controller = _controller;
    // Same readiness guard as _syncCircles, for the line manager.
    if (controller == null || controller.lineManager == null) return;
    // Same stale-manager reconciliation as _syncCircles, for lines. This is
    // more reachable here than for circles: the recording stream can emit
    // a new point (and thus request a sync) far more often than waypoints
    // change, so the window between a style reload creating a new line
    // manager and onStyleLoadedCallback clearing our tracking is more
    // likely to be hit mid-flight.
    final liveLineIds = controller.lines.map((l) => l.id).toSet();
    _linesByTrackId.removeWhere((id, line) {
      final stale = !liveLineIds.contains(line.id);
      if (stale) _appliedLineKeys.remove(id);
      return stale;
    });

    // Сохранённые треки — файлы меток, их рисует LandmarkLayer; здесь —
    // только линия идущей записи.
    final recordingState = ref.read(trackRecordingControllerProvider);
    if (recordingState is TrackRecordingActive && recordingState.points.length >= 2) {
      final geometryKey = _geometryKey(recordingState.points.map((p) => (p.lat, p.lng)).toList());
      final markerSize = _landmarkDisplay.markerSize;
      final key = '$geometryKey|${markerSize.name}';
      final existing = _linesByTrackId[_recordingLineKey];
      if (_appliedLineKeys[_recordingLineKey] != key || existing == null) {
        final options = LineOptions(
          geometry: [for (final p in recordingState.points) LatLng(p.lat, p.lng)],
          lineColor: '#E53935',
          lineWidth: 4 * LandmarkLayer.sizeScale(markerSize),
        );
        if (existing == null) {
          _linesByTrackId[_recordingLineKey] = await controller.addLine(options);
        } else {
          await controller.updateLine(existing, options);
        }
        _appliedLineKeys[_recordingLineKey] = key;
      }
    } else {
      final existing = _linesByTrackId.remove(_recordingLineKey);
      _appliedLineKeys.remove(_recordingLineKey);
      if (existing != null) {
        await controller.removeLine(existing);
      }
    }
  }

  /// Renders the one-shot "my location" dot. Unlike waypoint/track circles
  /// this never needs an updateCircle call -- _myLocation is fetched once
  /// and never changes for the lifetime of the screen -- so once added, the
  /// only thing that can invalidate it is a style reload (handled by
  /// clearing _myLocationCircle in _onStyleLoaded so it's re-added fresh).
  Future<void> _syncMyLocationCircle() async {
    final controller = _controller;
    if (controller == null || controller.circleManager == null) return;
    if (_myLocationCircle != null) return;
    final location = _myLocation;
    if (location == null) return;
    _myLocationCircle = await controller.addCircle(
      CircleOptions(
        geometry: LatLng(location.lat, location.lng),
        circleRadius: 7,
        circleColor: '#2196F3',
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2,
      ),
    );
  }

  /// Cheap proxy key for "did this line's geometry change": point count
  /// plus the last point's coordinates. Not a full geometry comparison, but
  /// sufficient to skip redundant updateLine calls for tracks/recordings
  /// whose points haven't changed since the last sync.
  String _geometryKey(List<(double, double)> points) {
    if (points.isEmpty) return '0';
    final last = points.last;
    return '${points.length}|${last.$1}|${last.$2}';
  }

  Future<void> _openLandmarks(List<LandmarkItem> items, Offset anchor, Offset crosshair) async {
    _landmarkPickerOpen = true;
    try {
      final geometry = ref.read(landmarkServicesProvider).geometry;
      final photos = <String, Uint8List>{};
      final recordings = <String, Uint8List>{};
      final setWaypoints = <String, List<WaypointObject>>{};
      for (final item in items) {
        if (item.type == LandmarkType.set) {
          final obj = await geometry.objectFor(item);
          if (obj is SetObject && obj.waypoints.isNotEmpty) setWaypoints[item.path] = obj.waypoints;
          continue;
        }
        if (item.type != LandmarkType.waypoint) continue;
        final metadata = (await geometry.objectFor(item))?.userMetadata;
        if (metadata?.waypointPhoto case final photo? when photo.isNotEmpty) photos[item.path] = photo;
        if (metadata?.waypointAudio case final audio? when audio.isNotEmpty) recordings[item.path] = audio;
      }
      if (!mounted) return;
      final selected = await showMapLandmarkPicker(
        context,
        anchor: anchor,
        crosshair: crosshair,
        items: items,
        findParent: _landmarkIndex.byPath,
        units: _landmarkUnits,
        photos: photos,
        recordings: recordings.keys.toSet(),
        setWaypoints: setWaypoints,
      );
      if (!mounted || selected == null) return;
      switch (selected.action) {
        case MapLandmarkAction.sheet:
          await showMapLandmarkSheet(context, ref, selected.item);
        case MapLandmarkAction.details:
          await LandmarkDetailsScreen.open(context, selected.item.path);
        case MapLandmarkAction.openPhoto:
          await openWaypointPhoto(context, photos[selected.item.path]!);
        case MapLandmarkAction.playAudio:
          await showWaypointAudio(context, recordings[selected.item.path]!);
      }
    } finally {
      _landmarkPickerOpen = false;
    }
  }

  void _showCrosshairInfo() {
    ref.read(crosshairMenuOpenProvider.notifier).close();
    final center = _controller?.cameraPosition?.target ?? ref.read(mapCrosshairProvider);
    if (center == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Карта ещё не готова')));
      return;
    }
    final dem = ref.read(landmarkServicesProvider).demManager;
    dem.invalidate();
    showPointInfoSheet(
      context,
      point: center,
      sk42: _settings.value.display.coordinateSystem == 'sk42',
      coordinateSystem: _settings.value.display.coordinateSystem,
      coordinatePrecision: _settings.value.display.coordinatePrecision,
      coordinateCrs: _settings.value.display.coordinateCrs,
      additionalCoordinateSystem: _settings.value.display.additionalCoordinateSystem,
      additionalCoordinateCrs: _settings.value.display.additionalCoordinateCrs,
      units: _settings.value.units,
      pointSource: _panelCenter,
      terrainAt: (point) async {
        await dem.loadSettings();
        return dem.terrainAt(LandmarkLocation(latitude: point.latitude, longitude: point.longitude));
      },
    );
  }

  Future<void> _openMapTools() async {
    ref.read(crosshairMenuOpenProvider.notifier).close();
    final tool = await showMapToolsSheet(context);
    if (!mounted || tool == null) return;
    if (tool == MapTool.info) {
      _showCrosshairInfo();
      return;
    }
    if (tool == MapTool.copy) {
      final point = _controller?.cameraPosition?.target ?? _panelCenter.value ?? ref.read(mapCrosshairProvider);
      if (point == null) {
        final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.projectionMapNotReady)));
        return;
      }
      await showCopyCoordinates(context, point: point,
          zoom: _controller?.cameraPosition?.zoom ?? _cameraZoom, display: _settings.value.display);
      return;
    }
    if (tool == MapTool.mapSearch || tool == MapTool.nameSearch) {
      await showMapSearch(context, ref, byName: tool == MapTool.nameSearch);
      return;
    }
    if (tool == MapTool.measure || tool == MapTool.slope) {
      await openMeasurement(
        context,
        ProviderScope.containerOf(context, listen: false),
        tool == MapTool.slope ? MeasureMode.slope : MeasureMode.distance,
        initialCenter: _measurementCenter,
      );
      return;
    }
    if (tool == MapTool.autoRouting) {
      await startAutoRouting(context, ProviderScope.containerOf(context, listen: false));
      return;
    }
    if (tool == MapTool.projectLocation) {
      await showLocationProjection(context, ProviderScope.containerOf(context, listen: false));
      return;
    }
    // Individual tool workflows are the next implementation steps.
    final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tool.title(t)}: ${t.notImplemented}')));
  }

  double? _targetZoom;
  int _zoomEpoch = 0;

  /// Кнопки справа внизу: масштаб. Ортофотопланы включаются и
  /// переставляются в «Картах на экране» (своей кнопки над картой больше
  /// нет — она дублировала глазик там же).
  void _stepZoom(int direction) {
    final controller = _controller;
    final zoom = controller?.cameraPosition?.zoom;
    if (controller == null || zoom == null) return;
    final base = _targetZoom ?? zoom;
    final level = (direction > 0 ? base.floor() + 1 : base.ceil() - 1).clamp(0, mapMaxZoom).toDouble();
    _targetZoom = level;
    final epoch = ++_zoomEpoch;
    unawaited(
      controller.animateCamera(CameraUpdate.zoomTo(level)).whenComplete(() {
        if (_zoomEpoch == epoch) _targetZoom = null;
      }),
    );
  }

  void _stepMapDetail(int direction) {
    final current = _temporaryDetailLevel ?? _permanentDetailLevel;
    final index = (current.index + direction).clamp(0, MapDetailLevel.values.length - 1);
    if (index == current.index || !Platform.isAndroid) return;
    final next = MapDetailLevel.values[index];
    _temporaryDetailLevel = next == _permanentDetailLevel ? null : next;
    unawaited(_syncMapDetailLevel());
  }

  Widget _mapButtons() => ListenableBuilder(
    listenable: _settings,
    builder: (context, _) {
      final display = _settings.value.display;
      final options = display.zoomControls;
      final buttonScale = display.menuBarStyle.scale;
      final media = MediaQuery.of(context);
      final buttonHeight = options.buttons ? MapZoomButtons.height * buttonScale : 0.0;
      final sliderRoom = media.size.height - media.viewPadding.vertical - 32 - buttonHeight - MapZoomSlider.hitSize;
      // The grip rests well above «+», or above the bottom edge in slider-only mode.
      final spacer = options.buttons
          ? 160 - (MapZoomSlider.hitSize + MapRoundButton.defaultSize * buttonScale) / 2
          : 80;
      final sliderSpacing = sliderRoom.clamp(0.0, spacer).toDouble();
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (options.slider)
            ValueListenableBuilder(
              valueListenable: _liveCamera,
              builder: (context, camera, _) => MapZoomSlider(
                zoom: camera?.zoom ?? _cameraZoom,
                onMove: (zoom) => _controller?.moveCamera(CameraUpdate.zoomTo(zoom)),
                onEnd: (zoom) {
                  if (options.snap) _controller?.moveCamera(CameraUpdate.zoomTo(zoom.roundToDouble()));
                },
              ),
            ),
          if (options.slider) SizedBox(height: sliderSpacing),
          if (options.buttons)
            MapZoomButtons(
              scale: buttonScale,
              onZoomIn: () => _stepZoom(1),
              onZoomOut: () => _stepZoom(-1),
              onHoldIn: options.holdDetail ? () => _stepMapDetail(-1) : null,
              onHoldOut: options.holdDetail ? () => _stepMapDetail(1) : null,
            ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    ref.listen<TrackRecordingState>(trackRecordingControllerProvider, (previous, next) {
      _requestSync();
    });
    // Styles and vector overlays can add or replace their map label layers.
    ref.listen<MapState>(mapLayersProvider, (_, _) => unawaited(_syncMapDetailLevel(refreshLabels: true)));
    ref.listen(catalogProvider, (_, next) {
      if (next.value case final providers?) {
        ref.read(mapLayersProvider.notifier).updateCatalog(providers);
        if (ref.read(mapLayersProvider).orthophotosOn) unawaited(_updateOrthophotos());
      }
    });
    // Ортофотопланы включает глазик в «Картах на экране».
    ref.listen<bool>(mapLayersProvider.select((state) => state.orthophotosOn), (previous, next) {
      if (next && previous == false) unawaited(_updateOrthophotos());
    });

    // Круг из диалога «Круг» — черновиком, пока выбирается радиус.
    ref.listen(drawingPreviewProvider, (previous, next) => unawaited(_syncDraft()));

    ref.listen(mapSearchHighlightsProvider, (_, _) => _requestSync());

    ref.listen<MapFocusRequest?>(mapFocusProvider, (previous, next) {
      if (next == null) return;
      final bounds = next.bounds;
      if (bounds == null) {
        _controller?.animateCamera(CameraUpdate.newLatLng(next.point));
      } else {
        final padding = MediaQuery.sizeOf(context).shortestSide * .12;
        _controller?.animateCamera(
          CameraUpdate.newLatLngBounds(bounds, left: padding, top: padding, right: padding, bottom: padding),
        );
      }
    });
    ref.listen<MapTargetState>(mapTargetProvider, (previous, next) {
      _syncTarget();
    });
    final target = ref.watch(mapTargetProvider).point;
    ref.listen<bool>(
      menuTogglesProvider.select((values) => values[MenuToggle.waypointsNames]!),
      (_, _) => _onLandmarksChanged(),
    );
    final calibrationPicture = ref.watch(pictureCalibrationProvider);
    final mapToggles = ref.watch(
      menuTogglesProvider.select(
        (values) => (
          values[MenuToggle.mapsLoadingIndicators]!,
          values[MenuToggle.mapsMapScale]!,
          values[MenuToggle.mapsScaleBar]!,
          values[MenuToggle.positioningRecordingStatus]!,
        ),
      ),
    );
    final toggles = <MenuToggle, bool>{
      MenuToggle.mapsLoadingIndicators: mapToggles.$1,
      MenuToggle.mapsMapScale: mapToggles.$2,
      MenuToggle.mapsScaleBar: mapToggles.$3,
      MenuToggle.positioningRecordingStatus: mapToggles.$4,
    };
    final recording = ref.watch(trackRecordingControllerProvider) is TrackRecordingActive;
    final menuOpen = ref.watch(crosshairMenuOpenProvider);
    final tripOpen = ref.watch(tripComputerOpenProvider);
    ref.listen<bool>(tripComputerOpenProvider, (previous, open) {
      if (previous == true && !open) _resetPerspective();
    });
    final catalogSources = {
      for (final provider in ref.watch(catalogProvider).value ?? const <MapProvider>[])
        for (final source in provider.sources) source.id: source,
    };
    final layers = ref.watch(mapLayersProvider);
    // No base chosen yet: the map defaults to the server source.
    final attribution = attributionText(catalogSources[layers.baseSourceId ?? CatalogRepository.defaultBaseSourceId], [
      for (final overlay in layers.overlays)
        if (overlay.visible && catalogSources[overlay.sourceId] != null) catalogSources[overlay.sourceId]!,
    ]);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          ListenableBuilder(
            listenable: _settings,
            builder: (context, child) => MapTouchTransform(
              onTap: (event) {
                if (calibrationPicture == null) unawaited(_onMapTap(event));
              },
              onLongPress: (event) {
                if (calibrationPicture == null) _onMapLongPress(event);
              },
              panAfterLongPress: _settings.value.display.longPressMapOnly,
              onLongPressMove: (position) {
                if (calibrationPicture == null &&
                    !_hideDuringPress &&
                    !_detailDuringPress &&
                    !_settings.value.display.hasLongPressReleaseAction) {
                  unawaited(_updateLongPress(position, measuring: true));
                }
              },
              onLongPressEnd: (event) {
                if (calibrationPicture == null) _onMapLongPressEnd(event);
              },
              onLongPressCancel: () {
                _restoreMapAfterLongPress();
                _clearLongPress();
              },
              onPanStart: () {
                _targetZoom = null;
                if (_longPressAnchor != null) _clearLongPress();
              },
              pinchZoomEnabled: _settings.value.display.pinchZoomEnabled,
              rotationEnabled: _settings.value.display.rotateGesture,
              perspectiveEnabled: _settings.value.display.perspectiveEnabled,
              onTripComputerSwipe: tripOpen || _settings.value.display.tripComputerAutoStart
                  ? (open) {
                      if (_drawing || ref.read(mapSheetOpenProvider) || ref.read(settingsOverlayProvider)) return;
                      if (!open || _settings.value.display.tripComputerAutoStart) {
                        ref.read(crosshairMenuOpenProvider.notifier).close();
                        ref.read(tripComputerOpenProvider.notifier).set(open);
                      }
                    }
                  : null,
              snapZoom: _settings.value.display.zoomControls.snap,
              zoomOutOnSeparateTaps: !_drawing,
              child: child!,
            ),
            child: MapLibreMap(
              styleString: AppConfig.mapStyleUrl,
              initialCameraPosition: initialMapCamera,
              trackCameraPosition: true,
              scrollGesturesEnabled: false,
              rotateGesturesEnabled: false,
              zoomGesturesEnabled: false,
              tiltGesturesEnabled: false,
              onMapCreated: _onMapCreated,
              onStyleLoadedCallback: _onStyleLoaded,
              onCameraIdle: _onCameraIdle,
              onMapIdle: _onMapIdle,
              minMaxZoomPreference: const MinMaxZoomPreference(null, mapMaxZoom),
              // Landmarks are tapped through their own style layers; the
              // annotations in use (lines, the my-location circle) take no
              // taps. The list can't be empty, and no fill annotations exist.
              annotationConsumeTapEvents: const [AnnotationType.fill],
              onCameraMove: _onCameraMove,
              // MapLibre's own (i) can't be switched off and opens empty (it
              // lists only attributions written as links): pushed off screen,
              // AttributionButton replaces it.
              attributionButtonPosition: AttributionButtonPosition.bottomRight,
              attributionButtonMargins: const Point(-200, -200),
              // Свой компас MapLibre не нужен: повёрнутую карту на север
              // возвращает компас с замком в нижнем меню.
              compassEnabled: false,
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              ignoring: ref.watch(mapTemporaryHudHiddenProvider),
              child: AnimatedOpacity(
                duration: ref.watch(mapTemporaryHudHiddenProvider) ? const Duration(milliseconds: 100) : Duration.zero,
                opacity: ref.watch(mapTemporaryHudHiddenProvider) ? 0 : 1,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ListenableBuilder(
                        listenable: _settings,
                        builder: (context, _) {
                          final settings = _settings.value;
                          if (!settings.display.circularScale) return const SizedBox.shrink();
                          return ValueListenableBuilder<CameraPosition?>(
                            valueListenable: _liveCamera,
                            builder: (context, camera, _) {
                              final position = camera ?? _controller?.cameraPosition ?? initialMapCamera;
                              return CircularScale(
                                zoom: position.zoom,
                                latitude: position.target.latitude,
                                bearing: position.bearing,
                                units: settings.units,
                                languageCode: Localizations.localeOf(context).languageCode,
                              );
                            },
                          );
                        },
                      ),
                    ),
                    if (_mapBusy && toggles[MenuToggle.mapsLoadingIndicators]!)
                      const Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: SafeArea(
                          bottom: false,
                          child: LinearProgressIndicator(key: Key('map_loading_bar'), minHeight: 2),
                        ),
                      ),
                    if (_crosshairPosition != null && ref.watch(mapHudVisibleProvider))
                      Positioned(
                        top: 0,
                        left: 12,
                        right: 12,
                        // No AppBar above the map anymore, so the HUD sits directly
                        // under the status bar/notch -- SafeArea keeps it clear of
                        // those system icons instead of overlapping them.
                        child: SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: ValueListenableBuilder<LatLng?>(
                                valueListenable: _panelCenter,
                                builder: (context, panelCenter, _) => ListenableBuilder(
                                  listenable: _settings,
                                  builder: (context, _) {
                                    final settings = _settings.value;
                                    return InfoPanel(
                                      center: panelCenter ?? _crosshairPosition!,
                                      zoom: _cameraZoom,
                                      zoomForLevelIndicator: _zoomForTileLevel(_cameraZoom),
                                      target: target,
                                      recording: recording,
                                      toggles: {
                                        ...toggles,
                                        MenuToggle.settingsCenterCoordinates: settings.display.centerCoordinates,
                                        MenuToggle.settingsSk42Grid: settings.display.coordinateSystem == 'sk42',
                                      },
                                      units: settings.units,
                                      size: settings.display.statusPanelSize,
                                      background: Color(settings.display.statusPanelArgb),
                                      earthRadiusMeters: settings.advanced.earthRadiusMeters,
                                      targetStatus: settings.display.targetStatus,
                                      coordinateSystem: settings.display.coordinateSystem,
                                      coordinatePrecision: settings.display.coordinatePrecision,
                                      coordinateCrs: settings.display.coordinateCrs,
                                      additionalCoordinateCrs: settings.display.additionalCoordinateCrs,
                                      additionalCoordinateSystem: settings.display.additionalCoordinateSystem,
                                      additionalCoordinatesVisible: settings.display.additionalCoordinatesVisible,
                                      languageCode: Localizations.localeOf(context).languageCode,
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    // Отрезок от последней точки до прицела: расстояние и азимут — в
                    // постоянном месте слева сверху от прицела, меняется только текст.
                    if (_legStart case final from?)
                      IgnorePointer(
                        child: Center(
                          child: Transform.translate(
                            offset: const Offset(-14, -14),
                            child: FractionalTranslation(
                              translation: const Offset(-1, -1),
                              child: ValueListenableBuilder<CameraPosition?>(
                                valueListenable: _liveCamera,
                                builder: (context, camera, _) {
                                  final to = camera?.target ?? ref.read(mapCrosshairProvider);
                                  if (to == null) return const SizedBox.shrink();
                                  return ListenableBuilder(
                                    listenable: _settings,
                                    builder: (context, _) => DrawingLegLabel(
                                      key: Key(
                                        _measure.state.panelVisible ? 'measurement_leg_label' : 'drawing_leg_label',
                                      ),
                                      hideZero: _measure.state.panelVisible,
                                      measurement:
                                          _measure.state.panelVisible && _measure.state.mode == MeasureMode.distance,
                                      from: from,
                                      to: to,
                                      units: _settings.value.units,
                                      coordinateSystem: _settings.value.display.coordinateSystem,
                                      languageCode: Localizations.localeOf(context).languageCode,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (target != null)
                      Positioned.fill(
                        child: ListenableBuilder(
                          listenable: _settings,
                          builder: (context, _) => ValueListenableBuilder<Map<dynamic, dynamic>?>(
                            valueListenable: _targetGeometry,
                            builder: (context, geometry, _) {
                              final settings = _settings.value;
                              if (!settings.display.targetStatus ||
                                  geometry == null ||
                                  geometry['visible'] != true ||
                                  geometry['latitude'] != target.latitude ||
                                  geometry['longitude'] != target.longitude ||
                                  geometry['x'] is! num ||
                                  geometry['y'] is! num) {
                                return const SizedBox.shrink();
                              }
                              final camera = _liveCamera.value;
                              final center = camera?.target ?? ref.read(mapCrosshairProvider);
                              if (center == null) return const SizedBox.shrink();
                              return ValueListenableBuilder<CameraPosition?>(
                                valueListenable: _liveCamera,
                                builder: (context, current, _) => ProjectedTargetLabel(
                                  point: Offset((geometry['x'] as num).toDouble(), (geometry['y'] as num).toDouble()),
                                  position: settings.display.labelPosition,
                                  offset: settings.line.labelOffsetDp,
                                  dotRadius: settings.line.dotRadiusDp,
                                  child: TargetDistanceLabel(
                                    key: const Key('target_distance_label'),
                                    from: current?.target ?? center,
                                    to: target,
                                    units: settings.units,
                                    earthRadiusMeters: settings.advanced.earthRadiusMeters,
                                    languageCode: Localizations.localeOf(context).languageCode,
                                    fontSize: settings.display.labelFontSize,
                                    color: Color(settings.line.colorArgb),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    // Required by the map providers. At the right screen edge, level
                    // with the bottom nav: under extendBody the bottom padding is the
                    // nav panel (60 dp) plus the system bar.
                    // Sources remain available alongside the account button.
                    if (ref.watch(mapHudVisibleProvider))
                      Positioned(
                        top: MediaQuery.paddingOf(context).top + 12,
                        right: MediaQuery.paddingOf(context).right + 24 +
                            MapRoundButton.defaultSize * _settings.value.display.menuBarStyle.scale,
                        child: AttributionButton(text: attribution),
                      ),
                    if (ref.watch(mapHudVisibleProvider) && !ref.watch(screenLockProvider))
                      Positioned(
                        top: MediaQuery.paddingOf(context).top + 12,
                        right: MediaQuery.paddingOf(context).right + 16,
                        child: ListenableBuilder(
                          listenable: _settings,
                          builder: (context, _) {
                            final scale = _settings.value.display.menuBarStyle.scale;
                            return MapRoundButton(
                              key: const Key('map_sign_in_button'),
                              tooltip: 'Авторизация',
                              size: MapRoundButton.defaultSize * scale,
                              onTap: () => showSignInSheet(context),
                              child: Icon(Icons.person_outline, size: 24 * scale, color: MapRoundButton.iconColor),
                            );
                          },
                        ),
                      ),
                    // Ортофотопланы и масштаб; при шторке набора точек или шторке
                    // над картой — над ними.
                    if (!_bottomPanelVisible &&
                        !ref.watch(mapSheetOpenProvider) &&
                        !ref.watch(screenLockProvider) &&
                        ref.watch(mapHudVisibleProvider))
                      Positioned(
                        // The loading bar can appear during a zoom drag.
                        key: const Key('map_zoom_controls'),
                        right: 16,
                        bottom: 16,
                        child: SafeArea(top: false, left: false, child: _mapButtons()),
                      ),
                    // Системное «Назад» во время рисования закрывает его (с точками —
                    // после вопроса), а не уходит с карты. PopScope действует на
                    // весь маршрут, где бы ни стоял.
                    // Открытую карточку прицела «Назад» сначала закрывает.
                    PopScope(
                      canPop: !_drawing && !_measure.state.panelVisible && !menuOpen && !ref.watch(settingsOverlayProvider),
                      onPopInvokedWithResult: (didPop, _) {
                        if (didPop) return;
                        if (ref.read(settingsOverlayProvider)) {
                          final editorBack = _settingsEditorBack;
                          if (editorBack != null) {
                            editorBack();
                          } else {
                            ref.read(settingsOverlayProvider.notifier).close();
                          }
                        } else if (menuOpen) {
                          ref.read(crosshairMenuOpenProvider.notifier).close();
                        } else if (_measure.state.panelVisible) {
                          _measure.close();
                        } else if (_drawing) {
                          _cancelCurrentDrawing();
                        }
                      },
                      child: const SizedBox.shrink(),
                    ),
                    // Набор точек — шторкой «Управление метками» у нижнего края;
                    // нижнее меню на это время спрятано (HomeShell).
                    if (_bottomPanelVisible)
                      Positioned(
                        key: const Key('map_drawing_controls'),
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: Alignment.centerRight,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 16, bottom: 12),
                                child: _mapButtons(),
                              ),
                            ),
                            MeasureSize(
                              onSize: (size) => ref.read(setPanelHeightProvider.notifier).set(size.height),
                              child: ListenableBuilder(
                                listenable: _settings,
                                builder: (context, _) => _measure.state.panelVisible
                                    ? MeasurementPanel(
                                        state: _measure.state,
                                        units: _settings.value.units,
                                        onPosition: _addMeasurementPosition,
                                        onDelete: _measure.removeLast,
                                        onSave: () => saveMeasurement(context, ProviderScope.containerOf(context, listen: false)),
                                        onClose: _measure.state.mode == MeasureMode.distance ? _measure.clear : _measure.close,
                                        onClear: () => clearMeasurement(context, _measure),
                                        onHelp: () => showMeasurementHelp(context),
                                        onSearch: _measure.state.mode == MeasureMode.distance
                                            ? () => showMapSearch(context, ref)
                                            : () => showMeasurementPositions(
                                                context,
                                                ProviderScope.containerOf(context, listen: false),
                                              ),
                                      )
                                    : _autoRouting.active
                                    ? AutoRoutingPanel(
                                        controller: _autoRouting,
                                        units: _settings.value.units,
                                        saving: _savingDrawing,
                                        onPosition: _addRoutingPosition,
                                        onFinish: _finishRouting,
                                        onCancel: _cancelCurrentDrawing,
                                        onSearch: () => showRoutingPositions(context, ProviderScope.containerOf(context, listen: false)),
                                      )
                                    : _drawingArea
                                    ? AreaPanel(
                                        count: LandmarkLayer.drawnPoints(_editMode.state.target?.object).length,
                                        newArea: _editMode.state.target!.isNew,
                                        name: _editMode.state.target!.object.userMetadata.name,
                                        perimeter: const CompositeCalculator().forArea(_editMode.state.target!.object as AreaObject).perimeterMeters ?? 0,
                                        drawing: _autoDraw,
                                        units: _settings.value.units,
                                        saving: _savingDrawing,
                                        onDrawingChanged: _setAutoDraw,
                                        onPosition: _addDrawingPoint,
                                        onDelete: _removeLastDrawingPoint,
                                        onSearch: () => showSetPointsSheet(context, ref),
                                        onFinish: _finishArea,
                                      )
                                    : SetPanel(
                                  units: _settings.value.units,
                                  pointCount: _editMode.pointCount,
                                  lengthMeters: switch (_editMode.state.target!.type) {
                                    LandmarkType.route || LandmarkType.track => Haversine.totalDistance(
                                      LandmarkLayer.drawnPoints(_editMode.state.target!.object),
                                    ),
                                    _ => null,
                                  },
                                  drawing: _drawingTrack ? _autoDraw : null,
                                  onDrawingChanged: _setAutoDraw,
                                  onDelete: _drawingTrack ? _removeTrackTail : _removeLastDrawingPoint,
                                  onAddPoint: _drawingTrack ? _addTrackWaypoint : _addDrawingPoint,
                                  onSearch: () => showSetPointsSheet(context, ref),
                                  onFinish: () => _editMode.pointCount == 0
                                      ? _editMode.close()
                                      : finishDrawing(context, ref.read(landmarkServicesProvider)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (_drawing)
                      Positioned(
                        top: 0,
                        left: 12,
                        right: 12,
                        // Под панелью X/Y: координаты точки в прицеле видны.
                        child: SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 84),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 480),
                                child: DrawingBar(
                                  type: _editMode.state.target!.type,
                                  pointCount: _editMode.pointCount,
                                  canUndo: _editMode.canUndo,
                                  canRedo: _editMode.canRedo,
                                  canFinish: _editMode.canFinish,
                                  onAddPoint: _addDrawingPoint,
                                  onUndo: _editMode.undo,
                                  onRedo: _editMode.redo,
                                  onFinish: () => finishDrawing(context, ref.read(landmarkServicesProvider)),
                                  onCancel: () => cancelDrawing(context, ref.read(landmarkServicesProvider)),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (menuOpen && (!_drawing || _bottomPanelVisible)) ...[
                      Positioned.fill(
                        // Любое касание карты — тап или начало сдвига — закрывает
                        // карточку и доходит до карты: она сразу двигается.
                        child: Listener(
                          key: const Key('crosshair_menu_barrier'),
                          behavior: HitTestBehavior.translucent,
                          onPointerDown: (event) {
                            MapTouchGuard.consume(event.pointer);
                            ref.read(crosshairMenuOpenProvider.notifier).close();
                          },
                        ),
                      ),
                      Positioned.fill(
                        child: TargetMenuPositioner(
                          gap: _targetMenuAnchor == null ? CrosshairMenu.rowHeightOf(context) * .125 : 10,
                          target: _targetMenuAnchor,
                          builder: (_, triangleAlignment, triangleOnTop) => CrosshairMenu(
                            triangleAlignment: triangleAlignment,
                            triangleOnTop: triangleOnTop,
                            hasTarget: target != null,
                            landmarkShortcut: _targetMenuAnchor == null && _crosshairLandmarks.isNotEmpty
                                ? _CrosshairLandmarksShortcut(
                                    items: _crosshairLandmarks,
                                    findParent: _landmarkIndex.byPath,
                                    defaultColor: Color(_settings.value.display.markerColorArgb),
                                    onSelect: (item) {
                                      ref.read(crosshairMenuOpenProvider.notifier).close();
                                      unawaited(showMapLandmarkSheet(context, ref, item));
                                    },
                                  )
                                : null,
                            onSetTarget: () {
                              ref.read(crosshairMenuOpenProvider.notifier).close();
                              final center = _controller?.cameraPosition?.target ?? ref.read(mapCrosshairProvider);
                              if (center == null) {
                                ScaffoldMessenger.of(
                                  context,
                                ).showSnackBar(const SnackBar(content: Text('Карта ещё не готова')));
                                return;
                              }
                              ref.read(mapTargetProvider.notifier).setAt(center);
                            },
                            // The target stays: the waypoint is just made at it.
                            onTargetWaypoint: () {
                              ref.read(crosshairMenuOpenProvider.notifier).close();
                              createWaypointAtCrosshair(context, ref, iconScanner: _iconLibraryScanner, at: target);
                            },
                            onRemoveTarget: () {
                              ref.read(crosshairMenuOpenProvider.notifier).close();
                              ref.read(mapTargetProvider.notifier).clear();
                            },
                            onInfo: _showCrosshairInfo,
                            onTools: _openMapTools,
                            onNewWaypoint: () {
                              ref.read(crosshairMenuOpenProvider.notifier).close();
                              openNewMarker(context, ref, iconScanner: _iconLibraryScanner);
                            },
                          ),
                        ),
                      ),
                    ],
                    if (_longPressAnchor case final anchor?)
                      if (_longPressPoint case final point?)
                        Positioned.fill(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final center = _panelCenter.value;
                              final units = _settings.value.units;
                              final language = Localizations.localeOf(context).languageCode;
                              final coordinate = formatMapCoordinates(
                                point.latitude,
                                point.longitude,
                                _settings.value.display.coordinateSystem,
                                precision: _settings.value.display.coordinatePrecision,
                                crs: _settings.value.display.coordinateCrs,
                              );
                              final reading = center == null
                                  ? '—'
                                  : '${formatDistance(distanceMeters(center.latitude, center.longitude, point.latitude, point.longitude), units, languageCode: language)}  '
                                        '${formatBearing(bearingFromNorth(bearingDegrees(center.latitude, center.longitude, point.latitude, point.longitude), center.latitude, center.longitude, units.northReference, coordinateSystem: _settings.value.display.coordinateSystem), units, languageCode: language)}';
                              final t = AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('ru'));
                              final geometry = _targetGeometry.value;
                              final target =
                                  geometry != null &&
                                      geometry['visible'] == true &&
                                      geometry['x'] is num &&
                                      geometry['y'] is num
                                  ? Offset((geometry['x'] as num).toDouble(), (geometry['y'] as num).toDouble())
                                  : null;
                              final rect = longPressMenuBounds(
                                constraints.biggest,
                                MediaQuery.paddingOf(context),
                                anchor,
                                target: target,
                              );
                              return Stack(
                                children: [
                                  Positioned(
                                    left: anchor.dx - 7,
                                    top: anchor.dy - 7,
                                    child: const IgnorePointer(
                                      child: Icon(Icons.location_on, size: 16, color: Color(0xFF00897B)),
                                    ),
                                  ),
                                  if (_measuring)
                                    Positioned(
                                      left: (anchor.dx - 90).clamp(
                                        8,
                                        (constraints.maxWidth - 188).clamp(8, double.infinity),
                                      ),
                                      top: (anchor.dy - 55).clamp(
                                        8,
                                        (constraints.maxHeight - 40).clamp(8, double.infinity),
                                      ),
                                      child: IgnorePointer(
                                        child: Material(
                                          color: Colors.white,
                                          elevation: 4,
                                          borderRadius: BorderRadius.circular(6),
                                          child: Padding(padding: const EdgeInsets.all(8), child: Text(reading)),
                                        ),
                                      ),
                                    ),
                                  if (_longPressMenu)
                                    Positioned.fromRect(
                                      rect: rect,
                                      child: Material(
                                        key: const Key('map_long_press_menu'),
                                        color: Colors.white,
                                        elevation: 6,
                                        borderRadius: BorderRadius.circular(6),
                                        clipBehavior: Clip.antiAlias,
                                        child: Column(
                                          children: [
                                            Container(
                                              color: const Color(0xFFF5F5F5),
                                              padding: const EdgeInsets.fromLTRB(10, 5, 2, 5),
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Text(coordinate, style: const TextStyle(fontSize: 11)),
                                                        Text(reading, style: const TextStyle(fontSize: 12)),
                                                      ],
                                                    ),
                                                  ),
                                                  IconButton(
                                                    visualDensity: VisualDensity.compact,
                                                    iconSize: 18,
                                                    tooltip: t.mapCopyCoordinates,
                                                    onPressed: () {
                                                      Clipboard.setData(ClipboardData(text: coordinate));
                                                      ScaffoldMessenger.of(
                                                        context,
                                                      ).showSnackBar(SnackBar(content: Text(t.mapCoordinatesCopied)));
                                                    },
                                                    icon: const Icon(Icons.copy),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Expanded(
                                              child: ListView(
                                                padding: EdgeInsets.zero,
                                                children: [
                                                  ListTile(
                                                    dense: true,
                                                    visualDensity: VisualDensity.compact,
                                                    title: Text(t.mapSetTarget),
                                                    onTap: () {
                                                      _clearLongPress();
                                                      ref.read(mapTargetProvider.notifier).setAt(point);
                                                    },
                                                  ),
                                                  ListTile(
                                                    dense: true,
                                                    visualDensity: VisualDensity.compact,
                                                    title: Text(t.mapCreateMarker),
                                                    onTap: () {
                                                      _clearLongPress();
                                                      unawaited(
                                                        createWaypointAtCrosshair(
                                                          context,
                                                          ref,
                                                          iconScanner: _iconLibraryScanner,
                                                          at: point,
                                                        ),
                                                      );
                                                    },
                                                  ),
                                                  ListTile(
                                                    dense: true,
                                                    visualDensity: VisualDensity.compact,
                                                    title: Text(t.mapCenterHere),
                                                    onTap: () {
                                                      _clearLongPress();
                                                      unawaited(_controller!.moveCamera(CameraUpdate.newLatLng(point)));
                                                    },
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ),
                    if (ref.watch(settingsOverlayProvider))
                      Positioned.fill(
                        child: QuickEntrance(
                          child: SettingsScreen(
                            mobile: true,
                            initialEditor: ref.watch(settingsQuickEditorProvider),
                            onEditorBackChanged: (callback) => _settingsEditorBack = callback,
                            onClose: () {
                              ref.read(settingsQuickEditorProvider.notifier).set(null);
                              ref.read(settingsOverlayProvider.notifier).close();
                            },
                          ),
                        ),
                      ),
                    if (!ref.watch(settingsOverlayProvider))
                      Center(
                        child: IgnorePointer(
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: Center(
                              child: Container(
                                key: const Key('map_crosshair'),
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                  border: Border.all(color: Theme.of(context).colorScheme.onSurface, width: 1),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (calibrationPicture != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: PictureCalibrationPanel(
                key: ValueKey(calibrationPicture),
                path: calibrationPicture,
                controller: _controller,
                styleGeneration: _gridGeneration,
                viewport: MediaQuery.sizeOf(context),
              ),
            ),
          if (ref.watch(mapTemporaryHudHiddenProvider))
            Center(
              child: IgnorePointer(
                child: Container(
                  key: const Key('map_crosshair_during_hold'),
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(color: Theme.of(context).colorScheme.onSurface, width: 1),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CrosshairLandmarksShortcut extends StatefulWidget {
  const _CrosshairLandmarksShortcut({
    required this.items,
    required this.findParent,
    required this.defaultColor,
    required this.onSelect,
  });

  final List<LandmarkItem> items;
  final LandmarkItem? Function(String path) findParent;
  final Color defaultColor;
  final ValueChanged<LandmarkItem> onSelect;

  @override
  State<_CrosshairLandmarksShortcut> createState() => _CrosshairLandmarksShortcutState();
}

class _CrosshairLandmarksShortcutState extends State<_CrosshairLandmarksShortcut> {
  bool _expanded = false;

  Color _colorOf(LandmarkItem item) => item.colorValue == null ? widget.defaultColor : Color(item.colorValue!);

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.length == 1) {
      final item = items.single;
      return ListTile(
        key: const Key('crosshair_landmark_choice'),
        dense: true,
        leading: Icon(ItemRow.iconFor(item.type), size: 20, color: _colorOf(item)),
        title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => widget.onSelect(item),
      );
    }
    if (!_expanded) {
      return ListTile(
        key: const Key('crosshair_landmark_choice'),
        dense: true,
        leading: const Icon(Icons.place_outlined, size: 20),
        title: Text('Ещё ${items.length} элем.', maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.expand_more),
        onTap: () => setState(() => _expanded = true),
      );
    }
    final groups = <String, (LandmarkItem?, List<LandmarkItem>)>{};
    for (final item in items) {
      final parent = item.isNested ? widget.findParent(item.filePath) : null;
      groups.putIfAbsent(item.filePath, () => (parent, [])).$2.add(item);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (parent, children) in groups.values) ...[
          if (parent != null)
            ListTile(
              key: ValueKey('crosshair_landmark_group_${parent.path}'),
              dense: true,
              visualDensity: VisualDensity.compact,
              leading: Icon(ItemRow.iconFor(parent.type), size: 20, color: _colorOf(parent)),
              title: Text(parent.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                icon: const Icon(Icons.expand_less, size: 20),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: () => setState(() => _expanded = false),
              ),
              onTap: () => widget.onSelect(parent),
            ),
          for (final item in children)
            ListTile(
              key: ValueKey('crosshair_landmark_pick_${item.path}'),
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.only(left: parent == null ? 16 : 28, right: 12),
              leading: Icon(ItemRow.iconFor(item.type), size: 18, color: _colorOf(item)),
              title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: item.maxElevationMeters != null
                  ? Text(
                      '+${item.maxElevationMeters!.round()} м',
                      style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Color(0xFF757575)),
                    )
                  : null,
              onTap: () => widget.onSelect(item),
            ),
        ],
      ],
    );
  }
}
