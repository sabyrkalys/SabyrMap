import 'package:app/map/tools/crs_definition.dart';
import 'package:app/map/coordinate_grid.dart';
import 'package:app/settings/settings_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:proj4dart/proj4dart.dart' as proj;
import 'package:app/map/coordinate_format.dart';

void main() {
  final bounds = LatLngBounds(southwest: const LatLng(47.9, 37.7), northeast: const LatLng(48.1, 37.9));
  const center = LatLng(48, 37.8);

  test('catalog grids use their own projection and never fall back to geographic degrees', () {
    final crs = CrsDefinition(
      id: 'EPSG:32637',
      name: 'UTM 37N',
      definition: '+proj=utm +zone=37 +datum=WGS84 +units=m',
    );
    final features = coordinateGrid(bounds, center, crs.id, crs: crs)['features'] as List;
    final lines = features.where((f) => f['geometry']['type'] == 'LineString').toList();
    expect(lines, isNotEmpty);
    expect(lines.every((f) => RegExp(r'^[XY] = ').hasMatch(f['properties']['label'] as String)), isTrue);
    for (final line in lines) {
      final label = line['properties']['label'] as String;
      final target = double.parse(label.substring(4));
      for (final coordinate in line['geometry']['coordinates'] as List) {
        final point = crs.project(coordinate[1] as double, coordinate[0] as double)!;
        expect(label.startsWith('X') ? point.first : point.second, closeTo(target, 1));
      }
    }
    expect(coordinateGrid(bounds, center, crs.id)['features'], isEmpty);
    expect(coordinateGrid(bounds, center, 'another', crs: crs)['features'], isEmpty);
  });

  test('density adds auxiliary lines without replacing major lines', () {
    for (final format in ['wgs84', 'utm', 'sk42', 'pseudo_mercator']) {
      final grids = GridDensity.values.map((density) {
        final features = coordinateGrid(bounds, center, format, density: density)['features'] as List;
        return features.where((f) => f['geometry']['type'] == 'LineString').toList();
      }).toList();
      expect(grids[0].length, lessThan(grids[1].length), reason: format);
      expect(grids[1].length, lessThan(grids[2].length), reason: format);
      Iterable<Object?> majorLabels(List<dynamic> lines) =>
          lines.where((f) => f['properties']['major'] == true).map((f) => f['properties']['label']);
      expect(majorLabels(grids[0]), majorLabels(grids[1]), reason: format);
      expect(majorLabels(grids[2]), majorLabels(grids[1]), reason: format);
    }
  });

  test('hiding auxiliary labels preserves grid lines, major labels and cell identifiers', () {
    final wide = LatLngBounds(southwest: const LatLng(47.1, 36.1), northeast: const LatLng(49.1, 41.9));
    for (final format in ['wgs84', 'utm', 'mgrs', 'sk42', 'world_mercator', 'geohash']) {
      final visible = coordinateGrid(wide, center, format)['features'] as List;
      final hidden = coordinateGrid(wide, center, format, showAuxiliaryLabels: false)['features'] as List;
      bool isAxisPoint(dynamic f) => f['geometry']['type'] == 'Point' && f['properties']['axisLabel'] == true;
      expect(hidden.where((f) => !isAxisPoint(f)), visible.where((f) => !isAxisPoint(f)), reason: format);
      final majorLabels = visible
          .where((f) => f['geometry']['type'] == 'LineString' && f['properties']['major'] == true)
          .map((f) => f['properties']['label'])
          .toSet();
      final visibleAxis = visible.where(isAxisPoint);
      final hiddenAxis = hidden.where(isAxisPoint);
      expect(hiddenAxis, visibleAxis.where((f) => majorLabels.contains(f['properties']['label'])), reason: format);
      if (format != 'geohash') {
        expect(hiddenAxis, isNotEmpty, reason: format);
        expect(hiddenAxis.length, lessThan(visibleAxis.length), reason: format);
      }
    }
  });

  test('draws geographic and projected grids in their own coordinates', () {
    final geographical = coordinateGrid(bounds, center, 'wgs84');
    final utm = coordinateGrid(bounds, center, 'utm');
    final mgrs = coordinateGrid(bounds, center, 'mgrs');
    final sk42 = coordinateGrid(bounds, center, 'sk42');
    final geoFeatures = geographical['features'] as List;
    expect(geoFeatures, isNotEmpty);
    expect((utm['features'] as List), isNotEmpty);
    expect((mgrs['features'] as List), isNotEmpty);
    expect((sk42['features'] as List), isNotEmpty);
    expect(utm, isNot(geographical));
    expect(sk42, isNot(utm));
    for (final feature in (sk42['features'] as List).where((f) => f['geometry']['type'] == 'LineString')) {
      final points = (feature['geometry'] as Map)['coordinates'] as List;
      for (final point in points) {
        expect((point as List)[0], inInclusiveRange(36.0, 40.0));
        expect(point[1], inInclusiveRange(46.0, 50.0));
      }
    }
  });

  test('MGRS labels 100 km squares on a wide map', () {
    final wide = LatLngBounds(southwest: const LatLng(47, 36), northeast: const LatLng(49, 42));
    final data = coordinateGrid(wide, center, 'mgrs');
    final features = data['features'] as List;
    expect(features.where((feature) => feature['geometry']['type'] == 'Point'), isNotEmpty);
  });

  test('cell grids label real cells and change precision with zoom', () {
    for (final format in ['geohash', 'open_location_code', 'maidenhead']) {
      final wide = LatLngBounds(southwest: const LatLng(42, -6), northeast: const LatLng(43, -5));
      final narrow = LatLngBounds(southwest: const LatLng(42.599, -5.601), northeast: const LatLng(42.601, -5.599));
      List<dynamic> labels(LatLngBounds box) =>
          (coordinateGrid(box, const LatLng(42.6, -5.6), format)['features'] as List)
              .where((feature) => feature['geometry']['type'] == 'Point')
              .toList();
      final near = labels(narrow);
      final far = labels(wide);
      expect(near, isNotEmpty, reason: format);
      expect(far, isNotEmpty, reason: format);
      for (final feature in near) {
        final coordinates = feature['geometry']['coordinates'] as List;
        final lat = coordinates[1] as double;
        final lon = coordinates[0] as double;
        final label = feature['properties']['label'] as String;
        final full = formatMapCoordinates(lat, lon, format).replaceAll(' ', '').replaceAll('+', '');
        final prefix = label.replaceAll('+', '').replaceAll('0', '');
        if (format == 'open_location_code') {
          expect(full.startsWith(prefix), isTrue, reason: label);
        } else {
          expect(full.startsWith(label), isTrue, reason: label);
        }
      }
      expect(
        (near.first['properties']['label'] as String).length,
        greaterThanOrEqualTo((far.first['properties']['label'] as String).length),
        reason: format,
      );
    }
  });

  test('Mercator lines lie at their projected metre coordinates', () {
    for (final format in ['world_mercator', 'pseudo_mercator']) {
      final def = format == 'world_mercator'
          ? '+proj=merc +lon_0=0 +k=1 +x_0=0 +y_0=0 +datum=WGS84 +units=m +no_defs'
          : '+proj=merc +lon_0=0 +k=1 +x_0=0 +y_0=0 +a=6378137 +b=6378137 +units=m +no_defs';
      final projection = proj.Projection.parse(def);
      final wgs = proj.Projection.get('EPSG:4326')!;
      final data = coordinateGrid(bounds, center, format);
      final lines = (data['features'] as List).where((f) => f['geometry']['type'] == 'LineString');
      expect(lines, isNotEmpty, reason: format);
      for (final feature in lines) {
        final coordinates = feature['geometry']['coordinates'] as List;
        final a = coordinates.first as List;
        final b = coordinates.last as List;
        final first = wgs.transform(projection, proj.Point(x: a[0], y: a[1]));
        final last = wgs.transform(projection, proj.Point(x: b[0], y: b[1]));
        final label = feature['properties']['label'] as String;
        final number = double.parse(RegExp(r'-?\d+').firstMatch(label)!.group(0)!);
        final eastWest = label.startsWith('X') || label.endsWith(' E') || label.endsWith(' W');
        final value = eastWest ? first.x : first.y;
        expect(
          eastWest ? (last.x - first.x).abs() : (last.y - first.y).abs(),
          lessThan(.01),
          reason: '$format $label $a $b ${first.x},${first.y} ${last.x},${last.y}',
        );
        expect(value.abs(), closeTo(number.abs(), 1), reason: label);
      }
    }
  });

  test('grid lines retain geographic values and emphasis after panning', () {
    final moved = LatLngBounds(southwest: const LatLng(47.91, 37.71), northeast: const LatLng(48.11, 37.91));
    for (final format in ['wgs84', 'utm', 'sk42', 'world_mercator', 'pseudo_mercator']) {
      Map<String, bool> lines(LatLngBounds box) => {
        for (final feature in coordinateGrid(box, center, format)['features'] as List)
          if (feature['geometry']['type'] == 'LineString')
            feature['properties']['label'] as String: feature['properties']['major'] as bool,
      };
      final before = lines(bounds);
      final after = lines(moved);
      expect(before.values, contains(true), reason: format);
      expect(before.values, contains(false), reason: format);
      final common = before.keys.toSet().intersection(after.keys.toSet());
      expect(common, isNotEmpty, reason: format);
      for (final label in common) {
        expect(after[label], before[label], reason: '$format $label');
      }
    }
  });

  test('axis labels keep fixed geographic anchors while panning', () {
    final moved = LatLngBounds(southwest: const LatLng(47.91, 37.71), northeast: const LatLng(48.11, 37.91));
    for (final format in ['wgs84', 'pulkovo42_dd', 'utm', 'sk42', 'world_mercator', 'pseudo_mercator']) {
      Set<String> anchors(LatLngBounds box) => {
        for (final feature in coordinateGrid(box, center, format)['features'] as List)
          if (feature['geometry']['type'] == 'Point' && feature['properties']['axisLabel'] == true)
            '${feature['properties']['label']}:${(feature['geometry']['coordinates'][0] as double).toStringAsFixed(6)}:${(feature['geometry']['coordinates'][1] as double).toStringAsFixed(6)}',
      };
      final before = anchors(bounds), after = anchors(moved);
      expect(before, isNotEmpty, reason: format);
      expect(before.intersection(after), isNotEmpty, reason: format);
    }
  });

  test('cell labels remain anchored to their cells while the viewport moves', () {
    final moved = LatLngBounds(southwest: const LatLng(47.91, 37.71), northeast: const LatLng(48.11, 37.91));
    for (final format in ['geohash', 'open_location_code', 'maidenhead']) {
      Map<String, List> points(LatLngBounds box) => {
        for (final feature in coordinateGrid(box, center, format)['features'] as List)
          if (feature['geometry']['type'] == 'Point')
            feature['properties']['label'] as String: feature['geometry']['coordinates'] as List,
      };
      final before = points(bounds), after = points(moved);
      final common = before.keys.toSet().intersection(after.keys.toSet());
      expect(common, isNotEmpty, reason: format);
      for (final label in common) {
        expect(after[label], before[label], reason: '$format $label');
      }
    }
  });

  test('all new grids split lines across the antimeridian', () {
    final wrapped = LatLngBounds(southwest: const LatLng(10, 179.8), northeast: const LatLng(10.2, -179.8));
    for (final format in ['geohash', 'open_location_code', 'maidenhead', 'world_mercator', 'pseudo_mercator']) {
      final data = coordinateGrid(wrapped, const LatLng(10.1, 179.9), format);
      final lines = (data['features'] as List).where((feature) => feature['geometry']['type'] == 'LineString');
      expect(lines, isNotEmpty, reason: format);
      for (final feature in lines) {
        final points = feature['geometry']['coordinates'] as List;
        final a = points.first as List, b = points.last as List;
        expect(((a[0] as num) - (b[0] as num)).abs(), lessThan(180), reason: format);
      }
    }
  });
}
