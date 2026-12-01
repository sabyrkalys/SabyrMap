import 'dart:async';

import 'package:app/auth/apex_sign_in.dart';
import 'package:app/auth/sign_in_sheet.dart';
import 'package:app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

class _TestApexSignIn extends ApexSignIn {
  _TestApexSignIn() : super(client: MockClient((_) async => throw StateError('Unexpected HTTP call')));

  final confirmation = Completer<bool>();

  @override
  Future<String?> activeSubject() async => null;

  @override
  Future<bool> signIn() => confirmation.future;
}

void main() {
  for (final approved in [true, false]) {
    testWidgets('only successful confirmation returns to the existing map (approved=$approved)', (tester) async {
      final client = _TestApexSignIn();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSignInSheet(context, createSignIn: () => client),
                child: const Text('Карта SabyrMap'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Карта SabyrMap'));
      await tester.pumpAndSettle();
      final sheet = find.byKey(const Key('sign_in_sheet'));
      await tester.tap(find.byKey(const Key('sign_in_apex')));
      await tester.pump();
      expect(sheet, findsOneWidget);
      client.confirmation.complete(approved);
      await tester.pumpAndSettle();
      expect(sheet, approved ? findsNothing : findsOneWidget);
      if (approved) expect(find.text('Карта SabyrMap').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [const Size(360, 640), const Size(640, 360)]) {
    testWidgets('account dialog fits and closes at $size', (tester) async {
      const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => null);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(onPressed: () => showSignInSheet(context), child: const Text('Открыть')),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Открыть'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sign_in_sheet')), findsOneWidget);
      expect(tester.getSize(find.byKey(const Key('sign_in_sheet'))).width, closeTo(size.shortestSide * .86, 1));
      expect(tester.widget<FilledButton>(find.byKey(const Key('sign_in_apex'))).onPressed, isNotNull);
      await tester.tap(find.text('ЗАКРЫТЬ'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sign_in_sheet')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
