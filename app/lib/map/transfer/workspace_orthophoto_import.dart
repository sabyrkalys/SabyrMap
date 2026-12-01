import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../landmarks/repository/file_naming.dart';
import '../../storage/workspace_media_root.dart';
import 'map_file_transfer.dart';
import 'mbtiles_candidate.dart';
import 'mbtiles_discovery.dart';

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
    final valid = await const MethodChannel('sabyrmap/mbtiles')
        .invokeMethod<bool>('validateIntegrity', {'path': path});
    if (valid != true) throw const FormatException('База карты повреждена');
  }

  Future<String> install(String source, String originalName, {bool reuseIdentical = false}) async {
    final name = MbtilesCandidate.normalizedName(originalName);
    if (name == null) throw const FormatException('Выбранный файл не является картой формата MBTiles');
    await _validate(source);
    final sourceFile = File(source);
    final size = await sourceFile.length();
    final digest = await sha256.bind(sourceFile.openRead()).first;
    if (await sourceFile.length() != size) throw const FileSystemException('Исходный файл изменился');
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
      final existing = await FileSystemEntity.type(file.path, followLinks: false);
      if (existing != FileSystemEntityType.notFound) {
        if (reuseIdentical && existing == FileSystemEntityType.file && await file.length() == size &&
            await sha256.bind(file.openRead()).first == digest &&
            await sha256.bind(sourceFile.openRead()).first == digest) {
          try {
            await _validate(file.path);
            await marker.delete();
            return file.path;
          } on Exception {
            // An unrelated file with the same name remains untouched.
          }
        }
        await marker.delete();
        continue;
      }
      await marker.writeAsString(
        jsonEncode({'version': 1, 'name': p.basename(file.path), 'size': size, 'sha256': digest.toString()}),
        flush: true,
      );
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

  /// Finds disguised files in the orthophoto directory and creates verified,
  /// correctly named copies. Sources remain in place. Recent files are deferred.
  /// Call only when no import or manual copy is in progress.
  Future<List<String>> normalizeManual({Duration quietPeriod = const Duration(minutes: 2)}) async {
    final directory = Directory(p.join(await _root(), 'maps', 'orthophoto'));
    final candidates = await MbtilesDiscovery(quietPeriod: quietPeriod).scan(directory);
    final installed = <String>[];
    for (final candidate in candidates) {
      if (candidate.status != MbtilesDiscoveryStatus.candidate ||
          candidate.path.toLowerCase().endsWith('.mbtiles')) {
        continue;
      }
      try {
        installed.add(await install(candidate.path, p.basename(candidate.path), reuseIdentical: true));
      } on Exception {
        // Keep both the source and any incomplete copy for later inspection.
      }
    }
    return installed;
  }

  /// Recover only complete, verified copies. Never removes incomplete files.
  /// Call only when no import is in progress.
  Future<int> recoverCompleted() async {
    final directory = Directory(p.join(await _root(), 'maps', 'orthophoto'));
    if (!await directory.exists()) return 0;
    var recovered = 0;
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File || !entity.path.endsWith(markerSuffix)) continue;
      try {
        if (await entity.length() > 4096) continue;
        final record = jsonDecode(await entity.readAsString());
        if (record is! Map<String, dynamic> || record['version'] != 1) continue;
        final name = record['name'];
        final size = record['size'];
        final hash = record['sha256'];
        if (name is! String || p.basename(name) != name || !name.toLowerCase().endsWith('.mbtiles') ||
            size is! int || size < 0 || hash is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash) ||
            p.basename(entity.path) != '$name$markerSuffix') {
          continue;
        }
        final candidate = File(p.join(directory.path, name));
        if (await FileSystemEntity.type(candidate.path, followLinks: false) != FileSystemEntityType.file ||
            await candidate.length() != size) {
          continue;
        }
        if ((await sha256.bind(candidate.openRead()).first).toString() != hash) continue;
        await _validate(candidate.path);
        await entity.delete();
        recovered++;
      } on Exception {
        // Leave the marker and data intact if validation or I/O fails.
      }
    }
    return recovered;
  }
}
