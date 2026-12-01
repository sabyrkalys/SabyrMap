import 'dart:typed_data';

import 'package:proj4dart/proj4dart.dart' as proj4;

import '../../models/landmark_file.dart';
import '../import/import_options.dart';
import '../import/import_options_schema.dart';
import '../registry/format_capability.dart';
import '../registry/format_descriptor.dart';
import '../registry/import_adapter.dart';
import 'format_support.dart';

/// Читает геометрию SHP. По умолчанию координаты географические WGS 84;
/// для иной проекции передаётся содержимое сопутствующего PRJ.
class ShapefileImport extends ImportAdapter {
  const ShapefileImport();

  static const id = 'shp';
  static const projection = 'shapefileProjection';

  static FormatDescriptor descriptor() => FormatDescriptor(
    id: id,
    displayName: 'Shapefile SHP',
    extensions: const [id],
    capabilities: const {
      FormatCapability.importWaypoint,
      FormatCapability.importTrack,
      FormatCapability.importArea,
      FormatCapability.multiObjectPerFile,
    },
    importAdapter: const ShapefileImport(),
  );

  @override
  String get formatId => id;

  @override
  ImportOptionsSchema get optionsSchema => const ImportOptionsSchema();

  @override
  Future<List<LandmarkObject>> parse(Uint8List bytes, ImportOptions options, {WarningSink? onWarning}) async {
    final data = ByteData.sublistView(bytes);
    if (data.lengthInBytes < 100 || data.getUint32(0) != 9994 || data.getUint32(28, Endian.little) != 1000) {
      throw const FormatException('Неверный заголовок Shapefile');
    }
    final fileLength = data.getUint32(24) * 2;
    if (fileLength < 100 || fileLength > data.lengthInBytes) throw const FormatException('Файл SHP обрезан');

    final definition = options.extra(projection, '').trim();
    proj4.Projection? source;
    if (definition.isNotEmpty) {
      try {
        source = proj4.Projection.parse(definition);
      } on Object {
        throw const FormatException('Не удалось прочитать систему координат из PRJ');
      }
    }

    final objects = <LandmarkObject>[];
    for (var offset = 100; offset < fileLength;) {
      if (offset + 8 > fileLength) throw const FormatException('Повреждён заголовок записи SHP');
      final number = data.getUint32(offset);
      final end = offset + 8 + data.getUint32(offset + 4) * 2;
      if (end < offset + 12 || end > fileLength) throw const FormatException('Неверный размер записи SHP');
      final record = ByteData.sublistView(bytes, offset + 8, end);
      offset = end;
      try {
        objects.addAll(_readRecord(record, number, options, source));
      } on FormatException catch (error) {
        onWarning?.call('SHP $number: ${error.message}');
      } on RangeError {
        onWarning?.call('SHP $number: неполная геометрия');
      }
    }
    return objects;
  }

  static List<LandmarkObject> _readRecord(
    ByteData record,
    int number,
    ImportOptions options,
    proj4.Projection? source,
  ) {
    final type = record.getUint32(0, Endian.little);
    if (type == 0) return const [];
    final metadata = FormatSupport.metadata(name: 'Объект $number');
    final hasZ = const {11, 13, 15, 18}.contains(type);
    LandmarkLocation readPoint(int offset, {int? zOffset}) {
      final x = record.getFloat64(offset, Endian.little);
      final y = record.getFloat64(offset + 8, Endian.little);
      final z = zOffset == null ? null : record.getFloat64(zOffset, Endian.little);
      final point = source == null
          ? proj4.Point(x: x, y: y)
          : source.transform(proj4.Projection.WGS84, proj4.Point(x: x, y: y));
      if (source == null && (x.abs() > 180 || y.abs() > 90)) {
        throw const FormatException('Координаты выходят за пределы WGS84. Выберите сопутствующий файл PRJ.');
      }
      return FormatSupport.location(
        point.y,
        point.x,
        elevation: z != null && z.isFinite && z > -1e38 ? z : null,
        options: options,
      );
    }

    if (const {1, 11, 21}.contains(type)) {
      return [
        WaypointObject(
          location: readPoint(4, zOffset: hasZ ? 20 : null),
          userMetadata: metadata,
        ),
      ];
    }
    final multipoint = const {8, 18, 28}.contains(type);
    final line = const {3, 13, 23}.contains(type);
    final polygon = const {5, 15, 25}.contains(type);
    if (!multipoint && !line && !polygon) throw FormatException('Тип геометрии $type не поддерживается');

    final partCount = multipoint ? 0 : record.getUint32(36, Endian.little);
    final pointCount = record.getUint32(multipoint ? 36 : 40, Endian.little);
    final pointsStart = multipoint ? 40 : 44 + 4 * partCount;
    final pointsEnd = pointsStart + 16 * pointCount;
    if (pointCount == 0 || (!multipoint && (partCount == 0 || partCount > pointCount))) {
      throw const FormatException('Пустая геометрия');
    }
    final requiredBytes = hasZ ? pointsEnd + 16 + 8 * pointCount : pointsEnd;
    if (requiredBytes > record.lengthInBytes) throw const FormatException('Неверная длина геометрии');

    final points = [
      for (var i = 0; i < pointCount; i++)
        readPoint(pointsStart + i * 16, zOffset: hasZ ? pointsEnd + 16 + i * 8 : null),
    ];
    if (multipoint) {
      return [
        for (final (index, point) in points.indexed)
          WaypointObject(
            location: point,
            userMetadata: FormatSupport.metadata(name: 'Объект $number.${index + 1}'),
          ),
      ];
    }

    final parts = [for (var i = 0; i < partCount; i++) record.getUint32(44 + i * 4, Endian.little), pointCount];
    if (parts.first != 0) throw const FormatException('Неверное начало геометрии');
    final shapes = <List<LandmarkLocation>>[];
    for (var i = 0; i < partCount; i++) {
      if (parts[i] >= parts[i + 1] || parts[i + 1] > pointCount) {
        throw const FormatException('Некорректная часть геометрии');
      }
      shapes.add(points.sublist(parts[i], parts[i + 1]));
    }
    if (line) {
      return [
        TrackObject(
          userMetadata: metadata,
          segments: [for (final part in shapes) TrackSegment(locations: part)],
        ),
      ];
    }
    return [AreaObject(userMetadata: metadata, polygons: _polygonParts(shapes))];
  }

  static List<AreaPolygon> _polygonParts(List<List<LandmarkLocation>> parts) {
    final rings = parts.map(FormatSupport.openRing).where((ring) => ring.length >= 3);
    final ordered = rings.map((ring) => (ring: ring, area: _signedArea(ring).abs())).where((r) => r.area > 0).toList()
      ..sort((a, b) => b.area.compareTo(a.area));
    final parents = <({List<LandmarkLocation> ring, int depth, int polygon})>[];
    final outlines = <List<LandmarkLocation>>[];
    final holes = <List<List<LandmarkLocation>>>[];
    for (final (:ring, area: _) in ordered) {
      final parent = parents.reversed.where((p) => _inside(ring.first, p.ring)).firstOrNull;
      final depth = (parent?.depth ?? -1) + 1;
      if (depth.isEven) {
        parents.add((ring: ring, depth: depth, polygon: outlines.length));
        outlines.add(ring);
        holes.add([]);
      } else {
        final polygon = parent!.polygon;
        holes[polygon].add(ring);
        parents.add((ring: ring, depth: depth, polygon: polygon));
      }
    }
    if (outlines.isEmpty) throw const FormatException('Пустой контур SHP');
    return [for (final (index, outline) in outlines.indexed) AreaPolygon(outline: outline, holes: holes[index])];
  }

  static double _signedArea(List<LandmarkLocation> ring) {
    var total = 0.0;
    for (final (i, point) in ring.indexed) {
      final next = ring[(i + 1) % ring.length];
      total += point.longitude * next.latitude - next.longitude * point.latitude;
    }
    return total / 2;
  }

  static bool _inside(LandmarkLocation point, List<LandmarkLocation> ring) {
    var inside = false;
    var last = ring.last;
    for (final next in ring) {
      if ((next.latitude > point.latitude) != (last.latitude > point.latitude) &&
          point.longitude <
              (last.longitude - next.longitude) * (point.latitude - next.latitude) / (last.latitude - next.latitude) +
                  next.longitude) {
        inside = !inside;
      }
      last = next;
    }
    return inside;
  }
}
