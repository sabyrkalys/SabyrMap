import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../mediafile/mediafile_subfolders.dart';
import '../../../storage/storage_paths.dart';

/// Reads the referenced icon without traversing unrelated library folders.
class ExportIconReader {
  const ExportIconReader(this.paths);

  final StoragePaths paths;

  Future<Uint8List?> read(String reference) async {
    if (reference.isEmpty ||
        reference.contains('\\') ||
        reference.contains(':') ||
        p.posix.isAbsolute(reference) ||
        p.posix.split(reference).contains('..') ||
        !const {
          '.svg',
          '.png',
          '.jpg',
          '.jpeg',
        }.contains(p.posix.extension(reference).toLowerCase())) {
      return null;
    }
    final root = Directory(p.join(paths.appRoot, kCustomTypesSubfolder));
    final file = File(p.join(root.path, reference));
    try {
      final type = await FileSystemEntity.type(file.path, followLinks: false);
      if (type != FileSystemEntityType.file) return null;
      final realRoot = await root.resolveSymbolicLinks();
      final realFile = await file.resolveSymbolicLinks();
      final length = await file.length();
      if (!p.isWithin(realRoot, realFile) || length > 512 * 1024) return null;
      final bytes = await file.readAsBytes();
      return bytes.isEmpty ? null : bytes;
    } on FileSystemException {
      return null;
    }
  }
}
