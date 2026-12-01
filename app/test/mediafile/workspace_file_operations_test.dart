import 'dart:io';

import 'package:app/mediafile/workspace_file_operations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late WorkspaceFileOperations operations;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('workspace-actions-');
    await Directory(p.join(root.path, 'maps')).create();
    operations = WorkspaceFileOperations(root.path);
  });
  tearDown(() => root.delete(recursive: true));

  test('copy preserves source and resolves a collision', () async {
    final source = await Directory(p.join(root.path, 'maps', 'region')).create();
    await File(p.join(source.path, 'tiles.mbtiles')).writeAsString('tiles');
    await operations.remember(source.path, move: false);
    final copy = await operations.paste(p.dirname(source.path));
    expect(copy, p.join(root.path, 'maps', 'region_1'));
    expect(await File(p.join(copy!, 'tiles.mbtiles')).readAsString(), 'tiles');
    expect(await source.exists(), isTrue);
  });

  test('moving a map repairs absolute style paths and clears clipboard', () async {
    final source = await Directory(p.join(root.path, 'maps', 'region')).create();
    await File(p.join(source.path, 'style.json')).writeAsString('{"url":"mbtiles://${source.path}/map.mbtiles"}');
    final destination = await Directory(p.join(root.path, 'maps', 'destination')).create();
    await operations.remember(source.path, move: true);
    final result = await operations.paste(destination.path);
    expect(await source.exists(), isFalse);
    expect(operations.clipboardPath, isNull);
    expect(await File(p.join(result!, 'style.json')).readAsString(), contains('mbtiles://$result/map.mbtiles'));
  });

  test('self paste and system directory deletion are rejected', () async {
    final source = await Directory(p.join(root.path, 'maps', 'region')).create();
    await operations.remember(source.path, move: false);
    await expectLater(operations.paste(source.path), throwsA(isA<FileSystemException>()));
    await expectLater(operations.delete(p.join(root.path, 'maps')), throwsA(isA<FileSystemException>()));
    expect(await source.exists(), isTrue);
  });

  test('symlinks outside workspace cannot be copied', () async {
    final outside = await Directory.systemTemp.createTemp('outside-workspace-');
    try {
      final link = await Link(p.join(root.path, 'maps', 'link')).create(outside.path);
      await expectLater(operations.remember(link.path, move: false), throwsA(isA<FileSystemException>()));
    } finally {
      await outside.delete();
    }
  });

  test('rename and deletion work for user folders', () async {
    final source = await Directory(p.join(root.path, 'maps', 'region')).create();
    final renamed = await operations.rename(source.path, 'new');
    expect(await Directory(renamed).exists(), isTrue);
    await operations.delete(renamed);
    expect(await Directory(renamed).exists(), isFalse);
  });
}
