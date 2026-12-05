import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

/// A wind vector at one point, in east/north metres per second.
class WindVector {
  const WindVector({required this.eastMs, required this.northMs});

  /// Builds a vector from a meteorological reading: [fromDegrees] is the
  /// direction the wind blows *from*, clockwise from north (as Open-Meteo and
  /// every weather station report it).
  factory WindVector.fromMeteorological({required double speedMs, required double fromDegrees}) {
    final toward = (fromDegrees + 180) * math.pi / 180;
    return WindVector(
      eastMs: speedMs * math.sin(toward),
      northMs: speedMs * math.cos(toward),
    );
  }

  final double eastMs;
  final double northMs;

  double get speedMs => math.sqrt(eastMs * eastMs + northMs * northMs);

  /// Direction the wind blows *towards*, clockwise from north, in 0..360.
  double get towardDegrees {
    final degrees = math.atan2(eastMs, northMs) * 180 / math.pi;
    return (degrees % 360 + 360) % 360;
  }

  bool get isCalm => speedMs < 0.3;

  static WindVector lerp(WindVector a, WindVector b, double t) => WindVector(
        eastMs: a.eastMs + (b.eastMs - a.eastMs) * t,
        northMs: a.northMs + (b.northMs - a.northMs) * t,
      );

  @override
  String toString() => 'WindVector(${speedMs.toStringAsFixed(1)} m/s → ${towardDegrees.toStringAsFixed(0)}°)';
}

/// A coarse wind grid for one screen, sampled once and interpolated between
/// its cells. Cells sit at the centres of a [columns] × [rows] grid inside the
/// requested box, so [vectorAt] never extrapolates from an edge sample.
class WindField {
  WindField({
    required this.west,
    required this.south,
    required this.east,
    required this.north,
    required this.columns,
    required this.rows,
    required this.vectors,
    required this.fetchedAt,
  })  : assert(columns > 0 && rows > 0),
        assert(vectors.length == columns * rows, 'a wind grid needs one vector per cell');

  final double west;
  final double south;
  final double east;
  final double north;
  final int columns;
  final int rows;
  final List<WindVector> vectors;
  final DateTime fetchedAt;

  bool get isEmpty => vectors.isEmpty;

  bool contains(double latitude, double longitude) =>
      latitude >= south && latitude <= north && longitude >= west && longitude <= east;

  bool isStale(DateTime now, {Duration maxAge = const Duration(minutes: 30)}) =>
      now.difference(fetchedAt) > maxAge;

  /// Bilinear sample, clamped to the grid. Returns `null` for a field with no
  /// cells; a point outside the box is sampled from the nearest edge, which is
  /// the same behaviour MapLibre's own raster sources have at their border.
  WindVector? vectorAt(double latitude, double longitude) {
    if (vectors.isEmpty) return null;
    final spanX = east - west;
    final spanY = north - south;
    final fx = spanX == 0 ? 0.0 : (longitude - west) / spanX * columns - 0.5;
    final fy = spanY == 0 ? 0.0 : (latitude - south) / spanY * rows - 0.5;
    final cx = fx.clamp(0.0, (columns - 1).toDouble());
    final cy = fy.clamp(0.0, (rows - 1).toDouble());
    final x0 = cx.floor();
    final y0 = cy.floor();
    final x1 = math.min(x0 + 1, columns - 1);
    final y1 = math.min(y0 + 1, rows - 1);
    final tx = cx - x0;
    final ty = cy - y0;
    final top = WindVector.lerp(vectors[y0 * columns + x0], vectors[y0 * columns + x1], tx);
    final bottom = WindVector.lerp(vectors[y1 * columns + x0], vectors[y1 * columns + x1], tx);
    return WindVector.lerp(top, bottom, ty);
  }

  @override
  String toString() =>
      'WindField($columns×$rows, $west..$east / $south..$north, ${vectors.length} cells)';
}

/// Samples a wind grid for a map view from Open-Meteo.
///
/// Open-Meteo takes several coordinates per request and answers with one entry
/// per coordinate, so a whole screen is one HTTP call rather than one per cell.
class WindFieldService {
  WindFieldService({
    http.Client? httpClient,
    DateTime Function()? now,
    this.columns = 4,
    this.rows = 3,
    this.cacheTtl = const Duration(minutes: 15),
  })  : _http = httpClient ?? http.Client(),
        _now = now ?? DateTime.now;

  final http.Client _http;
  final DateTime Function() _now;
  final int columns;
  final int rows;
  final Duration cacheTtl;

  String? _cachedKey;
  WindField? _cached;
  final Map<String, Future<WindField?>> _inFlight = {};

  /// Fetches the grid for [west]..[east] / [south]..[north]. Returns `null`
  /// when the provider is unreachable or answers without wind. A box that
  /// matches the previous call (to ~100 m) reuses the cached field.
  Future<WindField?> fetch({
    required double west,
    required double south,
    required double east,
    required double north,
  }) {
    if (columns < 1 || rows < 1) return Future.value(null);
    final safeWest = math.min(west, east);
    final safeEast = math.max(west, east);
    final safeSouth = math.min(south, north);
    final safeNorth = math.max(south, north);
    final key = [
      safeWest.toStringAsFixed(3),
      safeSouth.toStringAsFixed(3),
      safeEast.toStringAsFixed(3),
      safeNorth.toStringAsFixed(3),
    ].join('|');

    final cached = _cached;
    if (_cachedKey == key && cached != null && !cached.isStale(_now(), maxAge: cacheTtl)) {
      return Future.value(cached);
    }
    return _inFlight[key] ??= _fetch(
      key: key,
      west: safeWest,
      south: safeSouth,
      east: safeEast,
      north: safeNorth,
    );
  }

  Future<WindField?> _fetch({
    required String key,
    required double west,
    required double south,
    required double east,
    required double north,
  }) async {
    final latitudes = <double>[];
    final longitudes = <double>[];
    for (var row = 0; row < rows; row++) {
      final latitude = south + (north - south) * (row + 0.5) / rows;
      for (var column = 0; column < columns; column++) {
        final longitude = west + (east - west) * (column + 0.5) / columns;
        latitudes.add(latitude);
        longitudes.add(longitude);
      }
    }

    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': latitudes.map((value) => value.toStringAsFixed(4)).join(','),
      'longitude': longitudes.map((value) => value.toStringAsFixed(4)).join(','),
      'current': 'wind_speed_10m,wind_direction_10m',
      'wind_speed_unit': 'ms',
    });

    try {
      final response = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final vectors = _parse(response.bodyBytes);
      if (vectors == null || vectors.length != latitudes.length) return null;
      final field = WindField(
        west: west,
        south: south,
        east: east,
        north: north,
        columns: columns,
        rows: rows,
        vectors: vectors,
        fetchedAt: _now(),
      );
      _cachedKey = key;
      _cached = field;
      return field;
    } catch (_) {
      return null;
    } finally {
      _inFlight.remove(key);
    }
  }

  /// Open-Meteo answers with a list for several coordinates and with a single
  /// object for one: both shapes carry `current.wind_speed_10m/_direction_10m`.
  static List<WindVector>? _parse(List<int> bodyBytes) {
    final decoded = jsonDecode(utf8.decode(bodyBytes));
    final entries = switch (decoded) {
      final List<dynamic> list => list,
      final Map<String, dynamic> map => [map],
      _ => const <dynamic>[],
    };
    final vectors = <WindVector>[];
    for (final entry in entries) {
      if (entry is! Map) return null;
      final current = entry['current'];
      if (current is! Map) return null;
      final speed = (current['wind_speed_10m'] as num?)?.toDouble();
      final from = (current['wind_direction_10m'] as num?)?.toDouble();
      if (speed == null || from == null || !speed.isFinite || !from.isFinite) return null;
      vectors.add(WindVector.fromMeteorological(speedMs: speed, fromDegrees: from));
    }
    return vectors.isEmpty ? null : vectors;
  }
}
