import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../maps/color/layer_color_settings.dart';
import '../catalog/catalog_repository.dart';
import '../models/map_models.dart';
import 'google_tiles_service.dart';
import 'hybrid_road_style.dart';
import 'rainviewer_service.dart';
import 'vector_overlay.dart';
import 'weather_tile_mask_proxy.dart';
import 'yandex_tiles_service.dart';

/// What the layer manager needs from the map; implemented over
/// MapLibreMapController by [MapLibreLayerHost] and by fakes in tests.
abstract class MapLayerHost {
  /// Replaces the whole style and completes once the new style has loaded.
  /// Every source and layer added before is gone afterwards.
  Future<void> setStyleAndWait(String style);

  Future<void> addRasterSource(
    String sourceId, {
    required String tileUrl,
    required int tileSize,
    String? attribution,
    required int minZoom,
    required int maxZoom,
  });

  Future<void> addRasterLayer(
    String sourceId,
    String layerId, {
    required double opacity,
    RasterColor color = RasterColor.none,
    String? belowLayerId,
    double? fadeDuration,
  });

  Future<void> removeLayer(String layerId);

  Future<void> removeSource(String sourceId);

  /// Sets a raster layer's opacity together with its [color]: MapLibre
  /// resets every paint property not given, so both always go together.
  Future<void> setRasterOpacity(
    String layerId,
    double opacity, {
    RasterColor color = RasterColor.none,
    double? fadeDuration,
  });

  /// A source given as style JSON (a vector overlay's tiles).
  Future<void> addStyleSource(String sourceId, Map<String, dynamic> source);

  /// A layer given as style JSON (id, type, source, layout, paint, filter…).
  Future<void> addStyleLayer(Map<String, dynamic> layer, {String? belowLayerId});

  /// Re-applies a style-JSON layer's layout and paint (all of them: MapLibre
  /// resets what is not given).
  Future<void> setStyleLayerProperties(Map<String, dynamic> layer);

  /// Marks the tiles MapLibre keeps on the device as stale: each is fetched
  /// again from its server the next time it is shown.
  Future<void> invalidateTileCache();

  /// Shows or hides any layer (also one that came with the style).
  Future<void> setLayerVisibility(String layerId, bool visible);

  /// Changes the paint of a line layer that came with the style.
  Future<void> setLinePaint(String layerId, LinePaint paint);

  /// Ids of all the map's layers now, bottom → top.
  Future<List<String>> layerIds();

  /// Lowest layer of the app's own annotations (tracks, waypoints, target):
  /// overlays go below it so the app's data stays on top. Null before the
  /// annotation managers exist.
  String? get annotationsBottomLayerId;
}

/// A raster layer's colour correction in MapLibre's terms.
class RasterColor {
  const RasterColor({
    this.brightnessMin = 0,
    this.brightnessMax = 1,
    this.contrast = 0,
    this.saturation = 0,
    this.hueRotate = 0,
  });

  static const RasterColor none = RasterColor();

  /// [LayerColorSettings] as MapLibre paint: brightness narrows the
  /// brightness range, inversion swaps its ends. The tint has no MapLibre
  /// equivalent and is not shown.
  factory RasterColor.of(LayerColorSettings s) {
    final b = s.brightness.clamp(-1.0, 1.0);
    final low = b > 0 ? b : 0.0;
    final high = b < 0 ? 1 + b : 1.0;
    return RasterColor(
      brightnessMin: s.inverted ? high : low,
      brightnessMax: s.inverted ? low : high,
      contrast: (s.contrast - 1).clamp(-1.0, 1.0),
      saturation: (s.saturation - 1).clamp(-1.0, 1.0),
      hueRotate: s.hue.clamp(-1.0, 1.0) * 180,
    );
  }

  final double brightnessMin;
  final double brightnessMax;

  /// −1..1, 0 — unchanged.
  final double contrast;

  /// −1..1, 0 — unchanged.
  final double saturation;

  /// Degrees, 0 — unchanged.
  final double hueRotate;

  @override
  bool operator ==(Object other) =>
      other is RasterColor &&
      other.brightnessMin == brightnessMin &&
      other.brightnessMax == brightnessMax &&
      other.contrast == contrast &&
      other.saturation == saturation &&
      other.hueRotate == hueRotate;

  @override
  int get hashCode => Object.hash(brightnessMin, brightnessMax, contrast, saturation, hueRotate);
}

/// Whether [url] points at a whole tileset (TileJSON-like, e.g. a local
/// .mbtiles file) rather than a {z}/{x}/{y} template. MapLibre only opens
/// mbtiles:// through a source's `url`, and then takes the zoom range from
/// the file's metadata so it can overzoom past the file's last level.
bool isTilesetUrl(String url) => url.startsWith('mbtiles://');

/// Rule violations and unreachable sources, with a message for the user.
class LayerException implements Exception {
  const LayerException(this.message);

  final String message;

  @override
  String toString() => 'LayerException: $message';
}

/// Outcome of a change that may partly fail (restoring several overlays).
class LayerChangeResult {
  const LayerChangeResult([this.problems = const []]);

  /// One user-facing line per layer that could not be (re)added.
  final List<String> problems;

  bool get ok => problems.isEmpty;
}

/// Looks sources and providers up by id.
class LayerCatalog {
  LayerCatalog(List<MapProvider> providers) {
    replace(providers);
  }

  final _providerOf = <String, MapProvider>{};
  final _sources = <String, MapSource>{};

  void replace(List<MapProvider> providers) {
    _providerOf.clear();
    _sources.clear();
    for (final provider in providers) {
      for (final source in provider.sources) {
        _providerOf[source.id] = provider;
        _sources[source.id] = source;
      }
    }
  }

  MapSource? source(String id) => _sources[id];

  String? providerIdOf(String sourceId) => _providerOf[sourceId]?.id;

  /// Isolated providers (Google) may not share the screen with other maps.
  bool isIsolated(String sourceId) => _providerOf[sourceId]?.isolated ?? false;
}

/// Keeps the map's layer stack: one base source (a whole style) and raster
/// overlays ordered by zIndex, always below the app's own annotations.
///
/// Operations run one at a time, so an overlay added during a base change
/// lands on the new style. A failing source never breaks the others: it is
/// refused with a [LayerException], or reported in [LayerChangeResult].
class LayerManager {
  LayerManager({
    required MapLayerHost host,
    required LayerCatalog catalog,
    required GoogleTilesService google,
    required YandexTilesService yandex,
    RainViewerService? rainViewer,
    WeatherTileMaskProxy? weatherMask,
    Future<String> Function(Uri url)? fetchText,
  })  : _fetchText = fetchText ?? _httpText,
        _host = host,
        _catalog = catalog,
        _styles = MapStyleResolver(
          catalog: catalog,
          google: google,
          yandex: yandex,
          rainViewer: rainViewer,
          weatherMask: weatherMask,
          fetchText: fetchText,
        );

  static const int zStep = 10;
  static const int tileSize = 256;
  static const String glyphsUrl = 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf';

  /// «Нет карты»: пустой стиль (фон и шрифты для подписей меток) — видны
  /// только базовая карта, слои и ортофотопланы.
  static const String noMapId = '@none';
  static final MapSource noMap = MapSource(
    id: noMapId,
    name: 'Нет карты',
    format: TileFormat.vector,
    storageMode: StorageMode.offlineRegion,
    styleUrl: jsonEncode({
      'version': 8,
      'glyphs': glyphsUrl,
      'sources': <String, Object>{},
      'layers': [
        {
          'id': 'background',
          'type': 'background',
          'paint': {'background-color': '#e5e3df'},
        },
      ],
    }),
  );
  static const String isolatedMessage = 'Поверх карт Google нельзя накладывать другие карты';
  static const String orthophotoOverlayMessage = 'Ортофотопланы включаются кнопкой ортофотопланов';

  final MapLayerHost _host;
  final Future<String> Function(Uri url) _fetchText;

  /// Vector overlays on the map, by source id.
  final Map<String, VectorOverlay> _vectors = {};

  static Future<String> _httpText(Uri url) async {
    final response = await http.get(url);
    if (response.statusCode != 200) throw LayerException('Стиль не загрузился (${response.statusCode})');
    return utf8.decode(response.bodyBytes);
  }

  static const radarSourceId = 'weather-radar';
  static const _radarFrameLimit = 6;

  // The canonical source is the latest observation. Older frames stay next
  // to it in the stack so playback changes paint, not tile sources.
  List<String> _radarSources = const [];
  List<String> _radarTemplates = const [];
  String _shownRadar = radarSourceId;

  Iterable<String> _rasterSourcesOf(String id) =>
      id == radarSourceId && _radarSources.isNotEmpty ? _radarSources : [id];

  /// Weather layers cut to circles around the crosshair and the landmarks.
  ///
  /// Only the temperature field is a point reading: a colour wash over the whole
  /// map says nothing at a glance, while a disc on the spot under the crosshair
  /// does. Radar, clouds, precipitation and wind cover the screen the way a
  /// consumer map draws them, and skip the on-device proxy entirely — masked
  /// tiles outside the circles are blank, which is why the radar used to read as
  /// a few coloured blobs instead of moving rain.
  static const _maskedWeatherSources = {'weather-temp'};

  static bool usesWeatherMask(String id) => _maskedWeatherSources.contains(id);


  double _opacityFor(ActiveLayer layer, String sourceId) {
    if (!layer.visible || layer.opacity == 0) return 0;
    // A zero-opacity raster may not be loaded by the renderer. Keep the
    // other observations effectively transparent, but warm in MapLibre.
    return layer.sourceId == radarSourceId && sourceId != _shownRadar ? 0.0001 : layer.opacity;
  }

  Future<void> _applyRasterPaint(ActiveLayer layer) async {
    for (final id in _rasterSourcesOf(layer.sourceId)) {
      await _paintRaster(layer, id);
    }
  }

  Future<void> _paintRaster(ActiveLayer layer, String id) => _host.setRasterOpacity(
        layerIdOf(id),
        _opacityFor(layer, id),
        color: _colorOf(layer.sourceId),
        fadeDuration: _fadeDurationOf(layer.sourceId),
      );

  Future<void> stepRadar({bool latestOnly = false}) => _serial(() async {
        if (_radarSources.length < 2) return;
        final index = _overlays.indexWhere((layer) => layer.sourceId == radarSourceId);
        if (index < 0) return;
        final layer = _overlays[index];
        if (!layer.visible || layer.opacity == 0) return;
        final previous = _shownRadar;
        final next = latestOnly
            ? radarSourceId
            : _radarSources[(_radarSources.indexOf(previous) + 1) % _radarSources.length];
        if (previous == next) return;
        _shownRadar = next;
        await _paintRaster(layer, next);
        await _paintRaster(layer, previous);
      });

  /// Lowest map layer of overlay [sourceId].
  String _bottomLayerOf(String sourceId) => _vectors[sourceId]?.bottomLayerId ?? layerIdOf(_rasterSourcesOf(sourceId).first);

  /// Puts overlay [layer]'s map layers under [below].
  Future<void> _addLayersOf(ActiveLayer layer, String? below) async {
    final vector = _vectors[layer.sourceId];
    if (vector == null) {
      for (final id in _rasterSourcesOf(layer.sourceId)) {
        await _host.addRasterLayer(
          id,
          layerIdOf(id),
          opacity: _opacityFor(layer, id),
          color: _colorOf(layer.sourceId),
          fadeDuration: _fadeDurationOf(layer.sourceId),
          belowLayerId: below,
        );
      }
      return;
    }
    for (final json in vector.layers) {
      await _host.addStyleLayer(VectorOverlay.withOpacity(json, layer.opacity), belowLayerId: below);
      if (!layer.visible) await _host.setLayerVisibility(json['id'] as String, false);
    }
  }

  Future<void> _removeLayersOf(String sourceId) async {
    final vector = _vectors[sourceId];
    if (vector == null) {
      for (final id in _rasterSourcesOf(sourceId)) {
        await _host.removeLayer(layerIdOf(id));
      }
      return;
    }
    for (final json in vector.layers.reversed) {
      await _host.removeLayer(json['id'] as String);
    }
  }

  Future<Map<String, dynamic>> _styleJson(MapSource source) async {
    final style = source.styleUrl;
    if (style == null || style.isEmpty) throw LayerException('У карты «${source.name}» нет адреса стиля');
    final text = style.trimLeft().startsWith('{') ? style : await _fetchText(Uri.parse(style));
    return jsonDecode(text) as Map<String, dynamic>;
  }
  final LayerCatalog _catalog;
  void updateCatalog(List<MapProvider> providers) => _catalog.replace(providers);
  final MapStyleResolver _styles;

  MapSource? _base;
  final List<ActiveLayer> _overlays = [];

  /// The tiles URL the map holds for an overlay's source, by source id.
  ///
  /// MapLibre cannot point a source at new tiles: a new URL means taking the
  /// source and its layer down and building them again, and that part of the
  /// map stays empty until the new tiles arrive. A refresh that would hand the
  /// map the same URL therefore leaves the source alone.
  final Map<String, String> _tileUrlsOnMap = {};

  /// Orthophotos shown over the map, one file per territory.
  /// Their position among the overlays is [_orthophotosUnder], the same
  /// kind of marker [_overlaysUnderMap] is for the chosen map.
  final List<MapSource> _orthophotos = [];
  Future<void> _tail = Future.value();

  /// The built-in world map under every map ([setWorld]).
  static const String worldSourceId = 'sabyr-world';
  String? _worldPath;
  double _worldOpacity = 1;

  /// The chosen map's own layers (its style), to hide the map with
  /// [setMapVisible]; the style background stays under the world map.
  List<String> _styleLayerIds = const [];
  bool _mapVisible = true;

  bool get mapVisible => _mapVisible;

  /// How many overlays (the lowest ones) lie under the chosen map: they are
  /// drawn right above the world map, the rest above the map.
  int _overlaysUnderMap = 0;

  int get overlaysUnderMap => _overlaysUnderMap.clamp(0, _overlays.length);

  /// Where an overlay under the map goes: under the map's lowest own layer.
  /// Null without a map of its own (then everything is over the map).
  String? get _mapFloor {
    for (final id in _styleLayerIds) {
      if (!id.contains('background')) return id;
    }
    return null;
  }

  /// How many overlays (the lowest ones) lie under the orthophotos; null —
  /// not set yet (nothing was ever dragged), meaning their old, fixed spot:
  /// above every overlay.
  int? _orthophotosUnder;

  int get orthophotosUnder => (_orthophotosUnder ?? _overlays.length).clamp(0, _overlays.length);

  /// [orthophotosUnder], but null when never customized — for [MapState] to
  /// store, so a later overlay count change still reads as "above every
  /// overlay" instead of locking in today's count.
  int? get orthophotosUnderStored => _orthophotosUnder;

  /// For the first orthophotos put on the map: how many overlays will be
  /// under them. Null keeps the default (above every overlay).
  void setOrthophotosUnder(int? count) => _orthophotosUnder = count == null ? null : (count < 0 ? 0 : count);

  /// Bottom layer of the lowest orthophoto; null without any shown.
  String? get _orthophotoFloor => _orthophotos.isEmpty ? null : layerIdOf(_orthophotos.first.id);

  /// Ceiling for the overlay at stack position [position] (bottom = 0): under
  /// the chosen map or the orthophotos, whichever of the two markers is
  /// nearer [position] — a tie favours the map (orthophotos end up just
  /// above it) — or [_host.annotationsBottomLayerId] when [position] is
  /// above both (or there is no map/no orthophotos). Reads the stored
  /// counts, not the clamped getters: the overlay list may still be filling.
  String? _ceilingAt(int position) {
    // The stored [_orthophotosUnder], not [orthophotosUnder]: it may exceed
    // the list's length while the list is still filling (same reason
    // [_overlaysUnderMap] is read raw below). Null — no custom spot yet —
    // reads as "above every position", their old, fixed place.
    final orthoAt = _orthophotosUnder;
    final hasOrthophotos = _orthophotos.isNotEmpty;
    final belowMap = position < _overlaysUnderMap;
    final belowOrthophotos = hasOrthophotos && (orthoAt == null || position < orthoAt);
    if (belowMap && belowOrthophotos) {
      // Whichever marker is nearer wins; a tie (or orthoAt still unset,
      // i.e. infinitely high) favours the map.
      return (orthoAt == null || _overlaysUnderMap <= orthoAt)
          ? (_mapFloor ?? _host.annotationsBottomLayerId)
          : (_orthophotoFloor ?? _host.annotationsBottomLayerId);
    }
    if (belowMap) return _mapFloor ?? _host.annotationsBottomLayerId;
    if (belowOrthophotos) return _orthophotoFloor ?? _host.annotationsBottomLayerId;
    return _host.annotationsBottomLayerId;
  }

  /// For the first layers put on the map: how many overlays will be under it.
  void setOverlaysUnderMap(int count) => _overlaysUnderMap = count < 0 ? 0 : count;

  /// Opacity and colour of the chosen map; reset when another map is chosen.
  double _mapOpacity = 1;
  LayerColorSettings _mapColor = const LayerColorSettings();

  /// The chosen map's style text and, for a vector map, its parsed layers.
  String? _baseStyleText;
  Map<String, dynamic>? _baseStyle;

  /// Opacity and/or colour of the chosen map. A raster map is one layer; a
  /// vector map gets each of its layers' opacity scaled and the colour on its
  /// imagery (e.g. the satellite under the roads).
  Future<void> setMapPaint({double? opacity, LayerColorSettings? color}) => _serial(() async {
        if (opacity != null) _mapOpacity = opacity.clamp(0.0, 1.0);
        if (color != null) _mapColor = color;
        await _applyMapPaint();
      });

  Future<void> _applyMapPaint() async {
    final base = _base;
    if (base == null || base.id == noMapId) return;
    final rasterColor = RasterColor.of(_mapColor);
    if (base.format == TileFormat.raster) {
      try {
        await _host.setRasterOpacity(layerIdOf(base.id), _mapOpacity, color: rasterColor);
      } catch (_) {}
      return;
    }
    Map<String, dynamic>? style = _baseStyle;
    if (style == null) {
      try {
        final text = _baseStyleText;
        style = _baseStyle = text == null ? null : jsonDecode(text) as Map<String, dynamic>;
      } catch (_) {
        style = null;
      }
      if (style == null) {
        try {
          style = _baseStyle = await _styleJson(base);
        } catch (_) {
          return;
        }
      }
    }
    for (final raw in (style['layers'] as List<dynamic>? ?? const [])) {
      if (raw is! Map<String, dynamic>) continue;
      final id = raw['id'] as String?;
      if (id == null || !_styleLayerIds.contains(id)) continue;
      try {
        if (raw['type'] == 'raster') {
          await _host.setStyleLayerProperties(_rasterWithPaint(raw, _mapOpacity, _mapColor.isIdentity ? null : rasterColor));
        } else if (VectorOverlay.drawableTypes.contains(raw['type'])) {
          await _host.setStyleLayerProperties(VectorOverlay.withOpacity(raw, _mapOpacity));
        }
      } catch (_) {}
    }
    // Back to normal: our look of the hybrid roads comes back too.
    final text = _baseStyleText;
    if (_mapOpacity == 1 && text != null) await _tweakRoads(text);
  }

  /// A style raster layer with its opacity scaled and, if given, [color].
  static Map<String, dynamic> _rasterWithPaint(Map<String, dynamic> layer, double factor, RasterColor? color) {
    final paint = Map<String, dynamic>.of(layer['paint'] as Map<String, dynamic>? ?? const {});
    paint['raster-opacity'] = VectorOverlay.scaleOpacity(paint['raster-opacity'], factor);
    if (color != null) {
      paint['raster-brightness-min'] = color.brightnessMin;
      paint['raster-brightness-max'] = color.brightnessMax;
      paint['raster-contrast'] = color.contrast;
      paint['raster-saturation'] = color.saturation;
      paint['raster-hue-rotate'] = color.hueRotate;
    }
    return {...layer, 'paint': paint};
  }

  /// Fetches the map's saved tiles again from their servers as they are shown.
  Future<void> refreshTiles() => _serial(() => _host.invalidateTileCache());

  /// A refresh in progress, if any. The camera, the target and the landmarks
  /// all ask for one, and bursts are common.
  Future<void>? _weatherRefresh;
  bool _weatherRefreshAgain = false;

  /// Weather tiles fade in with no cross-fade: a refresh redraws the same
  /// spot, so a fade reads as a blink. Other rasters keep MapLibre's default.
  static const double weatherFadeDuration = 0;

  static double? _fadeDurationOf(String sourceId) => sourceId.startsWith('weather-') ? weatherFadeDuration : null;

  /// Re-applies active weather overlays so they pick up updated mask centers.
  ///
  /// MapLibre cannot point a source at new tiles, so a changed mask costs a
  /// teardown and a rebuild: the layer is gone until its new tiles are drawn.
  /// Hence two guards here — requests that arrive during a pass are folded
  /// into one follow-up pass for the newest mask, and a pass that would hand
  /// the map the same tiles URL as before only re-applies the paint.
  Future<void> refreshWeatherOverlays() {
    final running = _weatherRefresh;
    if (running != null) {
      _weatherRefreshAgain = true;
      return running;
    }
    return _weatherRefresh = _serial(() async {
      try {
        do {
          _weatherRefreshAgain = false;
          await _reapplyWeatherOverlays();
        } while (_weatherRefreshAgain);
      } finally {
        _weatherRefresh = null;
      }
    });
  }

  Future<void> _reapplyWeatherOverlays() async {
    // Top to bottom: a layer rebuilt above us is already available as an anchor.
    for (var index = _overlays.length - 1; index >= 0; index--) {
      final layer = _overlays[index];
      if (!usesWeatherMask(layer.sourceId)) continue;
      final source = _catalog.source(layer.sourceId);
      if (source == null || source.format != TileFormat.raster) continue;
      final ids = _rasterSourcesOf(source.id).toList();
      final ceiling = _ceilingAt(index);
      var below = ceiling;
      if (index + 1 < _overlays.length && _ceilingAt(index + 1) == ceiling) {
        below = _bottomLayerOf(_overlays[index + 1].sourceId);
      }
      for (var i = ids.length - 1; i >= 0; i--) {
        final id = ids[i];
        final layerId = layerIdOf(id);
        try {
          final tileUrl = source.id == radarSourceId && _radarTemplates.isNotEmpty
              ? await _styles.weatherTileUrl(id, _radarTemplates[i])
              : await _styles.tileUrl(source);
          if (_tileUrlsOnMap[id] != tileUrl) {
            if (_tileUrlsOnMap.containsKey(id)) {
              await _host.removeLayer(layerId);
              await _host.removeSource(id);
              _tileUrlsOnMap.remove(id);
            }
            await _addWeatherRaster(source, layer, id, tileUrl, below);
          } else {
            await _paintRaster(layer, id);
          }
        } catch (_) {
          // Keep the old frame if URL resolution failed, or retry on the next refresh.
        }
        if (_tileUrlsOnMap.containsKey(id)) below = layerId;
      }
    }
  }

  Future<void> _addWeatherRaster(MapSource source, ActiveLayer layer, String id, String tileUrl, String? below) async {
    await _host.addRasterSource(
      id,
      tileUrl: tileUrl,
      tileSize: source.tileSize,
      attribution: id == source.id ? source.attribution : null,
      minZoom: source.minZoom,
      maxZoom: source.maxZoom,
    );
    try {
      await _host.addRasterLayer(
        id,
        layerIdOf(id),
        opacity: _opacityFor(layer, id),
        color: _colorOf(source.id),
        belowLayerId: below,
        fadeDuration: _fadeDurationOf(source.id),
      );
    } catch (_) {
      await _host.removeSource(id);
      rethrow;
    }
    _tileUrlsOnMap[id] = tileUrl;
  }

  /// Shows or hides the chosen map: its style layers, except the background.
  /// Overlays, orthophotos and the world map stay. Kept across base changes.
  Future<void> setMapVisible(bool visible) => _serial(() async {
        _mapVisible = visible;
        await _applyMapVisible();
      });

  Future<void> _applyMapVisible() async {
    for (final id in _styleLayerIds) {
      if (id.contains('background')) continue;
      try {
        await _host.setLayerVisibility(id, _mapVisible);
      } catch (_) {}
    }
  }

  /// Opacity and colour shared by all orthophotos.
  double _orthophotoOpacity = 1;
  LayerColorSettings _orthophotoColor = const LayerColorSettings();

  /// Colour correction of overlays, by source id; kept while the overlay is
  /// on the map (also across base changes), dropped when it is removed.
  final Map<String, LayerColorSettings> _colors = {};

  MapSource? get base => _base;

  RasterColor _colorOf(String sourceId) {
    final settings = _colors[sourceId];
    return settings == null ? RasterColor.none : RasterColor.of(settings);
  }

  /// The world map file (.mbtiles) to lay under every map, right above the
  /// style's background: it shows wherever the map has no tiles. Null — none.
  Future<void> setWorld(String? mbtilesPath, {double? opacity}) => _serial(() async {
        if (opacity != null) _worldOpacity = opacity.clamp(0.0, 1.0);
        if (_worldPath != null && _base != null) {
          try {
            await _host.removeLayer(layerIdOf(worldSourceId));
            await _host.removeSource(worldSourceId);
          } catch (_) {}
        }
        _worldPath = mbtilesPath;
        if (_base != null) await _addWorld();
      });

  Future<void> setWorldOpacity(double opacity) => _serial(() async {
        _worldOpacity = opacity.clamp(0.0, 1.0);
        if (_worldPath != null && _base != null) {
          await _host.setRasterOpacity(layerIdOf(worldSourceId), _worldOpacity);
        }
      });

  /// Cosmetic like [_tweakRoads]: a map without the world under it still works.
  Future<void> _addWorld() async {
    final path = _worldPath;
    final base = _base;
    if (path == null || base == null || _catalog.isIsolated(base.id)) return;
    try {
      final ids = await _host.layerIds();
      final background = ids.indexWhere((id) => id.contains('background'));
      final ceiling = background + 1 < ids.length ? ids[background + 1] : null;
      await _host.addRasterSource(
        worldSourceId,
        tileUrl: 'mbtiles://$path',
        tileSize: tileSize,
        minZoom: 0,
        maxZoom: 5,
      );
      await _host.addRasterLayer(worldSourceId, layerIdOf(worldSourceId), opacity: _worldOpacity, belowLayerId: ceiling);
    } catch (_) {}
  }

  /// Opacity and/or colour of all orthophotos, now and for those put on
  /// the map later.
  Future<void> setOrthophotoPaint({double? opacity, LayerColorSettings? color}) => _serial(() async {
        if (opacity != null) _orthophotoOpacity = opacity.clamp(0.0, 1.0);
        if (color != null) _orthophotoColor = color;
        for (final source in _orthophotos) {
          await _host.setRasterOpacity(layerIdOf(source.id), _orthophotoOpacity, color: RasterColor.of(_orthophotoColor));
        }
      });

  /// Colour correction of [sourceId]; for an overlay not on the map yet it
  /// applies once it is added.
  Future<void> setColor(String sourceId, LayerColorSettings settings) => _serial(() async {
        settings.isIdentity ? _colors.remove(sourceId) : _colors[sourceId] = settings;
        final index = _overlays.indexWhere((l) => l.sourceId == sourceId);
        if (index == -1 || _vectors.containsKey(sourceId)) return;
        final layer = _overlays[index];
        await _applyRasterPaint(layer);
      });

  /// Current overlays, bottom → top.
  List<ActiveLayer> getActiveLayers() => List.unmodifiable(_overlays);

  /// Orthophotos on the map now.
  List<MapSource> getOrthophotos() => List.unmodifiable(_orthophotos);

  /// Shows exactly [sources] as orthophotos (an empty list removes them).
  /// Only the difference is applied: ones already shown stay as they are
  /// (no flicker while the map moves), ones no longer wanted are removed,
  /// new ones added. A source already on the map as the base or an overlay
  /// is skipped; one that fails is reported and left out.
  Future<LayerChangeResult> setOrthophotos(List<MapSource> sources) => _serial(() async {
        final wanted = {for (final s in sources) s.id};
        for (final source in List.of(_orthophotos)) {
          if (wanted.contains(source.id)) continue;
          try {
            await _host.removeLayer(layerIdOf(source.id));
            await _host.removeSource(source.id);
          } catch (_) {}
          _orthophotos.remove(source);
        }
        final shown = {for (final s in _orthophotos) s.id};
        return _addOrthophotos([
          for (final s in sources)
            if (!shown.contains(s.id)) s,
        ]);
      });

  Future<LayerChangeResult> _addOrthophotos(List<MapSource> sources) async {
    final base = _base;
    if (sources.isEmpty) return const LayerChangeResult();
    if (base != null && _catalog.isIsolated(base.id)) {
      return const LayerChangeResult(['$isolatedMessage — ортофотопланы не показаны']);
    }
    final problems = <String>[];
    final ceiling = await _orthophotoCeiling();
    for (final source in sources) {
      if (source.id == base?.id || _overlays.any((l) => l.sourceId == source.id)) continue;
      try {
        await _host.addRasterSource(
          source.id,
          tileUrl: await _styles.tileUrl(source),
          tileSize: tileSize,
          attribution: source.attribution,
          minZoom: source.minZoom,
          maxZoom: source.maxZoom,
        );
        // Each one at the same, shared ceiling: above the orthophotos
        // added before it (in this call or earlier), under whatever
        // [_orthophotoCeiling] found above [orthophotosUnder].
        await _host.addRasterLayer(
          source.id,
          layerIdOf(source.id),
          opacity: _orthophotoOpacity,
          color: RasterColor.of(_orthophotoColor),
          belowLayerId: ceiling,
        );
        _orthophotos.add(source);
      } on Exception catch (e) {
        problems.add('${source.name}: $e');
      }
    }
    return LayerChangeResult(problems);
  }

  /// Where orthophotos go: at [orthophotosUnder] among the overlays — right
  /// under the lowest one still above that spot, or under the annotations
  /// when none are (the same marker mechanism [_ceilingAt] gives overlays
  /// relative to the chosen map).
  Future<String?> _orthophotoCeiling() async {
    final at = orthophotosUnder;
    if (at < _overlays.length) return _bottomLayerOf(_overlays[at].sourceId);
    return _host.annotationsBottomLayerId;
  }

  static String layerIdOf(String sourceId) => '$sourceId-layer';

  Future<T> _serial<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  /// Replaces the base map; overlays are snapshotted and put back on the new
  /// style. If [source] can't be reached, the current map stays as it is.
  Future<LayerChangeResult> setBaseSource(MapSource source) => _serial(() async {
        final style = await _styles.styleOf(source);
        final snapshot = List.of(_overlays);
        final orthophotos = List.of(_orthophotos);
        await _host.setStyleAndWait(style);
        if (_base?.id != source.id) {
          _mapOpacity = 1;
          _mapColor = const LayerColorSettings();
        }
        _base = source;
        _baseStyleText = style.trimLeft().startsWith('{') ? style : null;
        _baseStyle = null;
        try {
          _styleLayerIds = await _host.layerIds();
        } catch (_) {
          _styleLayerIds = const [];
        }
        await _tweakRoads(style);
        await _addWorld();
        if (!_mapVisible) await _applyMapVisible();
        if (_mapOpacity != 1 || !_mapColor.isIdentity) await _applyMapPaint();
        _overlays.clear();
        _tileUrlsOnMap.clear();
        _radarSources = const [];
        _radarTemplates = const [];
        _shownRadar = radarSourceId;
        _vectors.clear();
        _orthophotos.clear();
        if (_catalog.isIsolated(source.id)) {
          _colors.clear();
          return LayerChangeResult(
            snapshot.isEmpty && orthophotos.isEmpty ? const [] : ['$isolatedMessage — наложенные слои убраны'],
          );
        }
        // The new style has none of them: orthophotos first, so the
        // overlays are put back under them.
        final shown = await _addOrthophotos(orthophotos);
        final restored = await _restore(snapshot);
        return LayerChangeResult([...shown.problems, ...restored.problems]);
      });

  /// Our look of the hybrid styles' roads ([hybridRoadPaint]). Cosmetic:
  /// a layer that can't be changed keeps the server's look.
  Future<void> _tweakRoads(String style) async {
    for (final entry in (hybridRoadPaint(style) ?? const <String, LinePaint>{}).entries) {
      try {
        await _host.setLinePaint(entry.key, entry.value);
      } catch (_) {}
    }
  }

  /// Re-adds [snapshot]'s overlays (e.g. after the style was replaced);
  /// ones that fail are reported and skipped.
  Future<LayerChangeResult> restoreOverlays(List<ActiveLayer> snapshot) => _serial(() => _restore(snapshot));

  Future<ActiveLayer> addOverlay(MapSource source, {double? opacity, bool visible = true}) =>
      _serial(() => _add(source, opacity: opacity ?? source.defaultOpacity, visible: visible));

  Future<void> removeOverlay(String sourceId) => _serial(() async {
        final index = _overlays.indexWhere((l) => l.sourceId == sourceId);
        if (index == -1) return;
        await _removeLayersOf(sourceId);
        for (final id in _vectors[sourceId]?.sources.keys ?? _rasterSourcesOf(sourceId)) {
          await _host.removeSource(id);
          _tileUrlsOnMap.remove(id);
        }
        _overlays.removeAt(index);
        _colors.remove(sourceId);
        if (sourceId == radarSourceId) {
          _radarSources = const [];
          _radarTemplates = const [];
          _shownRadar = radarSourceId;
        }
        _vectors.remove(sourceId);
        if (index < _overlaysUnderMap) _overlaysUnderMap--;
        if (_orthophotosUnder != null && index < _orthophotosUnder!) _orthophotosUnder = _orthophotosUnder! - 1;
      });

  Future<void> setOpacity(String sourceId, double opacity) => _serial(() async {
        final index = _indexOf(sourceId);
        final layer = _overlays[index];
        final clamped = opacity.clamp(0.0, 1.0);
        _overlays[index] = layer.copyWith(opacity: clamped);
        final vector = _vectors[sourceId];
        if (vector != null) {
          for (final json in vector.layers) {
            await _host.setStyleLayerProperties(VectorOverlay.withOpacity(json, clamped));
          }
        } else if (layer.visible) {
          await _applyRasterPaint(_overlays[index]);
        }
      });

  /// Hiding sets the map opacity to 0 but keeps the chosen opacity.
  Future<void> setVisibility(String sourceId, bool visible) => _serial(() async {
        final index = _indexOf(sourceId);
        final layer = _overlays[index];
        _overlays[index] = layer.copyWith(visible: visible);
        final vector = _vectors[sourceId];
        if (vector != null) {
          for (final json in vector.layers) {
            await _host.setLayerVisibility(json['id'] as String, visible);
          }
        } else {
          await _applyRasterPaint(_overlays[index]);
        }
      });

  /// [orderedIds] bottom → top; must name exactly the current overlays.
  /// [underMap]: how many of them (from the bottom) lie under the chosen map;
  /// unchanged when not given.
  /// [underOrthophotos]: how many overlays (from the bottom) lie under the
  /// orthophotos; unchanged when not given.
  Future<void> reorderOverlays(List<String> orderedIds, {int? underMap, int? underOrthophotos}) => _serial(() async {
        final current = {for (final l in _overlays) l.sourceId: l};
        if (orderedIds.length != current.length || !orderedIds.every(current.containsKey)) {
          throw ArgumentError.value(orderedIds, 'orderedIds', 'must list exactly the current overlays');
        }
        for (final layer in _overlays) {
          await _removeLayersOf(layer.sourceId);
        }
        _overlays.clear();
        if (underMap != null) _overlaysUnderMap = underMap.clamp(0, orderedIds.length);
        if (underOrthophotos != null) _orthophotosUnder = underOrthophotos.clamp(0, orderedIds.length);
        for (var i = 0; i < orderedIds.length; i++) {
          final layer = current[orderedIds[i]]!.copyWith(zIndex: (i + 1) * zStep);
          // Added bottom → top, each right under its ceiling (the map, the
          // orthophotos or the annotations), so each new one sits above the
          // previous.
          await _addLayersOf(layer, _ceilingAt(i));
          _overlays.add(layer);
        }
        // The orthophotos' own native layers don't move with the overlay
        // rebuild above; re-anchor them only when their spot changed.
        if (underOrthophotos != null) await _repositionOrthophotos();
      });

  /// Re-inserts the current orthophotos' native layers (not their sources,
  /// already on the map) at the ceiling [orthophotosUnder] now resolves to —
  /// used after a reorder moves them relative to the overlays.
  Future<void> _repositionOrthophotos() async {
    if (_orthophotos.isEmpty) return;
    final ceiling = await _orthophotoCeiling();
    for (final source in _orthophotos) {
      try {
        await _host.removeLayer(layerIdOf(source.id));
        await _host.addRasterLayer(
          source.id,
          layerIdOf(source.id),
          opacity: _orthophotoOpacity,
          color: RasterColor.of(_orthophotoColor),
          belowLayerId: ceiling,
        );
      } catch (_) {}
    }
  }

  int _indexOf(String sourceId) {
    final index = _overlays.indexWhere((l) => l.sourceId == sourceId);
    if (index == -1) throw ArgumentError.value(sourceId, 'sourceId', 'not an active overlay');
    return index;
  }

  Future<LayerChangeResult> _restore(List<ActiveLayer> snapshot) async {
    final problems = <String>[];
    final ordered = List.of(snapshot)..sort((a, b) => a.zIndex.compareTo(b.zIndex));
    for (final layer in ordered) {
      final source = _catalog.source(layer.sourceId);
      if (source == null) {
        problems.add('Слой «${layer.sourceId}» больше не найден в каталоге');
        continue;
      }
      try {
        await _add(source, opacity: layer.opacity, visible: layer.visible, zIndex: layer.zIndex);
      } on LayerException catch (e) {
        problems.add('${source.name}: ${e.message}');
      }
    }
    return LayerChangeResult(problems);
  }

  Future<ActiveLayer> _add(MapSource source, {required double opacity, required bool visible, int? zIndex}) async {
    final base = _base;
    if (base != null && _catalog.isIsolated(base.id)) throw const LayerException(isolatedMessage);
    if (_catalog.isIsolated(source.id) || !source.canBeOverlay) {
      throw LayerException('«${source.name}» нельзя добавить как слой');
    }
    if (_catalog.providerIdOf(source.id) == CatalogRepository.orthophotoProviderId) {
      throw const LayerException(orthophotoOverlayMessage);
    }
    if (_overlays.any((l) => l.sourceId == source.id)) throw LayerException('Слой «${source.name}» уже добавлен');
    if (_orthophotos.any((s) => s.id == source.id)) {
      throw LayerException('«${source.name}» уже показан среди ортофотопланов');
    }
    final z = zIndex ?? (_overlays.isEmpty ? zStep : _overlays.last.zIndex + zStep);
    final above = _overlays.where((l) => l.zIndex > z).toList();
    final below = above.isEmpty ? _ceilingAt(_overlays.length) : _bottomLayerOf(above.first.sourceId);
    final clamped = opacity.clamp(0.0, 1.0);
    final layer = ActiveLayer(sourceId: source.id, type: MapLayerType.overlay, opacity: clamped, visible: visible, zIndex: z);

    if (source.format == TileFormat.vector) {
      final VectorOverlay vector;
      try {
        vector = VectorOverlay.fromStyle(source.id, await _styleJson(source));
      } on LayerException {
        rethrow;
      } catch (e) {
        throw LayerException('Не удалось загрузить «${source.name}»: $e');
      }
      if (vector.layers.isEmpty) throw LayerException('В «${source.name}» нечего наложить');
      for (final entry in vector.sources.entries) {
        await _host.addStyleSource(entry.key, entry.value);
      }
      _vectors[source.id] = vector;
      await _addLayersOf(layer, below);
      _overlays
        ..add(layer)
        ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
      return layer;
    }

    try {
      if (source.id == radarSourceId && source.extraParams?['provider'] == 'rainviewer') {
        await _addRadar(source, layer, below);
        _overlays
          ..add(layer)
          ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
        return layer;
      }
      if (source.image != null || source.tms) {
        await _host.addStyleSource(source.id, await _styles.rasterSource(source));
      } else {
        final tileUrl = await _styles.tileUrl(source);
        await _host.addRasterSource(
          source.id,
          tileUrl: tileUrl,
          tileSize: source.tileSize,
          attribution: source.attribution,
          minZoom: source.minZoom,
          maxZoom: source.maxZoom,
        );
        _tileUrlsOnMap[source.id] = tileUrl;
      }
      try {
        await _host.addRasterLayer(
          source.id,
          layerIdOf(source.id),
          opacity: visible ? clamped : 0.0,
          color: _colorOf(source.id),
          belowLayerId: below,
          fadeDuration: _fadeDurationOf(source.id),
        );
      } catch (_) {
        _tileUrlsOnMap.remove(source.id);
        await _host.removeSource(source.id);
        rethrow;
      }
    } on RainViewerException catch (e) {
      throw LayerException(e.message);
    } on LayerException {
      rethrow;
    } catch (_) {
      throw LayerException('Не удалось подключить слой «${source.name}»');
    }
    _overlays
      ..add(layer)
      ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
    return layer;
  }
  Future<void> _addRadar(MapSource source, ActiveLayer layer, String? below) async {
    final templates = (await _styles.radarFrames()).reversed.take(_radarFrameLimit).toList().reversed.toList();
    final added = <String>[];
    final kept = <String>[];
    for (var i = 0; i < templates.length; i++) {
      final isLatest = i == templates.length - 1;
      final id = isLatest ? source.id : '${source.id}-history-$i';
      try {
        final tileUrl = await _styles.weatherTileUrl(id, templates[i]);
        await _addWeatherRaster(source, layer, id, tileUrl, below);
        added.add(id);
        kept.add(templates[i]);
      } catch (_) {
        if (isLatest) {
          // Without the latest observation there is nothing to show.
          for (final addedId in added.reversed) {
            await _host.removeLayer(layerIdOf(addedId));
            await _host.removeSource(addedId);
            _tileUrlsOnMap.remove(addedId);
          }
          rethrow;
        }
        // One history frame that failed costs the loop a frame, not the layer.
      }
    }
    _radarSources = added;
    _radarTemplates = kept;
  }
}

/// The style MapLibre gets for a base map: a vector map's own style (URL or
/// JSON), or a one-layer style around a raster map's tiles. Shared by the
/// map ([LayerManager]) and the map previews.
class MapStyleResolver {
  MapStyleResolver({
    required LayerCatalog catalog,
    required GoogleTilesService google,
    required YandexTilesService yandex,
    RainViewerService? rainViewer,
    WeatherTileMaskProxy? weatherMask,
    Future<String> Function(Uri url)? fetchText,
  })  : _catalog = catalog,
        _google = google,
        _yandex = yandex,
        _rainViewer = rainViewer ?? RainViewerService(),
        _weatherMask = weatherMask,
        _fetchText = fetchText ?? _httpText;

  final LayerCatalog _catalog;
  final GoogleTilesService _google;
  final YandexTilesService _yandex;
  final RainViewerService _rainViewer;
  final WeatherTileMaskProxy? _weatherMask;
  final Future<String> Function(Uri url) _fetchText;

  static Future<String> _httpText(Uri url) async {
    final response = await http.get(url);
    if (response.statusCode != 200) throw LayerException('Стиль не загрузился (${response.statusCode})');
    return utf8.decode(response.bodyBytes);
  }

  Future<String> styleOf(MapSource source) async {
    if (source.format == TileFormat.vector) {
      final url = source.styleUrl;
      if (url == null || url.isEmpty) throw LayerException('У карты «${source.name}» нет адреса стиля');
      return url;
    }
    return jsonEncode(_rasterStyle(source, await rasterSource(source)));
  }

  /// [styleOf], but for a preview snapshot (map_previews.dart): an
  /// overlay-only source (e.g. «Яндекс дороги (слой)») has no background of
  /// its own — on screen that's the point, it sits on another map — but
  /// drawn alone for a preview, MapLibre fills the gap with black (its
  /// snapshot has no alpha). [base] (the current base map, if any) supplies
  /// a background layer so the preview reads like it does over a real map.
  Future<String> previewStyleOf(MapSource source, MapSource? base) async {
    if (!source.isOverlayOnly) return styleOf(source);
    final overlay = await _fetchStyle(source);
    Map<String, dynamic> background = const {
      'id': 'background',
      'type': 'background',
      'paint': {'background-color': '#e5e3df'},
    };
    if (base != null) {
      try {
        final baseStyle = await _fetchStyle(base);
        background = (baseStyle['layers'] as List).cast<Map<String, dynamic>>().firstWhere(
              (l) => l['type'] == 'background',
            );
      } catch (_) {
        // base's style couldn't be fetched/parsed — keep the fallback above.
      }
    }
    overlay['layers'] = [background, ...overlay['layers'] as List];
    return jsonEncode(overlay);
  }

  /// [source]'s style as JSON: [styleOf] already inline, or fetched if it's
  /// a URL (every vector style).
  Future<Map<String, dynamic>> _fetchStyle(MapSource source) async {
    final style = await styleOf(source);
    final text = style.trimLeft().startsWith('{') ? style : await _fetchText(Uri.parse(style));
    return jsonDecode(text) as Map<String, dynamic>;
  }

  /// The raster tile URL, with the key/session and access check for Google
  /// and Яндекс.
  Future<List<String>> radarFrames() => _rainViewer.radarTileUrlTemplates();

  /// A weather tile URL: through the on-device mask proxy for the layers that
  /// are cut to circles, straight to the provider for the ones that cover the
  /// screen (the proxy answers blank outside its circles).
  Future<String> weatherTileUrl(String id, String upstream) async =>
      LayerManager.usesWeatherMask(id)
          ? (await _weatherMask?.proxiedTileUrl(id, upstream) ?? upstream)
          : upstream;


  Future<String> tileUrl(MapSource source) async {
    try {
      switch (_catalog.providerIdOf(source.id)) {
        case 'google':
          await _google.verifyAccess(source);
          return await _google.tileUrlTemplate(source);
        case 'yandex':
          await _yandex.verifyAccess(source);
          return _yandex.tileUrlTemplate(source);
      }
      String? upstream;
      if (source.extraParams?['provider'] == 'rainviewer') {
        upstream = await _rainViewer.latestRadarTileUrlTemplate();
      } else {
        upstream = source.tileUrlTemplate;
      }
      if (upstream != null && upstream.isNotEmpty && LayerManager.usesWeatherMask(source.id)) {
        return await weatherTileUrl(source.id, upstream);
      }
      if (upstream != null && upstream.isNotEmpty) return upstream;
    } on GoogleTilesException catch (e) {
      throw LayerException(e.message);
    } on YandexTilesException catch (e) {
      throw LayerException(e.message);
    } on RainViewerException catch (e) {
      throw LayerException(e.message);
    } on ArgumentError {
      throw LayerException('У карты «${source.name}» нет адреса тайлов');
    }
    throw LayerException('У карты «${source.name}» нет адреса тайлов');
  }

  Future<Map<String, dynamic>> rasterSource(MapSource source) async {
    final image = source.image;
    if (image != null) return image.styleSource;
    final url = await tileUrl(source);
    return {
            'type': 'raster',
            if (isTilesetUrl(url))
              'url': url
            else ...{
              'tiles': [url],
              'minzoom': source.minZoom,
              'maxzoom': source.maxZoom,
              if (source.tms) 'scheme': 'tms',
            },
            'tileSize': source.tileSize,
            if (source.attribution != null) 'attribution': source.attribution,
    };
  }

  Map<String, dynamic> _rasterStyle(MapSource source, Map<String, dynamic> rasterSource) => {
        'version': 8,
        'glyphs': LayerManager.glyphsUrl,
        'sources': {source.id: rasterSource},
        'layers': [
          {
            'id': 'background',
            'type': 'background',
            'paint': {'background-color': '#e5e3df'},
          },
          {'id': LayerManager.layerIdOf(source.id), 'type': 'raster', 'source': source.id},
        ],
      };
}
