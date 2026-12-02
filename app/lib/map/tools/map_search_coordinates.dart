import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import '../../landmarks/import_export/utils/coord_parser.dart';
import '../../waypoints/waypoint_dialog/coords_system.dart';

final _decimalPair = RegExp(r'^([+-]?\d+(?:[.,]\d+)?)\s*[\s;]\s*([+-]?\d+(?:[.,]\d+)?)$');
final _sk42Pair = RegExp(
  r'^(?:X\s*=\s*)?([+-]?\d+(?:[.,]\d+)?)(?:\s+|\s*[;,]\s*)(?:Y\s*=\s*)?([+-]?\d+(?:[.,]\d+)?)$',
  caseSensitive: false,
);

/// Accepts coordinates copied from the map, or a pair entered manually.
LatLng? parseMapSearchCoordinates(String input, CoordsSystem system) {
  final text = input.trim();
  if (system == CoordsSystem.sk42) {
    final parts = _sk42Pair.firstMatch(text);
    if (parts == null) return null;
    final x = double.parse(parts[1]!.replaceAll(',', '.'));
    final y = double.parse(parts[2]!.replaceAll(',', '.'));
    final result = CoordinatesResult(system: system, x: x, y: y);
    if (!result.isValid) return null;
    final point = result.point;
    return point.latitude.abs() <= 90 && point.longitude.abs() <= 180 ? point : null;
  }

  final pair = _decimalPair.firstMatch(text);
  final geographic = pair == null ? text : '${pair[1]!.replaceAll(',', '.')}; ${pair[2]!.replaceAll(',', '.')}';
  try {
    final (latitude, longitude) = CoordParser.parse(geographic);
    return LatLng(latitude, longitude);
  } on FormatException {
    return null;
  } on UnsupportedError {
    return null;
  }
}
