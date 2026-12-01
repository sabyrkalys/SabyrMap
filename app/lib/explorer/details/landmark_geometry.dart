import 'package:app/landmarks/models/landmark_file.dart';

/// Точки объекта для показа на карте и в превью.
abstract final class LandmarkGeometry {
  /// Все точки объекта: точка, точки набора и маршрута, сегменты трека,
  /// контуры области и геометрия внутри файла меток.
  static List<LandmarkLocation> pointsOf(LandmarkObject? object) => switch (object) {
    final WaypointObject o => [o.location],
    final TextObject o => [o.location],
    final CircleObject o => [o.center],
    final SetObject o => [for (final w in o.waypoints) w.location],
    final RouteObject o => [for (final w in o.waypoints) w.location],
    final TrackObject o => [
      for (final s in o.segments) ...s.locations,
      if (o.segments.every((s) => s.locations.isEmpty)) ...[for (final w in o.waypoints) w.location],
    ],
    final AreaObject o => [for (final poly in o.polygons) ...poly.outline],
    final LdkFileObject o => [for (final child in o.objects) ...pointsOf(child)],
    _ => const [],
  };

  /// Середина охватывающего прямоугольника; null — точек нет.
  static ({double latitude, double longitude})? centerOf(LandmarkObject? object) {
    final bounds = boundsOf(object);
    if (bounds == null) return null;
    final (south, west, north, east) = bounds;
    return (latitude: (south + north) / 2, longitude: (west + east) / 2);
  }

  static (double, double, double, double)? boundsOf(LandmarkObject? object) {
    final points = pointsOf(object);
    if (points.isEmpty) return null;
    var minLat = points.first.latitude, maxLat = minLat;
    var minLon = points.first.longitude, maxLon = minLon;
    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLon) minLon = p.longitude;
      if (p.longitude > maxLon) maxLon = p.longitude;
    }
    return (minLat, minLon, maxLat, maxLon);
  }
}
