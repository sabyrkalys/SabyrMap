import 'dart:io';

import 'package:app/map/transfer/mbtiles_candidate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('recognizes and normalizes MBTiles and double extensions', () {
    expect(MbtilesCandidate.normalizedName('ortho.mbtiles.mp3'), 'ortho.mbtiles');
    expect(MbtilesCandidate.normalizedName('Field.MBTILES.JPG'), 'Field.mbtiles');
    expect(MbtilesCandidate.normalizedName('backup.mbtiles.bin'), 'backup.mbtiles');
    expect(MbtilesCandidate.normalizedName('map.mbtiles'), 'map.mbtiles');
    expect(MbtilesCandidate.normalizedName('music.mp3'), isNull);
    expect(MbtilesCandidate.normalizedName('../map.mbtiles.jpg'), isNull);
    expect(MbtilesCandidate.normalizedName(r'..\map.mbtiles.jpg'), isNull);
  });

  test('requires all 16 bytes of the SQLite signature', () async {
    final dir = await Directory.systemTemp.createTemp('mbtiles_signature_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'test.mbtiles.mp3'));
    await file.writeAsBytes(MbtilesCandidate.sqliteHeader);
    expect(await MbtilesCandidate.hasSqliteHeader(file), isTrue);
    await file.writeAsBytes(MbtilesCandidate.sqliteHeader.sublist(0, 15));
    expect(await MbtilesCandidate.hasSqliteHeader(file), isFalse);
    await file.writeAsBytes([...MbtilesCandidate.sqliteHeader.sublist(0, 15), 1]);
    expect(await MbtilesCandidate.hasSqliteHeader(file), isFalse);
  });
}
