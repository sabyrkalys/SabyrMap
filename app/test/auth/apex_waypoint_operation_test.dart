import 'dart:convert';
import 'dart:typed_data';

import 'package:app/auth/apex_waypoint_operation.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:flutter_test/flutter_test.dart';

const _objectId = 'e84a92d0-d987-4390-9f05-09ca6bfe355a';
const _createId = '6a3f3882-4910-47b4-8952-7108df83dbbf';
const _updateId = '9eadcb77-a82c-4295-8006-e070ff8181ad';
const _projectId = 'test-project';

const _waypoint = WaypointObject(
  location: LandmarkLocation(longitude: 12.34, latitude: -56.78),
  userMetadata: LandmarkMetadata(
    entries: {
      LandmarkMetadata.nameKey: 'Тестовая точка',
      LandmarkMetadata.descriptionKey: 'Синтетическая метка\nдля проверки обмена',
      LandmarkMetadata.colorKey: 0xFE009688,
      LandmarkMetadata.iconKey: 'none',
      LandmarkMetadata.userIconKey: 'Тест/Флаг 1.svg',
    },
  ),
);

ApexWaypointOperation _operation({
  WaypointObject waypoint = _waypoint,
  int baseRevision = 0,
  String operationId = _createId,
}) => ApexWaypointOperation.fromWaypoint(
  operationId: operationId,
  objectId: _objectId,
  projectId: _projectId,
  baseRevision: baseRevision,
  waypoint: waypoint,
);

ApexWaypointOperation _decode(Uint8List bytes) => ApexWaypointOperation.decode(bytes, expectedProjectId: _projectId);

void main() {
  test('a synthetic waypoint preserves all first-stage fields in the JSON round trip', () {
    final original = _operation();
    final json = original.toJson();
    expect(json['schema_version'], 1);
    expect(json['action'], 'create');
    expect(json['waypoint'], {
      'type': 'Feature',
      'geometry': {
        'type': 'Point',
        'coordinates': [12.34, -56.78],
      },
      'properties': _waypoint.userMetadata.entries,
    });
    final parsed = _decode(original.encode());
    expect(parsed.waypoint, _waypoint);
    expect(parsed.operationId, _createId);
    expect(parsed.objectId, _objectId);
    expect(parsed.projectId, _projectId);
    expect(parsed.revision, 1);
    expect(parsed.encode(), original.encode());
  });

  test('an update can change the name and position while retaining the object ID', () {
    final updated = WaypointObject(
      location: const LandmarkLocation(longitude: -9, latitude: 3),
      userMetadata: _waypoint.userMetadata.withEntries({LandmarkMetadata.nameKey: 'Новая тестовая точка'}),
    );
    final create = _operation();
    final update = _decode(
      _operation(waypoint: updated, baseRevision: create.revision, operationId: _updateId).encode(),
    );
    expect(update.toJson()['action'], 'update');
    expect(update.baseRevision, create.revision);
    expect(update.revision, 2);
    expect(update.objectId, create.objectId);
    expect(update.operationId, isNot(create.operationId));
    expect(update.waypoint, updated);
  });

  test('rejects a different project, unknown schema, malformed IDs, and inconsistent action or revision', () {
    final json = _operation().toJson();
    expect(() => ApexWaypointOperation.fromJson(json, expectedProjectId: 'another-project'), throwsFormatException);
    for (final overrides in [
      {'schema_version': 2},
      {'schema_version': 1.0},
      {'project_id': '../test-project'},
      {'operation_id': _objectId},
      {'object_id': 'path-to-point.wpt'},
      {'action': 'update'},
      {'base_revision': -1},
      {'revision': 9},
      {'unknown': true},
    ]) {
      expect(
        () => ApexWaypointOperation.fromJson({...json, ...overrides}, expectedProjectId: _projectId),
        throwsFormatException,
        reason: '$overrides',
      );
    }
  });

  test('rejects non-points, out-of-range coordinates and unsupported properties', () {
    final json = _operation().toJson();
    void invalid(Map<String, dynamic> patch) {
      final feature = json['waypoint'] as Map<String, dynamic>;
      final bytes = utf8.encode(
        jsonEncode({
          ...json,
          'waypoint': {...feature, ...patch},
        }),
      );
      expect(() => _decode(bytes), throwsFormatException);
    }

    for (final invalidGeometry in [
      {
        'type': 'LineString',
        'coordinates': [0, 0],
      },
      {
        'type': 'Point',
        'coordinates': [180.01, 0],
      },
      {
        'type': 'Point',
        'coordinates': [0, -91],
      },
      {
        'type': 'Point',
        'coordinates': ['0', 0],
      },
      {
        'type': 'Point',
        'coordinates': [0, 0, 1],
      },
      {
        'type': 'Point',
        'coordinates': [0, 0],
        'unknown': 0,
      },
    ]) {
      invalid({'geometry': invalidGeometry});
    }
    for (final invalidProperties in [
      {LandmarkMetadata.nameKey: 123},
      {LandmarkMetadata.colorKey: 0x100000000},
      {LandmarkMetadata.userIconKey: '../private.svg'},
      {LandmarkMetadata.userIconKey: r'C:\private.svg'},
      {LandmarkMetadata.iconKey: 'https://example.test/icon.svg'},
      {LandmarkMetadata.waypointAudioKey: 'not-supported'},
    ]) {
      invalid({'properties': invalidProperties});
    }
  });

  test('rejects invalid bytes without including plaintext in the parse error', () {
    expect(() => _decode(Uint8List(128 * 1024 + 1)), throwsFormatException);
    expect(() => _decode(Uint8List.fromList([0xFF])), throwsFormatException);
    expect(() => _decode(utf8.encode('[]')), throwsFormatException);
    expect(
      () => _decode(utf8.encode('{"name":"private-example" malformed')),
      throwsA(isA<FormatException>().having((e) => e.toString(), 'message', isNot(contains('private-example')))),
    );
  });

  test('rejects exporting photo and audio attachments in a first-stage operation', () {
    for (final key in [LandmarkMetadata.waypointPhotoKey, LandmarkMetadata.waypointAudioKey]) {
      final waypoint = _waypoint.withUserMetadata(
        _waypoint.userMetadata.withEntries({
          key: Uint8List.fromList([1]),
        }),
      );
      expect(() => _operation(waypoint: waypoint), throwsFormatException);
    }
  });
}
