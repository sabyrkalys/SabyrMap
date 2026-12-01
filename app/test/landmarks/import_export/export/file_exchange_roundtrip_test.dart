import 'dart:io';

import 'package:app/landmarks/import_export/export/export_options.dart';
import 'package:app/landmarks/import_export/export/export_request.dart';
import 'package:app/landmarks/import_export/formats/kml/kml_serializer.dart';
import 'package:app/landmarks/import_export/import/import_request.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/serialization/landmark_codec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../services/fixture.dart';

void main() {
  for (final extension in ['kml', 'kmz', 'gpx']) {
    test('$extension file exchange preserves a synthetic waypoint in another repository', () async {
      final sender = await ServicesFixture.create();
      final receiver = await ServicesFixture.create();
      addTearDown(sender.dispose);
      addTearDown(receiver.dispose);

      final original = WaypointObject(
        location: const LandmarkLocation(longitude: -0.1246, latitude: 51.5009),
        userMetadata: LandmarkMetadata(
          entries: {
            LandmarkMetadata.nameKey: 'Тест Apex ${extension.toUpperCase()}',
            LandmarkMetadata.descriptionKey: 'Синтетическая точка: кириллица, & и <описание>.',
            LandmarkMetadata.colorKey: 0xFF00897B,
            LandmarkMetadata.iconKey: 'none',
          },
        ),
      );
      final source = p.join(sender.paths.landmarks, 'format-pilot.wpt');
      final sourceBytes = LandmarkCodec.encode(LandmarkFile.of(original));
      await sender.services.repository.storage.atomicWriteBytes(source, sourceBytes);
      final loaded = await sender.services.repository.load(source);
      final exported = await sender.services.exportService.export(
        ExportRequest(
          objects: [loaded.content],
          format: sender.services.formatRegistry.byId(extension == 'gpx' ? 'gpx' : 'kml')!,
          options: ExportOptions(extras: {KmlSerializer.asKmz: extension == 'kmz'}),
          targetFolder: p.join(sender.root.path, 'exports'),
          preferredFilename: 'apex-format-pilot.$extension',
        ),
      );
      expect(exported.success, isTrue, reason: exported.errorMessage);
      expect(exported.warnings, isEmpty);
      expect(p.extension(exported.filePath!), '.$extension');
      final bytes = await File(exported.filePath!).readAsBytes();
      expect(bytes.length, inInclusiveRange(1, 1024 * 1024));

      final imported = await receiver.services.importService.import(
        ImportRequest(
          bytes: bytes,
          sourcePath: p.basename(exported.filePath!),
          format: receiver.services.formatRegistry.byExtension(extension)!,
          targetFolder: receiver.paths.landmarks,
        ),
        collectionName: 'Apex ${extension.toUpperCase()} pilot',
      );
      expect(imported.success, isTrue, reason: imported.errorMessage);
      expect(imported.warnings, isEmpty);
      expect(imported.createdPaths, hasLength(1));
      final collection =
          (await receiver.services.repository.load(imported.createdPaths.single)).content as LdkFileObject;
      final restored = collection.objects.single as WaypointObject;
      expect(restored.location, original.location);
      expect(restored.userMetadata.name, original.userMetadata.name);
      expect(restored.userMetadata.description, original.userMetadata.description);
      expect(restored.userMetadata.colorValue, original.userMetadata.colorValue);
      expect(restored.userMetadata.iconId, original.userMetadata.iconId);
      expect(await File(source).readAsBytes(), sourceBytes);

      // Retain only synthetic exports when explicitly requested for device testing.
      final output = Platform.environment['SABYRMAP_FORMAT_TEST_OUTPUT'];
      if (output != null && output.isNotEmpty) {
        await Directory(output).create(recursive: true);
        await File(p.join(output, p.basename(exported.filePath!))).writeAsBytes(bytes);
      }
    });
  }
}
