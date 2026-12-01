import 'package:app/share/landmark_documents.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('sabyrmap/landmark_documents');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('quick export passes the path and MIME type and returns the published URI', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'exportLandmarks');
      expect(call.arguments, {
        'path': '/cache/route.gpx',
        'mimeType': 'application/gpx+xml',
        'chooseLocation': false,
      });
      return {'path': '/media/landmarks/exports/route.gpx', 'uri': 'content://app/route'};
    });
    final result = await LandmarkDocuments.exportLandmarks('/cache/route.gpx', chooseLocation: false);
    expect(result?.path, '/media/landmarks/exports/route.gpx');
    expect(result?.uri, 'content://app/route');
  });

  test('cancelling the system save dialog returns null', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.arguments['chooseLocation'], isTrue);
      expect(call.arguments['mimeType'], 'application/vnd.google-earth.kml+xml');
      return null;
    });
    expect(await LandmarkDocuments.exportLandmarks('/cache/route.kml', chooseLocation: true), isNull);
  });
}
