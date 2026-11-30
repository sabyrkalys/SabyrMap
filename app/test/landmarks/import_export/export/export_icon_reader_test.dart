import 'dart:io';

import 'package:app/landmarks/import_export/export/export_icon_reader.dart';
import 'package:app/mediafile/mediafile_subfolders.dart';
import 'package:app/storage/storage_paths.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late Directory icons;
  late ExportIconReader reader;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('export_icon_');
    icons = await Directory(p.join(root.path, kCustomTypesSubfolder)).create();
    reader = ExportIconReader(StoragePaths.forRoot(root.path));
  });
  tearDown(() => root.delete(recursive: true));

  test('reads the exact relative icon reference', () async {
    final file = File(p.join(icons.path, 'pilot', 'camera.svg'));
    await file.parent.create();
    await file.writeAsString('<svg xmlns="http://www.w3.org/2000/svg"/>');
    expect(await reader.read('pilot/camera.svg'), await file.readAsBytes());
    expect(await reader.read('camera.svg'), isNull);
  });

  test('rejects missing, unsupported, empty and oversized icons', () async {
    expect(await reader.read('missing.svg'), isNull);
    await File(p.join(icons.path, 'empty.svg')).writeAsBytes([]);
    await File(p.join(icons.path, 'large.png')).writeAsBytes(List.filled(512 * 1024 + 1, 0));
    expect(await reader.read('empty.svg'), isNull);
    expect(await reader.read('large.png'), isNull);
    expect(await reader.read('icon.txt'), isNull);
  });

  test('rejects paths and symlinks outside the icon library', () async {
    final outside = await File(p.join(root.path, 'outside.svg')).writeAsString('<svg/>');
    await Link(p.join(icons.path, 'shortcut')).create(root.path);
    await Link(p.join(icons.path, 'leaf.svg')).create(outside.path);
    expect(await reader.read('../outside.svg'), isNull);
    expect(await reader.read(outside.path), isNull);
    expect(await reader.read('shortcut/outside.svg'), isNull);
    expect(await reader.read('leaf.svg'), isNull);
  });
}
