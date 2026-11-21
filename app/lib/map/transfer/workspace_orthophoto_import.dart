import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../landmarks/repository/file_naming.dart';
import '../../storage/workspace_media_root.dart';
import 'map_file_transfer.dart';
import 'mbtiles_candidate.dart';

typedef OrthophotoCopy = Future<void> Function(String source, String destination);
typedef OrthophotoValidate = Future<void> Function(String path);

/// Copies a validated raster map without overwriting an existing file.
/// The marker keeps an interrupted copy out of the catalog.
class WorkspaceOrthophotoImport {
  WorkspaceOrthophotoImport({
    Future<String> Function()? root,
    OrthophotoCopy? copy,
    OrthophotoValidate? validate,
  }) : _root = root ?? const WorkspaceMediaRoot().resolve,
       _copy = copy ?? _copyNative,
       _validate = validate ?? _validateMap;

  final Future<String> Function() _root;
  final OrthophotoCopy _copy;
  final OrthophotoValidate _validate;
  static const markerSuffix = '.sabyr-incomplete';

  static Future<void> _copyNative(String source, String destination) =>
      const MethodChannel('sabyrmap/storage').invokeMethod<void>('copyExclusive', {
        'source': source,
        'destination': destination,
      });

  static Future<void> _validateMap(String path) async {
    await MapFileTransfer.inspectMbtiles(path);
  }

  Future<String> install(String source, String originalName) async {
    final name = MbtilesCandidate.normalizedName(originalName);
    if (name == null) throw const FormatException('Выбранный файл не является картой формата MBTiles');
    await _validate(source);
    final digest = await sha256.bind(File(source).openRead()).first;
    final directory = Directory(p.join(await _root(), 'maps', 'orthophoto'));
    await directory.create(recursive: true);
    final stem = FileNaming.exportBasename(p.basenameWithoutExtension(name));

    for (var index = 0; ; index++) {
      final file = File(p.join(directory.path, '$stem${index == 0 ? '' : '_$index'}.mbtiles'));
      final marker = File('${file.path}$markerSuffix');
      try {
        await marker.create(exclusive: true);
      } on PathExistsException {
        continue;
      }
      if (await FileSystemEntity.type(file.path, followLinks: false) != FileSystemEntityType.notFound) {
        await marker.delete();
        continue;
      }
      try {
        await _copy(source, file.path);
      } on PlatformException catch (error) {
        if (error.code != 'file_exists') rethrow;
        await marker.delete();
        continue;
      }
      final copyDigest = await sha256.bind(file.openRead()).first;
      final sourceDigest = await sha256.bind(File(source).openRead()).first;
      if (digest != copyDigest || digest != sourceDigest) {
        throw const FileSystemException('Копия карты повреждена или исходный файл изменился');
      }
      await _validate(file.path);
      await marker.delete();
      return file.path;
    }
  }
}
