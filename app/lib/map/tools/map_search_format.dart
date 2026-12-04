import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;
import 'package:mgrs_dart/mgrs_dart.dart';
import 'package:proj4dart/proj4dart.dart' as proj;

import '../../l10n/app_localizations.dart';
import '../../settings/settings_model.dart';
import '../../waypoints/waypoint_dialog/coords_system.dart';
import 'location_projection.dart';
import 'map_search_coordinates.dart';
import 'map_search_additional_coordinates.dart';

enum MapSearchFormat {
  name,
  onScreen,
  distance,
  bearing,
  reverseBearing,
  distanceBearing,
  distanceReverseBearing,
  wgs84,
  degreesMinutes,
  degreesMinutesSeconds,
  utm,
  mgrs,
  sk42,
  pulkovo42D,
  pulkovo42Dm,
  pulkovo42Dms,
  openLocationCode,
  geoUri,
  geohash,
  maidenhead,
  worldMercator,
  pseudoMercator,
  customGrid;

  bool get byName => this == name || this == onScreen;
  ProjectionMode? get projection => switch (this) {
    distance => ProjectionMode.distance,
    bearing => ProjectionMode.bearing,
    reverseBearing => ProjectionMode.reverseBearing,
    distanceBearing => ProjectionMode.distanceBearing,
    distanceReverseBearing => ProjectionMode.distanceReverseBearing,
    _ => null,
  };
  LocationFormat? get locationFormat => switch (this) {
    wgs84 => LocationFormat.decimalDegrees,
    degreesMinutes => LocationFormat.degreesDecimalMinutes,
    degreesMinutesSeconds => LocationFormat.degreesMinutesSeconds,
    utm => LocationFormat.utm,
    mgrs => LocationFormat.mgrs,
    sk42 => LocationFormat.sk42,
    pulkovo42D => LocationFormat.pulkovo42D,
    pulkovo42Dm => LocationFormat.pulkovo42Dm,
    pulkovo42Dms => LocationFormat.pulkovo42Dms,
    openLocationCode => LocationFormat.openLocationCode,
    geoUri => LocationFormat.geoUri,
    geohash => LocationFormat.geohash,
    maidenhead => LocationFormat.maidenhead,
    worldMercator => LocationFormat.worldMercator,
    pseudoMercator => LocationFormat.pseudoMercator,
    _ => null,
  };

  static MapSearchFormat? fromLocationFormat(LocationFormat? format) =>
      format == null ? null : values.where((mode) => mode.locationFormat == format).firstOrNull;

  bool get coded => this != customGrid && (this == utm || this == mgrs || index >= pulkovo42D.index);
  String get coordinateId => locationFormat?.legacyId ?? 'wgs84';

  String? subtitle(AppLocalizations t) => switch (this) {
    MapSearchFormat.wgs84 || MapSearchFormat.degreesMinutes || MapSearchFormat.degreesMinutesSeconds => 'WGS84',
    MapSearchFormat.utm || MapSearchFormat.mgrs => 'WGS84 · ${t.crsMeter}',
    MapSearchFormat.worldMercator => 'EPSG:3395 · WGS 84 · ${t.crsMeter}',
    MapSearchFormat.pseudoMercator => 'EPSG:3857 · WGS 84 · ${t.crsMeter}',
    MapSearchFormat.sk42 ||
    MapSearchFormat.pulkovo42D ||
    MapSearchFormat.pulkovo42Dm ||
    MapSearchFormat.pulkovo42Dms => 'Pulkovo 1942',
    _ => null,
  };

  String label(AppLocalizations t) => switch (this) {
    name => t.mapToolNameSearch,
    onScreen => t.mapSearchOnScreen,
    distance => t.projectionDistance,
    bearing => t.projectionBearing,
    reverseBearing => t.projectionReverseBearing,
    distanceBearing => '${t.projectionDistance} / ${t.projectionBearing}',
    distanceReverseBearing => '${t.projectionDistance} / ${t.projectionReverseBearing}',
    wgs84 => t.latitudeDegrees,
    degreesMinutes => t.latitudeMinutes,
    degreesMinutesSeconds => t.latitudeSeconds,
    utm => 'UTM',
    mgrs => 'MGRS',
    sk42 => t.sk42Full,
    pulkovo42D => 'Pulkovo 1942 · ${t.latitudeDegrees}',
    pulkovo42Dm => 'Pulkovo 1942 · ${t.latitudeMinutes}',
    pulkovo42Dms => 'Pulkovo 1942 · ${t.latitudeSeconds}',
    openLocationCode => 'Open Location Code (OLC)',
    geoUri => 'Geo URI',
    geohash => 'Geohash',
    maidenhead => 'Maidenhead Locator (QTH)',
    worldMercator => 'World Mercator',
    pseudoMercator => 'Pseudo-Mercator',
    customGrid => t.formatLocation,
  };
}

/// Input formats already offered by the map. All failures stay in the form.
LatLng? parseMapSearchFormat(String text, MapSearchFormat format) {
  if (format == MapSearchFormat.customGrid) return null;
  if (format.index >= MapSearchFormat.pulkovo42D.index) {
    return parseAdditionalMapCoordinates(text, format.locationFormat!);
  }
  if (format == MapSearchFormat.sk42) return parseMapSearchCoordinates(text, CoordsSystem.sk42);
  if (format == MapSearchFormat.utm) {
    final match = RegExp(
      r'^\s*(\d{1,2})\s*([C-HJ-NP-X])\s+(\d+(?:[.,]\d+)?)\s+(\d+(?:[.,]\d+)?)\s*$',
      caseSensitive: false,
    ).firstMatch(text);
    if (match == null) return null;
    final zone = int.parse(match[1]!);
    final band = match[2]!.toUpperCase();
    final easting = double.parse(match[3]!.replaceAll(',', '.'));
    final northing = double.parse(match[4]!.replaceAll(',', '.'));
    if (zone < 1 || zone > 60 || easting < 100000 || easting >= 1000000 || northing > 10000000) return null;
    try {
      final name = 'sabyr-search-utm-$zone-${band.compareTo('N') < 0 ? 's' : 'n'}';
      final projection =
          proj.Projection.get(name) ??
          proj.Projection.add(
            name,
            '+proj=utm +zone=$zone ${band.compareTo('N') < 0 ? '+south' : ''} +datum=WGS84 +units=m +no_defs',
          );
      final p = projection.transform(proj.Projection.get('EPSG:4326')!, proj.Point(x: easting, y: northing));
      final lower = -80 + 'CDEFGHJKLMNPQRSTUVWX'.indexOf(band) * 8;
      if (!p.x.isFinite ||
          !p.y.isFinite ||
          p.x.abs() > 180 ||
          p.y < lower - .001 ||
          p.y > (band == 'X' ? 84 : lower + 8) + .001) {
        return null;
      }
      return LatLng(p.y, p.x);
    } catch (_) {
      return null;
    }
  }
  if (format == MapSearchFormat.mgrs) {
    final value = text.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    final match = RegExp(r'^(\d{1,2})[C-HJ-NP-X][A-HJ-NP-Z]{2}(\d{0,10})$').firstMatch(value);
    if (match == null || int.parse(match[1]!) < 1 || int.parse(match[1]!) > 60 || match[2]!.length.isOdd) return null;
    try {
      final point = Mgrs.toPoint(value);
      if (!point.every((v) => v.isFinite) || point[0].abs() > 180 || point[1] < -80 || point[1] > 84) return null;
      return LatLng(point[1], point[0]);
    } catch (_) {
      return null;
    }
  }
  return parseMapSearchCoordinates(text, CoordsSystem.wgs84);
}
