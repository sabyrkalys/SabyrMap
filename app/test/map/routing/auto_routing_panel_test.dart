import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/map/routing/auto_routing_controller.dart';
import 'package:app/map/routing/auto_routing_panel.dart';
import 'package:app/map/routing/routing_engine.dart';
import 'package:app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../landmarks/services/fixture.dart';

class OfflineEngine implements RoutingEngine {
  @override
  Future<List<RoutingLeg>> route(List<LandmarkLocation> anchors, RoutingProfile profile) async =>
      throw const RoutingException(RoutingFailure.unavailable);
  @override
  void cancel() {}
}

void main() {
  for (final size in [const Size(320, 570), const Size(640, 360)]) {
    testWidgets('routing controls and error remain usable at $size with app text scaling', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final f = (await tester.runAsync(ServicesFixture.create))!;
      final controller = AutoRoutingController(f.services.editMode, OfflineEngine(), remember: (_) async {});
      addTearDown(() {
        controller.dispose();
        f.dispose();
      });
      controller.start(
        origin: const LandmarkLocation(latitude: 52.5, longitude: 13.4),
        metadata: const LandmarkMetadata(entries: {'name': 'QA routing'}),
        folder: f.paths.landmarks,
        profile: RoutingProfile.car,
      );
      await controller.add(const LandmarkLocation(latitude: 52.51, longitude: 13.4));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.2)),
            child: child!,
          ),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: AutoRoutingPanel(
                controller: controller,
                onPosition: () {},
                onFinish: () {},
                onCancel: () {},
                onSearch: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(find.byKey(const Key('routing_finish'))).onPressed, isNull);
      expect(find.byKey(const Key('routing_retry')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('routing_profile')));
      await tester.pumpAndSettle();
      expect(find.text('Автомобиль'), findsOneWidget);
      expect(find.text('Велосипед'), findsOneWidget);
      expect(find.text('Пешеход'), findsOneWidget);
      expect(find.text('Начертить'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('routing attribution exposes the provider, data attribution and fix-map links', (tester) async {
    final opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sabyrmap/external_links'), (
      call,
    ) async {
      opened.add(call.arguments as String);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('sabyrmap/external_links'),
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) =>
                TextButton(onPressed: () => showRoutingSource(context), child: const Text('Источник')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Источник'));
    await tester.pumpAndSettle();
    for (final label in ['FOSSGIS / OSRM', '© OpenStreetMap contributors', 'Исправить карту']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(opened, [
      'https://routing.openstreetmap.de/about.html',
      'https://www.openstreetmap.org/copyright',
      'https://www.openstreetmap.org/',
    ]);
  });
}
