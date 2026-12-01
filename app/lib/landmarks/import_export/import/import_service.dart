import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/exceptions/serialization_exception.dart';
import 'package:app/exceptions/storage_exception.dart';
import 'package:app/landmarks/composite/statistics/composite_calculator.dart';
import 'package:app/landmarks/composite/validation/composite_validator.dart';
import 'package:app/landmarks/import_export/formats/gpx/gpx_parser.dart';
import 'package:app/landmarks/import_export/registry/format_descriptor.dart';
import 'package:app/landmarks/import_export/registry/format_registry.dart';
import 'package:app/landmarks/import_export/utils/elevation_source.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/models/landmark_hierarchy.dart';
import 'package:app/landmarks/repository/landmark_repository.dart';
import 'package:app/landmarks/repository/file_naming.dart';
import 'package:app/landmarks/serialization/landmark_codec.dart';
import 'package:app/landmarks/services/folder_service.dart';
import 'package:app/landmarks/services/metadata_editor.dart';
import 'package:app/landmarks/validation/validation_result.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'import_options.dart';
import 'import_document.dart';
import 'import_icons.dart';
import 'import_request.dart';
import 'import_result.dart';

/// Импорт файлов других форматов в метки sabyrmap. Исходный файл не
/// меняется; каждый найденный объект сохраняется отдельным файлом метки.
class ImportService {
  ImportService(
    this._repository,
    this._folders,
    this._registry,
    this._editor, {
    CompositeCalculator calculator = const CompositeCalculator(),
    DateTime Function()? clock,
  }) : _calculator = calculator,
       _clock = clock ?? DateTime.now;

  final LandmarkRepository _repository;
  final FolderService _folders;
  final FormatRegistry _registry;
  final MetadataEditor _editor;
  final CompositeCalculator _calculator;
  final DateTime Function() _clock;

  static const sourceDigestKey = 'import_source_sha256';

  Future<void> _collectionImports = Future.value();

  /// Imports one collection per source digest in the chosen folder.
  /// A repeated delivery can have a different transport name.
  Future<({ImportResult result, String? existingPath})> importCollectionOnce(
    ImportRequest request, {
    required String collectionName,
  }) {
    final operation = _collectionImports.then((_) async {
      final directory = request.options.folder ?? request.targetFolder;
      final digest = sha256.convert(request.bytes).toString();
      for (final path in await _repository.listIn(directory)) {
        if (p.extension(path).toLowerCase() != '.ldk') continue;
        try {
          final content = (await _repository.load(path)).content;
          if (content is LdkFileObject && content.technicalMetadata.entries[sourceDigestKey] == digest) {
            return (result: const ImportResult(success: true), existingPath: path);
          }
        } on Exception {
          // A missing or unreadable collection cannot satisfy a received import.
        }
      }
      final result = await import(request, collectionName: collectionName, sourceDigest: digest);
      return (result: result, existingPath: null);
    });
    _collectionImports = operation.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return operation;
  }

  /// Импортирует [request]. Файл, который не удалось разобрать, — неудача;
  /// отдельные непрочитанные или неверные объекты — предупреждения.
  Future<ImportResult> import(ImportRequest request, {String? collectionName, String? sourceDigest}) async {
    final adapter = request.format.importAdapter;
    if (adapter == null) return ImportResult.failure('${request.format.displayName} cannot be imported');
    final options = collectionName == null
        ? request.options
        : request.options.copyWith(extras: {...request.options.extras, GpxParser.includeWaypointsInTrack: false});
    final warnings = <String>[?options.elevation.warning];

    final ImportDocument document;
    try {
      document = await adapter.parseDocument(request.bytes, options, onWarning: warnings.add);
    } on FormatException catch (e) {
      return ImportResult.failure('Cannot read ${p.basename(request.sourcePath)}: ${e.message}', warnings: warnings);
    } on UnsupportedError catch (e) {
      return ImportResult.failure('Cannot read ${p.basename(request.sourcePath)}: ${e.message}', warnings: warnings);
    }
    final objects = document.objects;
    final tree = document.tree;
    final keepFolders = collectionName != null && tree != null && tree.children.any((e) => e is LandmarkTreeFolder);
    if (objects.isEmpty && !keepFolders) {
      if (collectionName != null) return ImportResult.failure('В файле нет меток', warnings: warnings);
      return ImportResult(
        success: true,
        warnings: [...warnings, 'No objects found in ${p.basename(request.sourcePath)}'],
      );
    }

    final directory = options.folder ?? request.targetFolder;
    final paths = <String>[];
    final types = <LandmarkType>[];
    final collection = <LandmarkObject>[];
    final indexes = <int, int>{};
    final icons = ImportIcons(_repository.storage, document.icons);
    for (final (i, object) in objects.indexed) {
      final label = '${object.type.extension} ${i + 1} (${object.userMetadata.name ?? 'untitled'})';
      try {
        final check = CompositeValidator.validateObject(object);
        if (!check.isValid) throw ValidationException(check.errors);
        var stamped = _stamp(object);
        try {
          stamped = await icons.bind(stamped);
        } on Exception {
          warnings.add('Не удалось сохранить значок метки №${i + 1}');
        }
        if (collectionName == null) {
          paths.add(await _repository.save(LandmarkFile.of(stamped), directory: directory));
          types.add(object.type);
        } else {
          indexes[i] = collection.length;
          collection.add(stamped);
        }
      } on ValidationException catch (e) {
        warnings.add('$label: ${e.errors.join('; ')}, skipped');
      } on SerializationException catch (e) {
        warnings.add('$label: ${e.message}, skipped');
      } on StorageException catch (e) {
        warnings.add('$label: ${e.message}, skipped');
      }
    }
    if (collectionName != null) {
      if (collection.isEmpty && !keepFolders) {
        return ImportResult.failure('В файле нет пригодных для импорта меток', warnings: warnings);
      }
      try {
        final bytes = LandmarkCodec.encode(
          LandmarkFile.of(
            LdkFileObject(
              userMetadata: LandmarkMetadata(entries: {LandmarkMetadata.nameKey: collectionName}),
              technicalMetadata: LandmarkMetadata(
                entries: {
                  sourceDigestKey: ?sourceDigest,
                  if (tree != null) LandmarkTreeFolder.metadataKey: jsonEncode(tree.remap(indexes).toJson()),
                },
              ),
              objects: collection,
            ),
          ),
        );
        await _folders.ensureFolder(directory);
        final path = await FileNaming.writeUnique(
          directory,
          '${FileNaming.safeBasename(collectionName)}.ldk',
          (path) => _repository.storage.atomicWriteBytes(path, bytes),
        );
        await _repository.changed([path]);
        return ImportResult(
          success: true,
          createdPaths: [path],
          createdTypes: [LandmarkType.ldkFile],
          warnings: warnings,
        );
      } on Exception catch (e) {
        return ImportResult.failure('Не удалось сохранить файл меток: $e', warnings: warnings);
      }
    }
    return ImportResult(
      success: paths.isNotEmpty,
      createdPaths: paths,
      createdTypes: types,
      warnings: warnings,
      errorMessage: paths.isEmpty ? 'No object could be imported' : null,
    );
  }

  /// Опции по умолчанию из схемы формата.
  Future<ImportOptions> defaultOptions(FormatDescriptor format) async {
    final defaults = format.importAdapter?.optionsSchema.defaults ?? const <String, Object?>{};
    return ImportOptions(
      elevation: defaults.containsKey('elevationSource')
          ? ElevationSource.parse(defaults['elevationSource'])
          : ElevationSource.wgs84,
      extras: defaults,
    );
  }

  /// Импорт файла с диска: формат по расширению, опции по умолчанию,
  /// папка по умолчанию.
  Future<ImportResult> importFromFile(String path, {String? targetFolder, ImportOptions? options}) async {
    final format = _registry.byExtension(p.extension(path));
    if (format == null) return ImportResult.failure('Unknown file format: ${p.basename(path)}');
    final Uint8List bytes;
    try {
      bytes = await File(path).readAsBytes();
    } on FileSystemException catch (e) {
      return ImportResult.failure('Cannot read $path: ${e.message}');
    }
    return import(
      ImportRequest(
        bytes: bytes,
        sourcePath: path,
        format: format,
        options: options ?? await defaultOptions(format),
        targetFolder: targetFolder ?? await _folders.getDefaultFolder(),
      ),
    );
  }

  /// Пользовательские метаданные нового файла: статистика, created_at /
  /// updated_at (если в источнике не было), версия 0.
  LandmarkObject _stamp(LandmarkObject object) {
    final now = _clock().millisecondsSinceEpoch;
    final stats = _calculator.metadataFor(object);
    final entries = <String, dynamic>{
      ...object.userMetadata.entries,
      for (final MapEntry(:key, :value) in stats.set.entries) key: value,
    }..removeWhere((key, _) => stats.remove.contains(key));
    entries.putIfAbsent(LandmarkMetadata.createdAtKey, () => now);
    entries.putIfAbsent(LandmarkMetadata.updatedAtKey, () => now);
    final metadata = LandmarkMetadata(entries: entries);
    _editor.validateEntries(metadata);
    return object.withUserMetadata(metadata);
  }
}
