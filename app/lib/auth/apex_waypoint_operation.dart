import 'dart:convert';
import 'dart:typed_data';

import '../icons/icon_library_scanner.dart';
import '../landmarks/drafts/waypoint_patch.dart';
import '../landmarks/models/landmark_file.dart';
import '../landmarks/validation/waypoint_validator.dart';

/// The draft SabyrMap payload for one waypoint in a personal Apex project.
/// A caller must authenticate and decrypt the envelope before parsing it.
class ApexWaypointOperation {
  const ApexWaypointOperation._({
    required this.operationId,
    required this.objectId,
    required this.projectId,
    required this.baseRevision,
    required this.waypoint,
  });

  static const schemaVersion = 1;
  static const _maxPayloadBytes = 128 * 1024;
  static const _maxRevision = 0x7FFFFFFF;
  static final _uuidV4 = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
  static final _identifier = RegExp(r'^[a-zA-Z0-9_-]+$');
  static final _unsafeIconPath = RegExp(r'[:\\\x00-\x1f\x7f]');

  /// The caller assigns and persists both IDs before encoding. An update
  /// keeps the object's ID and uses a new operation ID.
  factory ApexWaypointOperation.fromWaypoint({
    required String operationId,
    required String objectId,
    required String projectId,
    required int baseRevision,
    required WaypointObject waypoint,
  }) {
    if (!_isUuid(operationId) || !_isUuid(objectId) || operationId == objectId) {
      throw const FormatException('Некорректный идентификатор метки или операции');
    }
    if (projectId.length > 200 || !_identifier.hasMatch(projectId)) {
      throw const FormatException('Некорректный проект');
    }
    if (baseRevision < 0 || baseRevision >= _maxRevision) {
      throw const FormatException('Некорректная версия метки');
    }

    final metadata = waypoint.userMetadata;
    if (metadata.waypointPhoto?.isNotEmpty == true || metadata.waypointAudio?.isNotEmpty == true) {
      throw const FormatException('Фото и аудио пока нельзя передать в операции метки');
    }
    final name = _optional<String>(metadata.entries, LandmarkMetadata.nameKey);
    final description = _optional<String>(metadata.entries, LandmarkMetadata.descriptionKey);
    final color = _optional<int>(metadata.entries, LandmarkMetadata.colorKey);
    final iconId = _optional<String>(metadata.entries, LandmarkMetadata.iconKey);
    final iconFile = _optional<String>(metadata.entries, LandmarkMetadata.userIconKey);
    if (iconId != null && (iconId.length > 128 || !_identifier.hasMatch(iconId))) {
      throw const FormatException('Некорректный идентификатор значка метки');
    }
    if (iconFile != null &&
        (iconFile.length > 512 ||
            _unsafeIconPath.hasMatch(iconFile) ||
            iconFileFormatForPath(iconFile) == null ||
            iconFile.split('/').any((part) => part.isEmpty || part == '.' || part == '..'))) {
      throw const FormatException('Некорректный путь значка метки');
    }

    final point = waypoint.location;
    final validation = WaypointValidator.validatePatch(
      WaypointPatch(
        name: name,
        description: description,
        colorValue: color,
        longitude: point.longitude,
        latitude: point.latitude,
      ),
    );
    if (!validation.isValid || (name?.length ?? 0) > WaypointValidator.maxNameLength) {
      throw const FormatException('Некорректные координаты или свойства метки');
    }

    return ApexWaypointOperation._(
      operationId: operationId,
      objectId: objectId,
      projectId: projectId,
      baseRevision: baseRevision,
      waypoint: WaypointObject(
        location: LandmarkLocation(longitude: point.longitude, latitude: point.latitude),
        userMetadata: LandmarkMetadata(
          entries: Map.unmodifiable({
            LandmarkMetadata.nameKey: ?name,
            LandmarkMetadata.descriptionKey: ?description,
            LandmarkMetadata.colorKey: ?color,
            LandmarkMetadata.iconKey: ?iconId,
            LandmarkMetadata.userIconKey: ?iconFile,
          }),
        ),
      ),
    );
  }

  /// Parse only data for the personal project already selected by the receiver.
  factory ApexWaypointOperation.fromJson(Map<String, dynamic> json, {required String expectedProjectId}) {
    const keys = {
      'schema_version',
      'operation_id',
      'object_id',
      'project_id',
      'action',
      'base_revision',
      'revision',
      'waypoint',
    };
    const waypointKeys = {'type', 'geometry', 'properties'};
    const propertyKeys = {
      LandmarkMetadata.nameKey,
      LandmarkMetadata.descriptionKey,
      LandmarkMetadata.colorKey,
      LandmarkMetadata.iconKey,
      LandmarkMetadata.userIconKey,
    };
    if (json.length != keys.length || !json.keys.every(keys.contains)) {
      throw const FormatException('Неизвестные или отсутствующие поля операции');
    }
    if (json
        case {
          'schema_version': schemaVersion,
          'operation_id': final String opId,
          'object_id': final String objectId,
          'project_id': final String projectId,
          'action': final String action,
          'base_revision': final int baseRevision,
          'revision': final int revision,
          'waypoint': final Map<String, dynamic> feature,
        }
        when json['schema_version'] is int &&
            projectId == expectedProjectId &&
            baseRevision >= 0 &&
            baseRevision < _maxRevision &&
            revision == baseRevision + 1 &&
            action == (baseRevision == 0 ? 'create' : 'update') &&
            feature.length == waypointKeys.length &&
            feature.keys.every(waypointKeys.contains)) {
      if (feature case {
        'type': 'Feature',
        'geometry': {'type': 'Point', 'coordinates': [final num longitude, final num latitude]},
        'properties': final Map<String, dynamic> properties,
      } when (feature['geometry'] as Map).length == 2 && properties.keys.every(propertyKeys.contains)) {
        return ApexWaypointOperation.fromWaypoint(
          operationId: opId,
          objectId: objectId,
          projectId: projectId,
          baseRevision: baseRevision,
          waypoint: WaypointObject(
            location: LandmarkLocation(longitude: longitude.toDouble(), latitude: latitude.toDouble()),
            userMetadata: LandmarkMetadata(entries: properties),
          ),
        );
      }
    }
    throw const FormatException('Неподдерживаемая операция метки или область Apex');
  }

  final String operationId;
  final String objectId;
  final String projectId;
  final int baseRevision;
  final WaypointObject waypoint;

  int get revision => baseRevision + 1;

  Map<String, dynamic> toJson() => {
    'schema_version': schemaVersion,
    'operation_id': operationId,
    'object_id': objectId,
    'project_id': projectId,
    'action': baseRevision == 0 ? 'create' : 'update',
    'base_revision': baseRevision,
    'revision': revision,
    'waypoint': {
      'type': 'Feature',
      'geometry': {
        'type': 'Point',
        'coordinates': [waypoint.location.longitude, waypoint.location.latitude],
      },
      'properties': {...waypoint.userMetadata.entries},
    },
  };

  static ApexWaypointOperation decode(Uint8List bytes, {required String expectedProjectId}) {
    if (bytes.length > _maxPayloadBytes) throw const FormatException('Операция метки слишком велика');
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      // A decoder error may embed a fragment of the plaintext in its message.
      throw const FormatException('Не удалось разобрать операцию метки');
    }
    if (json is! Map<String, dynamic>) throw const FormatException('Операция метки должна быть объектом JSON');
    return ApexWaypointOperation.fromJson(json, expectedProjectId: expectedProjectId);
  }

  Uint8List encode() {
    final bytes = utf8.encode(jsonEncode(toJson()));
    if (bytes.length > _maxPayloadBytes) throw const FormatException('Операция метки слишком велика');
    return bytes;
  }

  static bool _isUuid(String value) => value.length == 36 && _uuidV4.hasMatch(value);

  static T? _optional<T>(Map<String, dynamic> properties, String key) {
    if (!properties.containsKey(key)) return null;
    final value = properties[key];
    if (value is! T) throw const FormatException('Некорректный тип свойства метки');
    return value;
  }
}
