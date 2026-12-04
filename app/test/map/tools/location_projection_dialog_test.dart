import 'dart:async';

import 'package:app/map/tools/location_projection.dart';
import 'package:app/map/tools/location_projection_dialog.dart';
import 'package:app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

Future<void> open(WidgetTester tester, Future<void> Function(LocationProjection, String) submit) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => LocationProjectionDialog(origin: const LatLng(51.5, 0), onSubmit: submit),
            ),
            child: const Text('Открыть'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Открыть'));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in [const Size(320, 570), const Size(640, 360)]) {
    testWidgets('invalid input remains editable with keyboard at $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.viewInsets = const FakeViewPadding(bottom: 155);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      var calls = 0;
      await open(tester, (_, _) async {
        calls++;
      });
      final input = find.byKey(const Key('projection_distance'));
      await tester.ensureVisible(input);
      await tester.enterText(input, '-5');
      await tap(tester, 'projection_go');
      expect(find.byKey(const Key('projection_error')), findsOneWidget);
      expect(calls, 0);
      await tester.ensureVisible(input);
      await tester.enterText(input, '250');
      await tap(tester, 'projection_go');
      expect(calls, 1);
      expect(find.byType(LocationProjectionDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('unit conversion and single-field switching preserve the entered values', (tester) async {
    LocationProjection? saved;
    await open(tester, (request, _) async {
      saved = request;
    });
    await tap(tester, 'projection_mode_distanceBearing');
    await tester.enterText(find.byKey(const Key('projection_distance')), '1500');
    await tester.enterText(find.byKey(const Key('projection_bearing')), '90');
    await tap(tester, 'projection_unit');
    await tester.tap(find.text('км').last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('projection_distance'))).controller!.text, '1.5');
    await tap(tester, 'projection_single');
    final combined = find.byKey(const Key('projection_combined'));
    expect(tester.widget<TextField>(combined).keyboardType, const TextInputType.numberWithOptions(decimal: true));
    final client = tester.testTextInput.log.lastWhere((call) => call.method == 'TextInput.setClient');
    final config = (client.arguments as List<dynamic>)[1] as Map<String, dynamic>;
    expect(config['inputType'], containsPair('name', 'TextInputType.number'));
    await tester.enterText(combined, '');
    await tap(tester, 'projection_single');
    expect(tester.widget<TextField>(find.byKey(const Key('projection_distance'))).controller!.text, '1.5');
    expect(tester.widget<TextField>(find.byKey(const Key('projection_bearing'))).controller!.text, '90');
    await tap(tester, 'projection_single');
    await tester.enterText(combined, '2,5 км / 120°');
    await tap(tester, 'projection_mode_distanceReverseBearing');
    expect(tester.widget<TextField>(find.byKey(const Key('projection_combined'))).controller!.text, '2.5 км / 120°');
    await tap(tester, 'projection_single');
    expect(tester.widget<TextField>(find.byKey(const Key('projection_bearing'))).controller!.text, '120');
    await tap(tester, 'projection_go');
    expect(saved!.distanceMeters, 2500);
    expect(saved!.direction, 300);
  });

  testWidgets('failed save keeps input for retry and pending save prevents duplicates and dismissal', (tester) async {
    var calls = 0;
    final pending = Completer<void>();
    await open(tester, (_, _) async {
      calls++;
      if (calls == 1) throw StateError('Storage unavailable');
      await pending.future;
    });
    await tap(tester, 'projection_go');
    expect(find.text('Не удалось сохранить результат. Проверьте доступ к хранилищу и повторите.'), findsOneWidget);
    await tap(tester, 'projection_go');
    expect(calls, 2);
    expect(tester.widget<TextButton>(find.byKey(const Key('projection_go'))).onPressed, isNull);
    await Navigator.of(tester.element(find.byType(LocationProjectionDialog))).maybePop();
    await tester.pumpAndSettle();
    expect(find.byType(LocationProjectionDialog), findsOneWidget);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.byType(LocationProjectionDialog), findsNothing);
  });
}
