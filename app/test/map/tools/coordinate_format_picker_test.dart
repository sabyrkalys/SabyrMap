import 'package:app/landmarks/settings/app_settings.dart';
import 'package:app/map/tools/coordinate_format_picker.dart';
import 'package:app/map/tools/crs_catalog.dart';
import 'package:app/map/tools/crs_definition.dart';
import 'package:app/map/tools/map_search_format.dart';
import 'package:app/theme/app_text_scaler.dart';
import 'package:app/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _proj = '+proj=utm +zone=33 +datum=WGS84 +units=m +no_defs';

void main() {
  late AppSettings settings;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = AppSettings(await SharedPreferences.getInstance());
  });

  Future<CrsCatalog> load() async => CrsCatalog.fromJson({
    'groups': [
      {'id': 'GB', 'label': 'UNITED KINGDOM'},
    ],
    'entries': [
      CrsDefinition(id: 'EPSG:32633', name: 'QA grid', definition: _proj, groups: const ['GB', 'utm']).toJson(),
    ],
  }, settings: settings);

  Future<void> open(
    WidgetTester tester,
    void Function(CoordinateFormatSelection?) done, {
    CrsDefinition? selectedCrs,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const AppTextScaler(TextScaler.noScaling)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final result = await showDialog<CoordinateFormatSelection>(
                  context: context,
                  builder: (_) => CoordinateFormatPicker(
                    selected: MapSearchFormat.wgs84,
                    selectedCrs: selectedCrs,
                    settings: settings,
                    loadCatalog: load,
                  ),
                );
                done(result);
              },
              child: const Text('Открыть'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
  }

  for (final size in [const Size(320, 570), const Size(640, 360)]) {
    testWidgets('import retains invalid input and accepts PROJ at $size with keyboard', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      CoordinateFormatSelection? selected;
      await open(tester, (result) => selected = result);
      await tester.tap(find.byKey(const Key('crs_import')));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 155);
      await tester.pumpAndSettle();
      final field = find.byKey(const Key('crs_import_text'));
      await tester.ensureVisible(field);
      await tester.enterText(field, '+proj=unknown');
      final ok = find.byKey(const Key('crs_import_confirm'));
      await tester.ensureVisible(ok);
      await tester.tap(ok);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('crs_import_error')), findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, '+proj=unknown');
      await tester.ensureVisible(field);
      await tester.enterText(field, _proj);
      await tester.ensureVisible(ok);
      await tester.tap(ok);
      await tester.pumpAndSettle();
      expect(selected!.crs!.project(0, 15)!.first, closeTo(500000, .001));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the same CRS in two expanded groups has only one selected radio', (tester) async {
    final catalog = await load();
    final selected = catalog.byId('EPSG:32633')!;
    catalog.dispose();
    await open(tester, (_) {}, selectedCrs: selected);
    final scroll = find.descendant(of: find.byKey(const Key('crs_catalog_list')), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(find.byKey(const Key('crs_group_utm')), 200, scrollable: scroll);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('crs_group_utm')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('crs_entry_EPSG:32633_GB')), 100, scrollable: scroll);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('crs_entry_EPSG:32633_utm')), findsOneWidget);
    expect(find.byKey(const Key('crs_entry_EPSG:32633_GB')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleting selected imported descriptions keeps packaged grid intact', (tester) async {
    final seed = await load();
    final imported = await seed.importDescription(_proj);
    seed.dispose();
    await open(tester, (_) {});
    await tester.tap(find.byKey(const Key('crs_import')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('УДАЛИТЬ…'));
    await tester.pumpAndSettle();
    final checkbox = find.widgetWithText(CheckboxListTile, imported.name);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    await tester.tap(find.text('УДАЛИТЬ'));
    await tester.pumpAndSettle();
    final restored = await load();
    addTearDown(restored.dispose);
    expect(restored.imported, isEmpty);
    expect(restored.byId('EPSG:32633'), isNotNull);
    expect(tester.takeException(), isNull);
  });
}
