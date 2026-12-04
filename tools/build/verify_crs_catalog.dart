import 'dart:convert';
import 'dart:io';

import '../../app/lib/map/tools/crs_definition.dart';

// dart --packages=app/.dart_tool/package_config.json tools/build/verify_crs_catalog.dart input samples output
void main(List<String> args) {
  final data = jsonDecode(File(args[0]).readAsStringSync()) as Map<String, dynamic>;
  final samples = jsonDecode(File(args[1]).readAsStringSync()) as Map<String, dynamic>;
  final failures = <String, String>{};
  var valid = 0;
  for (final raw in data['entries'] as List) {
    final row = raw as Map<String, dynamic>;
    final references = samples[row['id']] as List?;
    if (row['unavailable'] != null || references == null) continue;
    try {
      final crs = CrsDefinition.fromJson(row);
      crs.validate();
      for (final sample in references) {
        final lon = (sample['lon'] as num).toDouble(), lat = (sample['lat'] as num).toDouble();
        final x = (sample['x'] as num).toDouble(), y = (sample['y'] as num).toDouble();
        // PROJ always_xy preserves south/west axes; north/east CRSs are reordered.
        final first = crs.axes == 'ne' ? y : x;
        final second = crs.axes == 'ne' ? x : y;
        final actual = crs.unproject(first, second);
        final projected = crs.project(lat, lon);
        if (actual == null || projected == null) throw const FormatException('Non-finite transformation');
        final error = crsDistance(actual, (latitude: lat, longitude: lon));
        final projectionError =
            [(projected.first - first).abs(), (projected.second - second).abs()].reduce((a, b) => a > b ? a : b) *
            crs.metersPerUnit;
        if (error > 2 || projectionError > 2) throw FormatException('PROJ mismatch: $error m, $projectionError m');
      }
      valid++;
    } catch (error) {
      row['unavailable'] = 'engine';
      failures[row['id'] as String] = '$error';
    }
  }
  data['validation'] = {'engine': 'proj4dart 3.0.0', 'maximumErrorMeters': 2, 'passed': valid};
  File(args[2]).writeAsStringSync(jsonEncode(data));
  File('${args[2]}.failures.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(failures));
  stdout.writeln(
    'Validated $valid CRS; ${failures.length} engine limitations; ${data['entries'].length} catalog entries.',
  );
}
