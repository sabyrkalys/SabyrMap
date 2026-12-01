import 'package:maplibre_gl/maplibre_gl.dart';

/// Image corners in clockwise order, starting with the top left.
/// MapLibre's image source needs a convex quadrilateral in its world bounds.
bool validPictureCorners(List<LatLng> corners) {
  if (corners.length != 4 ||
      corners.any(
        (point) => !point.latitude.isFinite || !point.longitude.isFinite || point.latitude.abs() > 85.051129,
      )) {
    return false;
  }
  for (var i = 0; i < corners.length; i++) {
    final a = corners[i];
    final b = corners[(i + 1) % 4];
    final c = corners[(i + 2) % 4];
    final dx = b.longitude - a.longitude;
    final dy = b.latitude - a.latitude;
    final cross = dx * (c.latitude - b.latitude) - dy * (c.longitude - b.longitude);
    if (dx.abs() >= 180 || cross >= 0) return false;
  }
  return true;
}
