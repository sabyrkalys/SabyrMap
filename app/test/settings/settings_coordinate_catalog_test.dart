import 'dart:convert';
import 'dart:io';

import 'package:app/map/info_panel.dart';
import 'package:app/map/tools/crs_catalog.dart';
import 'package:app/settings/settings_model.dart';
import 'package:app/settings/settings_screen.dart';
import 'package:app/settings/settings_service.dart';
import 'package:app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => (await CrsCatalog.load()).dispose());

  for (final size in [const Size(320, 570), const Size(640, 360)]) {
    testWidgets('both settings use the catalog, persist independent CRS and render coordinates at $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      SharedPreferences.setMockInitialValues({});
      final root = (await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_crs_settings_')))!;
      addTearDown(() => root.deleteSync(recursive: true));
      final file = File('${root.path}/settings.json');
      final service = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
      await tester.runAsync(service.initialize);
      addTearDown(service.dispose);

      Future<void> mount() => tester.pumpWidget(
        ProviderScope(
          overrides: [settingsServiceProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: SettingsScreen()),
          ),
        ),
      );
      await mount();
      await tester.pumpAndSettle();
      Future<void> select(String setting, String identifier) async {
        final row = find.byKey(Key(setting));
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('map_search_format_name')), findsNothing);
        expect(find.byKey(const Key('map_search_format_distance')), findsNothing);
        expect(
          find.byKey(const Key('crs_none')),
          setting == 'settings_additional_location' ? findsOneWidget : findsNothing,
        );
        await tester.tap(find.byKey(const Key('crs_import')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('crs_import_text')), identifier);
        await tester.tap(find.byKey(const Key('crs_import_confirm')));
        await tester.pumpAndSettle();
        for (var i = 0; i < 30; i++) {
          final id = setting == 'settings_coordinate_system'
              ? service.value.display.coordinateSystem
              : service.value.display.additionalCoordinateSystem;
          if (id == 'EPSG:$identifier') break;
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump();
        }
      }

      await select('settings_coordinate_system', '32630');
      expect(service.value.display.coordinateCrs!.id, 'EPSG:32630');
      await select('settings_additional_location', '27700');
      expect(service.value.display.coordinateSystem, 'EPSG:32630');
      expect(service.value.display.additionalCoordinateCrs!.id, 'EPSG:27700');
      final saved = SettingsConfig.fromJson(
        jsonDecode((await tester.runAsync(file.readAsString))!) as Map<String, dynamic>,
      );
      expect(saved.display.coordinateCrs!.id, 'EPSG:32630');
      expect(saved.display.additionalCoordinateCrs!.id, 'EPSG:27700');
      final display = saved.display;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: InfoPanel(
              center: const LatLng(51.5, -.125),
              zoom: 10,
              recording: false,
              toggles: const {},
              coordinateSystem: display.coordinateSystem,
              coordinateCrs: display.coordinateCrs,
              additionalCoordinateSystem: display.additionalCoordinateSystem,
              additionalCoordinateCrs: display.additionalCoordinateCrs,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Independent PROJ reference values at London, rounded to the nearest metre.
      expect(tester.widget<Text>(find.byKey(const Key('info_line_coordinates'))).data, 'X = 699543  Y = 5709349');
      expect(
        tester.widget<Text>(find.byKey(const Key('info_line_additional_coordinates'))).data,
        'X = 530244  Y = 179562',
      );
      await mount();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_additional_location')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('crs_none')));
      for (var i = 0; i < 30 && service.value.display.additionalCoordinateSystem != 'none'; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      expect(service.value.display.additionalCoordinateCrs, isNull);
      expect(service.value.display.coordinateCrs!.id, 'EPSG:32630');
      expect(tester.takeException(), isNull);
    });
  }
}
