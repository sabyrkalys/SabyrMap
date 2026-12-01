import 'dart:io';
import 'dart:typed_data';

import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/landmarks/import_export/formats/csv/csv_adapter.dart';
import 'package:app/landmarks/import_export/formats/alpine/alpine_ldk_reader.dart';
import 'package:app/landmarks/import_export/formats/alpine/alpine_ldk_attachments.dart';
import 'package:app/landmarks/import_export/formats/shapefile_import.dart';
import 'package:app/landmarks/import_export/import/import_options.dart';
import 'package:app/landmarks/import_export/import/import_request.dart';
import 'package:app/landmarks/import_export/import/import_result.dart';
import 'package:app/landmarks/import_export/import/import_service.dart';
import 'package:app/landmarks/import_export/utils/charset_detector.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/models/landmark_hierarchy.dart';
import 'package:app/landmarks/repository/file_naming.dart';
import 'package:app/landmarks/serialization/landmark_codec.dart';
import 'package:app/landmarks/services/landmark_services.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng, LatLngBounds;
import 'package:path/path.dart' as p;

import '../../home/home_nav_scope.dart';
import '../../map/map_focus.dart';
import '../../share/landmark_documents.dart';
import '../details/landmark_geometry.dart';
import '../landmark_file_dialog.dart';
import 'csv_import_dialog.dart';

enum _ImportAction { browse, show, again, attach }

abstract final class LdkImportFlow {
  static Future<ImportResult?> start(
    BuildContext context,
    LandmarkServices services,
    String folder, {
    String? sourceFolder,
    String? sourcePath,
    String? sourceName,
    Future<void> Function(String)? onBrowse,
    Future<void> Function(String)? onShow,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    ({String path, String name, bool temporary})? document;
    try {
      document = sourcePath == null
          ? await LandmarkDocuments.pick(folder: sourceFolder)
          : (path: sourcePath, name: sourceName ?? p.basename(sourcePath), temporary: false);
      if (document == null || !context.mounted) return null;
      final name = p.basename(document.name);
      final bytes = await _read(document.path);
      if (!context.mounted) return null;
      final digest = sha256.convert(bytes).toString();
      final existing = await _findExisting(services, folder, name, digest);
      if (!context.mounted) return null;
      if (existing != null) {
        final action = await showLandmarkFileDialog<_ImportAction>(
          context,
          (dialog) => LandmarkFileDialog(
            title: 'Импортировать…',
            content: Text('Этот файл уже импортирован.\n$name'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Отмена')),
              TextButton(
                onPressed: () => Navigator.pop(dialog, _ImportAction.again),
                child: const Text('Импортировать заново'),
              ),
              TextButton(onPressed: () => Navigator.pop(dialog, _ImportAction.browse), child: const Text('Открыть')),
            ],
          ),
        );
        if (action == _ImportAction.browse) {
          if (context.mounted) await _offerResult(context, services, existing, const [], onBrowse, onShow);
          return null;
        }
        if (action != _ImportAction.again || !context.mounted) return null;
      }

      ImportOptions? options;
      final format = services.formatRegistry.byExtension(p.extension(name));
      if (format?.id == CsvAdapter.id) {
        final defaults = await services.importService.defaultOptions(format!);
        if (!context.mounted) return null;
        options = await showLandmarkFileDialog<ImportOptions>(
          context,
          (_) => CsvImportDialog(bytes: bytes, defaults: defaults),
        );
        if (options == null || !context.mounted) return null;
      } else if (format?.id == ShapefileImport.id) {
        options = await _shapefileOptions(context, sourceFolder);
        if (options == null || !context.mounted) return null;
      }

      final navigator = Navigator.of(context, rootNavigator: true);
      final progress = DialogRoute<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PopScope(
          canPop: false,
          child: LandmarkFileDialog(
            key: const Key('ldk_import_progress'),
            title: 'Импорт файла',
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(name), const SizedBox(height: 16), const LinearProgressIndicator()],
            ),
          ),
        ),
      );
      navigator.push(progress);
      final ImportResult result;
      try {
        result = await _importBytes(services, bytes, name, folder, digest, options: options);
      } finally {
        if (progress.isActive) navigator.removeRoute(progress);
      }
      if (result.success) services.onScreen.removeAll(result.createdPaths);
      if (!context.mounted) return result;
      if (result.success) {
        await services.explorerController.refresh();
        if (context.mounted) {
          await _offerResult(context, services, result.createdPaths.single, result.warnings, onBrowse, onShow);
        }
      } else {
        await showLandmarkFileDialog<void>(
          context,
          (dialog) => LandmarkFileDialog(
            title: 'Импорт не удался',
            content: Text([result.errorMessage ?? name, ...result.warnings.take(3)].join('\n')),
            actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('OK'))],
          ),
        );
      }
      return result;
    } on Exception catch (error) {
      if (context.mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Не удалось импортировать файл: $error')));
      }
      return null;
    } finally {
      if (document != null && document.temporary) {
        await _removeTemp(document.path);
      }
    }
  }

  static Future<void> showOnMap(BuildContext context, LandmarkServices services, String path) async {
    final object = (await services.repository.load(path)).content;
    if (!context.mounted) return;
    services.onScreen.showAll([
      path,
      if (object is LdkFileObject)
        for (final (index, _) in object.objects.indexed) LandmarkItem.nestedPath(path, index),
    ]);
    services.displayRegistry.display(path);
    HomeNavScope.current?.closeMenu?.call();
    if (LandmarkGeometry.boundsOf(object) case (final south, final west, final north, final east)) {
      final focus = ProviderScope.containerOf(context, listen: false).read(mapFocusProvider.notifier);
      final southwest = LatLng(south, west);
      final northeast = LatLng(north, east);
      if (southwest == northeast) {
        focus.focus(southwest);
      } else {
        focus.fit(LatLngBounds(southwest: southwest, northeast: northeast));
      }
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  static Future<void> _removeTemp(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // Android может очистить кэш сам.
    }
  }

  static Future<ImportOptions?> _shapefileOptions(BuildContext context, String? folder) async {
    final usePrj = await showLandmarkFileDialog<bool>(
      context,
      (dialog) => LandmarkFileDialog(
        title: 'Система координат SHP',
        content: const Text(
          'Укажите систему координат исходного файла. Для проекции из комплекта SHP выберите файл PRJ.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('WGS 84')),
          TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Выбрать PRJ')),
        ],
      ),
    );
    if (usePrj == null || !context.mounted) return null;
    if (!usePrj) return const ImportOptions();
    final projection = await LandmarkDocuments.pick(folder: folder);
    if (projection == null) return null;
    try {
      if (p.extension(projection.name).toLowerCase() != '.prj') throw const FormatException('Выберите файл PRJ');
      final file = File(projection.path);
      if (await file.length() > 65536) throw const FormatException('Слишком большой файл PRJ');
      final definition = CharsetDetector.decode(await file.readAsBytes()).trim();
      if (definition.isEmpty) throw const FormatException('Файл PRJ пуст');
      return ImportOptions(extras: {ShapefileImport.projection: definition});
    } finally {
      if (projection.temporary) await _removeTemp(projection.path);
    }
  }

  static Future<void> _offerResult(
    BuildContext context,
    LandmarkServices services,
    String path,
    List<String> warnings,
    Future<void> Function(String)? onBrowse,
    Future<void> Function(String)? onShow,
  ) async {
    final remainingWarnings = warnings.toSet();
    try {
      final content = (await services.repository.load(path)).content;
      if (content is LdkFileObject) {
        for (final object in content.objects) {
          final metadata = object.userMetadata;
          if (metadata.entries[AlpineLdkReader.pictureReferenceKey] is String && metadata.waypointPhoto == null) {
            remainingWarnings.add('Фото хранится отдельно от LDK и не было импортировано');
          }
          if (metadata.entries[AlpineLdkReader.iconReferenceKey] is String && metadata.userIcon == null) {
            remainingWarnings.add('Значок хранится отдельно от LDK и не был импортирован');
          }
        }
      }
    } on Exception {
      // The result dialog still allows opening the imported file.
    }
    if (!context.mounted) return;
    final displayWarnings = remainingWarnings.toList();
    final action = await showLandmarkFileDialog<_ImportAction>(
      context,
      (dialog) => LandmarkFileDialog(
        key: const Key('ldk_import_result'),
        title: p.basename(path),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (displayWarnings.isNotEmpty)
              Text('Часть данных при импорте пропущена.\n${displayWarnings.take(3).join('\n')}'),
            if (displayWarnings.any((warning) => warning.contains('хранится отдельно от LDK')))
              ListTile(
                key: const Key('ldk_import_attachments'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.attach_file),
                title: const Text('Выбрать фотографии и значки'),
                onTap: () => Navigator.pop(dialog, _ImportAction.attach),
              ),
            ListTile(
              key: const Key('ldk_import_browse'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.folder_open_outlined),
              title: const Text('Обзор'),
              onTap: onBrowse == null ? null : () => Navigator.pop(dialog, _ImportAction.browse),
            ),
            ListTile(
              key: const Key('ldk_import_show'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.map_outlined),
              title: const Text('Показать'),
              onTap: onShow == null ? null : () => Navigator.pop(dialog, _ImportAction.show),
            ),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Отмена'))],
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case _ImportAction.browse:
        await onBrowse?.call(path);
      case _ImportAction.show:
        await onShow?.call(path);
      case _ImportAction.attach:
        try {
          final selection = await FilePicker.pickFiles(
            allowMultiple: true,
            type: FileType.custom,
            allowedExtensions: const ['jpg', 'jpeg', 'png', 'svg'],
          );
          if (!context.mounted) return;
          if (selection == null) {
            await _offerResult(context, services, path, displayWarnings, onBrowse, onShow);
            return;
          }
          final selected = <String, Uint8List>{};
          final duplicates = <String>{};
          for (final entry in selection.files) {
            final source = entry.path;
            final key = entry.name.toLowerCase();
            if (source == null || entry.size > 12 * 1024 * 1024 || await File(source).length() > 12 * 1024 * 1024) {
              continue;
            }
            if (selected.containsKey(key)) {
              duplicates.add(key);
              continue;
            }
            selected[key] = await File(source).readAsBytes();
          }
          for (final duplicate in duplicates) {
            selected.remove(duplicate);
          }
          final remaining = await attachSelectedAlpineFiles(path, services, selected);
          if (context.mounted) await _offerResult(context, services, path, remaining, onBrowse, onShow);
        } on Exception catch (error) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось добавить вложения: $error')));
            await _offerResult(context, services, path, displayWarnings, onBrowse, onShow);
          }
        }
      case _ImportAction.again || null:
        break;
    }
  }

  static Future<Uint8List> _read(String source) async {
    final file = File(source);
    if (await file.length() > 64 * 1024 * 1024) throw const FormatException('Файл превышает 64 МБ');
    return file.readAsBytes();
  }

  static Future<ImportResult> importFile(LandmarkServices services, String source, String folder) async {
    try {
      final bytes = await _read(source);
      return await _importBytes(services, bytes, p.basename(source), folder, sha256.convert(bytes).toString());
    } on Exception catch (e) {
      return ImportResult.failure('Не удалось прочитать ${p.basename(source)}: $e');
    }
  }

  static Future<String?> _findExisting(LandmarkServices services, String folder, String name, String digest) async {
    final paths = await services.repository.listIn(folder);
    final expectedName = FileNaming.safeBasename(name);
    final ext = p.extension(name).toLowerCase();
    String? matchingImport;
    for (final path in paths) {
      final base = p.basenameWithoutExtension(path);
      if (base == expectedName || base.startsWith('${expectedName}_')) {
        try {
          final content = (await services.repository.load(path)).content;
          if (content.technicalMetadata.entries[ImportService.sourceDigestKey] == digest) {
            if (content is LdkFileObject && content.folderTree != null) return path;
            matchingImport ??= path;
          }
        } on Exception {
          // Повреждённая копия не блокирует новый импорт.
        }
      }
      final nativeBase = FileNaming.safeBasename(p.basenameWithoutExtension(name));
      if (p.extension(path).toLowerCase() == ext && (base == nativeBase || base.startsWith('${nativeBase}_'))) {
        try {
          if ((await sha256.bind(File(path).openRead()).first).toString() == digest) return path;
        } on FileSystemException {
          // Файл мог быть перемещён после чтения списка.
        }
      }
    }
    return matchingImport;
  }

  static Future<ImportResult> _importBytes(
    LandmarkServices services,
    Uint8List bytes,
    String name,
    String folder,
    String digest, {
    ImportOptions? options,
  }) async {
    final extension = p.extension(name);
    final type = LandmarkType.fromExtension(extension);
    final format = services.formatRegistry.byExtension(extension);
    if (type == LandmarkType.ldkFile &&
        bytes.length >= 4 &&
        bytes[0] == 0x4c &&
        bytes[1] == 0x44 &&
        bytes[2] == 0x4b &&
        bytes[3] == 0x3a) {
      try {
        final reader = AlpineLdkReader(bytes);
        final tree = reader.read();
        await resolveAlpineAttachments(reader, services);
        final content = LdkFileObject(
          userMetadata: LandmarkMetadata(entries: {LandmarkMetadata.nameKey: p.basenameWithoutExtension(name)}),
          technicalMetadata: LandmarkMetadata(
            entries: {ImportService.sourceDigestKey: digest, LandmarkTreeFolder.metadataKey: reader.encodedTree(tree)},
          ),
          objects: reader.objects,
        );
        final encoded = LandmarkCodec.encode(LandmarkFile.of(content));
        await services.folders.ensureFolder(folder);
        final path = await FileNaming.writeUnique(
          folder,
          '${FileNaming.safeBasename(p.basenameWithoutExtension(name))}.ldk',
          (path) => services.storage.atomicWriteBytes(path, encoded),
        );
        await services.repository.changed([path]);
        return ImportResult(
          success: true,
          createdPaths: [path],
          createdTypes: [LandmarkType.ldkFile],
          warnings: reader.warnings.toSet().toList(),
        );
      } on Exception catch (error) {
        return ImportResult.failure('Не удалось прочитать LDK AlpineQuest: $error');
      }
    }
    if (type != null) {
      try {
        final file = LandmarkCodec.decode(bytes);
        if (file.type != type) throw const FormatException('Тип метки не совпадает с расширением файла');
        await services.folders.ensureFolder(folder);
        final base = FileNaming.safeBasename(p.basenameWithoutExtension(name));
        final target = await FileNaming.writeUnique(
          folder,
          '$base.${type.extension}',
          (path) => services.storage.atomicWriteBytes(path, bytes),
        );
        await services.repository.changed([target]);
        return ImportResult(success: true, createdPaths: [target], createdTypes: [file.type]);
      } on Exception catch (e) {
        if (format?.canImport != true) return ImportResult.failure('Не удалось прочитать $name: $e');
      }
    }
    if (format == null || !format.canImport) return ImportResult.failure('Формат файла $name не поддерживается');
    return services.importService.import(
      ImportRequest(
        bytes: bytes,
        sourcePath: name,
        format: format,
        options: options ?? await services.importService.defaultOptions(format),
        targetFolder: folder,
      ),
      collectionName: name,
      sourceDigest: digest,
    );
  }
}
