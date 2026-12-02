import 'package:app/map/coordinate_format.dart';
import 'package:app/map/tools/map_search_coordinates.dart';
import 'package:app/waypoints/waypoint_dialog/coords_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

void main() {
  test('search accepts decimal commas and coordinates copied in DMS', () {
    const point = LatLng(51.5, -0.125);
    expect(parseMapSearchCoordinates('51,5; -0,125', CoordsSystem.wgs84), point);
    expect(parseMapSearchCoordinates('51,5 -0,125', CoordsSystem.wgs84), point);
    expect(parseMapSearchCoordinates('51.5, -0.125', CoordsSystem.wgs84), point);
    final copied = formatMapCoordinates(point.latitude, point.longitude, 'wgs84_dms');
    expect(parseMapSearchCoordinates(copied, CoordsSystem.wgs84), point);
  });

  test('SK-42 accepts copied coordinates, including the zone in Y', () {
    const point = LatLng(55.7558, 37.6173);
    final copied = formatMapCoordinates(point.latitude, point.longitude, 'sk42');
    final result = parseMapSearchCoordinates(copied, CoordsSystem.sk42)!;
    expect(result.latitude, closeTo(point.latitude, 0.00005));
    expect(result.longitude, closeTo(point.longitude, 0.00005));
    expect(parseMapSearchCoordinates('X = 5700000 Y = 160000', CoordsSystem.sk42), isNull);
  });

  test('rejects invalid coordinates before a camera request can be sent', () {
    for (final input in ['91, 15', '20, 181', '51.5, -0.125, 3', 'London only', '']) {
      expect(parseMapSearchCoordinates(input, CoordsSystem.wgs84), isNull, reason: input);
    }
    expect(parseMapSearchCoordinates('X = 5700000 Y = 3160000 Z = 5', CoordsSystem.sk42), isNull);
  });
}
