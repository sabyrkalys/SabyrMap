import 'package:app/map/coordinate_format.dart';
import 'package:app/map/tools/map_search_format.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

void main() {
  test('each coordinate format accepts the map output in both hemispheres', () {
    for (final point in [const LatLng(51.5, -.125), const LatLng(-33.9, -70.25), const LatLng(75, 20)]) {
      for (final format in [
        MapSearchFormat.wgs84,
        MapSearchFormat.degreesMinutes,
        MapSearchFormat.degreesMinutesSeconds,
        MapSearchFormat.sk42,
        MapSearchFormat.utm,
        MapSearchFormat.mgrs,
      ]) {
        if (format == MapSearchFormat.sk42 && (point.latitude < 0 || point.longitude < 0)) continue;
        final text = formatMapCoordinates(point.latitude, point.longitude, format.coordinateId);
        final result = parseMapSearchFormat(text, format);
        expect(result, isNotNull, reason: '$format: $text');
        expect(result!.latitude, closeTo(point.latitude, .00005), reason: '$format: $text');
        expect(result.longitude, closeTo(point.longitude, .00005), reason: '$format: $text');
      }
    }
  });
  test('UTM rejects invalid zone, band, easting and mismatched hemisphere', () {
    for (final value in [
      '0N 500000 0',
      '61N 500000 0',
      '30I 500000 0',
      '30N 10 0',
      '30N 500000 10000001',
      '30N 500000 9000000',
      '30N 500000 0 trailing',
    ]) {
      expect(parseMapSearchFormat(value, MapSearchFormat.utm), isNull, reason: value);
    }
  });
  test('MGRS rejects malformed references without throwing', () {
    for (final value in ['', '0NAA12341234', '61NAA12341234', '30UYC123', '30UIO12341234', '30UYC123456123456']) {
      expect(parseMapSearchFormat(value, MapSearchFormat.mgrs), isNull, reason: value);
    }
  });
}
