import 'package:app/l10n/app_localizations.dart';
import 'package:app/config.dart';
import 'package:app/map/tools/copy_coordinates.dart';
import 'package:app/map/tools/crs_definition.dart';
import 'package:app/settings/settings_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

void main() {
  final labels = lookupAppLocalizations(const Locale('ru'));
  List<CoordinateCopyEntry> entries(DisplaySettings display, {LatLng point = const LatLng(52.52, 13.405)}) =>
      coordinateCopyEntries(
        point,
        display: display,
        zoom: 12.2,
        labels: labels,
        previewBase: Uri.parse('https://maps.example.test/api/preview/'),
      );

  test('configured formats change only the first two fields; decimal WGS84 and links stay fixed', () {
    final a = entries(
      const DisplaySettings(coordinateSystem: 'wgs84_dms', additionalCoordinateSystem: 'pulkovo42_dms'),
    );
    final b = entries(
      const DisplaySettings(coordinateSystem: 'utm', additionalCoordinateSystem: 'mgrs', coordinatePrecision: 1),
    );
    expect(a.map((e) => e.id), [
      'primary',
      'secondary',
      'latitude_longitude',
      'geo_uri',
      'preview',
      'geohash',
      'maidenhead',
      'olc',
    ]);
    expect(a.first.label, labels.latitudeSeconds);
    expect(a[1].label, 'Pulkovo 1942 (DMS)');
    expect(a.first.value, '52°31′12.00″\u202fN 13°24′18.00″\u202fE');
    expect(a[1].value, isNot(a.first.value));
    expect(b.first.value, startsWith('33U'));
    expect(b[1].value, startsWith('33U'));
    expect(b.skip(2).map((e) => e.value), a.skip(2).map((e) => e.value));
    expect(a[2].value, '52.5200000, 13.4050000');
    expect(a[3].value, 'geo:52.5200000,13.4050000');
    expect(a[4].value, 'https://maps.example.test/api/preview/#lat=52.5200000&lon=13.4050000&z=12');
    expect(a[5].value, matches(RegExp(r'^[0123456789bcdefghjkmnpqrstuvwxyz]{8}$')));
    expect(a[6].value, matches(RegExp(r'^[A-R]{2}\d{2}[A-X]{2}\d{2} [A-X]{2}$')));
    expect(a[7].value, '9F4MGCC4+22');
  });

  test('preview belongs to the API deployment, including its path prefix', () {
    expect(
      AppConfig.locationPreviewBaseUri('https://maps.example.test/api/').toString(),
      'https://maps.example.test/api/preview/',
    );
    expect(
      AppConfig.locationPreviewBaseUri('https://maps.example.test/api?x=1#old').toString(),
      'https://maps.example.test/api/preview/',
    );
    expect(AppConfig.locationPreviewBaseUri('http://127.0.0.1:8500').toString(), 'http://127.0.0.1:8500/preview/');
  });

  test('none omits the secondary field; hiding the HUD does not discard a configured format', () {
    expect(entries(const DisplaySettings()).map((e) => e.id), isNot(contains('secondary')));
    expect(
      entries(
        const DisplaySettings(additionalCoordinateSystem: 'sk42', additionalCoordinatesVisible: false),
      ).map((e) => e.id),
      contains('secondary'),
    );
  });

  test('custom CRS names and values come from the persisted definitions', () {
    final crs = CrsDefinition(
      id: 'EPSG:32633',
      name: 'WGS 84 / UTM zone 33N',
      definition: '+proj=utm +zone=33 +datum=WGS84 +units=m +no_defs',
    );
    final rows = entries(DisplaySettings(coordinateCrs: crs, additionalCoordinateCrs: crs));
    expect(rows.take(2).map((e) => e.label), everyElement(crs.name));
    expect(rows.first.value, 'X = 391779  Y = 5820072');
    expect(rows[1].value, rows.first.value);
  });

  test('southern/western coordinates preserve signs and an unchanged fixed precision', () {
    final rows = entries(const DisplaySettings(coordinatePrecision: 0), point: const LatLng(-33.86, -70.66));
    expect(rows.first.value, '34°\u202fS 71°\u202fW');
    expect(rows.firstWhere((e) => e.id == 'latitude_longitude').value, '-33.8600000, -70.6600000');
    expect(rows.firstWhere((e) => e.id == 'geo_uri').value, 'geo:-33.8600000,-70.6600000');
  });
}
