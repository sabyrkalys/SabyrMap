import 'dart:io';

import 'package:app/storage/migration_inventory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory temp;
  setUp(() async => temp = await Directory.systemTemp.createTemp('sabyr_inventory_'));
  tearDown(() async => temp.delete(recursive: true));

  Future<File> create(String path, String data) async {
    final file = File(path);
    await file.create(recursive: true);
    await file.writeAsString(data);
    return file;
  }

  test('reports new, identical and conflicting files without modifying either tree', () async {
    final old = Directory(p.join(temp.path, 'old'));
    final target = Directory(p.join(temp.path, 'new'));
    await create(p.join(old.path, 'new.wpt'), '123');
    await create(p.join(old.path, 'same.trk'), 'same');
    await create(p.join(old.path, 'conflict.ldk'), 'old');
    await create(p.join(target.path, 'same.trk'), 'same');
    await create(p.join(target.path, 'conflict.ldk'), 'new');
    final inventory = await MigrationInventory.scan([MigrationTree(old, target)]);
    expect(inventory.entries.map((e) => e.status), [
      MigrationFileStatus.conflict,
      MigrationFileStatus.copy,
      MigrationFileStatus.identical,
    ]);
    expect(inventory.hasConflicts, isTrue);
    expect(inventory.requiredBytes, 3);
    expect(await File(p.join(target.path, 'new.wpt')).exists(), isFalse);
    expect(await File(p.join(target.path, 'conflict.ldk')).readAsString(), 'new');
    expect(await File(p.join(old.path, 'conflict.ldk')).readAsString(), 'old');
  });

  test('detects collisions between multiple old trees mapping to same target', () async {
    final a = Directory(p.join(temp.path, 'a'));
    final b = Directory(p.join(temp.path, 'b'));
    final target = Directory(p.join(temp.path, 'target'));
    await create(p.join(a.path, 'same'), 'one');
    await create(p.join(b.path, 'same'), 'two');
    final result = await MigrationInventory.scan([MigrationTree(a, target), MigrationTree(b, target)]);
    expect(result.hasConflicts, isTrue);
    expect(result.entries.last.status, MigrationFileStatus.conflict);
    expect(await target.exists(), isFalse);
  });

  test('counts identical files from two sources only once', () async {
    final a = Directory(p.join(temp.path, 'a'));
    final b = Directory(p.join(temp.path, 'b'));
    final target = Directory(p.join(temp.path, 'target'));
    await create(p.join(a.path, 'same'), '12345');
    await create(p.join(b.path, 'same'), '12345');
    final result = await MigrationInventory.scan([MigrationTree(a, target), MigrationTree(b, target)]);
    expect(result.hasConflicts, isFalse);
    expect(result.requiredBytes, 5);
    expect(result.entries.last.status, MigrationFileStatus.identical);
  });

  test('rejects destination symlink and leaves external files alone', () async {
    final a = Directory(p.join(temp.path, 'old'));
    final target = Directory(p.join(temp.path, 'target'));
    final elsewhere = Directory(p.join(temp.path, 'elsewhere'));
    await create(p.join(a.path, 'maps', 'map.mbtiles'), 'map');
    await target.create();
    await elsewhere.create();
    await Link(p.join(target.path, 'maps')).create(elsewhere.path);
    await expectLater(MigrationInventory.scan([MigrationTree(a, target)]), throwsA(isA<FileSystemException>()));
    expect(await elsewhere.list().length, 0);
  });
}
