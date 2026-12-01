import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// One explicitly mapped source tree. No files are moved by the inventory.
class MigrationTree {
  const MigrationTree(this.source, this.destination, {this.mapRelative});
  final String Function(String)? mapRelative;
  final Directory source;
  final Directory destination;
}

/// An individual file mapping, for example settings.json.
class MigrationFile {
  const MigrationFile(this.source, this.destination);
  final File source;
  final File destination;
}

enum MigrationFileStatus { copy, identical, conflict }

class MigrationFileEntry {
  const MigrationFileEntry({
    required this.source,
    required this.destination,
    required this.size,
    required this.sha256,
    required this.status,
  });
  final String source;
  final String destination;
  final int size;
  final String sha256;
  final MigrationFileStatus status;
}

class MigrationInventory {
  MigrationInventory._(this.entries);
  final List<MigrationFileEntry> entries;
  bool get hasConflicts => entries.any((entry) => entry.status == MigrationFileStatus.conflict);

  /// Bytes for new file copies only; callers must add space for journals and safety margin.
  int get requiredBytes =>
      entries.where((entry) => entry.status == MigrationFileStatus.copy).fold(0, (sum, e) => sum + e.size);

  /// Read-only preflight. Fails closed on symbolic links and unreadable files.
  static Future<MigrationInventory> scan(List<MigrationTree> mappings, {List<MigrationFile> files = const []}) async {
    final entries = <MigrationFileEntry>[];
    final destinations = <String, MigrationFileEntry>{};
    Future<void> inspect(File file, String target) async {
      final sizeBefore = await file.length();
      final digest = (await sha256.bind(file.openRead()).first).toString();
      final sizeAfter = await file.length();
      if (sizeBefore != sizeAfter) throw FileSystemException('Source changed during inventory', file.path);
      final targetType = await FileSystemEntity.type(target, followLinks: false);
      if (targetType != FileSystemEntityType.file && targetType != FileSystemEntityType.notFound) {
        throw FileSystemException('Destination is not a file', target);
      }
      final previous = destinations[target];
      var status = MigrationFileStatus.copy;
      if (previous != null) {
        status = previous.status == MigrationFileStatus.conflict || previous.sha256 != digest
            ? MigrationFileStatus.conflict
            : MigrationFileStatus.identical;
      } else if (targetType == FileSystemEntityType.file) {
        status = (await sha256.bind(File(target).openRead()).first).toString() == digest
            ? MigrationFileStatus.identical
            : MigrationFileStatus.conflict;
      }
      final entry = MigrationFileEntry(
        source: file.path,
        destination: target,
        size: sizeBefore,
        sha256: digest,
        status: status,
      );
      entries.add(entry);
      destinations.putIfAbsent(target, () => entry);
    }

    for (final mapping in mappings) {
      final source = p.normalize(p.absolute(mapping.source.path));
      final destination = p.normalize(p.absolute(mapping.destination.path));
      if (p.equals(source, destination) || p.isWithin(source, destination) || p.isWithin(destination, source)) {
        throw ArgumentError('Source and destination must be separate directory trees');
      }
      final type = await FileSystemEntity.type(source, followLinks: false);
      if (type == FileSystemEntityType.notFound) continue;
      if (type != FileSystemEntityType.directory) throw FileSystemException('Source is not a directory', source);
      await for (final entity in Directory(source).list(recursive: true, followLinks: false)) {
        final entryType = await FileSystemEntity.type(entity.path, followLinks: false);
        if (entryType == FileSystemEntityType.directory) continue;
        if (entryType != FileSystemEntityType.file) throw FileSystemException('Unsupported source entry', entity.path);
        final sourceRelative = p.relative(entity.path, from: source);
        final relative = mapping.mapRelative?.call(sourceRelative) ?? sourceRelative;
        final target = p.join(destination, relative);
        if (!p.isWithin(destination, p.normalize(target))) {
          throw FileSystemException('Unsafe destination path', target);
        }
        await _checkDestination(destination, relative);
        await inspect(File(entity.path), target);
      }
    }
    for (final mapping in files) {
      final source = p.normalize(p.absolute(mapping.source.path));
      final target = p.normalize(p.absolute(mapping.destination.path));
      if (p.equals(source, target)) throw ArgumentError('Source and destination must differ');
      final type = await FileSystemEntity.type(source, followLinks: false);
      if (type == FileSystemEntityType.notFound) continue;
      if (type != FileSystemEntityType.file) throw FileSystemException('Source is not a regular file', source);
      await _checkDestination(p.dirname(target), p.basename(target));
      await inspect(File(source), target);
    }
    entries.sort((a, b) => a.source.compareTo(b.source));
    return MigrationInventory._(List.unmodifiable(entries));
  }

  static Future<void> _checkDestination(String root, String relative) async {
    var current = root;
    final rootType = await FileSystemEntity.type(current, followLinks: false);
    if (rootType != FileSystemEntityType.notFound && rootType != FileSystemEntityType.directory) {
      throw FileSystemException('Unsafe destination root', current);
    }
    for (final segment in p.split(p.dirname(relative))) {
      if (segment == '.' || segment.isEmpty) continue;
      if (segment == '..') throw FileSystemException('Unsafe destination path', relative);
      current = p.join(current, segment);
      final type = await FileSystemEntity.type(current, followLinks: false);
      if (type != FileSystemEntityType.notFound && type != FileSystemEntityType.directory) {
        throw FileSystemException('Unsafe destination directory', current);
      }
    }
  }
}
