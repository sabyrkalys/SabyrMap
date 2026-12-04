import 'dart:math' as math;

import 'package:proj4dart/proj4dart.dart' as proj;

typedef CrsLocation = ({double latitude, double longitude});
typedef CrsCoordinates = ({double first, double second});

/// One horizontal CRS. Projection instances are private: an import cannot
/// overwrite proj4dart's WGS84 or any projection registered by the map.
class CrsDefinition {
  CrsDefinition({
    required this.id,
    required this.name,
    required this.definition,
    this.datum = '',
    this.unit = 'metre',
    this.geographic = false,
    this.axes = 'en',
    this.groups = const [],
    this.area,
    this.accuracy,
    this.unavailable,
    this.deprecated = false,
    this.imported = false,
    this.degreesPerUnit = 1,
  }) {
    if (id.isEmpty ||
        id.length > 100 ||
        name.isEmpty ||
        name.length > 512 ||
        definition.isEmpty ||
        definition.length > 131072) {
      throw const FormatException('Invalid CRS description');
    }
  }

  factory CrsDefinition.fromJson(Map<String, dynamic> json) {
    final definition = json['definition'] as String;
    final declared = RegExp(r'\+axis=([a-z]{3})').firstMatch(definition)?[1];
    return CrsDefinition(
      id: json['id'] as String,
      name: json['name'] as String,
      definition: definition,
      datum: json['datum'] as String? ?? '',
      unit: json['unit'] as String? ?? 'metre',
      geographic: json['geographic'] == true,
      axes:
          json['axes'] as String? ??
          (declared == 'swu'
              ? 'sw'
              : declared == 'wsu'
              ? 'ws'
              : json['northFirst'] == true
              ? 'ne'
              : 'en'),
      groups: List<String>.from(json['groups'] as List? ?? const []),
      area: (json['area'] as List?)?.map((v) => (v as num).toDouble()).toList(),
      accuracy: (json['accuracy'] as num?)?.toDouble(),
      unavailable: json['unavailable'] as String?,
      deprecated: json['deprecated'] == true,
      imported: json['imported'] == true,
      degreesPerUnit: (json['degreesPerUnit'] as num?)?.toDouble() ?? 1,
    );
  }

  final String id, name, definition, datum, unit, axes;
  final bool geographic, deprecated, imported;
  final List<String> groups;
  final List<double>? area;
  final double? accuracy;
  final double degreesPerUnit;
  final String? unavailable;
  proj.Projection? _prepared;
  bool get available => unavailable == null;

  proj.Projection get _projection {
    if (!available) throw const FormatException('CRS transformation unavailable');
    final existing = _prepared;
    if (existing != null) return existing;
    var text = definition.trim();
    final unit = RegExp(r'\+units=(\S+)').firstMatch(text)?[1];
    if (unit != null && !text.contains('+to_meter=') && unit != 'degrees') {
      const units = {
        'm': 1.0,
        'km': 1000.0,
        'cm': .01,
        'mm': .001,
        'ft': .3048,
        'us-ft': 1200 / 3937,
        'yd': .9144,
        'in': .0254,
        'mi': 1609.344,
        'kmi': 1852.0,
      };
      final factor = units[unit];
      if (factor == null) throw const FormatException('Unknown linear unit');
      text += ' +to_meter=$factor';
    }
    var parsed = proj.Projection.parse(text);
    if (text.contains('+towgs84=') && text.contains('+datum=')) {
      text = text.replaceAll(RegExp(r'\s*\+datum=\S+'), '');
      text += ' +a=${parsed.a} +b=${parsed.b}';
      parsed = proj.Projection.parse(text);
    }
    final ellipsoid = RegExp(r'\+ellps=(\S+)').firstMatch(text)?[1];
    if (ellipsoid != null &&
        ellipsoid.toLowerCase() != 'wgs84' &&
        !text.contains('+a=') &&
        !text.contains('+b=') &&
        parsed.a == proj.Projection.WGS84.a &&
        parsed.b == proj.Projection.WGS84.b) {
      throw const FormatException('Unknown ellipsoid');
    }
    // Axis ordering belongs to this model, independent of PROJ/WKT syntax.
    parsed.axis = 'enu';
    return _prepared = parsed;
  }

  void validate() {
    final projection = _projection;
    if (projection.datum.grids?.any((g) => !g.isNull) == true) {
      throw const FormatException('Datum grid is not available');
    }
    if (!degreesPerUnit.isFinite || degreesPerUnit <= 0) throw const FormatException('Invalid angular unit');
    if (!{'en', 'ne', 'sw', 'ws'}.contains(axes)) throw const FormatException('Unsupported CRS axes');
  }

  double get metersPerUnit => geographic ? 111320 * degreesPerUnit : _projection.to_meter ?? 1;

  CrsCoordinates? project(double latitude, double longitude) {
    if (!_valid(latitude, longitude)) return null;
    try {
      final p = proj.Projection.WGS84.transform(_projection, proj.Point(x: longitude, y: latitude));
      if (!p.x.isFinite || !p.y.isFinite) return null;
      if (geographic) {
        p.x /= degreesPerUnit;
        p.y /= degreesPerUnit;
      }
      return switch (axes) {
        'ne' => (first: p.y, second: p.x),
        'sw' => (first: -p.y, second: -p.x),
        'ws' => (first: -p.x, second: -p.y),
        _ => (first: p.x, second: p.y),
      };
    } catch (_) {
      return null;
    }
  }

  CrsLocation? unproject(double first, double second) {
    if (!first.isFinite || !second.isFinite || first.abs() > 1e12 || second.abs() > 1e12) return null;
    var (x, y) = switch (axes) {
      'ne' => (second, first),
      'sw' => (-second, -first),
      'ws' => (-first, -second),
      _ => (first, second),
    };
    if (geographic) {
      x *= degreesPerUnit;
      y *= degreesPerUnit;
    }
    if (geographic && !_valid(y, x)) return null;
    try {
      final p = _projection.transform(proj.Projection.WGS84, proj.Point(x: x, y: y));
      return _valid(p.y, p.x) ? (latitude: p.y, longitude: p.x) : null;
    } catch (_) {
      return null;
    }
  }

  CrsLocation? parse(String input) {
    final pair = RegExp(
      r'^(?:X\s*=\s*)?([+-]?\d+(?:[.,]\d+)?)(?:\s+|\s*;\s*|,\s+)(?:Y\s*=\s*)?([+-]?\d+(?:[.,]\d+)?)$',
      caseSensitive: false,
    ).firstMatch(input.trim());
    if (pair == null) return null;
    return unproject(double.parse(pair[1]!.replaceAll(',', '.')), double.parse(pair[2]!.replaceAll(',', '.')));
  }

  String formatValue(double value) => value.toStringAsFixed(geographic ? 6 : 0);
  String format(double latitude, double longitude) {
    final point = project(latitude, longitude);
    return point == null ? '' : 'X = ${formatValue(point.first)}  Y = ${formatValue(point.second)}';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'definition': definition,
    'datum': datum,
    'unit': unit,
    'geographic': geographic,
    'degreesPerUnit': degreesPerUnit,
    'axes': axes,
    'groups': groups,
    if (area != null) 'area': area,
    if (accuracy != null) 'accuracy': accuracy,
    if (unavailable != null) 'unavailable': unavailable,
    'deprecated': deprecated,
    'imported': imported,
  };

  static bool _valid(double latitude, double longitude) =>
      latitude.isFinite && longitude.isFinite && latitude.abs() <= 90 && longitude.abs() <= 180;
}

double crsDistance(CrsLocation a, CrsLocation b) {
  final lat1 = a.latitude * math.pi / 180, lat2 = b.latitude * math.pi / 180;
  final dLat = lat2 - lat1, dLon = (b.longitude - a.longitude) * math.pi / 180;
  final h = math.pow(math.sin(dLat / 2), 2) + math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLon / 2), 2);
  return 12742017.6 * math.asin(math.sqrt(h.clamp(0, 1)));
}
