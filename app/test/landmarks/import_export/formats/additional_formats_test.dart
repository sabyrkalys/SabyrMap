import 'dart:convert';
import 'dart:typed_data';

import 'package:app/landmarks/import_export/export/export_options.dart';
import 'package:app/landmarks/import_export/formats/dxf/dxf_export_adapter.dart';
import 'package:app/landmarks/import_export/formats/format_support.dart';
import 'package:app/landmarks/import_export/formats/shapefile_import.dart';
import 'package:app/landmarks/import_export/import/import_options.dart';
import 'package:app/landmarks/import_export/registry/format_registry.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final formats = FormatRegistry.buildDefault();

  Future<List<LandmarkObject>> parse(String id, String content) =>
      formats.byId(id)!.importAdapter!.parse(utf8.encode(content), const ImportOptions());

  test('LOC keeps the cache name and identifier', () async {
    final objects = await parse(
      'loc',
      '<loc><waypoint><name id="GC123"><![CDATA[Название & место]]></name>'
          '<coord lat="50.45" lon="30.52"/></waypoint></loc>',
    );
    final waypoint = objects.single as WaypointObject;
    expect(waypoint.location.latitude, 50.45);
    expect(waypoint.userMetadata.name, 'Название & место');
    expect(waypoint.userMetadata.comment, 'GC123');
  });

  test('Ozi PLT honours segment splits and feet-to-metres conversion', () async {
    final objects = await parse('plt', '''
OziExplorer Track Point File Version 2.1
WGS 84
Altitude is in Feet
Reserved 3
0,2,255,Walk,0,0,2
3
48.0,37.0,1,100,45000
48.1,37.1,0,-777,45000.5
48.2,37.2,1,200,45001
''');
    final track = objects.single as TrackObject;
    expect(track.segments.map((s) => s.locations.length), [2, 1]);
    expect(FormatSupport.elevationOf(track.segments.first.locations.first), 30.48);
    expect(FormatSupport.elevationOf(track.segments.first.locations.last), isNull);
  });

  test('Ozi WPT reads a point and its description', () async {
    final objects = await parse('wpt', '''
OziExplorer Waypoint File Version 1.1
WGS 84
Reserved 2
garmin
1,Camp,48.0,37.0,45000,0,1,3,0,0,Description,0,0,0,100
''');
    final waypoint = objects.single as WaypointObject;
    expect(waypoint.userMetadata.name, 'Camp');
    expect(waypoint.userMetadata.description, 'Description');
    expect(FormatSupport.elevationOf(waypoint.location), 30.48);
  });

  test('IGC skips void fixes and keeps UTC on a flight across midnight', () async {
    final objects = await parse('igc', '''
AXXX123
HFDTE010625
B2359594802753N03743108EA0000000240
B0000004802753N03743108EV0000000240
B0000014802760N03743200EA0000000242
''');
    final track = objects.single as TrackObject;
    final points = track.segments.single.locations;
    expect(points, hasLength(2));
    expect(FormatSupport.timeOf(points.first), DateTime.utc(2025, 6, 1, 23, 59, 59).millisecondsSinceEpoch);
    expect(FormatSupport.timeOf(points.last), DateTime.utc(2025, 6, 2, 0, 0, 1).millisecondsSinceEpoch);
    expect(FormatSupport.elevationOf(points.last), 242);
  });

  test('SHP uses the supplied projection and returns WGS84 coordinates', () async {
    final data = ByteData(128)
      ..setUint32(0, 9994)
      ..setUint32(24, 64)
      ..setUint32(28, 1000, Endian.little)
      ..setUint32(32, 1, Endian.little)
      ..setUint32(100, 1)
      ..setUint32(104, 10)
      ..setUint32(108, 1, Endian.little)
      ..setFloat64(112, 3339584.723798207, Endian.little)
      ..setFloat64(120, 0, Endian.little);
    final warnings = <String>[];
    final objects = await const ShapefileImport().parse(
      data.buffer.asUint8List(),
      const ImportOptions(
        extras: {
          ShapefileImport.projection:
              'PROJCS["WGS_1984_Web_Mercator_Auxiliary_Sphere",'
              'GEOGCS["GCS_WGS_1984",DATUM["D_WGS_1984",SPHEROID["WGS_1984",6378137,298.257223563]],'
              'PRIMEM["Greenwich",0],UNIT["Degree",0.0174532925199433]],'
              'PROJECTION["Mercator_Auxiliary_Sphere"],PARAMETER["False_Easting",0],'
              'PARAMETER["False_Northing",0],PARAMETER["Central_Meridian",0],'
              'PARAMETER["Standard_Parallel_1",0],PARAMETER["Auxiliary_Sphere_Type",0],UNIT["Meter",1]]',
        },
      ),
      onWarning: warnings.add,
    );
    expect(objects, hasLength(1), reason: warnings.join(', '));
    final point = (objects.single as WaypointObject).location;
    expect(point.latitude, closeTo(0, 1e-6));
    expect(point.longitude, closeTo(30, 1e-6));
  });

  test('DXF keeps longitude, latitude and elevation in POINT and closes areas', () async {
    const waypoint = WaypointObject(
      location: LandmarkLocation(
        latitude: 48,
        longitude: 37,
        values: [LocationValue(type: LocationValueType.elevation, value: 220000)],
      ),
    );
    const area = AreaObject(
      polygons: [
        AreaPolygon(
          outline: [
            LandmarkLocation(latitude: 48, longitude: 37),
            LandmarkLocation(latitude: 48, longitude: 38),
            LandmarkLocation(latitude: 49, longitude: 38),
          ],
        ),
      ],
    );
    final text = utf8.decode(await const DxfExportAdapter().serialize([waypoint, area], const ExportOptions()));
    expect(text, contains('EPSG:4326'));
    expect(text, contains('0\nPOINT\n8\n0\n10\n37.0\n20\n48.0\n30\n220.0\n'));
    expect(text, contains('70\n9\n0\nVERTEX\n'));
    expect(text, endsWith('0\nEOF\n'));
    final imported = await parse('dxf', text);
    final restoredPoint = (imported.first as WaypointObject).location;
    expect(restoredPoint.longitude, 37);
    expect(restoredPoint.latitude, 48);
    expect(FormatSupport.elevationOf(restoredPoint), 220);
    expect((imported.last as AreaObject).polygons.single.outline, hasLength(3));
    await expectLater(parse('dxf', text.replaceFirst('EPSG:4326', 'EPSG:3857')), throwsFormatException);
  });
}
