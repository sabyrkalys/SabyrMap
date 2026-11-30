import 'dart:io';

import 'package:app/exceptions/storage_exception.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/serialization/landmark_codec.dart';
import 'package:app/storage/storage_paths.dart';
import 'package:app/storage/storage_service.dart';
import 'package:path/path.dart' as p;

import 'file_naming.dart';

/// Файлы меток на диске: сохранение, чтение, правка, удаление, перенос.
///
/// Decision: время создания/правки (`created_at`, `updated_at`) и версия
/// хранятся в технических метаданных объекта — это свойства файла, а не
/// то, что пользователь видит и редактирует.
class LandmarkRepository {
  LandmarkRepository(this._service, this._paths, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final StorageService _service;
  final StoragePaths _paths;
  final DateTime Function() _clock;
  final _updates = <String, Future<void>>{};

  /// Файловый слой, через который пишет репозиторий (для атомарной записи
  /// файлов не-меток, например экспорта).
  StorageService get storage => _service;

  /// Кому сообщать о путях, записанных репозиторием ([LandmarkIndex.refresh]).
  /// Ждётся: когда запись вернулась, индекс уже знает о ней.
  Future<void> Function(Iterable<String> paths)? onChanged;

  /// Сообщает об изменённых путях (файлах или папках). Для записей мимо
  /// репозитория — копирования, импорта своих файлов.
  Future<void> changed(Iterable<String> paths) async => onChanged?.call(paths);

  /// Сохраняет новый объект и возвращает абсолютный путь файла.
  /// Все типы сохраняются сразу; режим правки — забота UI.
  /// [directory] по умолчанию — [StoragePaths.landmarks]. Ставит
  /// `created_at` и `updated_at` = сейчас.
  Future<String> save(LandmarkFile file, {String? directory}) async {
    final now = _clock();
    final ms = now.millisecondsSinceEpoch;
    final technical = file.content.technicalMetadata.withEntries({
      LandmarkMetadata.createdAtKey: ms,
      LandmarkMetadata.updatedAtKey: ms,
    });
    final stamped = file.withContent(file.content.withTechnicalMetadata(technical));
    final bytes = LandmarkCodec.encode(stamped);

    final dir = directory ?? _paths.landmarks;
    await _ensureDirectory(dir);
    final name = FileNaming.filename(file.content.userMetadata.name ?? '', file.type, at: now);
    final path = await FileNaming.resolveCollision(dir, name);
    await _service.atomicWriteBytes(path, bytes);
    await changed([path]);
    return path;
  }

  /// Читает файл по абсолютному пути.
  Future<LandmarkFile> load(String absolutePath) async => LandmarkCodec.decode(await _service.readBytes(absolutePath));

  /// Перезаписывает существующий файл. Версия технических метаданных —
  /// версия файла на диске + 1, `updated_at` = сейчас, `created_at`
  /// сохраняется с диска.
  Future<void> update(String absolutePath, LandmarkFile file, {LandmarkFile? expected}) {
    final path = p.normalize(absolutePath);
    final previous = _updates[path] ?? Future<void>.value();
    final write = previous.catchError((Object _) {}).then((_) => _writeUpdate(path, file, expected));
    _updates[path] = write;
    return write.whenComplete(() {
      if (identical(_updates[path], write)) _updates.remove(path);
    });
  }

  Future<void> _writeUpdate(String absolutePath, LandmarkFile file, LandmarkFile? expected) async {
    final existing = await load(absolutePath);
    if (expected != null && existing.content != expected.content) {
      throw StorageException('Файл меток изменился. Откройте его заново.', path: absolutePath);
    }
    final previous = existing.content.technicalMetadata;
    final technical = file.content.technicalMetadata
        .withEntries({
          if (previous.createdAtMs != null) LandmarkMetadata.createdAtKey: previous.createdAtMs,
          LandmarkMetadata.updatedAtKey: _clock().millisecondsSinceEpoch,
        })
        .copyWith(version: previous.version + 1);
    final bytes = LandmarkCodec.encode(file.withContent(file.content.withTechnicalMetadata(technical)));
    await _service.atomicWriteBytes(absolutePath, bytes);
    await changed([absolutePath]);
  }

  /// Удаляет файл. Необратимо; отсутствующий файл — не ошибка.
  Future<void> delete(String absolutePath) async {
    await _service.deleteFile(absolutePath);
    await changed([absolutePath]);
  }

  /// Переносит файл в папку [to] и возвращает новый путь. [newName] —
  /// новое имя файла; без расширения типа оно добавляется. Занятое имя
  /// получает суффикс `_1`, `_2`, ...
  Future<String> move(String from, String to, {String? newName}) async {
    if (!await File(from).exists()) throw StorageException('File to move does not exist', path: from);
    final ext = p.extension(from);
    var name = newName ?? p.basename(from);
    if (ext.isNotEmpty && p.extension(name).toLowerCase() != ext.toLowerCase()) name = '$name$ext';
    final target = p.join(to, name);
    if (p.equals(target, from)) return from;

    await _ensureDirectory(to);
    final path = await FileNaming.resolveCollision(to, name);
    await _service.moveFile(from, path);
    await changed([from, path]);
    return path;
  }

  /// Абсолютные пути файлов меток в [directory] (не рекурсивно), по алфавиту.
  Future<List<String>> listIn(String directory) async {
    final files = await _service.listFiles(directory, extensions: LandmarkType.extensions);
    return [for (final f in files) f.path];
  }

  Future<void> _ensureDirectory(String dir) async {
    try {
      await Directory(dir).create(recursive: true);
    } on FileSystemException catch (e) {
      throw StorageException('Cannot create folder', path: dir, cause: e);
    }
  }
}
