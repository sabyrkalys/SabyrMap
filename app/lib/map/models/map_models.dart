import 'package:collection/collection.dart';

import 'layer_look.dart';

/// How a source's tiles may be kept on the device.
enum StorageMode {
  /// Online only, never downloaded for offline use (Google, Яндекс).
  onlineOnly,

  /// Normal tile cache, plus optional offline regions (OpenFreeMap).
  onlineCache,

  /// Only a local file (user .mbtiles).
  offlineRegion,
}

enum TileFormat { vector, raster }

enum MapLayerType { base, overlay }

class MapImage {
  const MapImage({required this.path, required this.corners});

  final String path;
  /// Longitude and latitude pairs, clockwise from the top-left corner.
  final List<List<double>> corners;

  Map<String, dynamic> get styleSource => {'type': 'image', 'url': Uri.file(path).toString(), 'coordinates': corners};

  Map<String, dynamic> toJson() => {'path': path, 'corners': corners};

  factory MapImage.fromJson(Map<String, dynamic> json) => MapImage(
    path: json['path'] as String,
    corners: [for (final corner in json['corners'] as List) [for (final n in corner as List) (n as num).toDouble()]],
  );

  @override
  bool operator ==(Object other) =>
      other is MapImage && other.path == path && const DeepCollectionEquality().equals(other.corners, corners);

  @override
  int get hashCode => Object.hash(path, const DeepCollectionEquality().hash(corners));
}

T _enumByName<T extends Enum>(List<T> values, Object? name, String field) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  throw FormatException('Unknown $field "$name"');
}

const _mapEquality = MapEquality<String, String>();
const _listEquality = ListEquality<Object?>();

/// One map a user can show: a vector style or a raster tile template.
class MapSource {
  const MapSource({
    required this.id,
    required this.name,
    this.styleUrl,
    this.tileUrlTemplate,
    this.image,
    this.tileSize = 256,
    this.tms = false,
    required this.format,
    required this.storageMode,
    this.attribution,
    this.minZoom = 0,
    this.maxZoom = 22,
    this.canBeOverlay = false,
    this.thumbnailAsset,
    this.defaultOpacity = 1.0,
    this.extraParams,
    this.downloadable = false,
    this.version,
  });

  /// Unique; also the MapLibre source id.
  final String id;
  final String name;

  /// Vector sources: the style JSON URL.
  final String? styleUrl;

  /// Raster sources: a `{z}/{x}/{y}` template. Google builds its URL at run
  /// time from a session, so its template is null.
  final String? tileUrlTemplate;
  final MapImage? image;
  final int tileSize;
  final bool tms;
  final TileFormat format;
  final StorageMode storageMode;

  /// Must be shown whenever the source is on screen (e.g. «© Google»).
  final String? attribution;
  final int minZoom;
  final int maxZoom;
  final bool canBeOverlay;
  final String? thumbnailAsset;

  /// Opacity when added as an overlay.
  final double defaultOpacity;

  /// Provider-specific settings (Google mapType/layerTypes, Яндекс layer).
  final Map<String, String>? extraParams;

  /// Our server can cut this map into an offline region (POST /regions).
  final bool downloadable;

  /// The server's map data version (e.g. "v1"); a new one means new tiles.
  final String? version;

  /// A transparent layer meant to sit on another map (e.g. «Яндекс дороги
  /// (слой)»), never shown on its own.
  bool get isOverlayOnly => extraParams?['overlayOnly'] == 'true';

  factory MapSource.fromJson(Map<String, dynamic> json) => MapSource(
        id: json['id'] as String,
        name: json['name'] as String,
        styleUrl: json['styleUrl'] as String?,
        tileUrlTemplate: json['tileUrlTemplate'] as String?,
        image: json['image'] == null ? null : MapImage.fromJson(json['image'] as Map<String, dynamic>),
        tileSize: (json['tileSize'] as num?)?.toInt() ?? 256,
        tms: json['tms'] == true,
        format: _enumByName(TileFormat.values, json['format'], 'format'),
        storageMode: _enumByName(StorageMode.values, json['storageMode'], 'storageMode'),
        attribution: json['attribution'] as String?,
        minZoom: (json['minZoom'] as num?)?.toInt() ?? 0,
        maxZoom: (json['maxZoom'] as num?)?.toInt() ?? 22,
        canBeOverlay: json['canBeOverlay'] as bool? ?? false,
        thumbnailAsset: json['thumbnailAsset'] as String?,
        defaultOpacity: (json['defaultOpacity'] as num?)?.toDouble() ?? 1.0,
        extraParams: (json['extraParams'] as Map<String, dynamic>?)?.map((k, v) => MapEntry(k, v as String)),
        downloadable: json['downloadable'] as bool? ?? false,
        version: json['version'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (styleUrl != null) 'styleUrl': styleUrl,
        if (tileUrlTemplate != null) 'tileUrlTemplate': tileUrlTemplate,
        if (image != null) 'image': image!.toJson(),
        if (tileSize != 256) 'tileSize': tileSize,
        if (tms) 'tms': tms,
        'format': format.name,
        'storageMode': storageMode.name,
        if (attribution != null) 'attribution': attribution,
        'minZoom': minZoom,
        'maxZoom': maxZoom,
        'canBeOverlay': canBeOverlay,
        if (thumbnailAsset != null) 'thumbnailAsset': thumbnailAsset,
        'defaultOpacity': defaultOpacity,
        if (extraParams != null) 'extraParams': extraParams,
        if (downloadable) 'downloadable': downloadable,
        if (version != null) 'version': version,
      };

  @override
  bool operator ==(Object other) =>
      other is MapSource &&
      other.id == id &&
      other.name == name &&
      other.styleUrl == styleUrl &&
      other.tileUrlTemplate == tileUrlTemplate &&
      other.image == image &&
      other.tileSize == tileSize &&
      other.tms == tms &&
      other.format == format &&
      other.storageMode == storageMode &&
      other.attribution == attribution &&
      other.minZoom == minZoom &&
      other.maxZoom == maxZoom &&
      other.canBeOverlay == canBeOverlay &&
      other.thumbnailAsset == thumbnailAsset &&
      other.defaultOpacity == defaultOpacity &&
      _mapEquality.equals(other.extraParams, extraParams) &&
      other.downloadable == downloadable &&
      other.version == version;

  @override
  int get hashCode => Object.hash(id, name, styleUrl, tileUrlTemplate, format, storageMode, minZoom, maxZoom);
}

/// A group of sources from one supplier, shown as one section in the UI.
class MapProvider {
  const MapProvider({
    required this.id,
    required this.name,
    this.attribution,
    this.isolated = false,
    required this.sources,
  });

  final String id;
  final String name;
  final String? attribution;

  /// The provider's maps may not be shown together with other providers'
  /// maps (Google Maps Platform terms): only as the base, with the app's own
  /// data on top.
  final bool isolated;
  final List<MapSource> sources;

  factory MapProvider.fromJson(Map<String, dynamic> json) => MapProvider(
        id: json['id'] as String,
        name: json['name'] as String,
        attribution: json['attribution'] as String?,
        isolated: json['isolated'] as bool? ?? false,
        sources: [
          for (final s in (json['sources'] as List<dynamic>? ?? const [])) MapSource.fromJson(s as Map<String, dynamic>),
        ],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (attribution != null) 'attribution': attribution,
        'isolated': isolated,
        'sources': [for (final s in sources) s.toJson()],
      };
}

/// One layer in the current stack.
class ActiveLayer {
  const ActiveLayer({
    required this.sourceId,
    required this.type,
    required this.opacity,
    required this.visible,
    required this.zIndex,
  });

  final String sourceId;
  final MapLayerType type;

  /// 0.0–1.0.
  final double opacity;
  final bool visible;

  /// Overlay order: higher is drawn on top.
  final int zIndex;

  ActiveLayer copyWith({double? opacity, bool? visible, int? zIndex}) => ActiveLayer(
        sourceId: sourceId,
        type: type,
        opacity: opacity ?? this.opacity,
        visible: visible ?? this.visible,
        zIndex: zIndex ?? this.zIndex,
      );

  factory ActiveLayer.fromJson(Map<String, dynamic> json) => ActiveLayer(
        sourceId: json['sourceId'] as String,
        type: _enumByName(MapLayerType.values, json['type'], 'layer type'),
        opacity: (json['opacity'] as num).toDouble(),
        visible: json['visible'] as bool,
        zIndex: (json['zIndex'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'sourceId': sourceId,
        'type': type.name,
        'opacity': opacity,
        'visible': visible,
        'zIndex': zIndex,
      };

  @override
  bool operator ==(Object other) =>
      other is ActiveLayer &&
      other.sourceId == sourceId &&
      other.type == type &&
      other.opacity == opacity &&
      other.visible == visible &&
      other.zIndex == zIndex;

  @override
  int get hashCode => Object.hash(sourceId, type, opacity, visible, zIndex);
}

/// A named base + overlays combination, switched with one tap.
class MapPreset {
  const MapPreset({
    required this.id,
    required this.name,
    required this.baseSourceId,
    required this.overlays,
    this.looks = const {},
    this.overlaysUnderMap = 0,
    this.mapOpacity = 1.0,
    this.mapVisible = true,
    this.worldOpacity = 1.0,
    this.orthophotosOn = false,
    this.orthophotoOpacity = 1.0,
    this.orthophotosUnder,
  });

  final String id;
  final String name;
  final String baseSourceId;
  final List<ActiveLayer> overlays;

  /// Overlays' colour, erasing and blending, by source id; only changed ones.
  final Map<String, LayerLook> looks;

  /// The rest of the screen as it was saved (see [MapState]).
  final int overlaysUnderMap;
  final double mapOpacity;
  final bool mapVisible;
  final double worldOpacity;
  final bool orthophotosOn;
  final double orthophotoOpacity;

  /// See [MapState.orthophotosUnder].
  final int? orthophotosUnder;

  MapPreset copyWith({String? name}) => MapPreset(
        id: id,
        name: name ?? this.name,
        baseSourceId: baseSourceId,
        overlays: overlays,
        looks: looks,
        overlaysUnderMap: overlaysUnderMap,
        mapOpacity: mapOpacity,
        mapVisible: mapVisible,
        worldOpacity: worldOpacity,
        orthophotosOn: orthophotosOn,
        orthophotoOpacity: orthophotoOpacity,
        orthophotosUnder: orthophotosUnder,
      );

  factory MapPreset.fromJson(Map<String, dynamic> json) => MapPreset(
        id: json['id'] as String,
        name: json['name'] as String,
        baseSourceId: json['baseSourceId'] as String,
        overlays: [
          for (final o in (json['overlays'] as List<dynamic>? ?? const [])) ActiveLayer.fromJson(o as Map<String, dynamic>),
        ],
        looks: {
          for (final e in (json['looks'] as Map<String, dynamic>? ?? const {}).entries)
            e.key: LayerLook.fromJson(e.value as Map<String, dynamic>),
        },
        overlaysUnderMap: (json['overlaysUnderMap'] as num?)?.toInt() ?? 0,
        mapOpacity: (json['mapOpacity'] as num?)?.toDouble() ?? 1.0,
        mapVisible: json['mapVisible'] as bool? ?? true,
        worldOpacity: (json['worldOpacity'] as num?)?.toDouble() ?? 1.0,
        orthophotosOn: json['orthophotosOn'] as bool? ?? false,
        orthophotoOpacity: (json['orthophotoOpacity'] as num?)?.toDouble() ?? 1.0,
        orthophotosUnder: (json['orthophotosUnder'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'baseSourceId': baseSourceId,
        'overlays': [for (final o in overlays) o.toJson()],
        if (looks.isNotEmpty) 'looks': {for (final e in looks.entries) e.key: e.value.toJson()},
        if (overlaysUnderMap != 0) 'overlaysUnderMap': overlaysUnderMap,
        if (mapOpacity != 1.0) 'mapOpacity': mapOpacity,
        if (!mapVisible) 'mapVisible': false,
        if (worldOpacity != 1.0) 'worldOpacity': worldOpacity,
        if (orthophotosOn) 'orthophotosOn': true,
        if (orthophotoOpacity != 1.0) 'orthophotoOpacity': orthophotoOpacity,
        if (orthophotosUnder != null) 'orthophotosUnder': orthophotosUnder,
      };

  @override
  bool operator ==(Object other) =>
      other is MapPreset &&
      other.id == id &&
      other.name == name &&
      other.baseSourceId == baseSourceId &&
      _listEquality.equals(other.overlays, overlays) &&
      const MapEquality<String, LayerLook>().equals(other.looks, looks) &&
      other.overlaysUnderMap == overlaysUnderMap &&
      other.mapOpacity == mapOpacity &&
      other.mapVisible == mapVisible &&
      other.worldOpacity == worldOpacity &&
      other.orthophotosOn == orthophotosOn &&
      other.orthophotoOpacity == orthophotoOpacity &&
      other.orthophotosUnder == orthophotosUnder;

  @override
  int get hashCode => Object.hash(id, name, baseSourceId, Object.hashAll(overlays));
}

/// What the map shows now, plus the user's favourites and presets.
class MapState {
  const MapState({
    required this.baseSourceId,
    required this.overlays,
    required this.favoriteIds,
    required this.presets,
    this.orthophotosOn = false,
    this.orthophotoOpacity = 1.0,
    this.worldOpacity = 1.0,
    this.mapVisible = true,
    this.mapOpacity = 1.0,
    this.overlaysUnderMap = 0,
    this.orthophotosUnder,
  });

  const MapState.initial()
      : baseSourceId = null,
        overlays = const [],
        favoriteIds = const [],
        presets = const [],
        orthophotosOn = false,
        orthophotoOpacity = 1.0,
        worldOpacity = 1.0,
        mapVisible = true,
        mapOpacity = 1.0,
        overlaysUnderMap = 0,
        orthophotosUnder = null;

  final String? baseSourceId;
  final List<ActiveLayer> overlays;
  final List<String> favoriteIds;
  final List<MapPreset> presets;

  /// All orthophotos (mediafile/orthophoto) are shown over the map.
  final bool orthophotosOn;

  /// Opacity shared by all orthophotos.
  final double orthophotoOpacity;

  /// Opacity of the built-in world map under every map.
  final double worldOpacity;

  /// The chosen map is shown (hidden — only the world map, layers and
  /// orthophotos are seen).
  final bool mapVisible;

  /// Opacity of the chosen map; back to 1 when another map is chosen.
  final double mapOpacity;

  /// How many overlays (the lowest ones) lie under the chosen map.
  final int overlaysUnderMap;

  /// How many overlays (the lowest ones) lie under the orthophotos; null —
  /// never dragged, their old, fixed spot: above every overlay.
  final int? orthophotosUnder;

  MapState copyWith({
    String? baseSourceId,
    List<ActiveLayer>? overlays,
    List<String>? favoriteIds,
    List<MapPreset>? presets,
    bool? orthophotosOn,
    double? orthophotoOpacity,
    double? worldOpacity,
    bool? mapVisible,
    double? mapOpacity,
    int? overlaysUnderMap,
    int? orthophotosUnder,
    bool orthophotosUnderGiven = false,
  }) =>
      MapState(
        baseSourceId: baseSourceId ?? this.baseSourceId,
        overlays: overlays ?? this.overlays,
        favoriteIds: favoriteIds ?? this.favoriteIds,
        presets: presets ?? this.presets,
        orthophotosOn: orthophotosOn ?? this.orthophotosOn,
        orthophotoOpacity: orthophotoOpacity ?? this.orthophotoOpacity,
        worldOpacity: worldOpacity ?? this.worldOpacity,
        mapVisible: mapVisible ?? this.mapVisible,
        mapOpacity: mapOpacity ?? this.mapOpacity,
        overlaysUnderMap: overlaysUnderMap ?? this.overlaysUnderMap,
        orthophotosUnder: orthophotosUnderGiven ? orthophotosUnder : this.orthophotosUnder,
      );

  factory MapState.fromJson(Map<String, dynamic> json) => MapState(
        baseSourceId: json['baseSourceId'] as String?,
        overlays: [
          for (final o in (json['overlays'] as List<dynamic>? ?? const [])) ActiveLayer.fromJson(o as Map<String, dynamic>),
        ],
        favoriteIds: [for (final id in (json['favoriteIds'] as List<dynamic>? ?? const [])) id as String],
        presets: [
          for (final p in (json['presets'] as List<dynamic>? ?? const [])) MapPreset.fromJson(p as Map<String, dynamic>),
        ],
        orthophotosOn: json['orthophotosOn'] as bool? ?? false,
        orthophotoOpacity: (json['orthophotoOpacity'] as num?)?.toDouble() ?? 1.0,
        worldOpacity: (json['worldOpacity'] as num?)?.toDouble() ?? 1.0,
        mapVisible: json['mapVisible'] as bool? ?? true,
        mapOpacity: (json['mapOpacity'] as num?)?.toDouble() ?? 1.0,
        overlaysUnderMap: (json['overlaysUnderMap'] as num?)?.toInt() ?? 0,
        orthophotosUnder: (json['orthophotosUnder'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        if (baseSourceId != null) 'baseSourceId': baseSourceId,
        'overlays': [for (final o in overlays) o.toJson()],
        'favoriteIds': favoriteIds,
        'presets': [for (final p in presets) p.toJson()],
        if (orthophotosOn) 'orthophotosOn': true,
        if (orthophotoOpacity != 1.0) 'orthophotoOpacity': orthophotoOpacity,
        if (worldOpacity != 1.0) 'worldOpacity': worldOpacity,
        if (!mapVisible) 'mapVisible': false,
        if (mapOpacity != 1.0) 'mapOpacity': mapOpacity,
        if (overlaysUnderMap != 0) 'overlaysUnderMap': overlaysUnderMap,
        if (orthophotosUnder != null) 'orthophotosUnder': orthophotosUnder,
      };

  @override
  bool operator ==(Object other) =>
      other is MapState &&
      other.baseSourceId == baseSourceId &&
      _listEquality.equals(other.overlays, overlays) &&
      _listEquality.equals(other.favoriteIds, favoriteIds) &&
      _listEquality.equals(other.presets, presets) &&
      other.orthophotosOn == orthophotosOn &&
      other.orthophotoOpacity == orthophotoOpacity &&
      other.worldOpacity == worldOpacity &&
      other.mapVisible == mapVisible &&
      other.mapOpacity == mapOpacity &&
      other.overlaysUnderMap == overlaysUnderMap &&
      other.orthophotosUnder == orthophotosUnder;

  @override
  int get hashCode =>
      Object.hash(
        baseSourceId,
        Object.hashAll(overlays),
        Object.hashAll(favoriteIds),
        Object.hashAll(presets),
        orthophotosOn,
        orthophotoOpacity,
        worldOpacity,
        mapVisible,
        mapOpacity,
        overlaysUnderMap,
        orthophotosUnder,
      );
}
