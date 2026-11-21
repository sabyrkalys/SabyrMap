import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Copies an explicitly selected directory tree without modifying its source.
/// Callers must switch all readers and rewrite stored paths before considering
/// any separate cleanup of old data.
///
/// This preparation is not yet wired to startup: it does not provide an
/// atomic no-replace rename against concurrent external writers or a journal
/// for process-death recovery. Do not use it for the production cutover.
class WorkspaceMigration {
  WorkspaceMigration({Future<void> Function(File source, File staged)? beforeVerify}) : _beforeVerify = beforeVerify;

  final Future<void> Function(File source, File staged)? _beforeVerify;
  final Random _random = Random.secure();

  /// Existing destination files must be byte-identical; different contents are
  /// a conflict because silently renaming could invalidate references.
  Future<MigrationCopyResult> copyDirectory(Directory source, Directory destination) async {
    final from = p.normalize(p.absolute(source.path));
    final to = p.normalize(p.absolute(destination.path));
    if (p.equals(from, to) || p.isWithin(from, to) || p.isWithin(to, from)) {
      throw ArgumentError('Source and destination must be separate directory trees');
    }
    final sourceType = await FileSystemEntity.type(from, followLinks: false);
    if (sourceType == FileSystemEntityType.notFound) return const MigrationCopyResult(0, 0);
    if (sourceType != FileSystemEntityType.directory) throw FileSystemException('Source is not a directory', from);

    var copied = 0;
    var reused = 0;
    await for (final entity in Directory(from).list(recursive: true, followLinks: false)) {
      final relative = p.relative(entity.path, from: from);
      final target = p.join(to, relative);
      final type = await FileSystemEntity.type(entity.path, followLinks: false);
      if (type == FileSystemEntityType.directory) continue;
      if (type != FileSystemEntityType.file) throw FileSystemException('Unsupported source entry', entity.path);
      final parent = await _safeParent(to, p.dirname(relative));
      final existing = await FileSystemEntity.type(target, followLinks: false);
      if (existing != FileSystemEntityType.notFound && existing != FileSystemEntityType.file) {
        throw FileSystemException('Destination is not a file', target);
      }
      final original = File(entity.path);
      final digest = await _digest(original);
      if (existing == FileSystemEntityType.file) {
        if (digest != await _digest(File(target))) {
          throw FileSystemException('Destination contains different data', target);
        }
        if (digest != await _digest(original)) {
          throw FileSystemException('Source changed during migration', original.path);
        }
        reused++;
        continue;
      }
      final staged = await _newStage(parent);
      try {
        final output = await staged.open(mode: FileMode.write);
        try {
          await for (final chunk in original.openRead()) {
            await output.writeFrom(chunk);
          }
          await output.flush();
        } finally {
          await output.close();
        }
        await _beforeVerify?.call(original, staged);
        if (digest != await _digest(staged) || digest != await _digest(original)) {
          throw FileSystemException('Copy verification failed or source changed', original.path);
        }
        if (await FileSystemEntity.type(target, followLinks: false) != FileSystemEntityType.notFound) {
          throw FileSystemException('Destination appeared during migration', target);
        }
        await staged.rename(target);
        copied++;
      } finally {
        if (await staged.exists()) await staged.delete();
      }
    }
    return MigrationCopyResult(copied, reused);
  }

  Future<Directory> _safeParent(String root, String relativeParent) async {
    var current = Directory(root);
    var type = await FileSystemEntity.type(current.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      await current.create(recursive: true);
      type = await FileSystemEntity.type(current.path, followLinks: false);
    }
    if (type != FileSystemEntityType.directory) throw FileSystemException('Unsafe destination root', current.path);
    for (final segment in p.split(relativeParent)) {
      if (segment == '.' || segment.isEmpty) continue;
      if (segment == '..') throw FileSystemException('Unsafe destination path', relativeParent);
      current = Directory(p.join(current.path, segment));
      type = await FileSystemEntity.type(current.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        await current.create();
        type = await FileSystemEntity.type(current.path, followLinks: false);
      }
      if (type != FileSystemEntityType.directory) {
        throw FileSystemException('Unsafe destination directory', current.path);
      }
    }
    return current;
  }

  Future<File> _newStage(Directory parent) async {
    while (true) {
      final file = File(p.join(parent.path, '.sabyr-migrate-${_random.nextInt(1 << 32)}.part'));
      try {
        return await file.create(exclusive: true);
      } on PathExistsException {
        continue;
      }
    }
  }

  static Future<Digest> _digest(File file) => sha256.bind(file.openRead()).first;
}

class MigrationCopyResult {
  const MigrationCopyResult(this.copiedFiles, this.reusedFiles);
  final int copiedFiles;
  final int reusedFiles;
}
