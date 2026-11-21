import 'dart:io';

import 'package:app/storage/migration_journal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late MigrationJournal journal;
  MigrationJournalEntry entry(MigrationJournalPhase phase, {String hash = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'}) =>
      MigrationJournalEntry(source: '/old/map', destination: '/new/map', size: 4, sha256: hash, phase: phase);
  setUp(() async {
    root = await Directory.systemTemp.createTemp('journal-test-');
    journal = MigrationJournal(File(p.join(root.path, 'journal.jsonl')));
  });
  tearDown(() async => root.delete(recursive: true));

  test('retains verified state across a new journal instance', () async {
    await journal.append(entry(MigrationJournalPhase.started));
    await journal.append(entry(MigrationJournalPhase.verified));
    final restored = await MigrationJournal(journal.file).read();
    expect(restored.map((e) => e.phase), [MigrationJournalPhase.started, MigrationJournalPhase.verified]);
    await journal.append(entry(MigrationJournalPhase.published));
    expect((await journal.read()).last.phase, MigrationJournalPhase.published);
  });

  test('rejects skipping steps and mismatched hashes without changing log', () async {
    await journal.append(entry(MigrationJournalPhase.started));
    final before = await journal.file.readAsString();
    await expectLater(journal.append(entry(MigrationJournalPhase.published)), throwsStateError);
    await expectLater(journal.append(entry(MigrationJournalPhase.verified, hash: 'b' * 64)), throwsStateError);
    expect(await journal.file.readAsString(), before);
  });

  test('a truncated record prevents recovery rather than marking a copy complete', () async {
    await journal.append(entry(MigrationJournalPhase.started));
    await journal.file.writeAsString('{', mode: FileMode.append, flush: true);
    await expectLater(journal.read(), throwsFormatException);
    await expectLater(journal.append(entry(MigrationJournalPhase.verified)), throwsFormatException);
  });
}
