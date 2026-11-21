import 'dart:io';

import 'package:app/storage/workspace_migration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory temp;
  late Directory oldRoot;
  late Directory newRoot;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('workspace_migration_test_');
    oldRoot = Directory(p.join(temp.path, 'old'));
    newRoot = Directory(p.join(temp.path, 'new'));
  });
  tearDown(() async => temp.delete(recursive: true));

  test('copies nested bytes, keeps originals and retries without duplicates', () async {
    final original = File(p.join(oldRoot.path, 'tracks', 'track.trk'));
    await original.create(recursive: true);
    await original.writeAsBytes([0, 1, 2, 255]);
    final migration = WorkspaceMigration();
    final first = await migration.copyDirectory(oldRoot, newRoot);
    expect(first.copiedFiles, 1);
    expect(await original.readAsBytes(), [0, 1, 2, 255]);
    expect(await File(p.join(newRoot.path, 'tracks', 'track.trk')).readAsBytes(), [0, 1, 2, 255]);
    final second = await migration.copyDirectory(oldRoot, newRoot);
    expect(second.copiedFiles, 0);
    expect(second.reusedFiles, 1);
  });

  test('retry after interruption reuses completed files and finishes the rest', () async {
    for (final name in ['a.wpt', 'b.trk']) {
      final file = File(p.join(oldRoot.path, name));
      await file.create(recursive: true);
      await file.writeAsString(name);
    }
    var verificationCount = 0;
    final interrupted = WorkspaceMigration(
      beforeVerify: (_, _) async {
        if (++verificationCount == 2) throw const FileSystemException('Simulated interruption');
      },
    );
    await expectLater(interrupted.copyDirectory(oldRoot, newRoot), throwsA(isA<FileSystemException>()));
    expect(await oldRoot.list().length, 2);
    expect(await newRoot.list().length, 1);
    final resumed = await WorkspaceMigration().copyDirectory(oldRoot, newRoot);
    expect(resumed.copiedFiles, 1);
    expect(resumed.reusedFiles, 1);
    for (final name in ['a.wpt', 'b.trk']) {
      expect(await File(p.join(newRoot.path, name)).readAsString(), name);
      expect(await File(p.join(oldRoot.path, name)).readAsString(), name);
    }
  });

  test('does not overwrite a destination created during copy', () async {
    final original = File(p.join(oldRoot.path, 'a.wpt'));
    await original.create(recursive: true);
    await original.writeAsString('source');
    final target = File(p.join(newRoot.path, 'a.wpt'));
    final migration = WorkspaceMigration(beforeVerify: (_, _) async => target.writeAsString('other writer'));
    await expectLater(migration.copyDirectory(oldRoot, newRoot), throwsA(isA<FileSystemException>()));
    expect(await original.readAsString(), 'source');
    expect(await target.readAsString(), 'other writer');
  });

  test('conflicting destination is not replaced or renamed', () async {
    final old = File(p.join(oldRoot.path, 'style.json'));
    final target = File(p.join(newRoot.path, 'style.json'));
    await old.create(recursive: true);
    await target.create(recursive: true);
    await old.writeAsString('old');
    await target.writeAsString('different');
    await expectLater(WorkspaceMigration().copyDirectory(oldRoot, newRoot), throwsA(isA<FileSystemException>()));
    expect(await old.readAsString(), 'old');
    expect(await target.readAsString(), 'different');
    expect(await newRoot.list().length, 1);
  });

  test('corrupted staged copy is rejected; retry succeeds', () async {
    final original = File(p.join(oldRoot.path, 'map.mbtiles'));
    await original.create(recursive: true);
    await original.writeAsString('map data');
    final target = File(p.join(newRoot.path, 'map.mbtiles'));
    final broken = WorkspaceMigration(beforeVerify: (_, staged) => staged.writeAsString('corrupted'));
    await expectLater(broken.copyDirectory(oldRoot, newRoot), throwsA(isA<FileSystemException>()));
    expect(await original.readAsString(), 'map data');
    expect(await target.exists(), isFalse);
    expect(await newRoot.list().length, 0);
    await WorkspaceMigration().copyDirectory(oldRoot, newRoot);
    expect(await target.readAsString(), 'map data');
  });

  test('changing source during transfer does not publish the copy', () async {
    final original = File(p.join(oldRoot.path, 'active.trk'));
    await original.create(recursive: true);
    await original.writeAsString('initial');
    final migration = WorkspaceMigration(beforeVerify: (source, _) => source.writeAsString('changed'));
    await expectLater(migration.copyDirectory(oldRoot, newRoot), throwsA(isA<FileSystemException>()));
    expect(await original.readAsString(), 'changed');
    expect(await File(p.join(newRoot.path, 'active.trk')).exists(), isFalse);
  });

  test('does not follow destination directory links outside the new root', () async {
    final original = File(p.join(oldRoot.path, 'maps', 'a.mbtiles'));
    await original.create(recursive: true);
    await original.writeAsString('map');
    await newRoot.create();
    final outside = Directory(p.join(temp.path, 'outside'));
    await outside.create();
    await Link(p.join(newRoot.path, 'maps')).create(outside.path);
    await expectLater(WorkspaceMigration().copyDirectory(oldRoot, newRoot), throwsA(isA<FileSystemException>()));
    expect(await original.readAsString(), 'map');
    expect(await File(p.join(outside.path, 'a.mbtiles')).exists(), isFalse);
  });

  test('rejects nested trees and symbolic links', () async {
    await oldRoot.create();
    await expectLater(
      WorkspaceMigration().copyDirectory(oldRoot, Directory(p.join(oldRoot.path, 'new'))),
      throwsArgumentError,
    );
    final link = Link(p.join(oldRoot.path, 'linked'));
    await link.create(temp.path);
    await expectLater(WorkspaceMigration().copyDirectory(oldRoot, newRoot), throwsA(isA<FileSystemException>()));
    expect(await link.exists(), isTrue);
  });
}
