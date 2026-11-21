import 'dart:io';

import 'package:app/storage/migration_journal.dart';
import 'package:app/storage/verified_migration_copy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late File source;
  late File target;
  late MigrationJournal journal;

  Future<void> exclusive(String from, String to) async {
    final destination = File(to);
    await destination.create(exclusive: true);
    await destination.writeAsBytes(await File(from).readAsBytes(), flush: true);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('verified-copy-');
    source = File(p.join(root.path, 'old', 'map'))..parent.createSync(recursive: true);
    await source.writeAsString('original');
    target = File(p.join(root.path, 'new', 'map'));
    journal = MigrationJournal(File(p.join(root.path, 'private', 'journal')));
  });
  tearDown(() async => root.delete(recursive: true));

  test('copies, verifies, keeps source and safely retries', () async {
    final copier = VerifiedMigrationCopy(journal, copyExclusive: exclusive);
    await copier.copy(source, target);
    await copier.copy(source, target);
    expect(await source.readAsString(), 'original');
    expect(await target.readAsString(), 'original');
    expect((await journal.read()).map((e) => e.phase), MigrationJournalPhase.values);
  });

  test('conflicting file is not overwritten or deleted', () async {
    await target.parent.create(recursive: true);
    await target.writeAsString('user data');
    await expectLater(VerifiedMigrationCopy(journal, copyExclusive: exclusive).copy(source, target), throwsA(isA<FileSystemException>()));
    expect(await target.readAsString(), 'user data');
    expect(await source.readAsString(), 'original');
    expect((await journal.read()).single.phase, MigrationJournalPhase.started);
  });

  test('interrupted copy retains both files and reports conflict on retry', () async {
    final copier = VerifiedMigrationCopy(journal, copyExclusive: (_, to) async {
      await File(to).writeAsString('partial');
      throw const FileSystemException('interrupted');
    });
    await expectLater(copier.copy(source, target), throwsA(isA<FileSystemException>()));
    await expectLater(VerifiedMigrationCopy(journal, copyExclusive: exclusive).copy(source, target), throwsA(isA<FileSystemException>()));
    expect(await source.readAsString(), 'original');
    expect(await target.readAsString(), 'partial');
  });

  test('complete copy is recovered after interruption before verification', () async {
    final copier = VerifiedMigrationCopy(journal, copyExclusive: (from, to) async {
      await exclusive(from, to);
      throw const FileSystemException('interrupted');
    });
    await expectLater(copier.copy(source, target), throwsA(isA<FileSystemException>()));
    await VerifiedMigrationCopy(journal, copyExclusive: exclusive).copy(source, target);
    expect((await journal.read()).last.phase, MigrationJournalPhase.published);
  });
}
