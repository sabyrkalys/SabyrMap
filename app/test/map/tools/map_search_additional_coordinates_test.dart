import 'package:app/map/coordinate_format.dart';
import 'package:app/map/tools/map_search_format.dart';
import 'package:app/settings/settings_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every configured location format has a working search mode', () {
    for (final format in LocationFormat.values) {
      final mode = MapSearchFormat.fromLocationFormat(format)!;
      final input = formatMapCoordinates(55.7558, 37.6173, format.legacyId);
      final point = parseMapSearchFormat(input, mode);
      expect(point, isNotNull, reason: format.name);
      expect(point!.latitude, closeTo(55.7558, .0002), reason: format.name);
      expect(point.longitude, closeTo(37.6173, .0002), reason: format.name);
    }
  });

  test('invalid coordinate codes leave the search form open', () {
    expect(parseMapSearchFormat('not geohash', MapSearchFormat.geohash), isNull);
    expect(parseMapSearchFormat('64C5+F7', MapSearchFormat.openLocationCode), isNull);
    expect(parseMapSearchFormat('ZZ99', MapSearchFormat.maidenhead), isNull);
    expect(parseMapSearchFormat('geo:123,33', MapSearchFormat.geoUri), isNull);
  });
}
