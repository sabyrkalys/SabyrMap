import 'dart:convert';

import 'package:app/auth/apex_sign_in.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('opens Apex and exchanges a matching one-time PKCE verifier', () async {
    const apex = MethodChannel('sabyrmap/apex_sso');
    const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? opened;
    String? stored;
    final steps = <String>[];
    messenger.setMockMethodCallHandler(apex, (call) async {
      steps.add(call.method);
      if (call.method == 'open') opened = call.arguments as String;
      return null;
    });
    messenger.setMockMethodCallHandler(storage, (call) async {
      if (call.method == 'write') {
        steps.add('write');
        stored = (call.arguments as Map)['value'] as String;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(apex, null);
      messenger.setMockMethodCallHandler(storage, null);
    });
    String? challenge;
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (request.url.path.endsWith('/begin')) {
        challenge = body['codeChallenge'] as String;
        expect(body.containsKey('clientKey'), isFalse);
        return http.Response(
          jsonEncode({'authorizationId': 'attempt', 'uri': 'apex-auth://test', 'expiresIn': 60, 'interval': 1}),
          200,
        );
      }
      if (request.url.path.endsWith('/exchange')) {
        final verifier = body['codeVerifier'] as String;
        expect(base64UrlEncode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', ''), challenge);
        return http.Response(jsonEncode({'state': 'complete', 'accessToken': 'test-token'}), 200);
      }
      expect(request.url.path.endsWith('/validate'), isTrue);
      return http.Response(jsonEncode({'active': true, 'subject': 'test-account'}), 200);
    });
    final signIn = ApexSignIn(client: client);
    addTearDown(signIn.close);
    await signIn.signIn();
    expect(opened, 'apex-auth://test');
    expect(stored, 'test-token');
    expect(steps, ['open', 'write', 'finishApproval']);
  });
}
