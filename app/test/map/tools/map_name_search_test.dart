import 'package:app/map/models/map_models.dart';
import 'package:app/map/services/tile_cache_stats.dart';
import 'package:app/map/tools/map_name_search.dart';
import 'package:flutter_test/flutter_test.dart';

class _Cache implements TileCacheReader {
  @override
  Future<Map<String, int>> bytesByTemplate() async => const {};

  @override
  Future<void> deleteTemplates(Set<String> templates) async {}

  @override
  Future<String?> resource(String url) async =>
      url == 'https://example.test/vector.json' ? '{"tiles":["https://example.test/osm/{z}/{x}/{y}"]}' : null;
}

MapSource source(String id, TileFormat format, [String? style]) =>
    MapSource(id: id, name: id, format: format, storageMode: StorageMode.offlineRegion, styleUrl: style);

void main() {
  test('search sources follow visible active maps and skip raster maps', () {
    final maps = [
      source('base', TileFormat.vector),
      source('roads', TileFormat.vector),
      source('hidden', TileFormat.vector),
      source('lp', TileFormat.raster),
      source('inactive', TileFormat.vector),
    ];
    final state = const MapState.initial().copyWith(
      baseSourceId: 'base',
      overlays: const [
        ActiveLayer(type: MapLayerType.overlay, sourceId: 'roads', opacity: 1, visible: true, zIndex: 1),
        ActiveLayer(type: MapLayerType.overlay, sourceId: 'hidden', opacity: 1, visible: false, zIndex: 2),
        ActiveLayer(type: MapLayerType.overlay, sourceId: 'lp', opacity: 1, visible: true, zIndex: 3),
      ],
    );
    expect(activeVectorMaps(state, maps).map((map) => map.id), ['base', 'roads']);
    expect(activeVectorMaps(state.copyWith(mapVisible: false), maps).map((map) => map.id), ['roads']);
  });

  test('includes local vector MBTiles and cached TileJSON but excludes raster sources', () async {
    final map = source('region', TileFormat.vector, '''
      {"sources":{
        "region":{"type":"vector","url":"mbtiles:///maps/Область/osm.mbtiles"},
        "overlay":{"type":"vector","url":"https://example.test/vector.json"},
        "satellite":{"type":"raster","url":"mbtiles:///maps/satellite.mbtiles"}
      }}
    ''');
    expect(await mapNameSources(map, cache: _Cache(), readStyle: (_) async => null), {
      'label': 'region',
      'files': ['/maps/Область/osm.mbtiles'],
      'templates': ['https://example.test/osm/{z}/{x}/{y}'],
    });
  });
}
