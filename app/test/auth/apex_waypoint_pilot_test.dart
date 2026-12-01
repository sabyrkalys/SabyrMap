import 'dart:io';

import 'package:app/auth/apex_waypoint_operation.dart';
import 'package:app/auth/apex_waypoint_pilot.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:flutter_test/flutter_test.dart';

import '../landmarks/services/fixture.dart';

const _id = 'e84a92d0-d987-4390-9f05-09ca6bfe355a';
const _operationId = '6a3f3882-4910-47b4-8952-7108df83dbbf';
const _otherOperationId = '9eadcb77-a82c-4295-8006-e070ff8181ad';
const _point = WaypointObject(
  location: LandmarkLocation(longitude: -0.1246, latitude: 51.5009),
  userMetadata: LandmarkMetadata(
    entries: {
      LandmarkMetadata.nameKey: 'Тест обмена Apex',
      LandmarkMetadata.descriptionKey: 'Синтетическая точка',
      LandmarkMetadata.colorKey: 0xFF00897B,
      LandmarkMetadata.iconKey: 'none',
    },
  ),
);

ApexWaypointOperation _operation({String operationId = _operationId, int baseRevision = 0}) =>
    ApexWaypointOperation.fromWaypoint(
      operationId: operationId,
      objectId: _id,
      projectId: 'test-project',
      baseRevision: baseRevision,
      waypoint: _point,
    );

void main() {
  test('concurrent delivery and a new importer keep one persisted file and index entry', () async {
    final f = await ServicesFixture.create();
    addTearDown(f.dispose);
    final repo = f.services.repository;
    final results = await Future.wait([
      ApexPilotWaypointImporter(repo).apply(_operation()),
      ApexPilotWaypointImporter(repo).apply(_operation()),
    ]);
    final repeated = await ApexPilotWaypointImporter(repo).apply(_operation());
    expect(results.map((r) => r.created), [true, false]);
    expect(repeated.created, isFalse);
    expect(repeated.path, results.first.path);
    expect(await Directory(File(repeated.path).parent.path).list().toList(), hasLength(1));
    final saved = (await repo.load(repeated.path)).content as WaypointObject;
    expect(saved.location, _point.location);
    expect(saved.userMetadata, _point.userMetadata);
    expect(f.services.index.byPath(repeated.path)?.name, 'Тест обмена Apex');
  });

  test('an existing object with another operation and an unsupported update are rejected', () async {
    final f = await ServicesFixture.create();
    addTearDown(f.dispose);
    final importer = ApexPilotWaypointImporter(f.services.repository);
    final original = await importer.apply(_operation());
    await expectLater(importer.apply(_operation(operationId: _otherOperationId)), throwsFormatException);
    await expectLater(importer.apply(_operation(baseRevision: 1)), throwsFormatException);
    final saved = (await f.services.repository.load(original.path)).content as WaypointObject;
    expect(saved.userMetadata, _point.userMetadata);
    expect(await importer.apply(_operation()), (created: false, path: original.path));
  });
}
