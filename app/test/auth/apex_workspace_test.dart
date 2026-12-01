import 'dart:convert';

import 'package:app/auth/apex_workspace.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('sabyrmap/apex_workspace');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('asks the local Apex service and parses departments and projects', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      final arguments = call.arguments as Map;
      final request = jsonDecode(arguments['request'] as String) as Map;
      expect(request, {'clientId': 'test-client', 'accessToken': 'test-token'});
      return jsonEncode({
        'ok': true,
        'departments': [{'id': 'd1', 'title': 'Отдел', 'projects': [{'id': 'p1', 'title': 'Проект'}]}],
        'projects': [{'id': 'p2', 'title': 'Личный проект'}],
      });
    });
    final workspace = await const ApexWorkspaceClient().load(clientId: 'test-client', token: 'test-token');
    expect(workspace.departments.single.projects.single.id, 'p1');
    expect(workspace.projects.single.title, 'Личный проект');
  });

  test('rejects errors and malformed entries', () {
    expect(() => ApexWorkspace.parse('{"ok":false,"error":"account_mismatch"}'), throwsFormatException);
    expect(() => ApexWorkspace.parse('{"ok":true,"departments":[{}],"projects":[]}'), throwsFormatException);
  });
}
