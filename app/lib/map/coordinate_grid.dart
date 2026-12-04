import 'dart:math' as math;

import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:mgrs_dart/mgrs_dart.dart';
import 'package:proj4dart/proj4dart.dart' as proj;

import '../settings/settings_model.dart';
import 'sk42.dart';
import 'coordinate_format.dart';
import 'tools/crs_definition.dart';

/// Grid geometry is geographic GeoJSON, so MapLibre transforms it with the map.
Map<String, dynamic> coordinateGrid(
  LatLngBounds bounds,
  LatLng center,
  String format, {
  CrsDefinition? crs,
  GridDensity density = GridDensity.medium,
  bool showAuxiliaryLabels = true,
}) {
  if (format == 'pulkovo42_dd') format = 'pulkovo42_d'; // Legacy geographic grid ID.
  if (crs != null && (!crs.available || crs.id != format)) return _collection([]);
  if (crs == null && !supportedCoordinateFormats.contains(format)) return _collection([]);
  final latitudeLimit = crs == null ? 84.0 : 89.999999;
  final subdivisions = density.subdivisions;
  var south = bounds.southwest.latitude.clamp(-latitudeLimit, latitudeLimit);
  var north = bounds.northeast.latitude.clamp(-latitudeLimit, latitudeLimit);
  var west = bounds.southwest.longitude;
  var east = bounds.northeast.longitude;
  if (east < west) east += 360;
  final area = crs?.area;
  if (area != null && area.length == 4 && area[0] <= area[2]) {
    west = math.max(west, area[0]);
    east = math.min(east, area[2]);
    south = math.max(south, area[1]);
    north = math.min(north, area[3]);
  }
  if (north <= south || east <= west || east - west > 360) return _collection([]);
  if ({'geohash', 'open_location_code', 'maidenhead'}.contains(format)) {
    return _cellGrid(south, north, west, east, format, density.cellBudget);
  }
  if (format == 'world_mercator' || format == 'pseudo_mercator') {
    return _mercatorGrid(south, north, west, east, format == 'world_mercator', subdivisions, showAuxiliaryLabels);
  }
  if (east - west > 300) return _collection([]);
  final lines = <Map<String, dynamic>>[];
  void add(List<List<double>> points, String label, {required bool major}) {
    if (points.length < 2) return;
    lines.add({
      'type': 'Feature',
      'properties': <String, dynamic>{'label': label, 'major': major, 'axisLabel': true},
      'geometry': {'type': 'LineString', 'coordinates': points},
    });
  }

  if (crs != null || format == 'utm' || format == 'mgrs' || format == 'sk42') {
    if ((crs == null && (center.latitude < -80 || center.latitude > 84)) || east > 180 || west < -180) {
      return _collection([]);
    }
    final isSk = format == 'sk42';
    final zone = isSk ? toSk42(center.latitude, center.longitude).zone : _utmZone(center.latitude, center.longitude);
    final projection = proj.Projection.parse(
      '+proj=utm +zone=$zone ${center.latitude < 0 ? '+south' : ''} +datum=WGS84 +units=m +no_defs',
    );
    final wgs = proj.Projection.get('EPSG:4326')!;
    (double, double) forward(double lat, double lon) {
      if (crs != null) {
        final point = crs.project(lat, lon);
        return point == null ? (double.nan, double.nan) : (point.first, point.second);
      }
      if (isSk) {
        final value = toSk42(lat, lon);
        return (value.y - value.zone * 1000000, value.x);
      }
      final point = wgs.transform(projection, proj.Point(x: lon, y: lat));
      return (point.x, point.y);
    }

    (double, double) inverse(double x, double y) {
      if (crs != null) {
        final point = crs.unproject(x, y);
        return point == null ? (double.nan, double.nan) : (point.latitude, point.longitude);
      }
      if (isSk) {
        final (lat, lon) = fromSk42(y, x + zone * 1000000);
        return (lat, lon);
      }
      final point = projection.transform(wgs, proj.Point(x: x, y: y));
      return (point.y, point.x);
    }

    final centerLon = center.longitude;
    final zoneWest = isSk ? (zone - 1) * 6.0 : (zone - 1) * 6.0 - 180;
    final zoneEast = zoneWest + 6;
    final boundedWest = crs != null ? west : math.max(west, math.min(zoneWest, centerLon));
    final boundedEast = crs != null ? east : math.min(east, math.max(zoneEast, centerLon));
    if (boundedWest >= boundedEast) return _collection([]);
    final corners = [
      for (var y = 0; y <= 4; y++)
        for (var x = 0; x <= 4; x++)
          forward(south + (north - south) * y / 4, boundedWest + (boundedEast - boundedWest) * x / 4),
    ].where((p) => p.$1.isFinite && p.$2.isFinite).toList();
    if (corners.length < 2) return _collection([]);
    final xs = corners.map((p) => p.$1).toList();
    final ys = corners.map((p) => p.$2).toList();
    final minX = xs.reduce(math.min), maxX = xs.reduce(math.max);
    final minY = ys.reduce(math.min), maxY = ys.reduce(math.max);
    final labelStep = _step(math.max(maxX - minX, maxY - minY) / 6);
    final step = labelStep / subdivisions;
    final axisLabels = <Map<String, dynamic>>[];
    for (
      var lineIndex = (minX / step - 1e-9).ceil();
      lineIndex <= maxX / step + 1e-9 && lines.length < 160;
      lineIndex++
    ) {
      final major = lineIndex % subdivisions == 0;
      final x = major ? (lineIndex ~/ subdivisions) * labelStep : lineIndex * step;
      final points = <List<double>>[];
      for (var i = 0; i <= 32; i++) {
        final (lat, lon) = inverse(x, minY + (maxY - minY) * i / 32);
        if (lat.isFinite && lon.isFinite && lat.abs() <= (crs == null ? 85 : 90) && lon.abs() <= 180) {
          points.add([lon, lat]);
        }
      }
      final label = crs != null
          ? 'X = ${crs.formatValue(x)}'
          : isSk
          ? 'Y = ${(x + zone * 1000000).round()}'
          : '${x.round()} E';
      add(points, label, major: major);
      if (!showAuxiliaryLabels && !major) continue;
      for (var index = (minY / labelStep).ceil(); index * labelStep <= maxY; index++) {
        final (lat, lon) = inverse(x, index * labelStep);
        if (lat.isFinite && lon.isFinite && lat.abs() <= (crs == null ? 85 : 90) && lon.abs() <= 180) {
          axisLabels.add(_axisLabel(lon, lat, label, 90));
        }
      }
    }
    for (
      var lineIndex = (minY / step - 1e-9).ceil();
      lineIndex <= maxY / step + 1e-9 && lines.length < 320;
      lineIndex++
    ) {
      final major = lineIndex % subdivisions == 0;
      final y = major ? (lineIndex ~/ subdivisions) * labelStep : lineIndex * step;
      final points = <List<double>>[];
      for (var i = 0; i <= 32; i++) {
        final (lat, lon) = inverse(minX + (maxX - minX) * i / 32, y);
        if (lat.isFinite && lon.isFinite && lat.abs() <= (crs == null ? 85 : 90) && lon.abs() <= 180) {
          points.add([lon, lat]);
        }
      }
      final label = crs != null
          ? 'Y = ${crs.formatValue(y)}'
          : isSk
          ? 'X = ${y.round()}'
          : '${y.round()} N';
      add(points, label, major: major);
      if (!showAuxiliaryLabels && !major) continue;
      for (var index = (minX / labelStep).ceil(); index * labelStep <= maxX; index++) {
        final (lat, lon) = inverse(index * labelStep, y);
        if (lat.isFinite && lon.isFinite && lat.abs() <= (crs == null ? 85 : 90) && lon.abs() <= 180) {
          axisLabels.add(_axisLabel(lon, lat, label, 0));
        }
      }
    }
    if (format == 'mgrs') {
      var squareCount = 0;
      for (var x = (minX / 100000).floor() * 100000 + 50000; x <= maxX && squareCount < 120; x += 100000) {
        for (var y = (minY / 100000).floor() * 100000 + 50000; y <= maxY && squareCount < 120; y += 100000) {
          final (lat, lon) = inverse(x.toDouble(), y.toDouble());
          if (lat < -80 || lat > 84 || lon < boundedWest || lon > boundedEast) continue;
          final code = Mgrs.forward([lon, lat], 0);
          squareCount++;
          lines.add({
            'type': 'Feature',
            'properties': {'label': code},
            'geometry': {
              'type': 'Point',
              'coordinates': [lon, lat],
            },
          });
        }
      }
    }
    return _collection([...lines, ...axisLabels]);
  }

  final pulkovo = format.startsWith('pulkovo42_');
  if (!pulkovo && !{'wgs84', 'wgs84_dm', 'wgs84_dms'}.contains(format)) return _collection([]);
  final (southValue, westValue) = pulkovo ? toSk42Geographic(south, west) : (south, west);
  final (northValue, eastValue) = pulkovo ? toSk42Geographic(north, east) : (north, east);
  final labelStep = _step(math.max(northValue - southValue, eastValue - westValue) / 6);
  final step = labelStep / subdivisions;
  List<double> coordinate(double lat, double lon) {
    final (wgsLat, wgsLon) = pulkovo ? fromSk42Geographic(lat, lon) : (lat, lon);
    return [wgsLon, wgsLat];
  }

  final axisLabels = <Map<String, dynamic>>[];
  int labelPrecision(bool major) {
    final spacing = major ? labelStep / GridDensity.medium.subdivisions : step;
    return spacing < 0.01 || (spacing * 100 - (spacing * 100).round()).abs() > 1e-9 ? 4 : 2;
  }

  for (
    var lineIndex = (southValue / step - 1e-9).ceil();
    lineIndex <= northValue / step + 1e-9 && lines.length < 160;
    lineIndex++
  ) {
    final major = lineIndex % subdivisions == 0;
    final lat = major ? (lineIndex ~/ subdivisions) * labelStep : lineIndex * step;
    final points = <List<double>>[];
    for (var i = 0; i <= 32; i++) {
      final lon = westValue + (eastValue - westValue) * i / 32;
      if (lon >= -180 && lon <= 180) points.add(coordinate(lat, lon));
    }
    final label = '${lat.abs().toStringAsFixed(labelPrecision(major))}° ${lat < 0 ? 'S' : 'N'}';
    add(points, label, major: major);
    if (!showAuxiliaryLabels && !major) continue;
    for (var index = (westValue / labelStep).ceil(); index * labelStep <= eastValue; index++) {
      final lon = index * labelStep;
      if (lon < -180 || lon > 180) continue;
      final point = coordinate(lat, lon);
      axisLabels.add(_axisLabel(point[0], point[1], label, 0));
    }
  }
  for (
    var lineIndex = (westValue / step - 1e-9).ceil();
    lineIndex <= eastValue / step + 1e-9 && lines.length < 320;
    lineIndex++
  ) {
    final major = lineIndex % subdivisions == 0;
    final lon = major ? (lineIndex ~/ subdivisions) * labelStep : lineIndex * step;
    if (lon > 180 || lon < -180) continue;
    final label = '${lon.abs().toStringAsFixed(labelPrecision(major))}° ${lon < 0 ? 'W' : 'E'}';
    add([coordinate(southValue, lon), coordinate(northValue, lon)], label, major: major);
    if (!showAuxiliaryLabels && !major) continue;
    for (var index = (southValue / labelStep).ceil(); index * labelStep <= northValue; index++) {
      final point = coordinate(index * labelStep, lon);
      axisLabels.add(_axisLabel(point[0], point[1], label, 90));
    }
  }
  return _collection([...lines, ...axisLabels]);
}

Map<String, dynamic> _axisLabel(double longitude, double latitude, String label, int rotation) => {
  'type': 'Feature',
  'properties': {'label': label, 'axisLabel': true, 'rotation': rotation},
  'geometry': {
    'type': 'Point',
    'coordinates': [longitude, latitude],
  },
};

double _step(double desired) {
  if (!desired.isFinite || desired <= 0) return 1;
  final magnitude = math.pow(10, (math.log(desired) / math.ln10).floor()).toDouble();
  final value = desired / magnitude;
  return (value <= 1
          ? 1
          : value <= 2
          ? 2
          : value <= 5
          ? 5
          : 10) *
      magnitude;
}

int _utmZone(double lat, double lon) {
  var zone = ((lon + 180) / 6).floor().clamp(1, 60);
  if (lat >= 56 && lat < 64 && lon >= 3 && lon < 12) return 32;
  if (lat >= 72 && lat < 84) {
    if (lon >= 0 && lon < 9) zone = 31;
    if (lon >= 9 && lon < 21) zone = 33;
    if (lon >= 21 && lon < 33) zone = 35;
    if (lon >= 33 && lon < 42) zone = 37;
  }
  return zone;
}

Map<String, dynamic> _collection(List<Map<String, dynamic>> features) => {
  'type': 'FeatureCollection',
  'features': features,
};

/// Splits a viewport at the antimeridian so individual GeoJSON lines do not
/// wrap across the entire world.
List<(double, double)> _longitudeSegments(double west, double east) {
  final result = <(double, double)>[];
  for (var shift = -360.0; shift <= 360; shift += 360) {
    final left = math.max(west, -180 + shift);
    final right = math.min(east, 180 + shift);
    if (right > left) result.add((left - shift, right - shift));
  }
  return result;
}

class _CellLevel {
  const _CellLevel(this.width, this.height, this.length);
  final double width;
  final double height;
  final int length;
}

List<_CellLevel> _cellLevels(String format) {
  if (format == 'geohash') {
    return [
      for (var length = 1; length <= 8; length++)
        _CellLevel(360 / math.pow(2, (length * 5 + 1) ~/ 2), 180 / math.pow(2, length * 5 ~/ 2), length),
    ];
  }
  if (format == 'open_location_code') {
    return const [
      _CellLevel(20, 20, 2),
      _CellLevel(1, 1, 4),
      _CellLevel(.05, .05, 6),
      _CellLevel(.0025, .0025, 8),
      _CellLevel(.000125, .000125, 10),
    ];
  }
  return const [
    _CellLevel(20, 10, 2),
    _CellLevel(2, 1, 4),
    _CellLevel(1 / 12, 1 / 24, 6),
    _CellLevel(1 / 120, 1 / 240, 8),
    _CellLevel(1 / 2880, 1 / 5760, 10),
  ];
}

String _cellLabel(double latitude, double longitude, String format, int length) {
  final code = formatMapCoordinates(latitude, longitude, format);
  if (format == 'geohash') return code.substring(0, length);
  if (format == 'maidenhead') {
    final compact = code.replaceAll(' ', '');
    return compact.substring(0, length);
  }
  final compact = code.replaceAll('+', '');
  if (length == 10) return code;
  return '${compact.substring(0, length).padRight(8, '0')}+';
}

Map<String, dynamic> _cellGrid(double south, double north, double west, double east, String format, int cellBudget) {
  final levels = _cellLevels(format);
  var selected = levels.first;
  for (final level in levels) {
    final columns = ((east - west) / level.width).ceil() + 2;
    final rows = ((north - south) / level.height).ceil() + 2;
    if (columns > 30 || rows > 30 || columns * rows > cellBudget) break;
    selected = level;
  }
  final features = <Map<String, dynamic>>[];
  void line(List<List<double>> points, {required bool major}) => features.add({
    'type': 'Feature',
    'properties': {'label': '', 'major': major},
    'geometry': {'type': 'LineString', 'coordinates': points},
  });
  final startLat = ((south + 90) / selected.height).ceil();
  final endLat = ((north + 90) / selected.height).floor();
  for (final (left, right) in _longitudeSegments(west, east)) {
    for (var row = startLat; row <= endLat && row - startLat < 32; row++) {
      final lat = row * selected.height - 90;
      line([
        [left, lat],
        [right, lat],
      ], major: row % 5 == 0);
    }
    final startLon = ((left + 180) / selected.width).ceil();
    final endLon = ((right + 180) / selected.width).floor();
    for (var column = startLon; column <= endLon && column - startLon < 32; column++) {
      final lon = column * selected.width - 180;
      line([
        [lon, south],
        [lon, north],
      ], major: column % 5 == 0);
    }
    final firstRow = ((south + 90) / selected.height).floor();
    final lastRow = ((north + 90) / selected.height).floor();
    final firstColumn = ((left + 180) / selected.width).floor();
    final lastColumn = ((right + 180) / selected.width).floor();
    for (var row = firstRow; row <= lastRow && row - firstRow < 32; row++) {
      for (var column = firstColumn; column <= lastColumn && column - firstColumn < 32; column++) {
        final cellSouth = row * selected.height - 90;
        final cellWest = column * selected.width - 180;
        final labelLat = cellSouth + selected.height / 2;
        final labelLon = cellWest + selected.width / 2;
        if (labelLat < -90 || labelLat > 90 || labelLon < -180 || labelLon > 180) continue;
        features.add({
          'type': 'Feature',
          'properties': {'label': _cellLabel(labelLat, labelLon, format, selected.length)},
          'geometry': {
            'type': 'Point',
            'coordinates': [labelLon, labelLat],
          },
        });
      }
    }
  }
  return _collection(features);
}

Map<String, dynamic> _mercatorGrid(
  double south,
  double north,
  double west,
  double east,
  bool ellipsoidal,
  int subdivisions,
  bool showAuxiliaryLabels,
) {
  const radius = 6378137.0;
  final eccentricity = ellipsoidal ? 0.08181919084262149 : 0.0;
  double projectY(double latitude) {
    final phi = latitude * math.pi / 180;
    final sine = math.sin(phi);
    return radius *
        (math.log(math.tan(math.pi / 4 + phi / 2)) -
            eccentricity / 2 * math.log((1 + eccentricity * sine) / (1 - eccentricity * sine)));
  }

  double unprojectY(double y) {
    final t = math.exp(-y / radius);
    var phi = math.pi / 2 - 2 * math.atan(t);
    for (var i = 0; i < 10; i++) {
      final sine = math.sin(phi);
      final next =
          math.pi / 2 -
          2 * math.atan(t * math.pow((1 - eccentricity * sine) / (1 + eccentricity * sine), eccentricity / 2));
      if ((next - phi).abs() < 1e-13) return next * 180 / math.pi;
      phi = next;
    }
    return phi * 180 / math.pi;
  }

  final lowY = projectY(south), highY = projectY(north);
  final minX = radius * west * math.pi / 180;
  final maxX = radius * east * math.pi / 180;
  final labelStep = _step(math.max(highY - lowY, maxX - minX) / 6);
  final step = labelStep / subdivisions;
  final features = <Map<String, dynamic>>[];
  final axisLabels = <Map<String, dynamic>>[];
  void line(List<List<double>> points, String label, {required bool major}) => features.add({
    'type': 'Feature',
    'properties': {'label': label, 'major': major, 'axisLabel': true},
    'geometry': {'type': 'LineString', 'coordinates': points},
  });
  for (
    var lineIndex = (lowY / step - 1e-9).ceil();
    lineIndex <= highY / step + 1e-9 && features.length < 160;
    lineIndex++
  ) {
    final major = lineIndex % subdivisions == 0;
    final y = major ? (lineIndex ~/ subdivisions) * labelStep : lineIndex * step;
    final latitude = unprojectY(y);
    for (final (left, right) in _longitudeSegments(west, east)) {
      line(
        [
          [left, latitude],
          [right, latitude],
        ],
        ellipsoidal ? '${y.abs().round()} ${y < 0 ? 'S' : 'N'}' : 'Y = ${y.round()}',
        major: major,
      );
    }
    if (!showAuxiliaryLabels && !major) continue;
    final label = ellipsoidal ? '${y.abs().round()} ${y < 0 ? 'S' : 'N'}' : 'Y = ${y.round()}';
    for (var index = (minX / labelStep).ceil(); index * labelStep <= maxX; index++) {
      final lon = ((index * labelStep / radius * 180 / math.pi + 180) % 360 + 360) % 360 - 180;
      axisLabels.add(_axisLabel(lon, latitude, label, 0));
    }
  }
  for (
    var lineIndex = (minX / step - 1e-9).ceil();
    lineIndex <= maxX / step + 1e-9 && features.length < 320;
    lineIndex++
  ) {
    final major = lineIndex % subdivisions == 0;
    final x = major ? (lineIndex ~/ subdivisions) * labelStep : lineIndex * step;
    final longitude = ((x / radius * 180 / math.pi + 180) % 360 + 360) % 360 - 180;
    final normalizedX = radius * longitude * math.pi / 180;
    line(
      [
        [longitude, south],
        [longitude, north],
      ],
      ellipsoidal ? '${normalizedX.abs().round()} ${normalizedX < 0 ? 'W' : 'E'}' : 'X = ${normalizedX.round()}',
      major: major,
    );
    if (!showAuxiliaryLabels && !major) continue;
    final label = ellipsoidal
        ? '${normalizedX.abs().round()} ${normalizedX < 0 ? 'W' : 'E'}'
        : 'X = ${normalizedX.round()}';
    for (var index = (lowY / labelStep).ceil(); index * labelStep <= highY; index++) {
      axisLabels.add(_axisLabel(longitude, unprojectY(index * labelStep), label, 90));
    }
  }
  return _collection([...features, ...axisLabels]);
}
