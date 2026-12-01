import 'dart:math' as math;

export 'coordinate_format.dart';

import '../settings/settings_model.dart';
import '../geo/wmm.dart';
import 'sk42.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'coordinate_format.dart';

/// Formatted coordinates share one conversion for display and clipboard.
class FormattedLocation {
  const FormattedLocation({required this.copyText, required this.lines});
  final String copyText;
  final List<String> lines;
}

FormattedLocation formatLocation(LatLng point, LocationFormat format, {int? precision}) {
  final value = formatMapCoordinates(point.latitude, point.longitude, format.legacyId, precision: precision);
  return FormattedLocation(copyText: value, lines: formatCoordinateLines(value, format.legacyId));
}

const double _earthRadiusMeters = 6371000;

double _degToRad(double deg) => deg * math.pi / 180;
double _radToDeg(double rad) => rad * 180 / math.pi;

/// Great-circle distance between two points, in meters (haversine formula).
double distanceMeters(
  double lat1,
  double lng1,
  double lat2,
  double lng2, {
  double earthRadiusMeters = _earthRadiusMeters,
}) {
  final dLat = _degToRad(lat2 - lat1);
  final dLng = _degToRad(lng2 - lng1);
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_degToRad(lat1)) * math.cos(_degToRad(lat2)) * math.sin(dLng / 2) * math.sin(dLng / 2);
  final safe = a.clamp(0.0, 1.0);
  final c = 2 * math.atan2(math.sqrt(safe), math.sqrt(1 - safe));
  return earthRadiusMeters * c;
}

/// Initial compass bearing (0-360, 0 = north) from point 1 to point 2.
double bearingDegrees(double lat1, double lng1, double lat2, double lng2) {
  final phi1 = _degToRad(lat1);
  final phi2 = _degToRad(lat2);
  final dLng = _degToRad(lng2 - lng1);
  final y = math.sin(dLng) * math.cos(phi2);
  final x = math.cos(phi1) * math.sin(phi2) - math.sin(phi1) * math.cos(phi2) * math.cos(dLng);
  final theta = math.atan2(y, x);
  return (_radToDeg(theta) + 360) % 360;
}

/// Converts a true bearing using the north reference at its origin.
double bearingFromNorth(double bearing, double latitude, double longitude, NorthReference reference,
    {String coordinateSystem = 'wgs84', DateTime? time}) {
  if (reference == NorthReference.trueNorth) return (bearing % 360 + 360) % 360;
  var offset = 0.0;
  if (reference == NorthReference.magneticNorth) {
    offset = magneticDeclination(latitude, longitude, decimalYear: decimalYear((time ?? DateTime.now()).toUtc()));
  } else if (coordinateSystem == 'sk42') {
    offset = sk42Convergence(latitude, longitude);
  } else if (coordinateSystem == 'utm' || coordinateSystem == 'mgrs') {
    var zone = ((longitude + 180) / 6).floor() + 1;
    zone = zone.clamp(1, 60);
    if (latitude >= 56 && latitude < 64 && longitude >= 3 && longitude < 12) zone = 32;
    if (latitude >= 72 && latitude < 84) {
      if (longitude >= 0 && longitude < 9) zone = 31;
      if (longitude >= 9 && longitude < 21) zone = 33;
      if (longitude >= 21 && longitude < 33) zone = 35;
      if (longitude >= 33 && longitude < 42) zone = 37;
    }
    final delta = _degToRad(longitude - (zone * 6 - 183));
    offset = _radToDeg(math.atan(math.tan(delta) * math.sin(_degToRad(latitude))));
  }
  return ((bearing - offset) % 360 + 360) % 360;
}

/// Converts sensor pressure from hectopascals without modifying the stored value.
String formatPressure(double hectopascals, PressureUnit unit, {int precision = 1, String languageCode = 'ru'}) {
  if (!hectopascals.isFinite || hectopascals < 0) return '—';
  final russian = languageCode == 'ru';
  final (value, suffix) = switch (unit) {
    PressureUnit.hectopascals => (hectopascals, russian ? 'гПа' : 'hPa'),
    PressureUnit.millimetersMercury => (hectopascals * 0.750061683, russian ? 'мм рт. ст.' : 'mmHg'),
    PressureUnit.inchesMercury => (hectopascals * 0.029529983, russian ? 'дюйм рт. ст.' : 'inHg'),
  };
  return '${value.toStringAsFixed(precision.clamp(0, 3))} $suffix';
}

/// Formats signed rise/run expressed in percent; the underlying value remains SI-independent.
String formatSlope(double percent, SlopeUnit unit, {int precision = 1}) {
  if (!percent.isFinite) return '—';
  final digits = precision.clamp(0, 3);
  if (unit == SlopeUnit.glideRatio) {
    if (percent == 0) return '—';
    return '${(100 / percent).toStringAsFixed(digits)}:1';
  }
  final radians = math.atan(percent / 100);
  final (value, suffix) = switch (unit) {
    SlopeUnit.percent => (percent, '%'),
    SlopeUnit.degrees => (radians * 180 / math.pi, '°'),
    SlopeUnit.milsExact => (radians * 1000, ' mil'),
    SlopeUnit.milsNato => (radians * 6400 / (2 * math.pi), ' mil'),
    SlopeUnit.milsWarsaw => (radians * 6000 / (2 * math.pi), ' mil'),
    SlopeUnit.milsSwedish => (radians * 6300 / (2 * math.pi), ' mil'),
    SlopeUnit.glideRatio => throw StateError('Handled above'),
  };
  return '${value.toStringAsFixed(digits)}$suffix';
}

/// Formats a geodesic distance without changing its SI value.
String formatDistance(double meters, UnitSettings units, {String languageCode = 'ru', int? precisionOverride}) {
  if (!meters.isFinite || meters < 0) return '—';
  final russian = languageCode == 'ru';
  final unit = units.distance;
  int adaptive(double value) => value < 10 ? 2 : value < 100 ? 1 : 0;
  const foot = 0.3048;
  const yard = 0.9144;
  const chain = 20.1168;
  const mile = 1609.344;
  const nauticalMile = 1852.0;
  final (value, precision, suffix) = switch (unit) {
    DistanceUnit.metricAuto || DistanceUnit.metricFeetAltitude when meters < 1000 =>
      (meters, precisionOverride ?? 0, russian ? 'м' : 'm'),
    DistanceUnit.metricAuto || DistanceUnit.metricFeetAltitude =>
      (meters / 1000, precisionOverride ?? adaptive(meters / 1000), russian ? 'км' : 'km'),
    DistanceUnit.imperial when meters / foot < 528 => (meters / foot, precisionOverride ?? 0, 'ft'),
    DistanceUnit.imperial => (meters / mile, precisionOverride ?? adaptive(meters / mile), 'mi'),
    DistanceUnit.nautical when meters < 185.2 => (meters, precisionOverride ?? 0, russian ? 'м' : 'm'),
    DistanceUnit.nautical => (meters / nauticalMile, precisionOverride ?? adaptive(meters / nauticalMile), 'NM'),
    DistanceUnit.englishFeetMiles when meters < mile => (meters / foot, units.shortPrecision, 'ft'),
    DistanceUnit.englishDecimalMiles when meters < mile / 10 => (meters / foot, units.shortPrecision, 'ft'),
    DistanceUnit.englishFeetYardsMiles || DistanceUnit.englishMetricAltitude || DistanceUnit.englishChains
        when meters < yard * 10 => (meters / foot, units.shortPrecision, 'ft'),
    DistanceUnit.englishFeetYardsMiles || DistanceUnit.englishMetricAltitude when meters < mile =>
      (meters / yard, units.shortPrecision, 'yd'),
    DistanceUnit.englishChains when meters < chain => (meters / yard, units.shortPrecision, 'yd'),
    DistanceUnit.englishChains when meters < mile => (meters / chain, units.longPrecision, 'ch'),
    DistanceUnit.englishMetersMiles when meters < mile => (meters, units.shortPrecision, russian ? 'м' : 'm'),
    DistanceUnit.englishFeetMiles || DistanceUnit.englishDecimalMiles || DistanceUnit.englishFeetYardsMiles ||
    DistanceUnit.englishMetricAltitude || DistanceUnit.englishChains || DistanceUnit.englishMetersMiles =>
      (meters / mile, units.longPrecision, 'mi'),
    DistanceUnit.nauticalMeters when meters < nauticalMile => (meters, units.shortPrecision, russian ? 'м' : 'm'),
    DistanceUnit.nauticalFeet when meters < nauticalMile => (meters / foot, units.shortPrecision, 'ft'),
    DistanceUnit.nauticalMeters || DistanceUnit.nauticalFeet => (meters / nauticalMile, units.longPrecision, 'nmi'),
    DistanceUnit.kilometers => (meters / 1000, units.longPrecision, russian ? 'км' : 'km'),
    DistanceUnit.feet => (meters / foot, units.shortPrecision, russian ? 'фут' : 'ft'),
    DistanceUnit.miles => (meters / mile, units.longPrecision, russian ? 'миль' : 'mi'),
  };
  final number = value.toStringAsFixed(precision);
  return '${russian ? number.replaceAll('.', ',') : number} $suffix';
}

/// Formats an area kept internally in square metres.
String formatArea(double squareMeters, AreaUnit unit, {String languageCode = 'ru'}) {
  if (!squareMeters.isFinite || squareMeters < 0) return '—';
  const acre = 4046.8564224;
  const squareMile = 2589988.110336;
  const squareNauticalMile = 3429904.0;
  final russian = languageCode == 'ru';
  final squareMetre = russian ? 'м²' : 'm²';
  final squareKilometre = russian ? 'км²' : 'km²';
  final (value, digits, suffix) = switch (unit) {
    AreaUnit.metric || AreaUnit.metricAres || AreaUnit.metricHectares when squareMeters >= 1000000 =>
      (squareMeters / 1000000, 2, squareKilometre),
    AreaUnit.metricHectares when squareMeters >= 10000 => (squareMeters / 10000, 2, russian ? 'га' : 'ha'),
    AreaUnit.metricAres || AreaUnit.metricHectares when squareMeters >= 100 =>
      (squareMeters / 100, 2, russian ? 'а' : 'a'),
    AreaUnit.metric || AreaUnit.metricAres || AreaUnit.metricHectares => (squareMeters, 0, squareMetre),
    AreaUnit.english || AreaUnit.englishYards when squareMeters >= squareMile =>
      (squareMeters / squareMile, 2, 'mi²'),
    AreaUnit.english || AreaUnit.englishYards when squareMeters >= acre => (squareMeters / acre, 2, 'acre'),
    AreaUnit.englishYards when squareMeters >= .83612736 => (squareMeters / .83612736, 2, 'yd²'),
    AreaUnit.english || AreaUnit.englishYards => (squareMeters / .09290304, 0, 'ft²'),
    AreaUnit.nauticalMetric || AreaUnit.nauticalFeet when squareMeters >= squareNauticalMile =>
      (squareMeters / squareNauticalMile, 2, 'nmi²'),
    AreaUnit.nauticalMetric => (squareMeters, 0, squareMetre),
    AreaUnit.nauticalFeet => (squareMeters / .09290304, 0, 'ft²'),
  };
  final number = value.toStringAsFixed(digits);
  return '${russian ? number.replaceAll('.', ',') : number} $suffix';
}

/// Height is stored in metres independently of its presentation.
String formatElevation(double meters, UnitSettings units, {String languageCode = 'ru'}) {
  if (!meters.isFinite) return '—';
  final useFeet = switch (units.distance) {
    DistanceUnit.imperial || DistanceUnit.metricFeetAltitude || DistanceUnit.englishFeetMiles || DistanceUnit.englishDecimalMiles ||
    DistanceUnit.englishFeetYardsMiles || DistanceUnit.englishChains || DistanceUnit.nauticalFeet => true,
    _ => false,
  };
  final value = useFeet ? meters / 0.3048 : meters;
  final number = value.toStringAsFixed(units.shortPrecision);
  final suffix = useFeet ? 'ft' : (languageCode == 'ru' ? 'м' : 'm');
  return '${languageCode == 'ru' ? number.replaceAll('.', ',') : number} $suffix';
}

/// Formats a clockwise bearing from north without changing the underlying angle.
String formatBearing(double degrees, UnitSettings units, {String languageCode = 'ru'}) {
  if (!degrees.isFinite) return '—';
  final normalized = (degrees % 360 + 360) % 360;
  final precision = units.bearingPrecision;
  if (units.bearing == BearingUnit.quadrants) {
    final north = normalized <= 90 || normalized >= 270;
    final east = normalized <= 180;
    final angle = north ? (east ? normalized : 360 - normalized) : (east ? 180 - normalized : normalized - 180);
    final russian = languageCode == 'ru';
    final first = north ? (russian ? 'С' : 'N') : (russian ? 'Ю' : 'S');
    final second = east ? (russian ? 'В' : 'E') : (russian ? 'З' : 'W');
    return '$first ${angle.toStringAsFixed(precision)}° $second';
  }
  final (turn, suffix, signed) = switch (units.bearing) {
    BearingUnit.degrees => (360.0, '°', false),
    BearingUnit.degreesSigned => (360.0, '°', true),
    BearingUnit.gradians => (400.0, ' gon', false),
    BearingUnit.gradiansSigned => (400.0, ' gon', true),
    BearingUnit.milsExact => (2000 * math.pi, ' mil', false),
    BearingUnit.mils => (6400.0, ' mil', false),
    BearingUnit.milsWarsaw => (6000.0, ' mil', false),
    BearingUnit.milsSwedish => (6300.0, ' mil', false),
    BearingUnit.quadrants => throw StateError('Quadrant bearing already formatted'),
  };
  var value = normalized * turn / 360;
  if (signed && value > turn / 2) value -= turn;
  var rounded = double.parse(value.toStringAsFixed(precision));
  if (!signed && rounded >= turn) rounded = 0;
  if (rounded == 0) rounded = 0; // Avoid a negative zero at north.
  return '${rounded.toStringAsFixed(precision)}$suffix';
}
