import 'dart:math' as math;

import 'package:mgrs_dart/mgrs_dart.dart';
import 'package:proj4dart/proj4dart.dart' as proj;

import 'sk42.dart';
import 'tools/crs_definition.dart';

/// Stable persisted IDs for formats implemented by [formatMapCoordinates].
const supportedCoordinateFormats = <String>{
  'pulkovo42_d',
  'pulkovo42_dm',
  'pulkovo42_dms',
  'utm',
  'mgrs',
  'open_location_code',
  'wgs84',
  'wgs84_dm',
  'wgs84_dms',
  'sk42',
  'geo_uri',
  'geohash',
  'maidenhead',
  'world_mercator',
  'pseudo_mercator',
};

String formatMapCoordinates(double latitude, double longitude, String format, {int? precision, CrsDefinition? crs}) {
  if (format == 'pulkovo42_dd') format = 'pulkovo42_d'; // Legacy geographic grid ID.
  if (crs != null) {
    if (crs.id != format) return '—';
    final value = crs.project(latitude, longitude);
    if (value == null) return '—';
    return 'X = ${crs.formatValue(value.first)}  Y = ${crs.formatValue(value.second)}';
  }
  // A missing custom definition must never be displayed as WGS84.
  if (!supportedCoordinateFormats.contains(format)) return '—';
  switch (format) {
    case 'sk42':
      final p = toSk42(latitude, longitude);
      return 'X = ${p.x.round()}  Y = ${p.y.round()}';
    case 'pulkovo42_d':
    case 'pulkovo42_dm':
    case 'pulkovo42_dms':
      final (lat, lon) = toSk42Geographic(latitude, longitude);
      if (format == 'pulkovo42_d') return '${_decimal(lat, true, precision)} ${_decimal(lon, false, precision)}';
      final seconds = format == 'pulkovo42_dms';
      return '${_angle(lat, true, seconds, precision)} ${_angle(lon, false, seconds, precision)}';
    case 'wgs84_dm':
      return '${_angle(latitude, true, false, precision)} ${_angle(longitude, false, false, precision)}';
    case 'wgs84_dms':
      return '${_angle(latitude, true, true, precision)} ${_angle(longitude, false, true, precision)}';
    case 'utm':
      if (latitude < -80 || latitude > 84) return '—';
      final zone = _utmZone(latitude, longitude);
      final name = 'sabyr-utm-$zone-${latitude < 0 ? 's' : 'n'}';
      final target =
          proj.Projection.get(name) ??
          proj.Projection.add(
            name,
            '+proj=utm +zone=$zone ${latitude < 0 ? '+south' : ''} +datum=WGS84 +units=m +no_defs',
          );
      final point = proj.Projection.get('EPSG:4326')!.transform(target, proj.Point(x: longitude, y: latitude));
      const bands = 'CDEFGHJKLMNPQRSTUVWX';
      final band = bands[((latitude + 80) / 8).floor().clamp(0, bands.length - 1)];
      return '$zone$band  ${point.x.round()}  ${point.y.round()}';
    case 'mgrs':
      if (latitude < -80 || latitude > 84) return '—';
      final value = Mgrs.forward([longitude, latitude], 5);
      final parts = RegExp(r'^(\d{1,2}[C-HJ-NP-X])([A-HJ-NP-Z]{2})(\d{5})(\d{5})$').firstMatch(value);
      if (parts == null) return value;
      return '${parts[1]}  ${parts[2]}  ${parts[3]}  ${parts[4]}';
    case 'open_location_code':
      return _openLocationCode(latitude, longitude);
    case 'geo_uri':
      return 'geo:${latitude.toStringAsFixed(7)},${longitude.toStringAsFixed(7)}';
    case 'geohash':
      return _geohash(latitude, longitude);
    case 'maidenhead':
      return _maidenhead(latitude, longitude);
    case 'world_mercator':
    case 'pseudo_mercator':
      const radius = 6378137.0;
      if (latitude.abs() >= 90 || (format == 'pseudo_mercator' && latitude.abs() > 85.05112878)) return '—';
      final lat = latitude * math.pi / 180;
      final x = radius * longitude * math.pi / 180;
      final sinLat = math.sin(lat);
      final eccentricity = format == 'world_mercator' ? 0.08181919084262149 : 0.0;
      final y =
          radius *
          (math.log(math.tan(math.pi / 4 + lat / 2)) -
              eccentricity / 2 * math.log((1 + eccentricity * sinLat) / (1 - eccentricity * sinLat)));
      if (format == 'world_mercator') {
        return '${x.abs().round()} ${x < 0 ? 'W' : 'E'}  ${y.abs().round()} ${y < 0 ? 'S' : 'N'}';
      }
      return 'X = ${x.round()}  Y = ${y.round()}';
    default:
      return '${_decimal(latitude, true, precision)} ${_decimal(longitude, false, precision)}';
  }
}

String _decimal(double value, bool latitude, int? precision) {
  final hemisphere = latitude ? (value < 0 ? 'S' : 'N') : (value < 0 ? 'W' : 'E');
  return '${value.abs().toStringAsFixed((precision ?? 6).clamp(0, 8))}° $hemisphere';
}

String _angle(double value, bool latitude, bool seconds, int? precision) {
  final hemisphere = latitude ? (value < 0 ? 'S' : 'N') : (value < 0 ? 'W' : 'E');
  final digits = (precision ?? (seconds ? 2 : 3)).clamp(0, 8);
  final factor = math.pow(10, digits).toInt();
  if (!seconds) {
    final units = (value.abs() * 60 * factor).round();
    final degree = units ~/ (60 * factor);
    final minute = (units % (60 * factor)) / factor;
    final width = digits == 0 ? 2 : digits + 3;
    return '$degree°${minute.toStringAsFixed(digits).padLeft(width, '0')}′ $hemisphere';
  }
  final units = (value.abs() * 3600 * factor).round();
  final degree = units ~/ (3600 * factor);
  final minute = (units % (3600 * factor)) ~/ (60 * factor);
  final second = (units % (60 * factor)) / factor;
  final width = digits == 0 ? 2 : digits + 3;
  return '$degree°${minute.toString().padLeft(2, '0')}′${second.toStringAsFixed(digits).padLeft(width, '0')}″ $hemisphere';
}

String _geohash(double latitude, double longitude) {
  const alphabet = '0123456789bcdefghjkmnpqrstuvwxyz';
  var minLat = -90.0, maxLat = 90.0, minLon = -180.0, maxLon = 180.0;
  var bits = 0, value = 0;
  var even = true;
  final out = StringBuffer();
  while (out.length < 8) {
    if (even) {
      final mid = (minLon + maxLon) / 2;
      value = (value << 1) | (longitude >= mid ? 1 : 0);
      if (longitude >= mid) {
        minLon = mid;
      } else {
        maxLon = mid;
      }
    } else {
      final mid = (minLat + maxLat) / 2;
      value = (value << 1) | (latitude >= mid ? 1 : 0);
      if (latitude >= mid) {
        minLat = mid;
      } else {
        maxLat = mid;
      }
    }
    even = !even;
    if (++bits == 5) {
      out.write(alphabet[value]);
      bits = 0;
      value = 0;
    }
  }
  return out.toString();
}

String _maidenhead(double latitude, double longitude) {
  var x = (longitude + 180).clamp(0.0, 359.999999999);
  var y = (latitude + 90).clamp(0.0, 179.999999999);
  final a = x ~/ 20, b = y ~/ 10;
  x -= a * 20;
  y -= b * 10;
  final c = x ~/ 2, d = y.floor();
  x -= c * 2;
  y -= d;
  x *= 12;
  y *= 24;
  final e = x.floor(), f = y.floor();
  x = (x - e) * 10;
  y = (y - f) * 10;
  final g = x.floor(), h = y.floor();
  x = (x - g) * 24;
  y = (y - h) * 24;
  return '${String.fromCharCode(65 + a)}${String.fromCharCode(65 + b)}$c$d'
      '${String.fromCharCode(65 + e)}${String.fromCharCode(65 + f)}$g$h '
      '${String.fromCharCode(65 + x.floor())}${String.fromCharCode(65 + y.floor())}';
}

int _utmZone(double lat, double lon) {
  var zone = ((lon + 180) / 6).floor() + 1;
  zone = zone.clamp(1, 60);
  if (lat >= 56 && lat < 64 && lon >= 3 && lon < 12) return 32;
  if (lat >= 72 && lat < 84) {
    if (lon >= 0 && lon < 9) return 31;
    if (lon >= 9 && lon < 21) return 33;
    if (lon >= 21 && lon < 33) return 35;
    if (lon >= 33 && lon < 42) return 37;
  }
  return zone;
}

String _openLocationCode(double latitude, double longitude) {
  const alphabet = '23456789CFGHJMPQRVWX';
  // Quantize before adding the origin and use integer pair cells. Repeated
  // floating-point subtraction can move an exact boundary into the prior cell.
  const latPrecision = 25000000, lonPrecision = 8192000;
  var lat = ((latitude.clamp(-90.0, 90.0) * latPrecision).floor() + 90 * latPrecision)
      .clamp(0, 180 * latPrecision - 1) ~/ 3125;
  var lon = ((longitude * lonPrecision).floor() + 180 * lonPrecision) % (360 * lonPrecision) ~/ 1024;
  final out = StringBuffer();
  for (final resolution in [160000, 8000, 400, 20, 1]) {
    final a = lat ~/ resolution, b = lon ~/ resolution;
    out.write(alphabet[a]);
    out.write(alphabet[b]);
    lat %= resolution;
    lon %= resolution;
    if (out.length == 8) out.write('+');
  }
  return out.toString();
}

/// Splits a formatted coordinate into its natural components for compact displays.
/// Formats that represent a single code remain one line.
List<String> formatCoordinateLines(String formatted, String format) {
  if (formatted.startsWith('X = ') || format == 'sk42' || format == 'pseudo_mercator' || format == 'world_mercator') {
    return formatted.split('  ');
  }
  if (format == 'mgrs') {
    final parts = formatted.split('  ');
    return parts.length == 4 ? ['${parts[0]} ${parts[1]}', '${parts[2]} ${parts[3]}'] : [formatted];
  }
  if (format == 'utm') {
    final parts = formatted.split('  ');
    return parts.length == 3 ? ['${parts[0]}  ${parts[1]}', parts[2]] : [formatted];
  }
  if (format.startsWith('wgs84') || format.startsWith('pulkovo42')) {
    final match = RegExp(r'(?<=[NS]) ').firstMatch(formatted);
    if (match != null) return [formatted.substring(0, match.start), formatted.substring(match.end)];
  }
  return [formatted];
}
