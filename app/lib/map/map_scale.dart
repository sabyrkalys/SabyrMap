import 'dart:math' as math;

import '../settings/settings_model.dart';
import 'geo_utils.dart';

/// The map never zooms past this; also the denominator of «6/22». 22 is
/// deep enough for a 1 m scale bar at any latitude.
const double mapMaxZoom = 22;

const double _earthCircumference = 40075016.686;
const double _tileSize = 512;
// Nominal Android density: 160 dp per inch.
const double _metersPerDp = 0.0254 / 160;

/// Ground metres covered by one logical pixel at [zoom] and [lat]
/// (MapLibre native renders 512-px tiles in logical pixels).
double metersPerDp(double zoom, double lat) {
  final cosLat = math.cos(lat.clamp(-85.0, 85.0) * math.pi / 180);
  return _earthCircumference * cosLat / (_tileSize * math.pow(2, zoom));
}

String _grouped(int value) {
  final digits = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(' ');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// «1:5 000» under 10 000, «1:14 546K» from 10 000 up.
String scaleText(double zoom, double lat) {
  final ratio = (metersPerDp(zoom, lat) / _metersPerDp).round();
  if (ratio < 10000) return '1:${_grouped(ratio)}';
  return '1:${_grouped((ratio / 1000).round())}K';
}

/// «6/20»: rounded current zoom over the map's maximum.
String zoomText(double zoom) {
  final current = zoom.round().clamp(0, mapMaxZoom.toInt());
  return '$current/${mapMaxZoom.toInt()}';
}

/// The largest 1/2/5·10ⁿ-metre distance that fits in [maxWidthDp].
({double meters, double widthDp, String label}) scaleBar(double zoom, double lat, {double maxWidthDp = 100, UnitSettings units = const UnitSettings(), String languageCode = 'ru'}) {
  final perDp = metersPerDp(zoom, lat);
  final maxMeters = perDp * maxWidthDp;
  final base = switch (units.distance) {
    DistanceUnit.imperial => maxMeters >= 160.9344 ? 1609.344 : 0.3048,
    DistanceUnit.nautical => maxMeters >= 185.2 ? 1852.0 : 1.0,
    _ => 1.0,
  };
  final maxUnits = maxMeters / base;
  final power = math.pow(10, (math.log(maxUnits) / math.ln10).floor()).toDouble();
  var meters = power * base;
  for (final step in const [5, 2, 1]) {
    if (step * power <= maxUnits) {
      meters = step * power * base;
      break;
    }
  }
  final label = units.distance == DistanceUnit.metricAuto && languageCode == 'ru'
      ? (meters >= 1000 ? '${(meters / 1000).round()} км' : '${meters.round()} м')
      : formatDistance(meters, units, languageCode: languageCode);
  return (meters: meters, widthDp: meters / perDp, label: label);
}

/// «232,03 км»; under a kilometre, to 0.1 m: «349,6 м».
String formatTargetDistance(double meters) => formatDistance(meters, const UnitSettings());

/// «→ 232,03 км 348.6°».
String targetText(double meters, double azimuth) =>
    '→ ${formatTargetDistance(meters)} ${azimuth.toStringAsFixed(1)}°';
