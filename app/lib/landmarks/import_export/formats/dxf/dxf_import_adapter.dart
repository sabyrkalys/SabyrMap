import 'dart:convert';
import 'dart:typed_data';

import '../../../models/landmark_file.dart';
import '../../import/import_options.dart';
import '../../import/import_options_schema.dart';
import '../../registry/import_adapter.dart';
import '../../utils/charset_detector.dart';
import '../format_support.dart';

typedef _Entity = ({String type, Map<int, String> values});

/// Reads the ASCII DXF entities written by SabyrMap, in geographic WGS84.
class DxfImportAdapter extends ImportAdapter {
  const DxfImportAdapter();

  static const id = 'dxf';
  static const coordinateSystemComment = 'CRS: WGS 84 (EPSG:4326), X/Y in degrees, Z in metres';

  @override
  String get formatId => id;

  @override
  ImportOptionsSchema get optionsSchema => const ImportOptionsSchema();

  @override
  Future<List<LandmarkObject>> parse(Uint8List bytes, ImportOptions options, {WarningSink? onWarning}) async {
    final lines = const LineSplitter().convert(CharsetDetector.decode(bytes, charset: options.charset));
    if (lines.isEmpty || lines.length.isOdd) throw const FormatException('Некорректные группы DXF');
    var wgs84 = false;
    var type = '';
    var values = <int, String>{};
    final entries = <_Entity>[];
    for (var i = 0; i < lines.length; i += 2) {
      final code = int.tryParse(lines[i].trim());
      final value = lines[i + 1].trim();
      if (code == null) throw const FormatException('Некорректный код группы DXF');
      if (code == 999 && value == coordinateSystemComment) wgs84 = true;
      if (code == 0) {
        if (type.isNotEmpty) entries.add((type: type, values: values));
        type = value;
        values = {};
      } else {
        values[code] = value;
      }
    }
    if (!wgs84) throw const FormatException('Для DXF необходимы координаты WGS 84 в градусах');
    if (type != 'EOF') throw const FormatException('Файл DXF обрывается');

    final objects = <LandmarkObject>[];
    var inEntities = false;
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      switch (entry.type) {
        case 'SECTION':
          inEntities = entry.values[2] == 'ENTITIES';
        case 'ENDSEC':
          inEntities = false;
        case 'POINT' when inEntities:
          try {
            objects.add(WaypointObject(location: _location(entry, options), userMetadata: _metadata(entry)));
          } on FormatException catch (error) {
            onWarning?.call('DXF POINT: ${error.message}');
          }
        case 'POLYLINE' when inEntities:
          final vertices = <_Entity>[];
          while (i + 1 < entries.length && entries[i + 1].type == 'VERTEX') {
            vertices.add(entries[++i]);
          }
          if (i + 1 >= entries.length || entries[i + 1].type != 'SEQEND') {
            onWarning?.call('DXF: незавершённая полилиния пропущена');
            continue;
          }
          i++;
          try {
            final locations = vertices.map((vertex) => _location(vertex, options)).toList();
            final closed = ((int.tryParse(entry.values[70] ?? '') ?? 0) & 1) != 0;
            if (closed) {
              final ring = FormatSupport.openRing(locations);
              if (ring.length < 3) throw const FormatException('для области нужны три вершины');
              objects.add(
                AreaObject(
                  userMetadata: _metadata(entry),
                  polygons: [AreaPolygon(outline: ring)],
                ),
              );
            } else {
              if (locations.length < 2) throw const FormatException('для линии нужны две вершины');
              objects.add(
                TrackObject(
                  userMetadata: _metadata(entry),
                  segments: [TrackSegment(locations: locations)],
                ),
              );
            }
          } on FormatException catch (error) {
            onWarning?.call('DXF POLYLINE: ${error.message}');
          }
        default:
          if (inEntities) onWarning?.call('DXF: пропущен объект ${entry.type}');
      }
    }
    return objects;
  }

  static LandmarkMetadata _metadata(_Entity entry) =>
      FormatSupport.metadata(name: entry.values[8] == '0' ? null : entry.values[8]);

  static LandmarkLocation _location(_Entity entry, ImportOptions options) {
    final lon = double.tryParse(entry.values[10] ?? '');
    final lat = double.tryParse(entry.values[20] ?? '');
    final elevation = double.tryParse(entry.values[30] ?? '');
    if (lon == null || lat == null || (elevation != null && !elevation.isFinite)) {
      throw const FormatException('некорректные координаты');
    }
    return FormatSupport.location(lat, lon, elevation: elevation, options: options);
  }
}
