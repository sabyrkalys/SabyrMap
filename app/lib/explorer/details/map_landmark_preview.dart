import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import '../../landmarks/map_data/landmark_features.dart';
import '../../landmarks/models/landmark_file.dart';
import '../../map/catalog/catalog_repository.dart';
import '../../map/services/google_tiles_service.dart';
import '../../map/services/layer_manager.dart';
import '../../map/services/map_previews.dart';
import '../../map/services/yandex_tiles_service.dart';
import 'landmark_geometry.dart';

typedef MapLandmarkPreview = ({Uint8List image, String? attribution});

/// Uses the existing offline-capable snapshot renderer. Preview tiles load
/// separately from the selection popup and the details sheet.
Future<MapLandmarkPreview?> renderLandmarkPreview(
  ProviderContainer container,
  LandmarkObject object,
  int color, {
  double pointZoom = 12,
  bool drawPoint = true,
}) async {
  final bounds = LandmarkGeometry.boundsOf(object);
  if (!Platform.isAndroid || bounds == null) return null;
  final (south, west, north, east) = bounds;
  const width = 512;
  const height = 128;
  double y(double latitude) {
    final lat = latitude.clamp(-85.051129, 85.051129) * math.pi / 180;
    return .5 - math.log(math.tan(math.pi / 4 + lat / 2)) / (2 * math.pi);
  }

  final middleY = (y(south) + y(north)) / 2;
  final latitude = (2 * math.atan(math.exp((.5 - middleY) * 2 * math.pi)) - math.pi / 2) * 180 / math.pi;
  final center = LatLng(latitude, (west + east) / 2);
  final span = math.max((east - west) / 360 / (width - 48), (y(south) - y(north)) / (height - 36));
  final zoom = span == 0 ? pointZoom : -math.log(512 * span) / math.ln2;
  try {
    final catalog = LayerCatalog(await container.read(catalogProvider.future));
    final source = catalog.source('osm-standard');
    if (source == null) return null;
    final resolver = MapStyleResolver(
      catalog: catalog,
      google: container.read(googleTilesServiceProvider),
      yandex: container.read(yandexTilesServiceProvider),
    );
    final style = jsonDecode(await resolver.styleOf(source)) as Map<String, dynamic>;
    final rgb = '#${(color & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    const sourceId = 'selected-landmark';
    final features = LandmarkFeatures.of('', object)
        .where((feature) {
          final role = (feature['properties'] as Map)['role'];
          return role == 'line' || role == 'fill' || (drawPoint && (role == 'point' || role == 'label'));
        })
        .toList(growable: false);
    (style['sources'] as Map<String, dynamic>)[sourceId] = {
      'type': 'geojson',
      'data': LandmarkFeatures.collection(features),
    };
    (style['layers'] as List<dynamic>).addAll([
      {
        'id': 'selected-landmark-fill',
        'source': sourceId,
        'type': 'fill',
        'filter': [
          '==',
          ['geometry-type'],
          'Polygon',
        ],
        'paint': {'fill-color': rgb, 'fill-opacity': .18, 'fill-outline-color': rgb},
      },
      {
        'id': 'selected-landmark-line',
        'source': sourceId,
        'type': 'line',
        'filter': [
          '==',
          ['geometry-type'],
          'LineString',
        ],
        'paint': {'line-color': rgb, 'line-width': 2.5},
      },
      {
        'id': 'selected-landmark-point',
        'source': sourceId,
        'type': 'circle',
        'filter': [
          '==',
          ['geometry-type'],
          'Point',
        ],
        'paint': {
          'circle-color': rgb,
          'circle-radius': 4.5,
          'circle-stroke-color': '#FFFFFF',
          'circle-stroke-width': 1.5,
        },
      },
    ]);
    final image = await const PlatformMapPreviewRenderer().render(
      style: jsonEncode(style),
      center: center,
      zoom: zoom.clamp(0.0, source.maxZoom.toDouble()).toDouble(),
      width: width,
      height: height,
    );
    return image == null || image.isEmpty ? null : (image: image, attribution: source.attribution);
  } on Exception {
    return null;
  }
}
