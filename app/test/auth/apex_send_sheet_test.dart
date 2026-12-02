import 'dart:async';
import 'dart:typed_data';

import 'package:app/auth/apex_asset_sender.dart';
import 'package:app/auth/apex_outgoing_file.dart';
import 'package:app/auth/apex_send_sheet.dart';
import 'package:app/auth/apex_transfer_error.dart';
import 'package:app/auth/apex_workspace.dart';
import 'package:app/explorer/landmark_file_dialog.dart';
import 'package:app/l10n/app_localizations.dart';
import 'package:app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const project = ApexProject(id: 'personal', title: 'Личный тестовый проект');

class Sender extends ApexAssetSender {
  String? subject = 'account';
  String afterLoginSubject = 'account';
  bool loginResult = true;
  bool closed = false;
  int logins = 0;
  List<ApexProject> projects = [project];
  final sent = <({ApexOutgoingFile file, String subject, String projectId})>[];
  Future<void> Function()? onSend;
  @override
  Future<String?> activeSubject() async => subject;
  @override
  Future<List<ApexProject>> personalProjects() async => projects;
  @override
  Future<bool> signIn() async {
    logins++;
    if (loginResult) subject = afterLoginSubject;
    return loginResult;
  }

  @override
  Future<void> send(ApexOutgoingFile file, {required String subject, required String projectId}) async {
    sent.add((file: file, subject: subject, projectId: projectId));
    await onSend?.call();
  }

  @override
  void close() => closed = true;
}

void main() {
  late Sender sender;
  late ApexOutgoingFile file;
  late int reads;
  setUp(() {
    sender = Sender();
    file = ApexOutgoingFile(name: 'camera.kmz', bytes: Uint8List.fromList([80, 75, 1]));
    reads = 0;
  });

  Future<void> open(WidgetTester tester, {Size size = const Size(360, 800), ApexTransferErrorCode? readError}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showLandmarkFileDialog<void>(
                context,
                (_) => ApexSendSheet(
                  path: 'camera.kmz',
                  createSender: () => sender,
                  readFile: (path, {contentUri}) async {
                    reads++;
                    if (readError != null) throw ApexTransferException(readError);
                    return file;
                  },
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String key) async {
    final target = find.byKey(Key(key));
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('login retains the file and only an acknowledged send shows queued', (tester) async {
    sender.subject = null;
    await open(tester);
    expect(find.text('camera.kmz'), findsOneWidget);
    await press(tester, 'apex_send_sign_in');
    expect(sender.sent, isEmpty);
    await press(tester, 'apex_send_submit');
    expect(sender.sent.single.file, same(file));
    expect(sender.sent.single.projectId, project.id);
    expect(reads, 1);
    expect(find.text('Принят в очередь Apex'), findsOneWidget);
    expect(find.byKey(const Key('apex_send_submit')), findsNothing);
    await press(tester, 'apex_send_close');
    expect(sender.closed, isTrue);
  });

  testWidgets('expired session preserves an explicitly selected project after login', (tester) async {
    sender.projects = [project, const ApexProject(id: 'other', title: 'Другой проект')];
    await open(tester);
    expect(tester.widget<TextButton>(find.byKey(const Key('apex_send_submit'))).onPressed, isNull);
    await press(tester, 'apex_send_project');
    await tester.tap(find.text('Другой проект').last);
    await tester.pumpAndSettle();
    sender.onSend = () async => throw const ApexTransferException(ApexTransferErrorCode.sessionExpired);
    await press(tester, 'apex_send_submit');
    expect(find.textContaining('Вход истёк'), findsOneWidget);
    await press(tester, 'apex_send_sign_in');
    expect(sender.sent.length, 1);
    sender.onSend = null;
    await press(tester, 'apex_send_submit');
    expect(sender.sent.map((s) => s.projectId), ['other', 'other']);
    expect(reads, 1);
  });

  testWidgets('account switch clears the project and requires a fresh choice', (tester) async {
    await open(tester);
    sender.onSend = () async => throw const ApexTransferException(ApexTransferErrorCode.accountChanged);
    await press(tester, 'apex_send_submit');
    sender.afterLoginSubject = 'different-account';
    await press(tester, 'apex_send_sign_in');
    expect(tester.widget<TextButton>(find.byKey(const Key('apex_send_submit'))).onPressed, isNull);
    expect(sender.sent.length, 1);
    await press(tester, 'apex_send_project');
    await tester.tap(find.text(project.title).last);
    await tester.pumpAndSettle();
    sender.onSend = null;
    await press(tester, 'apex_send_submit');
    expect(sender.sent.last.subject, 'different-account');
    expect(reads, 1);
  });

  testWidgets('retry reuses bytes and blocks double send while waiting in landscape', (tester) async {
    await open(tester, size: const Size(820, 400));
    sender.onSend = () async => throw const ApexTransferException(ApexTransferErrorCode.transportFailed);
    await press(tester, 'apex_send_submit');
    expect(find.text('Повторить'), findsOneWidget);
    final pending = Completer<void>();
    sender.onSend = () => pending.future;
    await tester.tap(find.byKey(const Key('apex_send_submit')));
    await tester.pump();
    expect(sender.sent.length, 2);
    expect(tester.widget<TextButton>(find.byKey(const Key('apex_send_submit'))).onPressed, isNull);
    expect(tester.widget<TextButton>(find.byKey(const Key('apex_send_close'))).onPressed, isNull);
    expect(find.text('Принят в очередь Apex'), findsNothing);
    pending.complete();
    await tester.pumpAndSettle();
    expect(sender.sent.first.file, same(sender.sent.last.file));
    expect(find.text('Принят в очередь Apex'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('oversized exports cannot start login or send', (tester) async {
    await open(tester, readError: ApexTransferErrorCode.fileTooLarge);
    expect(find.textContaining('Файл больше 1 МиБ'), findsOneWidget);
    expect(find.byKey(const Key('apex_send_submit')), findsNothing);
    expect(sender.logins, 0);
    expect(sender.sent, isEmpty);
  });

  testWidgets('cancelled login keeps file available for another login', (tester) async {
    sender.subject = null;
    sender.loginResult = false;
    await open(tester);
    await press(tester, 'apex_send_sign_in');
    expect(find.textContaining('Вход не выполнен'), findsOneWidget);
    sender.loginResult = true;
    await press(tester, 'apex_send_sign_in');
    await press(tester, 'apex_send_submit');
    expect(reads, 1);
    expect(sender.sent.length, 1);
  });
}
