import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// File operations are restricted to the app's shared workspace.
class WorkspaceFileOperations {
  WorkspaceFileOperations(this.root, {this.protectedPaths = const []});

  final String root;
  final List<String> protectedPaths;
  String? clipboardPath;
  bool cut = false;

  bool canModify(String path) =>
      p.isWithin(root, path) &&
      !p.equals(p.dirname(path), root) &&
      !protectedPaths.any((protected) => p.equals(path, protected) || p.isWithin(path, protected));

  Future<void> _check(String path) async {
    if (!p.isWithin(root, path) && !p.equals(root, path)) throw const FileSystemException('Путь вне рабочей папки');
    final resolved = await File(path).resolveSymbolicLinks();
    final resolvedRoot = await Directory(root).resolveSymbolicLinks();
    if (!p.equals(resolvedRoot, resolved) && !p.isWithin(resolvedRoot, resolved)) {
      throw const FileSystemException('Ссылка выходит за пределы рабочей папки');
    }
  }

  Future<void> remember(String path, {required bool move}) async {
    await _check(path);
    if (move && !canModify(path)) throw const FileSystemException('Системную папку нельзя перемещать');
    clipboardPath = path;
    cut = move;
  }

  Future<String> rename(String path, String name) async {
    await _check(path);
    if (!canModify(path)) throw const FileSystemException('Системную папку нельзя переименовать');
    if (name.trim().isEmpty || name == '.' || name == '..' || name.contains(RegExp(r'[\\/\x00]'))) {
      throw const FileSystemException('Недопустимое имя');
    }
    final destination = p.join(p.dirname(path), name.trim());
    if (p.equals(path, destination)) return path;
    if (await FileSystemEntity.type(destination, followLinks: false) != FileSystemEntityType.notFound) {
      throw const FileSystemException('Имя уже занято');
    }
    await _move(path, destination);
    if (clipboardPath == path) clipboardPath = destination;
    return destination;
  }

  Future<void> delete(String path) async {
    await _check(path);
    if (!canModify(path)) throw const FileSystemException('Системную папку нельзя удалить');
    await _entity(path).delete(recursive: true);
    if (clipboardPath == path) clipboardPath = null;
  }

  Future<String?> paste(String folder) async {
    final source = clipboardPath;
    if (source == null) return null;
    await _check(source);
    if (!await Directory(folder).exists()) {
      var ancestor = p.dirname(folder);
      while (!await Directory(ancestor).exists() && p.isWithin(root, ancestor)) {
        ancestor = p.dirname(ancestor);
      }
      await _check(ancestor);
      if (!p.isWithin(root, folder)) throw const FileSystemException('Путь вне рабочей папки');
      await Directory(folder).create(recursive: true);
    }
    await _check(folder);
    if (p.equals(source, folder) || p.isWithin(source, folder)) {
      throw const FileSystemException('Нельзя вставить папку в саму себя');
    }
    if (cut && p.equals(p.dirname(source), folder)) {
      clipboardPath = null;
      return source;
    }
    final name = p.basename(source);
    var target = p.join(folder, name);
    var suffix = 1;
    while (await FileSystemEntity.type(target, followLinks: false) != FileSystemEntityType.notFound) {
      target = p.join(folder, '${p.basenameWithoutExtension(name)}_${suffix++}${p.extension(name)}');
    }
    if (cut) {
      await _move(source, target);
      clipboardPath = null;
    } else {
      // Publish only a complete copy. A failed copy leaves the original intact.
      final staging = await Directory(folder).createTemp('.copy-');
      try {
        final temporary = p.join(staging.path, name);
        await _copy(_entity(source), temporary);
        if (Directory(temporary).existsSync()) await _rewritePaths(temporary, source, target);
        await _entity(temporary).rename(target);
      } finally {
        await staging.delete(recursive: true);
      }
    }
    return target;
  }

  Future<void> _move(String source, String target) async {
    final directory = Directory(source).existsSync();
    final originals = <String, String>{};
    if (directory) {
      await for (final file in Directory(source).list(recursive: true, followLinks: false)) {
        if (file is File && p.extension(file.path).toLowerCase() == '.json') {
          originals[p.relative(file.path, from: source)] = await file.readAsString();
        }
      }
    }
    await _entity(source).rename(target);
    try {
      if (directory) await _rewritePaths(target, source, target);
    } catch (_) {
      for (final entry in originals.entries) {
        await File(p.join(target, entry.key)).writeAsString(entry.value, flush: true);
      }
      await _entity(target).rename(source);
      rethrow;
    }
  }

  Future<void> _rewritePaths(String directory, String source, String target) async {
    Object? rewrite(Object? value) {
      if (value is String) return value.replaceAll('$source/', '$target/');
      if (value is List) return value.map(rewrite).toList();
      if (value is Map<String, dynamic>) return value.map((key, item) => MapEntry(key, rewrite(item)));
      return value;
    }

    await for (final file in Directory(directory).list(recursive: true, followLinks: false)) {
      if (file is! File || p.extension(file.path).toLowerCase() != '.json') continue;
      final text = await file.readAsString();
      if (!text.contains(source)) continue;
      try {
        final value = rewrite(jsonDecode(text));
        await file.writeAsString(const JsonEncoder.withIndent('  ').convert(value), flush: true);
      } on FormatException {
        // Unrelated user documents are left as supplied.
      }
    }
  }

  FileSystemEntity _entity(String path) => Directory(path).existsSync() ? Directory(path) : File(path);

  Future<void> _copy(FileSystemEntity source, String target) async {
    if (source is File) {
      await source.copy(target);
      return;
    }
    await Directory(target).create();
    await for (final entry in (source as Directory).list(followLinks: false)) {
      if (entry is Link) throw const FileSystemException('Копирование символических ссылок не поддерживается');
      await _copy(entry, p.join(target, p.basename(entry.path)));
    }
  }
}
