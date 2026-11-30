import 'dart:convert';
import 'dart:io';

import 'package:app/landmarks/import_export/export/export_options.dart';
import 'package:app/landmarks/import_export/export/export_request.dart';
import 'package:app/landmarks/import_export/formats/kml/kml_serializer.dart';
import 'package:app/landmarks/import_export/import/import_request.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/mediafile/mediafile_subfolders.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../services/fixture.dart';

void main() {
  test('KMZ embeds the camera photo and custom icon for import on another device', () async {
    final sender = await ServicesFixture.create();
    final receiver = await ServicesFixture.create();
    addTearDown(sender.dispose);
    addTearDown(receiver.dispose);
    final photo = image.encodeJpg(image.Image(width: 80, height: 60));
    final icon = image.encodePng(image.Image(width: 32, height: 32));
    const reference = 'pilot/custom-pin.png';
    final iconFile = File(p.join(sender.paths.appRoot, kCustomTypesSubfolder, reference));
    await iconFile.parent.create(recursive: true);
    await iconFile.writeAsBytes(icon);
    final point = WaypointObject(
      location: const LandmarkLocation(longitude: -0.1246, latitude: 51.5009),
      userMetadata: LandmarkMetadata(
        entries: {
          LandmarkMetadata.nameKey: 'Тест NX809J: фото и иконка',
          LandmarkMetadata.descriptionKey: 'Проверка KMZ с вложениями.',
          LandmarkMetadata.colorKey: 0xFF00897B,
          LandmarkMetadata.userIconKey: reference,
          LandmarkMetadata.waypointPhotoKey: photo,
        },
      ),
    );
    final result = await sender.services.exportService.export(
      ExportRequest(
        objects: [point, point],
        format: sender.services.formatRegistry.byId('kml')!,
        options: const ExportOptions(extras: {KmlSerializer.asKmz: true, KmlSerializer.embedPictures: true}),
        targetFolder: p.join(sender.root.path, 'exports'),
        preferredFilename: 'nx809j-photo-icon.kmz',
      ),
    );
    expect(result.success, isTrue, reason: result.errorMessage);
    expect(result.warnings, isEmpty);
    final bytes = await File(result.filePath!).readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    final doc = XmlDocument.parse(utf8.decode(archive.findFile('doc.kml')!.readBytes()!));
    final hrefs = doc.descendantElements.where((e) => e.localName == 'href').map((e) => e.innerText).toList();
    expect(hrefs, hasLength(2));
    expect(hrefs.toSet(), hasLength(1));
    expect(hrefs.first, startsWith('icons/'));
    expect(archive.findFile(hrefs.first)!.readBytes(), icon);
    expect(archive.files.where((e) => e.name.startsWith('icons/')), hasLength(1));

    final imported = await receiver.services.importService.import(
      ImportRequest(
        bytes: bytes,
        sourcePath: result.filePath!,
        format: receiver.services.formatRegistry.byExtension('kmz')!,
        targetFolder: receiver.paths.landmarks,
      ),
      collectionName: 'NX809J photo icon',
    );
    expect(imported.success, isTrue, reason: imported.errorMessage);
    expect(imported.warnings, isEmpty);
    final collection = (await receiver.services.repository.load(imported.createdPaths.single)).content as LdkFileObject;
    expect(collection.objects, hasLength(2));
    for (final restored in collection.objects.cast<WaypointObject>()) {
      expect(restored.location, point.location);
      expect(restored.userMetadata.name, point.userMetadata.name);
      expect(restored.userMetadata.description, point.userMetadata.description);
      expect(restored.userMetadata.colorValue, point.userMetadata.colorValue);
      expect(restored.userMetadata.waypointPhoto, photo);
      expect(restored.userMetadata.userIcon, isNotNull);
      final restoredIcon = File(p.join(receiver.paths.appRoot, kCustomTypesSubfolder, restored.userMetadata.userIcon!));
      expect(await restoredIcon.readAsBytes(), icon);
    }
  });
}
