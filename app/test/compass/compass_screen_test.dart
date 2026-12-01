import 'dart:async';
import 'dart:io';

import 'package:app/compass/compass_screen.dart';
import 'package:app/compass/compass_source.dart';
import 'package:app/settings/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  test('cardinalLabel maps headings to the nearest compass point', () {
    expect(cardinalLabel(0), 'С');
    expect(cardinalLabel(22), 'С');
    expect(cardinalLabel(24), 'СВ');
    expect(cardinalLabel(90), 'В');
    expect(cardinalLabel(180), 'Ю');
    expect(cardinalLabel(270), 'З');
    expect(cardinalLabel(359), 'С');
  });

  testWidgets('shows an unavailable message when there is no compass sensor', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [compassSourceProvider.overrideWithValue(FakeUnavailableCompassSource())],
        child: const MaterialApp(home: CompassScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Компас недоступен на этом устройстве'), findsOneWidget);
  });

  testWidgets('compass uses the selected azimuth units', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_compass_units_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    await tester.runAsync(
      () => File('${root.path}/settings.json').writeAsString('{"schema_version":1,"units":{"bearing":"gradians"}}'),
    );
    final settings = SettingsService(
      file: () async => File('${root.path}/settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(() => settings.initialize());
    addTearDown(settings.dispose);
    final controller = StreamController<double?>();
    addTearDown(controller.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsServiceProvider.overrideWithValue(settings),
          compassSourceProvider.overrideWithValue(FakeCompassSource(controller.stream)),
        ],
        child: const MaterialApp(home: CompassScreen()),
      ),
    );
    controller.add(90);
    await tester.pump();
    expect(find.text('100.0 gon В'), findsOneWidget);
  });

  testWidgets('shows the heading and cardinal label once the sensor emits', (tester) async {
    final controller = StreamController<double?>();
    addTearDown(controller.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [compassSourceProvider.overrideWithValue(FakeCompassSource(controller.stream))],
        child: const MaterialApp(home: CompassScreen()),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('compass_loading')), findsOneWidget);

    controller.add(90);
    await tester.pump();

    expect(find.text('90° В'), findsOneWidget);
  });
}
