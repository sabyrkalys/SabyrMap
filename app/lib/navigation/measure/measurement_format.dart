import '../../map/geo_utils.dart';
import '../../settings/settings_model.dart';

/// Metric auto keeps short precision below ten metres and long precision for
/// kilometres. A non-breaking narrow space joins the value and unit.
String formatMeasurementDistance(double meters, UnitSettings units, {String languageCode = 'ru'}) {
  final precision = switch (units.distance) {
    DistanceUnit.metricAuto || DistanceUnit.metricFeetAltitude when meters < 10 => units.shortPrecision,
    DistanceUnit.metricAuto || DistanceUnit.metricFeetAltitude => meters < 1000 ? 0 : units.longPrecision,
    DistanceUnit.imperial => meters / .3048 < 528 ? 0 : units.longPrecision,
    DistanceUnit.nautical => meters < 185.2 ? 0 : units.longPrecision,
    _ => null,
  };
  final text = formatDistance(meters, units, languageCode: languageCode, precisionOverride: precision);
  final separator = text.lastIndexOf(' ');
  return separator < 0 ? text : '${text.substring(0, separator)}\u202f${text.substring(separator + 1)}';
}
