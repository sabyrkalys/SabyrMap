import 'dart:io';
import 'dart:typed_data';

import 'package:app/exceptions/storage_exception.dart';
import 'package:app/landmarks/drafts/marker_draft.dart';
import 'package:app/landmarks/drafts/waypoint_patch.dart';
import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/repository/file_naming.dart';
import 'package:app/landmarks/services/landmark_services.dart';
import 'package:app/landmarks/validation/validation_result.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../app/landmark_services_provider.dart';
import 'waypoint_color.dart';
import 'waypoint_dialog/waypoint_data.dart';

/// Правки путевых точек из диалогов карты — файлы `.wpt` через сервисы
/// меток. Отдельной модели точки нет: карта и списки читают точки из
/// индекса меток, а он обновляется после каждой записи.
///
/// Поля диалога хранятся в пользовательских метаданных: тип метки —
/// `type`, заметка — `description`, цвет — `color` (ARGB), значок из
/// библиотеки — `user_icon`, комментарий и значок метки — `comment` и
/// `icon`.
class WaypointEdits {
  WaypointEdits(this._services);

  final LandmarkServices _services;

  /// Ключ типа метки приложения в метаданных.
  static const String typeKey = 'type';

  /// Имена всех путевых точек — для следующего «Путевая точка N».
  Iterable<String> get names => _services.index.byType(LandmarkType.waypoint).map((item) => item.name);

  /// Новая точка и отдельные файлы её вложений в рабочем хранилище.
  /// [WaypointMediaWriteException] означает, что метка с вложениями сохранена,
  /// но одну или несколько отдельных копий записать не удалось.
  Future<String> create({
    required String name,
    required String type,
    required String note,
    required String? color,
    required double lat,
    required double lng,
    String? iconFileName,
    String? folder,
    Map<String, Object> extra = const {},
  }) async {
    final path = await _guard(
      'Could not create waypoint',
      () => _services.creation.create(
        MarkerDraft(
          type: LandmarkType.waypoint,
          longitude: lng,
          latitude: lat,
          name: name,
          description: note,
          colorValue: _argb(color),
          targetFolder: folder,
          extraMetadata: {typeKey: type, LandmarkMetadata.userIconKey: ?iconFileName, ...extra},
        ),
      ),
    );
    final pictureSaved = await _writeMediaCopy(
      path,
      extra[LandmarkMetadata.waypointPhotoKey],
      _services.paths.pictures,
      'jpg',
    );
    final audioSaved = await _writeMediaCopy(
      path,
      extra[LandmarkMetadata.waypointAudioKey],
      _services.paths.audio,
      'm4a',
    );
    if (!pictureSaved || !audioSaved) {
      throw WaypointMediaWriteException(pictureFailed: !pictureSaved, audioFailed: !audioSaved);
    }
    return path;
  }

  Future<bool> _writeMediaCopy(String waypoint, Object? attachment, String directory, String extension) async {
    if (attachment is! Uint8List || attachment.isEmpty) return true;
    final name = FileNaming.exportBasename(p.basenameWithoutExtension(waypoint));
    try {
      await Directory(directory).create(recursive: true);
      await FileNaming.writeUnique(
        directory,
        '$name.$extension',
        (target) => _services.storage.atomicWriteBytes(target, attachment),
      );
      return true;
    } on FileSystemException {
      return false;
    } on StorageException {
      return false;
    }
  }

  /// Правка точки [path]; [iconFileName] null — значок из библиотеки
  /// снимается.
  Future<void> update(
    String path, {
    required String name,
    required String type,
    required String note,
    required String? color,
    required String? iconFileName,
  }) => _guard('Could not update waypoint', () {
    return _services.waypoints.update(
      path,
      WaypointPatch(
        name: name,
        description: note,
        extra: {typeKey: type, LandmarkMetadata.colorKey: _argb(color), LandmarkMetadata.userIconKey: iconFileName},
      ),
    );
  });

  Future<void> updateMediaParameters(String path, WaypointObject original, WaypointData data) async {
    await _guard(
      'Не удалось обновить параметры метки',
      () => _services.waypoints.update(
        path,
        WaypointPatch(
          name: data.name.isEmpty ? null : data.name,
          description: data.note,
          comment: data.comment,
          latitude: data.point?.latitude,
          longitude: data.point?.longitude,
          extra: {
            typeKey: data.type,
            LandmarkMetadata.colorKey: data.colorValue,
            LandmarkMetadata.userIconKey: data.iconId,
            LandmarkMetadata.iconKey: data.markerIconId,
            LandmarkMetadata.waypointCourseKey: data.course,
            if (data.website != null) LandmarkMetadata.websiteKey: data.website!.isEmpty ? null : data.website,
            if (data.keywords != null) LandmarkMetadata.keywordsKey: data.keywords!.isEmpty ? null : data.keywords,
            if (!identical(data.photo, original.userMetadata.waypointPhoto))
              LandmarkMetadata.waypointPhotoKey: data.photo,
            if (!identical(data.audio, original.userMetadata.waypointAudio))
              LandmarkMetadata.waypointAudioKey: data.audio,
          },
        ),
        expected: original,
      ),
    );
    final mediaPath = LandmarkItem.fileOf(path);
    final pictureSaved =
        identical(data.photo, original.userMetadata.waypointPhoto) ||
        await _writeMediaCopy(mediaPath, data.photo, _services.paths.pictures, 'jpg');
    final audioSaved =
        identical(data.audio, original.userMetadata.waypointAudio) ||
        await _writeMediaCopy(mediaPath, data.audio, _services.paths.audio, 'm4a');
    if (!pictureSaved || !audioSaved) {
      throw WaypointMediaWriteException(pictureFailed: !pictureSaved, audioFailed: !audioSaved);
    }
  }

  Future<void> delete(String path) => _guard('Could not delete waypoint', () => _services.waypoints.delete(path));

  static Future<T> _guard<T>(String what, Future<T> Function() action) async {
    try {
      return await action();
    } on ValidationException catch (e) {
      throw WaypointException(e.errors.join('; '));
    } on Exception catch (e) {
      throw WaypointException('$what: $e');
    }
  }

  /// `#RRGGBB` → непрозрачный ARGB; null — без своего цвета.
  static int? _argb(String? hex) => hex == null ? null : colorFromHex(hex).toARGB32();
}

final waypointEditsProvider = Provider<WaypointEdits>((ref) => WaypointEdits(ref.watch(landmarkServicesProvider)));

class WaypointMediaWriteException implements Exception {
  const WaypointMediaWriteException({required this.pictureFailed, required this.audioFailed});

  final bool pictureFailed;
  final bool audioFailed;
}

class WaypointException implements Exception {
  const WaypointException(this.message);

  final String message;

  @override
  String toString() => 'WaypointException: $message';
}
