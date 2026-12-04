import 'package:app/map/coordinate_format.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgrs_dart/mgrs_dart.dart';
import 'package:app/map/sk42.dart';
import 'package:app/settings/settings_model.dart';

void main() {
  test('all supported format IDs survive config reload for both displays', () {
    for (final format in supportedCoordinateFormats) {
      final config = SettingsConfig(
        display: DisplaySettings(coordinateSystem: format, additionalCoordinateSystem: format),
      );
      final restored = SettingsConfig.fromJson(config.toJson());
      expect(restored.display.coordinateSystem, format);
      expect(restored.display.additionalCoordinateSystem, format);
    }
  });
  test('migrates legacy IDs and serializes canonical location format keys', () {
    const aliases = {
      'dd': 'wgs84',
      'ddm': 'wgs84_dm',
      'dms': 'wgs84_dms',
      'utm': 'utm',
      'mgrs': 'mgrs',
      'sk42': 'sk42',
    };
    for (final entry in aliases.entries) {
      final legacy = SettingsConfig.fromJson({
        'display': {'coordinate_system': entry.value},
      });
      expect(legacy.display.locationFormat.key, entry.key);
      expect((legacy.toJson()['display'] as Map)['location_format'], entry.key);
      final modern = SettingsConfig.fromJson({
        'display': {'location_format': entry.key},
      });
      expect(modern.display.coordinateSystem, entry.value);
    }
    expect(
      SettingsConfig.fromJson({
        'display': {'location_format': 'invalid'},
      }).display.locationFormat,
      LocationFormat.decimalDegrees,
    );
    expect(const SettingsConfig().display.locationFormat, LocationFormat.decimalDegrees);
    expect(const DisplaySettings().secondaryLocationFormat, isNull);
    expect(
      const DisplaySettings().copyWith(secondaryLocationFormat: LocationFormat.mgrs).secondaryLocationFormat,
      LocationFormat.mgrs,
    );
    expect(
      const DisplaySettings(
        additionalCoordinateSystem: 'sk42',
      ).copyWith(secondaryLocationFormat: null).secondaryLocationFormat,
      isNull,
    );
    expect(
      SettingsConfig.fromJson({
        'display': {'secondary_location_format': 'bad'},
      }).display.secondaryLocationFormat,
      isNull,
    );
  });

  test('custom coordinate precision rounds and carries', () {
    expect(formatMapCoordinates(12.9999999, -34.5, 'wgs84_dm', precision: 1), '13°00.0′ N 34°30.0′ W');
    expect(formatMapCoordinates(1.23456, -2.34567, 'wgs84', precision: 3), '1.235° N 2.346° W');
    final restored = SettingsConfig.fromJson({
      'display': {'coordinate_precision': 4},
    });
    expect(restored.display.coordinatePrecision, 4);
  });

  test('St Petersburg point converts consistently across the six formats', () {
    const lat = 59.93428, lon = 30.33510;
    expect(formatMapCoordinates(lat, lon, 'wgs84'), '59.934280° N 30.335100° E');
    expect(formatMapCoordinates(lat, lon, 'wgs84_dm'), '59°56.057′ N 30°20.106′ E');
    expect(formatMapCoordinates(lat, lon, 'wgs84_dms'), '59°56′03.41″ N 30°20′06.36″ E');
    expect(formatMapCoordinates(lat, lon, 'utm'), startsWith('36V  '));
    final grid = formatMapCoordinates(lat, lon, 'mgrs').replaceAll(' ', '');
    final mgrsPoint = Mgrs.toPoint(grid);
    expect(mgrsPoint[0], closeTo(lon, 0.00005));
    expect(mgrsPoint[1], closeTo(lat, 0.00005));
    final sk = toSk42(lat, lon);
    expect(formatMapCoordinates(lat, lon, 'sk42'), 'X = ${sk.x.round()}  Y = ${sk.y.round()}');
    final restored = fromSk42(sk.x, sk.y);
    expect(restored.$1, closeTo(lat, 0.00001));
    expect(restored.$2, closeTo(lon, 0.00001));
  });

  test('degrees and minutes carry correctly at the boundary', () {
    expect(formatMapCoordinates(12.999999999, -34.5, 'wgs84_dm'), '13°00.000′ N 34°30.000′ W');
    expect(formatMapCoordinates(12.999999999, -34.5, 'wgs84_dms'), '13°00′00.00″ N 34°30′00.00″ W');
  });
  test('global codes match published reference points', () {
    expect(formatMapCoordinates(36.236123461597515, -115.08209766323476, 'mgrs'), '11S  PA  72349  11844');
    expect(formatMapCoordinates(42.6, -5.6, 'geohash'), startsWith('ezs42'));
    expect(formatMapCoordinates(47.36559, 8.524997, 'open_location_code'), '8FVC9G8F+6X');
    expect(formatMapCoordinates(0, 0, 'maidenhead'), 'JJ00AA00 AA');
    expect(formatMapCoordinates(1.2, -2.3, 'geo_uri'), 'geo:1.2000000,-2.3000000');
  });
  test('OLC pair cells preserve boundaries, poles and normalized longitudes', () {
    // Independent ten-character cases: google/open-location-code test_data/encoding.csv.
    for (final (lat, lon, code) in [
      (20.3700625, 2.7821875, '7FG49QCJ+2V'),
      (47.0000625, 8.0000625, '8FVC2222+22'),
      (-41.2730625, 174.7859375, '4VCPPQGP+Q9'),
      (-89.9999375, -179.9999375, '22222222+22'),
      (90.0, 1.0, 'CFX3X2X2+X2'),
      (47.0000625, 728.0000625, '8FVC2222+22'),
      (-41.2730625, 1254.7859375, '4VCPPQGP+Q9'),
      (47.0000625, -711.9999375, '8FVC2222+22'),
      (52.52, 13.405, '9F4MGCC4+22'),
    ]) {
      expect(formatMapCoordinates(lat, lon, 'open_location_code'), code, reason: '$lat,$lon');
    }
  });
  test('reference formats match the original application', () {
    const lat = 49.1623883, lon = 38.3739849;
    expect(formatMapCoordinates(lat, lon, 'wgs84'), '49.162388° N 38.373985° E');
    expect(formatMapCoordinates(lat, lon, 'wgs84_dm'), '49°09.743′ N 38°22.439′ E');
    expect(formatMapCoordinates(lat, lon, 'wgs84_dms'), '49°09′44.60″ N 38°22′26.35″ E');
    expect(formatMapCoordinates(lat, lon, 'utm'), '37U  454361  5445697');
    expect(formatMapCoordinates(lat, lon, 'mgrs'), '37U  DQ  54360  45696');
    expect(formatMapCoordinates(lat, lon, 'maidenhead'), 'KN99ED48 VX');
    expect(formatMapCoordinates(lat, lon, 'geohash'), 'uber9jxp');
    expect(formatMapCoordinates(lat, lon, 'geo_uri'), 'geo:49.1623883,38.3739849');
    expect(formatMapCoordinates(lat, lon, 'world_mercator'), '4271772 E  6270115 N');
    expect(formatMapCoordinates(lat, lon, 'pseudo_mercator'), 'X = 4271772  Y = 6302460');
  });
  test('UTM and Mercator respect zones and validity', () {
    expect(formatMapCoordinates(0, 3, 'utm'), '31N  500000  0');
    expect(formatMapCoordinates(0, 180, 'utm'), startsWith('60N'));
    expect(formatMapCoordinates(60, 6, 'utm'), startsWith('32V'));
    expect(formatMapCoordinates(85, 0, 'utm'), '—');
    expect(formatMapCoordinates(90, 0, 'world_mercator'), '—');
    expect(formatMapCoordinates(0, 0, 'pseudo_mercator'), 'X = 0  Y = 0');
  });
}
