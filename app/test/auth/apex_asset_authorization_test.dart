import 'dart:convert';

import 'package:app/auth/apex_map_transport.dart';
import 'package:app/auth/apex_outgoing_file.dart';
import 'package:app/auth/apex_sign_in.dart';
import 'package:app/auth/apex_transfer_error.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'apex_outgoing_file_test.dart' show failure;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('revalidates the account and personal project before sending file data', () async {
    const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    const workspace = MethodChannel('sabyrmap/apex_workspace');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(storage, (_) async => 'synthetic-token');
    var hasProject = true;
    var workspaceCalls = 0;
    messenger.setMockMethodCallHandler(workspace, (call) async {
      workspaceCalls++;
      return jsonEncode({
        'ok': true,
        'departments': [],
        'projects': hasProject
            ? [
                {'id': 'personal', 'title': 'Personal'},
              ]
            : [],
      });
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(storage, null);
      messenger.setMockMethodCallHandler(workspace, null);
    });
    var active = false;
    var subject = 'account';
    final gateway = MockClient((request) async {
      expect(request.url.path, endsWith('/validate'));
      expect(request.followRedirects, isFalse);
      return http.Response(jsonEncode({'active': active, 'subject': subject}), 200);
    });
    final signIn = ApexSignIn(client: gateway, clientId: 'public-test-client');
    addTearDown(signIn.close);
    var sends = 0;
    final client = MockClient((_) async {
      sends++;
      return http.Response('{"success":true,"data":{"queued":true,"id":"id"}}', 200);
    });
    addTearDown(client.close);
    Future<String> send() => signIn.sendAsset(
      transport: ApexMapTransport(apexBase: Uri.parse('https://apex.example'), client: client),
      subject: 'account',
      projectId: 'personal',
      file: ApexOutgoingFile(name: 'test.kml', bytes: Uint8List.fromList([1])),
    );
    await expectLater(send(), failure(ApexTransferErrorCode.sessionExpired));
    active = true;
    subject = 'other';
    await expectLater(send(), failure(ApexTransferErrorCode.accountChanged));
    expect(workspaceCalls, 0);
    subject = 'account';
    hasProject = false;
    await expectLater(send(), failure(ApexTransferErrorCode.projectUnavailable));
    expect(sends, 0);
    hasProject = true;
    expect(await send(), 'id');
    expect(sends, 1);
  });
}
