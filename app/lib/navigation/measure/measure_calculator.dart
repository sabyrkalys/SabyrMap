import 'package:app/landmarks/composite/distance/geo_math.dart';
import 'package:app/landmarks/models/landmark_location.dart';

import 'measure_color_scheme.dart';
import 'measure_segment.dart';
import 'wgs84_geodesic.dart';

/// Отрезки и длина измерения.
abstract final class MeasureCalculator {
  static List<MeasureSegment> buildSegments(List<LandmarkLocation> points, {bool ellipsoidal = true}) => [
    for (var i = 1; i < points.length; i++)
      () {
        final a = points[i - 1], b = points[i];
        final inverse = ellipsoidal ? Wgs84Geodesic.inverse(a.latitude, a.longitude, b.latitude, b.longitude) : null;
        final azimuth = inverse?.azimuthDegrees ?? Bearing.fromTo(a, b);
        return MeasureSegment(
          from: points[i - 1],
          to: points[i],
          distanceMeters: inverse?.distanceMeters ?? Haversine.distance(points[i - 1], points[i]),
          azimuthDeg: azimuth,
          segmentColor: MeasureColorScheme.colorFor(azimuth),
        );
      }(),
  ];

  static double totalDistance(List<LandmarkLocation> points, {bool ellipsoidal = true}) =>
      buildSegments(points, ellipsoidal: ellipsoidal).fold(0.0, (total, segment) => total + segment.distanceMeters);
}
