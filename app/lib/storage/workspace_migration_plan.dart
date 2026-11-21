import 'dart:io';

import 'package:path/path.dart' as p;

import 'migration_inventory.dart';

/// Explicit copy-only mappings; no source directory is deleted or renamed.
/// Maps stay at maps/ until every region style and stored reference can be
/// rewritten and verified. No startup switch is performed by this plan.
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
    MigrationTree tree(String root, String from, String to) =>
        MigrationTree(Directory(p.join(root, from)), Directory(p.join(media, to)));

    trees = List.unmodifiable([
      for (final name in const ['landmarks', 'custom-types', 'datastore', 'icons', 'pictures', 'logs', 'maps'])
        tree(legacy, name, name),
      tree(legacy, 'orthophoto', 'maps/orthophoto'),
      for (final name in const ['landmarks', 'icons', 'pictures', 'maps', 'audio', 'backups', 'exports'])
        tree(downloads, name, name),
      tree(media, 'SabyrMap/Экспортированные метки', 'landmarks/exports'),
    ]);
    files = List.unmodifiable([
      MigrationFile(File(p.join(legacy, 'settings.json')), File(p.join(media, 'settings.json'))),
      MigrationFile(File(p.join(downloads, 'settings.json')), File(p.join(media, 'settings.json'))),
    ]);
  }

  late final List<MigrationTree> trees;
  late final List<MigrationFile> files;

  Future<MigrationInventory> inspect() => MigrationInventory.scan(trees, files: files);
}
