import 'package:app/map/geo_utils.dart';
import 'package:app/settings/settings_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('north reference uses true, magnetic and grid north at the bearing origin', () {
    final time = DateTime.utc(2026, 1, 1);
    expect(bearingFromNorth(90, 60, 30, NorthReference.trueNorth, time: time), 90);
    final magnetic = bearingFromNorth(90, 60, 30, NorthReference.magneticNorth, time: time);
    expect(magnetic, isNot(closeTo(90, 0.1)));
    expect(bearingFromNorth(0, 60, 33, NorthReference.gridNorth, coordinateSystem: 'utm'), closeTo(0, .0001));
    expect(bearingFromNorth(0, 60, 30, NorthReference.gridNorth, coordinateSystem: 'utm'), closeTo(2.5987, .01));
    expect(bearingFromNorth(0, 60, 30, NorthReference.gridNorth, coordinateSystem: 'sk42'), closeTo(2.5987, .01));
    expect(bearingFromNorth(0, 60, 30, NorthReference.gridNorth, coordinateSystem: 'wgs84'), 0);
  });

  test('pressure converts from hectopascals to mercury units', () {
    expect(formatPressure(1013.25, PressureUnit.hectopascals, precision: 2), '1013.25 гПа');
    expect(formatPressure(1013.25, PressureUnit.millimetersMercury, precision: 1), '760.0 мм рт. ст.');
    expect(formatPressure(1013.25, PressureUnit.inchesMercury, precision: 2, languageCode: 'en'), '29.92 inHg');
    expect(formatPressure(double.nan, PressureUnit.hectopascals), '—');
    expect(formatPressure(-1, PressureUnit.hectopascals), '—');
  });

  test('slope conversion uses an angle derived from rise and run', () {
    expect(formatSlope(100, SlopeUnit.percent), '100.0%');
    expect(formatSlope(100, SlopeUnit.degrees), '45.0°');
    expect(formatSlope(100, SlopeUnit.milsExact), '785.4 mil');
    expect(formatSlope(100, SlopeUnit.milsNato), '800.0 mil');
    expect(formatSlope(100, SlopeUnit.milsWarsaw), '750.0 mil');
    expect(formatSlope(100, SlopeUnit.milsSwedish), '787.5 mil');
    expect(formatSlope(10, SlopeUnit.glideRatio), '10.0:1');
    expect(formatSlope(-10, SlopeUnit.degrees), '-5.7°');
    expect(formatSlope(0, SlopeUnit.glideRatio), '—');
    expect(formatSlope(double.nan, SlopeUnit.percent), '—');
  });

  test('adaptive metric formatting follows distance boundaries', () {
    const units = UnitSettings();
    expect(formatDistance(0, units), '0 м');
    expect(formatDistance(999, units), '999 м');
    expect(formatDistance(1000, units), '1,00 км');
    expect(formatDistance(10000, units), '10,0 км');
    expect(formatDistance(100000, units), '100 км');
    expect(formatDistance(1.25, units, precisionOverride: 1), '1,3 м');
  });

  test('requested distance formats switch at their specified boundaries', () {
    String format(double meters, DistanceUnit unit) => formatDistance(meters, UnitSettings(distance: unit));
    expect(format(527 * .3048, DistanceUnit.imperial), '527 ft');
    expect(format(528 * .3048, DistanceUnit.imperial), '0,10 mi');
    expect(format(185, DistanceUnit.nautical), '185 м');
    expect(format(186, DistanceUnit.nautical), '0,10 NM');
    for (final unit in [DistanceUnit.metricAuto, DistanceUnit.imperial, DistanceUnit.nautical]) {
      final config = SettingsConfig(units: UnitSettings(distance: unit));
      expect(SettingsConfig.fromJson(config.toJson()).units.distance, unit);
    }
    expect(SettingsConfig.fromJson({'units': {'distance': 'invalid'}}).units.distance, DistanceUnit.metricAuto);
    expect(SettingsConfig.fromJson({}).units.distance, DistanceUnit.metricAuto);
  });

  test('formats all supported units and languages', () {
    expect(formatDistance(1, const UnitSettings(distance: DistanceUnit.feet)), '3,3 фут');
    expect(formatDistance(1609.344, const UnitSettings(distance: DistanceUnit.miles)), '1,00 миль');
    expect(formatDistance(1000, const UnitSettings(distance: DistanceUnit.kilometers), languageCode: 'en'), '1.00 km');
    expect(formatDistance(double.nan, const UnitSettings()), '—');
  });

  test('reference distance formats convert measurements and round-trip their settings', () {
    for (final unit in DistanceUnit.values) {
      final settings = SettingsConfig(units: UnitSettings(distance: unit));
      expect(SettingsConfig.fromJson(settings.toJson()).units.distance, unit);
      expect(formatDistance(100, settings.units), isNot('—'));
    }
    expect(formatDistance(1609.344, const UnitSettings(distance: DistanceUnit.englishFeetMiles)), '1,00 mi');
    expect(formatDistance(1852, const UnitSettings(distance: DistanceUnit.nauticalMeters)), '1,00 nmi');
    expect(formatDistance(20.1168, const UnitSettings(distance: DistanceUnit.englishChains)), '1,00 ch');
    expect(formatDistance(100, const UnitSettings(distance: DistanceUnit.englishMetersMiles)), '100,0 м');
    expect(formatElevation(30.48, const UnitSettings(distance: DistanceUnit.metricFeetAltitude)), '100,0 ft');
    expect(formatElevation(-10, const UnitSettings(distance: DistanceUnit.englishMetricAltitude)), '-10,0 м');
  });

  test('area formats convert square metres and preserve each selection', () {
    expect(formatArea(0, AreaUnit.metric), '0 м²');
    expect(formatArea(999999, AreaUnit.metric), '999999 м²');
    expect(formatArea(1000000, AreaUnit.metric), '1,00 км²');
    expect(formatArea(100, AreaUnit.metricAres), '1,00 а');
    expect(formatArea(10000, AreaUnit.metricHectares), '1,00 га');
    expect(formatArea(4046.8564224, AreaUnit.english), '1,00 acre');
    expect(formatArea(.83612736, AreaUnit.englishYards), '1,00 yd²');
    expect(formatArea(3429904, AreaUnit.nauticalMetric), '1,00 nmi²');
    expect(formatArea(.09290304, AreaUnit.nauticalFeet), '1 ft²');
    expect(formatArea(-1, AreaUnit.metric), '—');
    expect(formatArea(double.nan, AreaUnit.metric), '—');
    expect(formatArea(1000000, AreaUnit.metric, languageCode: 'en'), '1.00 km²');
    for (final unit in AreaUnit.values) {
      final config = SettingsConfig(units: UnitSettings(area: unit));
      expect(SettingsConfig.fromJson(config.toJson()).units.area, unit);
    }
    expect(SettingsConfig.fromJson({}).units.area, AreaUnit.metric);
    expect(SettingsConfig.fromJson({'units': {'area': 'invalid'}}).units.area, AreaUnit.metric);
  });

  test('normalizes bearings and avoids displaying rounded 360', () {
    expect(formatBearing(359.99, const UnitSettings()), '0.0°');
    expect(formatBearing(-90, const UnitSettings()), '270.0°');
    expect(formatBearing(360, const UnitSettings(bearingPrecision: 0)), '0°');
    expect(formatBearing(90, const UnitSettings(bearing: BearingUnit.gradians, bearingPrecision: 0)), '100 gon');
    expect(formatBearing(180, const UnitSettings(bearing: BearingUnit.mils, bearingPrecision: 0)), '3200 mil');
  });

  test('formats every reference bearing system at representative directions', () {
    String format(double value, BearingUnit unit, [int precision = 1]) =>
        formatBearing(value, UnitSettings(bearing: unit, bearingPrecision: precision));
    expect(format(225, BearingUnit.degreesSigned), '-135.0°');
    expect(format(180, BearingUnit.degreesSigned), '180.0°');
    expect(format(359.99, BearingUnit.degreesSigned), '0.0°');
    expect(format(225, BearingUnit.quadrants), 'Ю 45.0° З');
    expect(format(45, BearingUnit.quadrants), 'С 45.0° В');
    expect(formatBearing(135, const UnitSettings(bearing: BearingUnit.quadrants), languageCode: 'en'), 'S 45.0° E');
    expect(format(225, BearingUnit.gradiansSigned), '-150.0 gon');
    expect(format(180, BearingUnit.milsExact, 3), '3141.593 mil');
    expect(format(90, BearingUnit.mils), '1600.0 mil');
    expect(format(90, BearingUnit.milsWarsaw), '1500.0 mil');
    expect(format(90, BearingUnit.milsSwedish), '1575.0 mil');
    for (final unit in BearingUnit.values) {
      final settings = SettingsConfig(units: UnitSettings(bearing: unit));
      expect(SettingsConfig.fromJson(settings.toJson()).units.bearing, unit);
      expect(formatBearing(double.nan, settings.units), '—');
    }
    expect(
      SettingsConfig.fromJson({
        'units': {'bearing': 'mils'},
      }).units.bearing,
      BearingUnit.mils,
    );
  });

  test('identical coordinates and configurable radius are handled', () {
    expect(distanceMeters(48, 37, 48, 37), 0);
    final a = distanceMeters(0, 0, 0, 1);
    final b = distanceMeters(0, 0, 0, 1, earthRadiusMeters: 6500000);
    expect(b / a, closeTo(6500000 / 6371000, 1e-10));
  });
}
