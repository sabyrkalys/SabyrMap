import 'dart:convert';
import 'dart:io';

import 'package:app/landmarks/import_export/registry/format_registry.dart';
import 'package:app/landmarks/models/landmark_type.dart';
import 'package:app/map/transfer/map_file_transfer.dart';
import 'package:app/share/document_import_classifier.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final registry = FormatRegistry.buildDefault();
  final classifier = DocumentImportClassifier(registry);
  late Directory scratch;

  setUp(() async => scratch = await Directory.systemTemp.createTemp('classified-import-'));
  tearDown(() => scratch.delete(recursive: true));

  Future<ImportDestination> classify(String name, String content, {bool zip = false}) async {
    final bytes = utf8.encode(content);
    // Android passes an extensionless staging path alongside the real name.
    final file = File('${scratch.path}/incoming.tmp');
    await file.writeAsBytes(
      zip ? ZipEncoder().encodeBytes(Archive()..addFile(ArchiveFile.bytes('doc.kml', bytes))) : bytes,
    );
    return classifier.classify(file.path, name);
  }

  test('each registered exchange format and native landmark type is available to the picker', () async {
    for (final extension in {
      ...LandmarkType.extensions,
      ...registry.importers.expand((descriptor) => descriptor.extensions),
      ...MapFileTransfer.extensions,
    }) {
      expect(classifier.supportsFilename('incoming.${extension.toUpperCase()}'), isTrue, reason: extension);
      if (const {'json', 'kml', 'kmz'}.contains(extension)) continue;
      final expected = MapFileTransfer.extensions.contains(extension)
          ? ImportDestination.maps
          : ImportDestination.landmarks;
      expect(await classifier.classify('unused', 'incoming.$extension'), expected, reason: extension);
    }
    expect(await classifier.classify('unused', 'Field.MBTILES.JPG'), ImportDestination.maps);
    expect(classifier.supportsFilename('notes.txt'), isFalse);
  });

  test('KML and KMZ route placemarks and ground overlays by content', () async {
    const placemark = '<Placemark><LineString><coordinates>1,2 2,3</coordinates></LineString></Placemark>';
    const overlay = '<GroundOverlay><Icon><href>tile.png</href></Icon></GroundOverlay>';
    for (final zip in [false, true]) {
      final filename = zip ? 'document.kmz' : 'document.kml';
      expect(await classify(filename, '<kml>$placemark</kml>', zip: zip), ImportDestination.landmarks);
      expect(await classify(filename, '<kml>$overlay</kml>', zip: zip), ImportDestination.maps);
      expect(await classify(filename, '<kml>$placemark$overlay</kml>', zip: zip), ImportDestination.maps);
    }
    await expectLater(classify('empty.kml', '<kml/>'), throwsFormatException);
  });

  test('shared JSON suffix distinguishes MapLibre styles and GeoJSON', () async {
    expect(await classify('style.json', '{"version":8,"sources":{},"layers":[]}'), ImportDestination.maps);
    expect(await classify('points.json', '{"type":"Point","coordinates":[1,2]}'), ImportDestination.landmarks);
    await expectLater(classify('settings.json', '{"type":"settings"}'), throwsFormatException);
  });
}
