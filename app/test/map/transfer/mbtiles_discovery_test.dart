import 'dart:io';

import 'package:app/map/transfer/mbtiles_candidate.dart';
import 'package:app/map/transfer/mbtiles_discovery.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory directory;
  setUp(() async => directory = await Directory.systemTemp.createTemp('mbtiles-discovery-'));
  tearDown(() async => directory.delete(recursive: true));

  test('discovers double extensions without renaming or modifying source files', () async {
    final file = File(p.join(directory.path, 'Field.MBTILES.JPG'));
    final contents = [...MbtilesCandidate.sqliteHeader, 1, 2, 3];
    await file.writeAsBytes(contents);
    final results = await const MbtilesDiscovery(quietPeriod: Duration.zero).scan(directory);
    expect(results.single.normalizedName, 'Field.mbtiles');
    expect(results.single.status, MbtilesDiscoveryStatus.candidate);
    expect(await file.readAsBytes(), contents);
    expect(await File(p.join(directory.path, 'Field.mbtiles')).exists(), isFalse);
  });

  test('rejects fake headers and defers recently modified files', () async {
    final fake = File(p.join(directory.path, 'a.mbtiles.mp3'));
    final recent = File(p.join(directory.path, 'b.mbtiles'));
    await fake.writeAsString('not a database');
    await recent.writeAsBytes(MbtilesCandidate.sqliteHeader);
    final cutoff = DateTime.now();
    await fake.setLastModified(cutoff.subtract(const Duration(minutes: 10)));
    final results = await const MbtilesDiscovery().scan(directory, now: cutoff);
    expect(results.map((entry) => entry.status).toList(), [
      MbtilesDiscoveryStatus.invalid,
      MbtilesDiscoveryStatus.recentlyModified,
    ]);
    expect(await fake.exists(), isTrue);
    expect(await recent.exists(), isTrue);
  });

  test('ignores unrelated names and symbolic links', () async {
    await File(p.join(directory.path, 'other.txt')).writeAsString('x');
    final target = File(p.join(directory.path, 'target.txt'));
    await target.writeAsBytes(MbtilesCandidate.sqliteHeader);
    await Link(p.join(directory.path, 'linked.mbtiles.jpg')).create(target.path);
    expect(await const MbtilesDiscovery(quietPeriod: Duration.zero).scan(directory), isEmpty);
  });

  test('missing directory stays missing', () async {
    final missing = Directory(p.join(directory.path, 'absent'));
    expect(await const MbtilesDiscovery().scan(missing), isEmpty);
    expect(await missing.exists(), isFalse);
  });
}
