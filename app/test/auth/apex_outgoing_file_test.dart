import 'dart:io';

import 'package:app/auth/apex_outgoing_file.dart';
import 'package:app/auth/apex_transfer_error.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher failure(ApexTransferErrorCode code) =>
    throwsA(isA<ApexTransferException>().having((e) => e.code, 'code', code));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('validates names and limits and takes an immutable copy', () {
    final source = Uint8List.fromList([1, 2, 3]);
    final file = ApexOutgoingFile(name: 'Тест camera.KMZ', bytes: source);
    source[0] = 9;
    expect(file.bytes, [1, 2, 3]);
    expect(() => file.bytes[0] = 7, throwsUnsupportedError);
    expect(ApexOutgoingFile(name: 'max.gpx', bytes: Uint8List(ApexOutgoingFile.maxBytes)).bytes.length, 1048576);
    expect(
      () => ApexOutgoingFile(name: 'big.kmz', bytes: Uint8List(1048577)),
      failure(ApexTransferErrorCode.fileTooLarge),
    );
    expect(
      () => ApexOutgoingFile(name: 'empty.kml', bytes: Uint8List(0)),
      failure(ApexTransferErrorCode.fileUnavailable),
    );
    for (final name in ['../test.kml', 'test?.kmz', 'test.txt', '${'a' * 117}.gpx']) {
      expect(() => ApexOutgoingFile(name: name, bytes: source), failure(ApexTransferErrorCode.invalidFileName));
    }
  });

  test('reads a bounded file and preserves the snapshot after the source changes', () async {
    final directory = await Directory.systemTemp.createTemp('apex-outgoing-test-');
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}/test.kml');
    await source.writeAsBytes([1, 2, 3]);
    final file = await ApexOutgoingFile.read(source.path);
    await source.writeAsBytes([7]);
    expect(file.bytes, [1, 2, 3]);
    await source.writeAsBytes(Uint8List(1048577));
    await expectLater(ApexOutgoingFile.read(source.path), failure(ApexTransferErrorCode.fileTooLarge));
    expect(await source.length(), 1048577);
  });

  test('reads a SAF-only export and classifies native size and access errors', () async {
    const channel = MethodChannel('sabyrmap/landmark_documents');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? error;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'readExport');
      expect(call.arguments, {'uri': 'content://documents/export', 'maxBytes': 1048576});
      if (error != null) throw PlatformException(code: error);
      return Uint8List.fromList([4, 5]);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<ApexOutgoingFile> read() => ApexOutgoingFile.read('export.kmz', contentUri: 'content://documents/export');
    expect((await read()).bytes, [4, 5]);
    error = 'export_too_large';
    await expectLater(read(), failure(ApexTransferErrorCode.fileTooLarge));
    error = 'export_unavailable';
    await expectLater(read(), failure(ApexTransferErrorCode.fileUnavailable));
  });
}
