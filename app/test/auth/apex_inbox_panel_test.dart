import 'dart:async';
import 'dart:convert';

import 'package:app/app/landmark_services_provider.dart';
import 'package:app/auth/apex_inbox_panel.dart';
import 'package:app/auth/apex_workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../landmarks/services/fixture.dart';

void main() {
  testWidgets('lists the personal project and imports just the selected file', (tester) async {
    const channel = MethodChannel('sabyrmap/apex_sync_folder');
    const subject = 'test-subject';
    const project = ApexProject(id: 'test-project', title: 'Test project');
    const name = '00112233445566778899aabb-field.kml';
    final bytes = Uint8List.fromList(
      utf8.encode(
        '<kml xmlns="http://www.opengis.net/kml/2.2"><Placemark><name>Test waypoint</name>'
        '<Point><coordinates>-0.12,51.5</coordinates></Point></Placemark></kml>',
      ),
    );
    final calls = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'listAssets') {
        return {
          'files': [
            {'name': name, 'size': bytes.length},
            {'name': '00112233445566778899aabc-other.gpx'},
          ],
          'truncated': false,
        };
      }
      return bytes;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final fixture = (await tester.runAsync(ServicesFixture.create))!;
    addTearDown(fixture.dispose);
    final imported = Completer<void>();
    final updateIndex = fixture.services.repository.onChanged;
    fixture.services.repository.onChanged = (paths) async {
      await updateIndex?.call(paths);
      if (!imported.isCompleted) imported.complete();
    };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [landmarkServicesProvider.overrideWithValue(fixture.services)],
        child: const MaterialApp(
          home: _TestPage(subject: subject, project: project),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('field.kml'), findsOneWidget);
    expect(find.text('other.gpx'), findsOneWidget);
    expect(calls.single.arguments, {'subject': subject, 'projectId': project.id});

    await tester.tap(find.text('field.kml'));
    for (var attempt = 0; attempt < 100 && !imported.isCompleted; attempt++) {
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    }
    expect(imported.isCompleted, isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Импортирован'), findsOneWidget);
    expect(calls.map((call) => call.method), ['listAssets', 'readAsset']);
    expect(calls.last.arguments, {'subject': subject, 'projectId': project.id, 'name': name});
  });
}

class _TestPage extends StatelessWidget {
  const _TestPage({required this.subject, required this.project});
  final String subject;
  final ApexProject project;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ApexInboxPanel(subject: subject, projects: [project], activeSubject: () async => subject, onBack: () {}),
  );
}
