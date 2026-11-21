import 'dart:io';

import 'package:app/storage/migration_inventory.dart';
import 'package:app/storage/migration_journal.dart';
import 'package:app/storage/migration_preparation.dart';
import 'package:app/storage/verified_migration_copy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late Directory source;
  late Directory destination;
  late MigrationJournal journal;
  var copies = 0;

  Future<void> copy(String from, String to) async {
    copies++;
    final file = File(to);
    await file.create(exclusive: true);
    await file.writeAsBytes(await File(from).readAsBytes(), flush: true);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('migration-preparation-');
    source = await Directory(p.join(root.path, 'old')).create();
    destination = Directory(p.join(root.path, 'new'));
    journal = MigrationJournal(File(p.join(root.path, 'private', 'journal')));
    copies = 0;
  });
  tearDown(() async => root.delete(recursive: true));

  test('copies verified inventory and a second run does not recopy', () async {
    await File(p.join(source.path, 'map')).writeAsString('map data');
    final prep = MigrationPreparation(VerifiedMigrationCopy(journal, copyExclusive: copy));
    final tree = MigrationTree(source, destination);
    final inventory = await prep.prepare([tree]);
    expect(inventory.entries, hasLength(1));
    await prep.prepare([tree]);
    expect(copies, 1);
    expect(await File(p.join(destination.path, 'map')).readAsString(), 'map data');
    expect(await File(p.join(source.path, 'map')).readAsString(), 'map data');
  });

  test('a later conflict stops the entire operation before any file is copied', () async {
    await File(p.join(source.path, 'a')).writeAsString('first');
    await File(p.join(source.path, 'z')).writeAsString('new');
    await destination.create();
    await File(p.join(destination.path, 'z')).writeAsString('existing');
    final prep = MigrationPreparation(VerifiedMigrationCopy(journal, copyExclusive: copy));
    await expectLater(prep.prepare([MigrationTree(source, destination)]), throwsA(isA<MigrationPreparationConflict>()));
    expect(copies, 0);
    expect(await File(p.join(destination.path, 'a')).exists(), isFalse);
    expect(await File(p.join(destination.path, 'z')).readAsString(), 'existing');
    expect(await journal.file.exists(), isFalse);
  });

  test('a source changed after inventory is not copied under a stale inventory', () async {
    final first = File(p.join(source.path, 'a'));
    final second = File(p.join(source.path, 'b'));
    await first.writeAsString('first');
    await second.writeAsString('second');
    final prep = MigrationPreparation(VerifiedMigrationCopy(journal, copyExclusive: (from, to) async {
      await copy(from, to);
      await second.writeAsString('altered');
    }));
    await expectLater(prep.prepare([MigrationTree(source, destination)]), throwsA(isA<FileSystemException>()));
    expect(await File(p.join(destination.path, 'b')).exists(), isFalse);
    expect(await second.readAsString(), 'altered');
  });

  test('conflicting sources mapping to the same destination do not start copies', () async {
    final other = await Directory(p.join(root.path, 'other')).create();
    await File(p.join(source.path, 'map')).writeAsString('first');
    await File(p.join(other.path, 'map')).writeAsString('second');
    final prep = MigrationPreparation(VerifiedMigrationCopy(journal, copyExclusive: copy));
    await expectLater(
      prep.prepare([MigrationTree(source, destination), MigrationTree(other, destination)]),
      throwsA(isA<MigrationPreparationConflict>()),
    );
    expect(copies, 0);
    expect(await destination.exists(), isFalse);
  });
}
