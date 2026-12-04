import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import '../catalog/catalog_repository.dart';
import '../map_crosshair.dart';
import '../models/map_models.dart';
import '../services/style_cache.dart';
import '../services/tile_cache_stats.dart';
import '../state/map_layers_controller.dart';

class MapNameMatch {
  const MapNameMatch({
    required this.label,
    required this.point,
    required this.street,
    required this.source,
    this.nearbyPlace,
    this.settlement = false,
    this.exact = false,
  });

  final String label;
  final LatLng point;
  final bool street;
  final bool settlement;
  final bool exact;
  final String source;
  final String? nearbyPlace;
}

class MapNameSearchResult {
  const MapNameSearchResult({required this.searched, this.matches = const []});

  final bool searched;
  final List<MapNameMatch> matches;
}

typedef FindMapNames = Future<MapNameSearchResult> Function(String query);

final findMapNamesProvider = Provider<FindMapNames>((ref) {
  final cache = ref.watch(tileCacheReaderProvider);
  final styles = ref.watch(styleCacheProvider);
  return (query) async {
    final state = ref.read(mapLayersProvider);
    final origin = ref.read(mapCrosshairProvider) ?? const LatLng(0, 0);
    final catalog = await ref.read(catalogProvider.future);
    final sources = activeVectorMaps(state, [for (final provider in catalog) ...provider.sources]);
    final targets = await Future.wait(
      sources.map((source) => mapNameSources(source, cache: cache, readStyle: styles.cached)),
    );
    final raw = await const MethodChannel('sabyrmap/map_name_search').invokeMapMethod<String, Object?>('find', {
      'query': query,
      'lat': origin.latitude,
      'lon': origin.longitude,
      'sources': targets.where((entry) => entry != null).toList(growable: false),
    });
    final items = raw?['items'] as List<Object?>? ?? const [];
    return MapNameSearchResult(
      searched: raw?['searched'] == true,
      matches: [
        for (final item in items.whereType<Map<Object?, Object?>>())
          MapNameMatch(
            label: item['label'] as String,
            point: LatLng((item['lat'] as num).toDouble(), (item['lon'] as num).toDouble()),
            street: item['street'] == true,
            settlement: item['settlement'] == true,
            exact: item['exact'] == true,
            source: item['source'] as String,
            nearbyPlace: item['place'] as String?,
          ),
      ],
    );
  };
});

List<MapSource> activeVectorMaps(MapState state, Iterable<MapSource> all) {
  final active = {
    for (final layer in state.overlays)
      if (layer.visible && layer.opacity > 0) layer.sourceId,
    if (state.mapVisible && state.mapOpacity > 0) state.baseSourceId ?? CatalogRepository.defaultBaseSourceId,
  };
  return [
    for (final source in all)
      if (source.format == TileFormat.vector && active.contains(source.id)) source,
  ];
}

Future<Map<String, Object>?> mapNameSources(
  MapSource source, {
  required TileCacheReader cache,
  required Future<String?> Function(Uri) readStyle,
}) async {
  final styleUrl = source.styleUrl;
  if (styleUrl == null) return null;
  final inline = styleUrl.trimLeft().startsWith('{');
  final style = inline
      ? _decode(styleUrl)
      : _decode(await cache.resource(styleUrl) ?? await readStyle(Uri.parse(styleUrl)));
  final sources = style?['sources'];
  if (sources is! Map) return null;
  final paths = <String>{};
  final templates = <String>{};
  for (final spec in sources.values.whereType<Map>()) {
    if (spec['type'] != 'vector') continue;
    final url = spec['url'];
    if (url is String && url.startsWith('mbtiles:///')) {
      paths.add(url.substring('mbtiles://'.length));
      continue;
    }
    final tiles = spec['tiles'] ?? (url is String ? (_decode(await cache.resource(url))?['tiles']) : null);
    if (tiles is List) templates.addAll(tiles.whereType<String>());
  }
  if (paths.isEmpty && templates.isEmpty) return null;
  return {'label': source.name, 'files': paths.toList(), 'templates': templates.toList()};
}

Map<String, dynamic>? _decode(String? json) {
  if (json == null) return null;
  try {
    final value = jsonDecode(json);
    return value is Map<String, dynamic> ? value : null;
  } on FormatException {
    return null;
  }
}
