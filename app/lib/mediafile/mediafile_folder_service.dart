import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:app/storage/storage_paths.dart';

class MediaFileEntry {
  const MediaFileEntry({required this.path, required this.fileName, required this.sizeBytes});

  final String path;
  final String fileName;
  final int sizeBytes;
}

/// Lists, imports into, and deletes from one named subfolder under the
/// workspace root resolved by [StoragePaths].
class MediaFileFolderService {
  MediaFileFolderService({
    required this.subfolder,
    FileSystem? fileSystem,
    this.baseDirectoryPath,
    this.workspaceSubfolder,
    Future<StoragePaths> Function()? paths,
  }) : _fileSystem = fileSystem ?? const LocalFileSystem(),
       _paths = paths ?? StoragePaths.resolve;

  final String subfolder;
  final String? baseDirectoryPath;
  final String? workspaceSubfolder;
  final FileSystem _fileSystem;
  final Future<StoragePaths> Function() _paths;

  Future<Directory> _resolveDirectory() async {
    final fixed = baseDirectoryPath;
    if (fixed != null) return _fileSystem.directory(fixed);

    final root = (await _paths()).appRoot;
    final folder = StoragePaths.workspaceActive ? workspaceSubfolder ?? subfolder : subfolder;
    return _fileSystem.directory(_fileSystem.path.join(root, folder));
  }

  /// The service for the subfolder [name] inside this one.
  MediaFileFolderService child(String name) => MediaFileFolderService(
    subfolder: subfolder.isEmpty ? name : '$subfolder/$name',
    fileSystem: _fileSystem,
    paths: _paths,
    workspaceSubfolder: workspaceSubfolder == null ? null : _fileSystem.path.join(workspaceSubfolder!, name),
    baseDirectoryPath: baseDirectoryPath == null ? null : '$baseDirectoryPath/$name',
  );

  /// Resolves a path without creating the folder.
  Future<String> path() async => (await _resolveDirectory()).path;

  /// The folder itself (created if missing).
  Future<Directory> directory() async {
    final dir = await _resolveDirectory();
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// Subfolders (e.g. offline regions under mediafile/maps), sorted by name.
  Future<List<Directory>> listDirectories() async {
    final dir = await _resolveDirectory();
    if (!dir.existsSync()) return [];
    return dir.listSync().whereType<Directory>().toList()..sort((a, b) => a.basename.compareTo(b.basename));
  }

  /// Deletes the subfolder [name] with everything in it.
  Future<void> deleteDirectory(String name) async {
    final target = (await _resolveDirectory()).childDirectory(name);
    if (target.existsSync()) await target.delete(recursive: true);
  }

  Future<bool> containsFile(String name) async {
    if (name.contains('/') || name.contains('\\')) return false;
    final dir = await _resolveDirectory();
    return dir.childFile(name).existsSync();
  }

  Future<List<MediaFileEntry>> list() async {
    final dir = await _resolveDirectory();
    if (!dir.existsSync()) return [];

    final entries = <MediaFileEntry>[];
    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      entries.add(MediaFileEntry(path: entity.path, fileName: entity.basename, sizeBytes: entity.lengthSync()));
    }
    entries.sort((a, b) => a.fileName.compareTo(b.fileName));
    return entries;
  }

  Future<void> importFile(String sourcePath) async {
    final dir = await _resolveDirectory();
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    // copy, not readAsBytes: map files run to gigabytes.
    final source = _fileSystem.file(sourcePath);
    await source.copy(dir.childFile(source.basename).path);
  }

  Future<void> delete(String fileName) async {
    final dir = await _resolveDirectory();
    final target = dir.childFile(fileName);
    if (await target.exists()) {
      await target.delete();
    }
  }
}
