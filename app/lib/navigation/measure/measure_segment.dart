import 'package:app/landmarks/models/landmark_location.dart';

/// Отрезок измерения между соседними точками.
class MeasureSegment {
  const MeasureSegment({
    required this.from,
    required this.to,
    required this.distanceMeters,
    required this.azimuthDeg,
    required this.segmentColor,
  });

  final LandmarkLocation from;
  final LandmarkLocation to;
  final double distanceMeters;
  final double azimuthDeg;

  /// Цвет ARGB по азимуту.
  final int segmentColor;

  double? get riseMeters {
    final a = elevationMeters(from), b = elevationMeters(to);
    return a == null || b == null ? null : b - a;
  }

  double? get slopePercent => distanceMeters < .001 || riseMeters == null ? null : riseMeters! / distanceMeters * 100;
}

double? elevationMeters(LandmarkLocation point) {
  final value = point.valueOf(LocationValueType.elevation)?.value;
  return value is num && value.isFinite ? value / 1000 : null;
}

LandmarkLocation withElevation(LandmarkLocation point, double? meters) => LandmarkLocation(
  latitude: point.latitude,
  longitude: point.longitude,
  values: [
    for (final value in point.values)
      if (value.type != LocationValueType.elevation) value,
    if (meters != null) LocationValue(type: LocationValueType.elevation, value: (meters * 1000).round()),
  ],
);

double? parseMeasurementElevation(String text) {
  final meters = double.tryParse(text.trim().replaceAll(',', '.'));
  return meters != null && meters.isFinite && meters >= -12000 && meters <= 100000 ? meters : null;
}
