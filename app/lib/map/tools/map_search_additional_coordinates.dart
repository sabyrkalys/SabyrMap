import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;
import 'dart:math' as math;

import '../../settings/settings_model.dart';
import '../../waypoints/waypoint_dialog/coords_system.dart';
import '../sk42.dart';
import 'map_search_coordinates.dart';

const _geohashAlphabet = '0123456789bcdefghjkmnpqrstuvwxyz';
const _plusAlphabet = '23456789CFGHJMPQRVWX';

LatLng? parseAdditionalMapCoordinates(String input, LocationFormat format) {
  final text = input.trim();
  switch (format) {
    case LocationFormat.pulkovo42D:
    case LocationFormat.pulkovo42Dm:
    case LocationFormat.pulkovo42Dms:
      final point = parseMapSearchCoordinates(text, CoordsSystem.wgs84);
      if (point == null) return null;
      final (lat, lon) = fromSk42Geographic(point.latitude, point.longitude);
      return _valid(lat, lon);
    case LocationFormat.geoUri:
      final match = RegExp(
        r'^geo:([+-]?\d+(?:\.\d+)?),([+-]?\d+(?:\.\d+)?)(?:,[+-]?\d+(?:\.\d+)?)?(?:;u=\d+(?:\.\d+)?)?$',
        caseSensitive: false,
      ).firstMatch(text);
      return match == null ? null : _valid(double.parse(match[1]!), double.parse(match[2]!));
    case LocationFormat.geohash:
      return _geohash(text.toLowerCase());
    case LocationFormat.openLocationCode:
      return _plusCode(text.toUpperCase());
    case LocationFormat.maidenhead:
      return _maidenhead(text.toUpperCase().replaceAll(RegExp(r'\s+'), ''));
    case LocationFormat.pseudoMercator:
    case LocationFormat.worldMercator:
      return _mercator(text, format == LocationFormat.worldMercator);
    default:
      return null;
  }
}

LatLng? _valid(double lat, double lon) =>
    lat.isFinite && lon.isFinite && lat.abs() <= 90 && lon.abs() <= 180 ? LatLng(lat, lon) : null;

LatLng? _geohash(String code) {
  if (code.isEmpty || code.length > 12) return null;
  var south = -90.0, north = 90.0, west = -180.0, east = 180.0;
  var longitude = true;
  for (final char in code.split('')) {
    final value = _geohashAlphabet.indexOf(char);
    if (value < 0) return null;
    for (var mask = 16; mask > 0; mask >>= 1) {
      final upper = value & mask != 0;
      if (longitude) {
        final mid = (west + east) / 2;
        if (upper) {
          west = mid;
        } else {
          east = mid;
        }
      } else {
        final mid = (south + north) / 2;
        if (upper) {
          south = mid;
        } else {
          north = mid;
        }
      }
      longitude = !longitude;
    }
  }
  return _valid((south + north) / 2, (west + east) / 2);
}

LatLng? _plusCode(String code) {
  // Full, unpadded codes, including the codes formatted by the map.
  if (!RegExp(r'^[23456789CFGHJMPQRVWX]{8}\+(?:[23456789CFGHJMPQRVWX]{2,7})?$').hasMatch(code)) return null;
  final chars = code.replaceFirst('+', '');
  var lat = -90.0, lon = -180.0, latStep = 400.0, lonStep = 400.0;
  for (var i = 0; i < chars.length; i += 2) {
    if (i >= 10) break;
    latStep /= 20;
    lonStep /= 20;
    lat += _plusAlphabet.indexOf(chars[i]) * latStep;
    lon += _plusAlphabet.indexOf(chars[i + 1]) * lonStep;
  }
  for (var i = 10; i < chars.length; i++) {
    final value = _plusAlphabet.indexOf(chars[i]);
    latStep /= 5;
    lonStep /= 4;
    lat += (value ~/ 4) * latStep;
    lon += (value % 4) * lonStep;
  }
  return _valid(lat + latStep / 2, lon + lonStep / 2);
}

LatLng? _maidenhead(String code) {
  if (!RegExp(r'^[A-R]{2}(?:\d{2}(?:[A-X]{2}(?:\d{2}(?:[A-X]{2})?)?)?)?$').hasMatch(code)) return null;
  var lat = -90.0, lon = -180.0, latStep = 180.0, lonStep = 360.0;
  const divisions = [18, 10, 24, 10, 24];
  for (var pair = 0; pair < code.length ~/ 2; pair++) {
    latStep /= divisions[pair];
    lonStep /= divisions[pair];
    final base = pair.isEven ? 65 : 48;
    lon += (code.codeUnitAt(pair * 2) - base) * lonStep;
    lat += (code.codeUnitAt(pair * 2 + 1) - base) * latStep;
  }
  return _valid(lat + latStep / 2, lon + lonStep / 2);
}

LatLng? _mercator(String text, bool ellipsoid) {
  final value = text.toUpperCase();
  final directions = RegExp(r'^(\d+(?:[.,]\d+)?)\s*([EW])\s+(\d+(?:[.,]\d+)?)\s*([NS])$').firstMatch(value);
  final pair = RegExp(
    r'^(?:X\s*=\s*)?([+-]?\d+(?:[.,]\d+)?)\s+[;,]?\s*(?:Y\s*=\s*)?([+-]?\d+(?:[.,]\d+)?)$',
  ).firstMatch(value);
  final x = directions == null
      ? double.tryParse(pair?[1]?.replaceAll(',', '.') ?? '')
      : double.parse(directions[1]!.replaceAll(',', '.')) * (directions[2] == 'W' ? -1 : 1);
  final y = directions == null
      ? double.tryParse(pair?[2]?.replaceAll(',', '.') ?? '')
      : double.parse(directions[3]!.replaceAll(',', '.')) * (directions[4] == 'S' ? -1 : 1);
  if (x == null || y == null || !x.isFinite || !y.isFinite || x.abs() > 20037508.5) return null;
  const radius = 6378137.0;
  const eccentricity = 0.08181919084262149;
  final t = math.exp(-y / radius);
  var phi = math.pi / 2 - 2 * math.atan(t);
  if (ellipsoid) {
    for (var i = 0; i < 8; i++) {
      final correction = eccentricity * math.sin(phi);
      final ratio = math.pow((1 - correction) / (1 + correction), eccentricity / 2);
      phi = math.pi / 2 - 2 * math.atan(t * ratio);
    }
  }
  final latitude = phi * 180 / math.pi;
  if (!ellipsoid && latitude.abs() > 85.051135) return null;
  final longitude = x / radius * 180 / math.pi;
  return _valid(latitude, longitude.clamp(-180.0, 180.0));
}
