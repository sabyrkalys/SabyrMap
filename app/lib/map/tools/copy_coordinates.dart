import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import '../../config.dart';
import '../../l10n/app_localizations.dart';
import '../../settings/settings_model.dart';
import '../coordinate_format.dart';
import 'crs_definition.dart';
import 'map_search_format.dart';

class CoordinateCopyEntry {
  const CoordinateCopyEntry(this.id, this.label, this.value);
  final String id, label, value;
}

/// A snapshot of the crosshair, formatted locally without requesting any website.
List<CoordinateCopyEntry> coordinateCopyEntries(
  LatLng point, {
  required DisplaySettings display,
  required double zoom,
  required AppLocalizations labels,
  Uri? previewBase,
}) {
  if (!point.latitude.isFinite ||
      !point.longitude.isFinite ||
      point.latitude.abs() > 90 ||
      point.longitude.abs() > 180 ||
      !zoom.isFinite) {
    throw ArgumentError('Invalid map position');
  }
  String title(String id, CrsDefinition? crs) =>
      crs?.name ??
      switch (LocationFormat.parse(id)) {
        LocationFormat.pulkovo42D => 'Pulkovo 1942 (Deg)',
        LocationFormat.pulkovo42Dm => 'Pulkovo 1942 (DM)',
        LocationFormat.pulkovo42Dms => 'Pulkovo 1942 (DMS)',
        final format => MapSearchFormat.fromLocationFormat(format)?.label(labels) ?? labels.formatLocation,
      };
  CoordinateCopyEntry configured(String row, String id, CrsDefinition? crs) => CoordinateCopyEntry(
    row,
    title(id, crs),
    formatMapCoordinates(point.latitude, point.longitude, id, precision: display.coordinatePrecision, crs: crs),
  );
  final latitude = (point.latitude == 0 ? 0.0 : point.latitude).toStringAsFixed(7);
  final longitude = (point.longitude == 0 ? 0.0 : point.longitude).toStringAsFixed(7);
  String code(String id) => formatMapCoordinates(point.latitude, point.longitude, id);
  return [
    configured('primary', display.coordinateSystem, display.coordinateCrs),
    if (display.additionalCoordinateSystem != 'none' || display.additionalCoordinateCrs != null)
      configured('secondary', display.additionalCoordinateSystem, display.additionalCoordinateCrs),
    CoordinateCopyEntry('latitude_longitude', labels.copyLatitudeLongitude, '$latitude, $longitude'),
    CoordinateCopyEntry('geo_uri', 'Geo URI', 'geo:$latitude,$longitude'),
    CoordinateCopyEntry(
      'preview',
      labels.copyLocationPreview,
      (previewBase ?? AppConfig.locationPreviewBaseUri())
          .replace(fragment: 'lat=$latitude&lon=$longitude&z=${zoom.round().clamp(0, 22)}')
          .toString(),
    ),
    // The old geohash.org address no longer opens a coordinate viewer.
    CoordinateCopyEntry('geohash', 'Geohash', code('geohash')),
    CoordinateCopyEntry('maidenhead', 'Maidenhead Locator (QTH)', code('maidenhead')),
    CoordinateCopyEntry('olc', 'Open Location Code (OLC)', code('open_location_code')),
  ];
}
