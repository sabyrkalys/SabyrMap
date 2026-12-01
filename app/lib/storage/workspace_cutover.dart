import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../landmarks/explorer/explorer_controller.dart';
import '../landmarks/settings/app_settings.dart';
import '../share/landmark_documents.dart';
import 'migration_inventory.dart';
import 'migration_journal.dart';
import 'migration_preparation.dart';
import 'offline_style_path_migration.dart';
import 'settings_path_migration.dart';
import 'storage_paths.dart';
import 'verified_migration_copy.dart';
import 'workspace_media_root.dart';
import 'workspace_migration_plan.dart';

/// Commits the workspace switch after verified copies and durable path updates.
class WorkspaceCutover {
  static Future<void> activateOnAndroid() async {
    if (!Platform.isAndroid) return;
    final support = await getApplicationSupportDirectory();
    final state = Directory(p.join(support.path, 'workspace-migration-v1'));
    final legacy = await StoragePaths.resolve();
    final pending = File(p.join(state.path, 'pending.json'));
    final ready = File(p.join(state.path, 'active-root'));

    try {
      final media = await const WorkspaceMediaRoot().resolve();
      if (await ready.exists()) {
        if (await ready.readAsString() != media) throw StateError('Active workspace volume changed');
        StoragePaths.activateWorkspace(StoragePaths.forRoot(media));
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      if (!await pending.exists()) {
        final downloads = await LandmarkDocuments.sharedMediaDirectory() ?? p.join(state.path, 'no-downloads');
        final plan = WorkspaceMigrationPlan(legacyRoot: legacy.appRoot, downloadRoot: downloads, mediaRoot: media);
        final inventory = await plan.inspect();
        final mappedPaths = await _pathMappings(plan, inventory, legacy.appRoot, media);
        final before = AppSettings(prefs).exportAll();
        final after = SettingsPathMigration.plan(before, mappedPaths);
        final delta = <String, Object?>{
          for (final item in after.entries)
            if (!_sameValue(before[item.key], item.value)) item.key: item.value,
          for (final key in before.keys)
            if (!after.containsKey(key)) key: null,
        };

        final prepared = await _relocateStyles(inventory, mappedPaths, state, media);
        final copier = VerifiedMigrationCopy(MigrationJournal(File(p.join(state.path, 'copies.jsonl'))));
        await MigrationPreparation(copier).copyInventory(prepared);
        await _writeCheckpoint(pending, jsonEncode({
          'root': media,
          'changes': delta,
          'previous': {for (final key in delta.keys) key: before[key]},
        }));
      }

      // Retrying repeats the recorded delta if a launch stopped during commit.
      final transaction = jsonDecode(await pending.readAsString()) as Map<String, dynamic>;
      if (transaction['root'] != media) throw StateError('Pending workspace volume changed');
      try {
        await _writePreferences(prefs, transaction['changes'] as Map<String, dynamic>);
        await _writeCheckpoint(ready, media);
      } catch (_) {
        await _writePreferences(prefs, transaction['previous'] as Map<String, dynamic>);
        rethrow;
      }
      StoragePaths.activateWorkspace(StoragePaths.forRoot(media));
      debugPrint('Workspace migration complete');
    } on Exception catch (error) {
      if (await ready.exists()) rethrow;
      debugPrint('Workspace migration deferred: $error');
    } on StateError catch (error) {
      if (await ready.exists()) rethrow;
      debugPrint('Workspace migration deferred: $error');
    }
  }

  static bool _sameValue(Object? old, Object? updated) =>
      old is List<String> && updated is List<String> ? listEquals(old, updated) : old == updated;

  static Future<Map<String, String>> _pathMappings(
    WorkspaceMigrationPlan plan,
    MigrationInventory inventory,
    String legacy,
    String media,
  ) async {
    final paths = <String, String>{
      legacy: media,
      for (final tree in plan.trees) tree.source.path: tree.destination.path,
      for (final item in plan.files) item.source.path: item.destination.path,
    };
    for (final entry in inventory.entries) {
      paths[entry.source] = entry.destination;
      var old = p.dirname(entry.source);
      var next = p.dirname(entry.destination);
      while (!paths.containsKey(old) && old != '/' && next != '/') {
        paths[old] = next;
        old = p.dirname(old);
        next = p.dirname(next);
      }
    }
    const storage = '/storage/emulated/0';
    final withAliases = <String, String>{...paths};
    for (final item in paths.entries) {
      if (p.isWithin(storage, item.key)) {
        final relative = p.relative(item.key, from: storage);
        withAliases[p.join('/sdcard', relative)] = item.value;
        withAliases[p.join('/storage/self/primary', relative)] = item.value;
      }
      if (await FileSystemEntity.type(item.key, followLinks: false) == FileSystemEntityType.directory) {
        withAliases[ExplorerController.viewModeKey(item.key)] = ExplorerController.viewModeKey(item.value);
      }
    }
    return withAliases;
  }

  static Future<MigrationInventory> _relocateStyles(
    MigrationInventory inventory,
    Map<String, String> mappings,
    Directory state,
    String media,
  ) async {
    final changed = <String, File>{};
    final maps = p.join(media, 'maps');
    final roots = {for (final item in mappings.entries) if (p.isAbsolute(item.key)) item.key: item.value};
    for (final entry in inventory.entries) {
      if (!p.isWithin(maps, entry.destination) || p.extension(entry.destination).toLowerCase() != '.json') continue;
      final original = await File(entry.source).readAsString();
      final decoded = jsonDecode(original);
      if (decoded is! Map || decoded['version'] != 8 || decoded['sources'] is! Map || decoded['layers'] is! List) {
        continue;
      }
      final newStyle = OfflineStylePathMigration.rewrite(original, roots);
      if (newStyle == jsonEncode(decoded)) continue;
      final staged = File(p.join(state.path, 'styles', sha256.convert(utf8.encode(entry.source)).toString()));
      await staged.parent.create(recursive: true);
      await staged.writeAsString(newStyle, flush: true);
      changed[entry.source] = staged;
    }
    if (changed.isEmpty) return inventory;
    return MigrationInventory.scan([], files: [
      for (final entry in inventory.entries)
        MigrationFile(changed[entry.source] ?? File(entry.source), File(entry.destination)),
    ]);
  }

  static Future<void> _writePreferences(SharedPreferences prefs, Map<String, dynamic> changes) async {
    for (final item in changes.entries) {
      final key = item.key;
      final written = await switch (item.value) {
        null => prefs.remove(key),
        final String value => prefs.setString(key, value),
        final bool value => prefs.setBool(key, value),
        final int value => prefs.setInt(key, value),
        final double value => prefs.setDouble(key, value),
        final List<dynamic> value => prefs.setStringList(key, value.cast<String>()),
        _ => throw const FormatException('Unsupported preference type'),
      };
      if (!written) throw StateError('Could not save migrated preference');
    }
  }

  static Future<void> _writeCheckpoint(File target, String contents) async {
    await target.parent.create(recursive: true);
    final temporary = File('${target.path}.tmp');
    await temporary.writeAsString(contents, flush: true);
    await temporary.rename(target.path);
  }
}
