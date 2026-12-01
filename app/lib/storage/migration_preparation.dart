import 'dart:io';

import 'migration_inventory.dart';
import 'verified_migration_copy.dart';

/// Copies only after all mapped trees pass a read-only conflict check.
/// The active workspace and source files are never changed here.
class MigrationPreparation {
  const MigrationPreparation(this._copier);
  final VerifiedMigrationCopy _copier;

  Future<MigrationInventory> prepare(List<MigrationTree> trees, {List<MigrationFile> files = const []}) async {
    final inventory = await MigrationInventory.scan(trees, files: files);
    await copyInventory(inventory);
    return inventory;
  }

  Future<void> copyInventory(MigrationInventory inventory) async {
    if (inventory.hasConflicts) {
      throw const MigrationPreparationConflict('Destination contains conflicting files');
    }
    for (final entry in inventory.entries) {
      await _copier.copy(
        File(entry.source),
        File(entry.destination),
        expectedSize: entry.size,
        expectedSha256: entry.sha256,
      );
    }
  }
}

class MigrationPreparationConflict implements Exception {
  const MigrationPreparationConflict(this.message);
  final String message;
  @override
  String toString() => message;
}
