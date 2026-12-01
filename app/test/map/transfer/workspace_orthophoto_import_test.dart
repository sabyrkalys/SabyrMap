import 'dart:io';

import 'package:app/map/transfer/workspace_orthophoto_import.dart';
import 'package:app/map/transfer/mbtiles_candidate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late File source;
  late Directory target;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('orthophoto-import-');
    source = File(p.join(root.path, 'source'))..writeAsStringSync('test map');
    target = Directory(p.join(root.path, 'workspace', 'maps', 'orthophoto'));
  });
  tearDown(() async => root.delete(recursive: true));

  WorkspaceOrthophotoImport importer({
    OrthophotoCopy? copy,
    OrthophotoValidate? validate,
  }) => WorkspaceOrthophotoImport(
    root: () async => p.join(root.path, 'workspace'),
    copy: copy ?? (from, to) async {
      final file = File(to);
      await file.create(exclusive: true);
      await file.writeAsBytes(await File(from).readAsBytes());
    },
    validate: validate ?? (path) async {
      if (await File(path).readAsString() != 'test map') throw const FormatException('invalid map');
    },
  );

  test('copies and validates a normalized name without changing source', () async {
    final path = await importer().install(source.path, 'Field.MBTILES.JPG');
    expect(p.basename(path), 'Field.mbtiles');
    expect(await File(path).readAsString(), 'test map');
    expect(await source.readAsString(), 'test map');
    expect(await File('$path${WorkspaceOrthophotoImport.markerSuffix}').exists(), isFalse);
  });

  test('chooses a different name when destination or marker exists', () async {
    await target.create(recursive: true);
    await File(p.join(target.path, 'Field.mbtiles')).writeAsString('user map');
    await File(p.join(target.path, 'Field_1.mbtiles${WorkspaceOrthophotoImport.markerSuffix}')).writeAsString('');
    final path = await importer().install(source.path, 'Field.mbtiles');
    expect(p.basename(path), 'Field_2.mbtiles');
    expect(await File(p.join(target.path, 'Field.mbtiles')).readAsString(), 'user map');
  });

  test('leaves marker after failed copy and keeps source', () async {
    await expectLater(
      importer(copy: (_, to) async { await File(to).writeAsString('partial'); throw const FileSystemException('failed'); })
          .install(source.path, 'Field.mbtiles'),
      throwsA(isA<FileSystemException>()),
    );
    expect(await File(p.join(target.path, 'Field.mbtiles${WorkspaceOrthophotoImport.markerSuffix}')).exists(), isTrue);
    expect(await source.readAsString(), 'test map');
  });

  test('does not publish a different copy even if validation accepts it', () async {
    await expectLater(
      importer(copy: (_, to) async { await File(to).writeAsString('corrupt'); }, validate: (_) async {})
          .install(source.path, 'Field.mbtiles'),
      throwsA(isA<FileSystemException>()),
    );
    expect(await File(p.join(target.path, 'Field.mbtiles${WorkspaceOrthophotoImport.markerSuffix}')).exists(), isTrue);
  });
  test('recovers a fully copied map after interruption', () async {
    final interrupted = importer(copy: (from, to) async {
      await File(to).writeAsBytes(await File(from).readAsBytes());
      throw const FileSystemException('interrupted');
    });
    await expectLater(interrupted.install(source.path, 'Field.mbtiles'), throwsA(isA<FileSystemException>()));
    final marker = File(p.join(target.path, 'Field.mbtiles${WorkspaceOrthophotoImport.markerSuffix}'));
    expect(await marker.exists(), isTrue);
    expect(await importer().recoverCompleted(), 1);
    expect(await marker.exists(), isFalse);
    expect(await File(p.join(target.path, 'Field.mbtiles')).readAsString(), 'test map');
    expect(await source.readAsString(), 'test map');
  });

  test('does not expose partial or malformed copies during recovery', () async {
    final interrupted = importer(copy: (_, to) async {
      await File(to).writeAsString('partial');
      throw const FileSystemException('interrupted');
    });
    await expectLater(interrupted.install(source.path, 'Field.mbtiles'), throwsA(isA<FileSystemException>()));
    final marker = File(p.join(target.path, 'Field.mbtiles${WorkspaceOrthophotoImport.markerSuffix}'));
    await File(p.join(target.path, 'bad.mbtiles${WorkspaceOrthophotoImport.markerSuffix}')).writeAsString('{');
    expect(await importer().recoverCompleted(), 0);
    expect(await marker.exists(), isTrue);
    expect(await File(p.join(target.path, 'Field.mbtiles')).readAsString(), 'partial');
  });

  test('manual disguised maps are copied once across repeated scans', () async {
    await target.create(recursive: true);
    final disguised = File(p.join(target.path, 'Field.mbtiles.mp3'));
    await disguised.writeAsBytes([...MbtilesCandidate.sqliteHeader, 1, 2, 3]);
    final service = importer(validate: (_) async {});
    final first = await service.normalizeManual(quietPeriod: Duration.zero);
    final second = await service.normalizeManual(quietPeriod: Duration.zero);
    expect(first, hasLength(1));
    expect(second, first);
    expect(await disguised.exists(), isTrue);
    expect(await File(first.single).readAsBytes(), await disguised.readAsBytes());
    expect(await File(p.join(target.path, 'Field_1.mbtiles')).exists(), isFalse);
  });

  test('manual normalization ignores invalid and very recent files', () async {
    await target.create(recursive: true);
    await File(p.join(target.path, 'fake.mbtiles.jpg')).writeAsString('not sqlite');
    await File(p.join(target.path, 'recent.mbtiles.mp3')).writeAsBytes(MbtilesCandidate.sqliteHeader);
    final result = await importer(validate: (_) async {}).normalizeManual();
    expect(result, isEmpty);
    expect(await File(p.join(target.path, 'recent.mbtiles.mp3')).exists(), isTrue);
  });

}
