import 'package:app/auth/apex_sync_folder.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('sabyrmap/apex_sync_folder');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('folder operations use the validated account subject', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'scan') return {'count': 2, 'truncated': false};
      return true;
    });
    const folder = ApexSyncFolder();
    expect(await folder.select('account-a'), isTrue);
    expect(await folder.isAvailable('account-a'), isTrue);
    expect(await folder.scan('account-a'), (count: 2, truncated: false));
    expect(calls.map((call) => call.method), ['select', 'status', 'scan']);
    expect(calls.every((call) => (call.arguments as Map)['subject'] == 'account-a'), isTrue);
  });

  test('rejects malformed scan result instead of reporting success', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => {'count': 1});
    expect(() => const ApexSyncFolder().scan('account-a'), throwsFormatException);
  });

  test('rejects a name that points outside the selected project', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => {
        'files': [
          {'name': '00112233445566778899aabb-../other.kmz'},
        ],
        'truncated': false,
      },
    );
    expect(() => const ApexSyncFolder().listAssets('account-a', 'personal-project'), throwsFormatException);
  });
}
