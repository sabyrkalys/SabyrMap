import 'dart:convert';
import 'dart:typed_data';

import 'package:app/landmarks/import_export/import/import_request.dart';
import 'package:app/landmarks/import_export/import/import_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../services/fixture.dart';

void main() {
  test('repeated delivery with a different name keeps one collection, including after a new service starts', () async {
    final fixture = await ServicesFixture.create();
    addTearDown(fixture.dispose);
    final services = fixture.services;
    final folder = services.paths.importedLandmarks;
    final bytes = Uint8List.fromList(
      utf8.encode(
        '<kml xmlns="http://www.opengis.net/kml/2.2"><Placemark><name>Test waypoint</name>'
        '<Point><coordinates>-0.12,51.5</coordinates></Point></Placemark></kml>',
      ),
    );
    ImportRequest request(String name) => ImportRequest(
      bytes: bytes,
      sourcePath: name,
      format: services.formatRegistry.byExtension('kml')!,
      targetFolder: folder,
    );
    final deliveries = await Future.wait([
      services.importService.importCollectionOnce(request('first.kml'), collectionName: 'first.kml'),
      services.importService.importCollectionOnce(request('replay.kml'), collectionName: 'replay.kml'),
    ]);
    final path = deliveries.first.result.createdPaths.single;
    expect(deliveries.first.existingPath, isNull);
    expect(deliveries.last.result.success, isTrue);
    expect(deliveries.last.result.createdPaths, isEmpty);
    expect(deliveries.last.existingPath, path);

    final restarted = ImportService(services.repository, services.folders, services.formatRegistry, services.editor);
    final replay = await restarted.importCollectionOnce(request('later.kml'), collectionName: 'later.kml');
    expect(replay.existingPath, path);
    expect(await services.repository.listIn(folder), [path]);
  });
}
