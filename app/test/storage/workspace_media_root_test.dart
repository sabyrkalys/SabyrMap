import 'dart:io';

import 'package:app/storage/workspace_media_root.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test/workspace_media_root');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('uses the platform-provided root', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'externalMediaRoot');
      return '/storage/emulated/0/Android/media/com.example/';
    });
    expect(await const WorkspaceMediaRoot(channel: channel).resolve(), '/storage/emulated/0/Android/media/com.example');
  });

  test('fails when the platform does not return an absolute path', () async {
    for (final path in [null, '', 'relative/path']) {
      messenger.setMockMethodCallHandler(channel, (_) async => path);
      await expectLater(const WorkspaceMediaRoot(channel: channel).resolve(), throwsA(isA<FileSystemException>()));
    }
  });

  test('does not silently fall back when Android reports an error', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => throw PlatformException(code: 'media_unavailable'));
    await expectLater(const WorkspaceMediaRoot(channel: channel).resolve(), throwsA(isA<PlatformException>()));
  });
}
