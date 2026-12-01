import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app/landmark_services_provider.dart';
import '../../explorer/details/landmark_details_screen.dart';
import '../../explorer/landmark_file_dialog.dart';
import '../../explorer/ldk/ldk_import_flow.dart';
import '../../format_bytes.dart';
import '../../landmarks/repository/file_naming.dart';
import '../../share/document_import_classifier.dart';
import '../../share/landmark_documents.dart';
import '../../widgets/quick_entrance.dart';
import '../catalog/catalog_repository.dart';
import '../models/map_models.dart';
import 'map_file_transfer.dart';
import 'mbtiles_candidate.dart';
import 'workspace_orthophoto_import.dart';

abstract final class MapFileTransferFlow {
  static Future<bool> importOrthophoto(BuildContext context, String folder) async {
    String? temporaryPath;
    try {
      final picked = await LandmarkDocuments.pickMap(folder: folder);
      if (picked == null || !context.mounted) return false;
      final normalizedName = MbtilesCandidate.normalizedName(picked.name);
      if (normalizedName == null) {
        throw const FormatException('Выберите ортофотоплан в формате растрового MBTiles');
      }
      return await _withProgress(context, 'Добавить ортофотоплан', picked.name, () async {
        final local = picked.path;
        if (!Platform.isAndroid && local != null && p.equals(p.dirname(local), folder) && picked.name == normalizedName) {
          await MapFileTransfer.inspectMbtiles(local);
          return true;
        }
        if (picked.uri case final uri?) temporaryPath = await LandmarkDocuments.copyPickedMap(uri);
        final source = temporaryPath ?? local!;
        if (Platform.isAndroid) {
          await WorkspaceOrthophotoImport().install(source, picked.name);
          return true;
        }
        await MapFileTransfer.inspectMbtiles(source);
        final filename = '${FileNaming.exportBasename(p.basenameWithoutExtension(normalizedName))}.mbtiles';
        return await LandmarkDocuments.publishExport(source, filename: filename, orthophotos: true) != null;
      });
    } on Exception catch (error) {
      _message(context, 'Не удалось добавить ортофотоплан. ${_reason(error)}');
      return false;
    } finally {
      await _deleteStaged(temporaryPath);
    }
  }

  static Future<List<InstalledMapFile>> importFile(
    BuildContext context, {
    String? folder,
    String? path,
    Future<void> Function(String)? onBrowseLandmark,
  }) async {
    final container = ProviderScope.containerOf(context, listen: false);
    String? temporaryPath;
    String? landmarkPath;
    try {
      final picked = path == null
          ? await LandmarkDocuments.pickMap(folder: folder)
          : (path: path, name: p.basename(path), uri: null);
      if (picked == null || !context.mounted) return const [];
      final services = container.read(landmarkServicesProvider);
      final classifier = DocumentImportClassifier(services.formatRegistry);
      if (!classifier.supportsFilename(picked.name)) {
        throw const FormatException('Формат файла не поддерживается');
      }
      final maps = await _withProgress(context, 'Импорт файла', picked.name, () async {
        if (picked.uri case final uri?) {
          temporaryPath = await LandmarkDocuments.copyPickedMap(uri, maxBytes: classifier.sizeLimit(picked.name));
        }
        final source = temporaryPath ?? picked.path!;
        final destination = await classifier.classify(source, picked.name);
        if (!context.mounted) return const <InstalledMapFile>[];
        if (destination == ImportDestination.landmarks) {
          landmarkPath = source;
          return const <InstalledMapFile>[];
        }
        return container.read(catalogRepositoryProvider).importMapFile(
          source,
          picked.name,
          originalPath: picked.path,
          temporary: temporaryPath != null,
        );
      });
      if (landmarkPath case final source? when context.mounted) {
        await LdkImportFlow.start(
          context,
          services,
          services.paths.importedLandmarks,
          sourceFolder: folder,
          sourcePath: source,
          sourceName: picked.name,
          onBrowse: onBrowseLandmark ?? (path) async {
            if (context.mounted) await LandmarkDetailsScreen.open(context, path);
          },
          onShow: (path) => LdkImportFlow.showOnMap(context, services, path),
        );
      }
      return maps;
    } on Exception catch (error) {
      if (context.mounted) _message(context, 'Не удалось импортировать файл. ${_reason(error)}');
      return const [];
    } finally {
      await _deleteStaged(temporaryPath);
    }
  }

  static Future<void> _deleteStaged(String? path) async {
    if (path == null) return;
    try {
      await File(path).delete();
    } on FileSystemException {
      // A successful map import may have moved the staged file.
    }
  }

  static Future<void> exportFile(BuildContext context, MapSource source, String path) async {
    final extension = p.extension(path).toLowerCase();
    final title = source.id.startsWith(CatalogRepository.localRegionPrefix)
        ? source.name
        : p.basenameWithoutExtension(path);
    final filename = '${FileNaming.exportBasename(title)}$extension';
    final confirmed = await showLandmarkFileDialog<bool>(
      context,
      (dialog) => LandmarkFileDialog(
        title: 'Экспорт карты',
        content: Text(filename, key: const Key('map_export_name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Отмена')),
          TextButton(
            key: const Key('map_export_confirm'),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Экспортировать'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final size = await File(path).length();
      if (!context.mounted) return;
      final saved = await _withProgress(context, 'Экспорт карты', filename, () async {
        if (Platform.isAndroid) {
          final result = await LandmarkDocuments.publishExport(path, filename: filename, maps: true);
          return result == null ? null : (path: result.path, uri: result.uri as String?);
        }
        final downloads = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
        final target = Directory(p.join(downloads.path, 'SabyrMap', 'mediafile', 'maps'));
        await target.create(recursive: true);
        final staged = await target.createTemp('.map-export-');
        try {
          final copy = await File(path).copy(p.join(staged.path, filename));
          final saved = await FileNaming.writeUnique(target.path, filename, (name) async => copy.rename(name));
          return (path: saved, uri: null);
        } finally {
          await staged.delete(recursive: true);
        }
      });
      if (saved == null || !context.mounted) return;
      final uri = saved.uri;
      Future<void> open(bool share) async {
        try {
          if (share) {
            await LandmarkDocuments.shareDocument(saved.path, uri!);
          } else {
            await LandmarkDocuments.open(saved.path, contentUri: uri);
          }
        } on PlatformException {
          if (context.mounted) {
            _message(context, share ? 'Не удалось открыть меню отправки' : 'Нет приложения для открытия файла карты');
          }
        }
      }

      await showLandmarkFileDialog<void>(
        context,
        (dialog) => LandmarkFileDialog(
          key: const Key('map_export_result'),
          title: 'Карта экспортирована',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [SelectableText(saved.path), const SizedBox(height: 8), Text(formatBytes(size))],
          ),
          actions: [
            if (uri != null) ...[
              TextButton(onPressed: () => open(true), child: const Text('Поделиться')),
              TextButton(onPressed: () => open(false), child: const Text('Открыть')),
            ],
            TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('OK')),
          ],
        ),
      );
    } on Exception catch (error) {
      if (context.mounted) _message(context, 'Не удалось экспортировать карту. ${_reason(error)}');
    }
  }

  static Future<T> _withProgress<T>(
    BuildContext context,
    String title,
    String filename,
    Future<T> Function() transfer,
  ) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = RawDialogRoute<void>(
      barrierDismissible: false,
      barrierColor: Colors.black54,
      transitionDuration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : QuickEntrance.duration,
      transitionBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      pageBuilder: (context, _, _) => PopScope(
        canPop: false,
        child: LandmarkFileDialog(
          title: title,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(filename), const SizedBox(height: 16), const LinearProgressIndicator()],
          ),
        ),
      ),
    );
    unawaited(navigator.push(route));
    try {
      return await transfer();
    } finally {
      if (route.isActive) navigator.removeRoute(route);
    }
  }

  static void _message(BuildContext context, String message) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  static String _reason(Exception error) => switch (error) {
    FormatException(:final message) => message,
    PlatformException(:final message) => message ?? 'Ошибка доступа к файлу',
    FileSystemException(:final osError) => osError?.message ?? 'Ошибка доступа к файлу',
    _ => error.toString(),
  };
}
