import 'dart:convert';
import 'dart:typed_data';

import 'package:app/auth/apex_map_transport.dart';
import 'package:app/auth/apex_outgoing_file.dart';
import 'package:app/auth/apex_transfer_error.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'apex_outgoing_file_test.dart' show failure;

void main() {
  final file = ApexOutgoingFile(name: 'photo.kmz', bytes: Uint8List.fromList([80, 75, 0, 255]));
  test('sends unchanged file bytes to a personal project without redirects', () async {
    final bodies = <String>[];
    final client = MockClient((request) async {
      expect(request.url.toString(), 'https://apex.example:15002/sso/map/sync');
      expect(request.followRedirects, isFalse);
      bodies.add(request.body);
      expect(jsonDecode(request.body), {
        'userToken': 'synthetic-token',
        'messageType': 'mapAssets',
        'projectId': 'project_1',
        'fileName': 'photo.kmz',
        'fileData': base64Encode(file.bytes),
      });
      return http.Response('{"success":true,"data":{"queued":true,"id":"queue-1"}}', 200);
    });
    addTearDown(client.close);
    final transport = ApexMapTransport(apexBase: Uri.parse('https://apex.example:15002'), client: client);
    for (var i = 0; i < 2; i++) {
      expect(await transport.sendAsset(token: 'synthetic-token', projectId: 'project_1', file: file), 'queue-1');
    }
    expect(bodies.first, bodies.last);
  });

  test('requires a valid destination and a strict queue acknowledgement', () async {
    var status = 200;
    var body = '';
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response(body, status);
    });
    addTearDown(client.close);
    final transport = ApexMapTransport(apexBase: Uri.parse('https://apex.example'), client: client);
    Future<String> send({String token = 'token', String project = 'personal'}) =>
        transport.sendAsset(token: token, projectId: project, file: file);
    await expectLater(send(project: '../department'), failure(ApexTransferErrorCode.projectUnavailable));
    await expectLater(send(token: ''), failure(ApexTransferErrorCode.sessionExpired));
    expect(calls, 0);
    for (final invalid in [
      'no json',
      '{"success":true}',
      '{"success":true,"data":{"queued":false,"id":"id"}}',
      '{"success":true,"data":{"queued":true,"id":""}}',
    ]) {
      body = invalid;
      await expectLater(send(), failure(ApexTransferErrorCode.invalidAcknowledgement));
    }
    for (final code in [401, 403, 413, 302, 500]) {
      status = code;
      await expectLater(
        send(),
        failure(
          code == 413
              ? ApexTransferErrorCode.fileTooLarge
              : code == 401 || code == 403
              ? ApexTransferErrorCode.sessionExpired
              : ApexTransferErrorCode.transportFailed,
        ),
      );
    }
  });
}
