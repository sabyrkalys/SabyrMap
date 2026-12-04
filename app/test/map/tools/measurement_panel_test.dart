import 'package:app/app/landmark_services_provider.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/map/tools/measurement_actions.dart';
import 'package:app/map/tools/measurement_panel.dart';
import 'package:app/navigation/measure/measure_segment.dart';
import 'package:app/navigation/measure/measure_state.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/settings/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../landmarks/services/fixture.dart';

Future<void> tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in [const Size(320, 570), const Size(640, 360)]) {
    testWidgets('slope heights and saving remain usable with keyboard at $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.viewInsets = const FakeViewPadding(bottom: 140);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      final f = (await tester.runAsync(ServicesFixture.create))!;
      final settings = SettingsService(
        file: () async => File('${f.root.path}/measurement-settings.json'),
        preferences: SharedPreferences.getInstance,
      );
      await tester.runAsync(settings.initialize);
      addTearDown(settings.dispose);
      final container = ProviderContainer(
        overrides: [
          settingsServiceProvider.overrideWithValue(settings),
          landmarkServicesProvider.overrideWithValue(f.services),
          markerGroupFoldersProvider.overrideWithValue(
            MarkerGroupFolders(unsorted: f.paths.landmarks, myMarkers: f.paths.landmarks),
          ),
        ],
      );
      addTearDown(() {
        container.dispose();
        f.dispose();
      });
      final controller = f.services.measureController;
      await controller.start(
        MeasureMode.slope,
        withElevation(const LandmarkLocation(latitude: 10.5, longitude: 10.5), 0),
        name: 'Уклон 1',
      );
      await controller.addPosition(withElevation(const LandmarkLocation(latitude: 10.51, longitude: 10.5), 100));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.2)),
              child: child!,
            ),
            home: Scaffold(
              resizeToAvoidBottomInset: false,
              body: Builder(
                builder: (context) => ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) => controller.state.panelVisible
                      ? Align(
                          alignment: Alignment.bottomCenter,
                          child: MeasurementPanel(
                            state: controller.state,
                            onPosition: () {},
                            onDelete: controller.removeLast,
                            onSave: () => saveMeasurement(context, container),
                            onClose: controller.close,
                            onClear: () => clearMeasurement(context, controller),
                            onSearch: () => showMeasurementPositions(context, container),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(controller.state.busy, isFalse);
      expect(controller.state.saving, isFalse);
      await tap(tester, 'measurement_search');
      await tester.scrollUntilVisible(find.byKey(const Key('measurement_point_1')), 60,
        scrollable: find.descendant(of: find.byType(AlertDialog), matching: find.byType(Scrollable)).last);
      expect(controller.state.busy, isFalse);
      expect(controller.state.saving, isFalse);
      expect(tester.widget<IconButton>(find.byKey(const Key('measurement_height_1'))).onPressed, isNotNull);
      await tester.tap(find.byKey(const Key('measurement_height_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('measurement_height_input')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('measurement_height_input')), 'NaN');
      await tap(tester, 'measurement_height_confirm');
      expect(find.text('Введите высоту от −12 000 до 100 000 м.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('measurement_height_input')), '-50,5');
      await tap(tester, 'measurement_height_confirm');
      expect(elevationMeters(controller.state.points[1]), -50.5);
      await tester.tap(find.text('Закрыть'));
      await tester.pumpAndSettle();
      await tap(tester, 'measurement_save');
      await tester.enterText(find.byKey(const Key('measurement_name')), 'QA_SLOPE_WIDGET');
      await tester.ensureVisible(find.byKey(const Key('measurement_save_confirm')));
      await tester.tap(find.byKey(const Key('measurement_save_confirm')));
      await tester.pump();
      for (var i = 0; i < 100 && f.services.index.byType(LandmarkType.track).isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      }
      await tester.pumpAndSettle();
      final item = f.services.index.byType(LandmarkType.track).single;
      expect(item.name, 'QA_SLOPE_WIDGET');
      expect(f.services.onScreen.isVisible(item.path), isTrue);
      expect(controller.state.hasMeasurement, isFalse);
      expect(tester.takeException(), isNull);
    });
  }
}
