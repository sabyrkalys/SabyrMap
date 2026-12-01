import 'dart:io';

import 'package:path/path.dart' as p;

import 'migration_inventory.dart';

/// Explicit copy-only mappings; no source directory is deleted or renamed.
/// Top-level maps and imported packages remain in maps/. Downloaded
/// region directories are grouped under maps/regions/.
class WorkspaceMigrationPlan {
  WorkspaceMigrationPlan({required String legacyRoot, required String downloadRoot, required String mediaRoot}) {
    final legacy = p.normalize(p.absolute(legacyRoot));
    final downloads = p.normalize(p.absolute(downloadRoot));
    final media = p.normalize(p.absolute(mediaRoot));
    if ([
      legacy,
      downloads,
    ].any((root) => p.equals(root, media) || p.isWithin(root, media) || p.isWithin(media, root))) {
      throw ArgumentError('Source and target roots must be separate');
    }
    MigrationTree maps(String root) => MigrationTree(
      Directory(p.join(root, 'maps')),
      Directory(p.join(media, 'maps')),
      mapRelative: mapRelative,
    );
    MigrationTree tree(String root, String from, String to) =>
        MigrationTree(Directory(p.join(root, from)), Directory(p.join(media, to)));

    trees = List.unmodifiable([
      for (final name in const ['landmarks', 'custom-types', 'datastore', 'icons', 'pictures', 'logs'])
        tree(legacy, name, name),
      maps(legacy),
      tree(legacy, 'Exports', 'landmarks/exports'),
      tree(legacy, 'orthophoto', 'maps/orthophoto'),
      for (final name in const ['landmarks', 'icons', 'pictures', 'audio', 'backups'])
        tree(downloads, name, name),
      maps(downloads),
      tree(downloads, 'exports', 'landmarks/exports'),
      tree(media, 'SabyrMap/Экспортированные метки', 'landmarks/exports'),
    ]);
    files = List.unmodifiable([
      MigrationFile(File(p.join(legacy, 'settings.json')), File(p.join(media, 'settings.json'))),
      MigrationFile(File(p.join(downloads, 'settings.json')), File(p.join(media, 'settings.json'))),
    ]);
  }

  static String mapRelative(String relative) {
    final parts = p.split(relative);
    final first = parts.first;
    if (parts.length < 2 || first == 'orthophoto' || first == 'regions' ||
        first.startsWith('import-') || first.startsWith('.')) {
      return relative;
    }
    return p.join('regions', relative);
  }

  late final List<MigrationTree> trees;
  late final List<MigrationFile> files;

  Future<MigrationInventory> inspect() => MigrationInventory.scan(trees, files: files);
}
