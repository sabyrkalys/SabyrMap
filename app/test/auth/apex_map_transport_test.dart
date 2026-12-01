import 'dart:convert';

import 'package:app/auth/apex_map_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('sends the unchanged ciphertext and returns only the queue acknowledgement', () async {
    final requests = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      expect(request.url.toString(), 'https://apex.example:15002/sso/map/sync');
      requests.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response(jsonEncode({'success': true, 'data': {'queued': true, 'id': 'queue-id'}}), 200);
    });
    addTearDown(client.close);
    final transport = ApexMapTransport(apexBase: Uri.parse('https://apex.example:15002'), client: client);
    for (var i = 0; i < 2; i++) {
      expect(await transport.send(token: 'test-token', encryptedText: 'encrypted-test', projectId: 'test_1'), 'queue-id');
    }
    expect(requests.first, requests.last);
    expect(requests.first['messageType'], 'map');
    expect(requests.first['encryptedText'], 'encrypted-test');
    expect(requests.first.containsKey('departmentId'), isFalse);
  });

  test('refuses invalid destination and unconfirmed queue results', () async {
    var sent = false;
    final client = MockClient((_) async {
      sent = true;
      return http.Response(jsonEncode({'success': true, 'data': {'queued': false, 'id': 'id'}}), 200);
    });
    addTearDown(client.close);
    expect(() => ApexMapTransport(apexBase: Uri.parse('http://example.test'), client: client), throwsFormatException);
    final transport = ApexMapTransport(apexBase: Uri.parse('https://example.test'), client: client);
    await expectLater(transport.send(token: 'test', encryptedText: 'encrypted', departmentId: '../bad'), throwsFormatException);
    expect(sent, isFalse);
    await expectLater(transport.send(token: 'test', encryptedText: 'encrypted', projectId: 'test'), throwsFormatException);
    expect(sent, isTrue);
  });
}
