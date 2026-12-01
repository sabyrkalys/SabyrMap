import 'dart:convert';
import 'dart:typed_data';

import '../../export/export_options.dart';
import '../../export/export_options_schema.dart';
import '../../registry/export_adapter.dart';
import '../../registry/format_capability.dart';
import '../../registry/format_descriptor.dart';
import '../../registry/import_adapter.dart';
import '../../../models/landmark_file.dart';
import '../format_support.dart';
import 'dxf_import_adapter.dart';

/// Экспорт POINT и трёхмерных POLYLINE в DXF. X/Y — долгота и широта
/// WGS84 в градусах, Z — сохранённая высота в метрах.
class DxfExportAdapter extends ExportAdapter {
  const DxfExportAdapter();

  static const id = DxfImportAdapter.id;
  static FormatDescriptor descriptor() => FormatDescriptor(
    id: id,
    displayName: 'DXF',
    extensions: const [id],
    capabilities: const {
      FormatCapability.importWaypoint,
      FormatCapability.importTrack,
      FormatCapability.importArea,
      FormatCapability.exportWaypoint,
      FormatCapability.exportSet,
      FormatCapability.exportRoute,
      FormatCapability.exportTrack,
      FormatCapability.exportArea,
      FormatCapability.multiObjectPerFile,
    },
    importAdapter: const DxfImportAdapter(),
    exportAdapter: const DxfExportAdapter(),
  );

  @override
  String get formatId => id;

  @override
  ExportOptionsSchema get optionsSchema => const ExportOptionsSchema();

  @override
  String extensionFor(ExportOptions options) => id;

  @override
  Future<Uint8List> serialize(List<LandmarkObject> objects, ExportOptions options, {WarningSink? onWarning}) async {
    final out = StringBuffer();
    void group(int code, Object value) => out
      ..writeln(code)
      ..writeln(value);
    String layer(LandmarkMetadata metadata) {
      final name = (metadata.name ?? '').trim().replaceAll(RegExp(r'[<>/\\":;?*|=,\x00-\x1f]'), '_');
      return name.isEmpty ? '0' : String.fromCharCodes(name.runes.take(200));
    }

    void coordinates(LandmarkLocation location) {
      group(10, location.longitude);
      group(20, location.latitude);
      group(30, FormatSupport.elevationOf(location) ?? 0);
    }

    void point(WaypointObject waypoint) {
      group(0, 'POINT');
      group(8, layer(waypoint.userMetadata));
      coordinates(waypoint.location);
    }

    void line(String name, List<LandmarkLocation> locations, {bool closed = false}) {
      if (locations.isEmpty) return;
      group(0, 'POLYLINE');
      group(8, name);
      group(66, 1);
      group(10, 0);
      group(20, 0);
      group(30, 0);
      group(70, closed ? 9 : 8);
      for (final location in locations) {
        group(0, 'VERTEX');
        group(8, name);
        coordinates(location);
        group(70, 32);
      }
      group(0, 'SEQEND');
      group(8, name);
    }

    group(0, 'SECTION');
    group(2, 'HEADER');
    group(9, r'$ACADVER');
    group(1, 'AC1021');
    group(999, DxfImportAdapter.coordinateSystemComment);
    group(0, 'ENDSEC');
    group(0, 'SECTION');
    group(2, 'ENTITIES');
    for (final object in objects) {
      final name = layer(object.userMetadata);
      switch (object) {
        case WaypointObject():
          point(object);
        case SetObject():
          object.waypoints.forEach(point);
        case RouteObject():
          line(name, [for (final waypoint in object.waypoints) waypoint.location]);
        case TrackObject():
          if (options.includeSegments) {
            for (final segment in object.segments) {
              line(name, segment.locations);
            }
          } else {
            line(name, [for (final segment in object.segments) ...segment.locations]);
          }
          if (options.includeWaypoints) object.waypoints.forEach(point);
        case AreaObject():
          for (final polygon in object.polygons) {
            line(name, polygon.outline, closed: true);
            for (final hole in polygon.holes) {
              line(name, hole, closed: true);
            }
          }
        default:
          onWarning?.call('DXF: пропущен объект .${object.type.extension}');
      }
    }
    group(0, 'ENDSEC');
    group(0, 'EOF');
    return utf8.encode(out.toString());
  }
}
