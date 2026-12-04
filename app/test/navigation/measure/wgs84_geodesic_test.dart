import 'dart:convert';
import 'dart:io';
import 'package:app/navigation/measure/wgs84_geodesic.dart';
import 'package:app/navigation/measure/measurement_format.dart';
import 'package:app/settings/settings_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('WGS84 inverse matches independent PROJ samples including nearly antipodal pairs', () {
    final samples =
        jsonDecode(File('test/navigation/measure/fixtures/wgs84_proj_references.json').readAsStringSync()) as List;
    for (final s in samples) {
      final c = (s['coordinates'] as List).map((v) => (v as num).toDouble()).toList();
      final value = Wgs84Geodesic.inverse(c[0], c[1], c[2], c[3]);
      expect(value.distanceMeters, closeTo(s['distance'], .001), reason: '$c');
      if (s['ambiguous'] != true && s['distance'] > .001 && c[0].abs() < 89.9999 && c[2].abs() < 89.9999) {
        final error = ((value.azimuthDegrees - s['azimuth'] + 540) % 360 - 180).abs();
        expect(error, lessThan(.00001), reason: '$c');
      }
    }
  });
  test('invalid geodesic inputs are rejected rather than giving a plausible distance', () {
    for (final lat in [double.nan, double.infinity, 90.01, -90.01]) {
      expect(() => Wgs84Geodesic.inverse(lat, 0, 0, 0), throwsArgumentError);
    }
  });
  test('metric measurement keeps short precision below ten metres, matching the reference', () {
    for (final distance in [DistanceUnit.metricAuto, DistanceUnit.metricFeetAltitude]) {
      final units = UnitSettings(distance: distance);
      expect(formatMeasurementDistance(0, units), '0,0\u202fм');
      expect(formatMeasurementDistance(9.04, units), '9,0\u202fм');
      expect(formatMeasurementDistance(10, units), '10\u202fм');
      expect(formatMeasurementDistance(37.1, units), '37\u202fм');
      expect(formatMeasurementDistance(136.8, units), '137\u202fм');
      expect(formatMeasurementDistance(9.04, units.copyWith(shortPrecision: 2)), '9,04\u202fм');
      expect(formatMeasurementDistance(9.04, units, languageCode: 'en'), '9.0\u202fm');
    }
  });

  test('measurement preserves long precision and keeps a number with its unit', () {
    expect(formatMeasurementDistance(14580, const UnitSettings()), '14,58\u202fкм');
    expect(formatMeasurementDistance(678.669348, const UnitSettings()), '679\u202fм');
    expect(formatMeasurementDistance(14580, const UnitSettings(longPrecision: 3)), '14,580\u202fкм');
    expect(formatMeasurementDistance(14580, const UnitSettings(), languageCode: 'en'), '14.58\u202fkm');
    expect(formatMeasurementDistance(double.nan, const UnitSettings()), '—');
  });
}
