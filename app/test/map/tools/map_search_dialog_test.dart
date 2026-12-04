import 'package:app/map/tools/crs_definition.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/map/tools/map_search_dialog.dart';
import 'package:app/map/tools/map_search_results.dart';
import 'package:app/map/landmark_layer.dart';
import 'package:app/settings/settings_model.dart';
import 'package:app/map/tools/map_name_search.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/theme/app_text_scaler.dart';
import 'package:app/map/tools/map_search_format.dart';
import 'package:app/map/tools/crs_catalog.dart';
import 'package:app/map/tools/coordinate_format_picker.dart';
import 'package:app/map/tools/location_projection.dart';
import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;
import 'package:app/waypoints/waypoint_dialog/coords_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../landmarks/services/fixture.dart';

Future<void> openSearch(
  WidgetTester tester,
  ServicesFixture fixture, {
  void Function(Object?)? onResult,
  bool byName = false,
  FindMapNames? findMapNames,
  LocationFormat? additionalFormat,
  CrsDefinition? coordinateCrs,
  CrsDefinition? additionalCrs,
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
              final value = await presentMapSearch(
                context,
                MapSearchDialog(
                  index: fixture.services.index,
                  settings: fixture.services.settings,
                  onScreen: fixture.services.onScreen,
                  system: CoordsSystem.wgs84,
                  origin: const LatLng(51.5, -.125),
                  byName: byName,
                  findMapNames: findMapNames,
                  additionalFormat: additionalFormat,
                  coordinateCrs: coordinateCrs,
                  additionalCrs: additionalCrs,
                ),
              );
              onResult?.call(value);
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final data = await CrsCatalog.load();
    data.dispose();
  });
  late ServicesFixture fixture;

  setUp(() async {
    fixture = await ServicesFixture.create();
  });

  tearDown(() async => fixture.dispose());

  testWidgets('one name query combines landmarks and vector names in a separate sheet', (tester) async {
    const point = LatLng(49.12, 36.34);
    Object? result;
    await tester.runAsync(
      () => fixture.services.repository.save(
        LandmarkFile.of(
          WaypointObject(
            location: const LandmarkLocation(latitude: 51.5, longitude: 0),
            userMetadata: LandmarkMetadata(entries: {LandmarkMetadata.nameKey: 'Метка Лесная'}),
          ),
        ),
      ),
    );
    await openSearch(
      tester,
      fixture,
      onResult: (value) => result = value,
      findMapNames: (query) async {
        expect(query, 'Лесная');
        return const MapNameSearchResult(
          searched: true,
          matches: [MapNameMatch(label: 'Лесная улица', point: point, street: true, source: 'Векторный слой')],
        );
      },
    );
    await tester.tap(find.byKey(const Key('map_search_mode_name')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('map_search_name')), 'Лесная');
    expect(find.text('Лесная улица'), findsNothing);
    await tester.tap(find.byKey(const Key('map_search_go')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_search_dialog')), findsNothing);
    expect(find.byKey(const Key('map_search_results')), findsOneWidget);
    expect(find.text('Основные результаты'), findsOneWidget);
    expect(find.text('Другие результаты'), findsOneWidget);
    expect(find.text('Лесная улица'), findsOneWidget);
    expect(find.text('Метка Лесная'), findsOneWidget);
    await tester.tap(find.byKey(const Key('map_search_show_all')));
    await tester.pumpAndSettle();
    final selected = result! as ShowMapSearchHits;
    expect(selected.hits.map((hit) => hit.name), ['Лесная улица', 'Метка Лесная']);
    final pins = LandmarkLayer.searchResultCircles(selected.hits.map((hit) => hit.highlight).toList());
    expect(pins.map((pin) => pin.geometry), [point, const LatLng(51.5, 0)]);
    expect(pins.every((pin) => pin.circleOpacity == 1), isTrue);

    expect(
      LandmarkLayer.searchResultFeatures(selected.hits.map((hit) => hit.highlight).toList())['features'],
      hasLength(2),
    );
  });

  testWidgets('four search criteria include name lookup and keep the additional format picker', (tester) async {
    await openSearch(tester, fixture, additionalFormat: LocationFormat.geohash);
    final name = find.byKey(const Key('map_search_mode_name'));
    final wgs84 = find.byKey(const Key('map_search_mode_wgs84'));
    final sk42 = find.byKey(const Key('map_search_mode_sk42'));
    final picker = find.byKey(const Key('map_search_format_picker'));
    expect(find.byType(Radio<MapSearchFormat>), findsNWidgets(3));
    expect(find.descendant(of: name, matching: find.text('Поиск по имени')), findsOneWidget);
    expect(tester.getTopLeft(name).dy, lessThan(tester.getTopLeft(wgs84).dy));
    expect(tester.getTopLeft(wgs84).dy, lessThan(tester.getTopLeft(sk42).dy));
    expect(tester.getTopLeft(sk42).dy, lessThan(tester.getTopLeft(picker).dy));
    expect(find.text('GEOHASH'), findsOneWidget);
    expect(find.text('АЗИМУТ'), findsNothing);
    expect(find.byKey(const Key('map_search_code')), findsOneWidget);

    await tester.tap(name);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_search_name')), findsOneWidget);
    expect(find.text('GEOHASH'), findsOneWidget);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_search_format_name')), findsOneWidget);
    expect(find.byKey(const Key('map_search_format_bearing')), findsOneWidget);
  });

  for (final size in [const Size(320, 570), const Size(640, 360)]) {
    testWidgets('map search remains usable at $size with the keyboard', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.viewInsets = const FakeViewPadding(bottom: 155);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: MapSearchDialog(index: fixture.services.index, system: CoordsSystem.sk42),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<RadioGroup<MapSearchFormat>>(find.byType(RadioGroup<MapSearchFormat>)).groupValue,
        MapSearchFormat.sk42,
      );
      expect(find.byType(ChoiceChip), findsNothing);
      final input = find.byKey(const Key('map_search_first'));
      await tester.ensureVisible(input);
      await tester.enterText(input, 'invalid');
      await tester.pumpAndSettle();
      final go = find.byKey(const Key('map_search_go'));
      await tester.ensureVisible(go);
      await tester.tap(go);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Проверьте координаты и выбранную систему.'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('search by name finds a local waypoint and returns the selected result', (tester) async {
    const point = WaypointObject(
      location: LandmarkLocation(longitude: -0.125, latitude: 51.5),
      userMetadata: LandmarkMetadata(entries: {LandmarkMetadata.nameKey: 'Search fixture'}),
    );
    await tester.runAsync(() => fixture.services.repository.save(LandmarkFile.of(point)));
    Object? result;
    await openSearch(tester, fixture, byName: true, onResult: (value) => result = value);
    expect(find.byType(Radio<MapSearchFormat>), findsNWidgets(2));
    expect(find.byKey(const Key('map_search_mode_name')), findsOneWidget);
    expect(find.byKey(const Key('map_search_mode_onScreen')), findsOneWidget);
    expect(find.byKey(const Key('map_search_format_picker')), findsNothing);
    expect(find.byKey(const Key('map_search_mode_wgs84')), findsNothing);
    await tester.enterText(find.byKey(const Key('map_search_name')), 'Search fixture');
    await tester.tap(find.byKey(const Key('map_search_go')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Search fixture'));
    await tester.pumpAndSettle();
    expect((result! as MapSearchNameHit).point, const LatLng(51.5, -.125));
  });
  for (final size in [const Size(320, 570), const Size(640, 360)]) {
    testWidgets('search results fade in place, size to content, and keep actions visible at $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => Row(
                children: [
                  for (final count in [1, 25])
                    Expanded(
                      child: TextButton(
                        onPressed: () => showMapNameResults(
                          context,
                          MapSearchNameBatch(
                            query: 'Метка',
                            origin: const LatLng(51.5, 0),
                            hits: [
                              for (var i = 0; i < count; i++)
                                MapSearchNameHit(name: 'Метка $i', point: const LatLng(51.5, 0), source: 'Метки'),
                            ],
                          ),
                          const UnitSettings(),
                        ),
                        child: Text('$count'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      final results = find.byKey(const Key('map_search_results'));
      final panel = find.descendant(of: results, matching: find.byType(Material)).first;
      final showAll = find.byKey(const Key('map_search_show_all'));

      await tester.tap(find.text('1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final fading = find.ancestor(of: results, matching: find.byType(FadeTransition));
      expect(
        tester.widgetList<FadeTransition>(fading).any((fade) => fade.opacity.value > 0 && fade.opacity.value < 1),
        isTrue,
      );
      final duringEntrance = tester.getRect(panel);
      await tester.pumpAndSettle();
      final shortPanel = tester.getRect(panel);
      expect(shortPanel, duringEntrance);
      expect(shortPanel.center, Offset(size.width / 2, size.height / 2));
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('25'));
      await tester.pumpAndSettle();
      final longPanel = tester.getRect(panel);
      expect(longPanel.height, greaterThan(shortPanel.height));
      expect(longPanel.height, lessThanOrEqualTo(size.height * .9 + .1));
      expect(longPanel.width, closeTo(size.shortestSide * .85625, 1));
      expect(longPanel.contains(tester.getCenter(showAll)), isTrue);
      final viewport = find.descendant(of: results, matching: find.byType(ListView));
      await tester.scrollUntilVisible(
        find.text('Метка 24'),
        300,
        scrollable: find.descendant(of: viewport, matching: find.byType(Scrollable)),
      );
      expect(longPanel.contains(tester.getCenter(showAll)), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('separate fields and hemisphere buttons locate a southern western point', (tester) async {
    Object? result;
    await openSearch(tester, fixture, onResult: (value) => result = value);
    expect(find.text('Критерий поиска'), findsOneWidget);
    expect(find.text('Широта/Долгота (Град.)'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    await tester.enterText(find.byKey(const Key('map_search_first')), '33,9');
    await tester.enterText(find.byKey(const Key('map_search_second')), '70.25');
    await tester.tap(find.byKey(const Key('map_search_latitude_hemisphere')));
    await tester.tap(find.byKey(const Key('map_search_go')));
    await tester.pumpAndSettle();
    expect(result, const LatLng(-33.9, -70.25));
  });

  testWidgets('pasted single field converts back to separate fields and SK42 without losing the point', (tester) async {
    Object? result;
    await openSearch(tester, fixture, onResult: (value) => result = value);
    await tester.tap(find.byKey(const Key('map_search_single')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('map_search_coordinates')), '55.7558, 37.6173');
    await tester.tap(find.byKey(const Key('map_search_single')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('map_search_first'))).decoration!.hintText, '55.755800');
    await tester.tap(find.byKey(const Key('map_search_mode_sk42')));
    await tester.pumpAndSettle();
    expect(find.text('X = '), findsOneWidget);
    await tester.tap(find.byKey(const Key('map_search_go')));
    await tester.pumpAndSettle();
    final point = result! as LatLng;
    expect(point.latitude, closeTo(55.7558, .00005));
    expect(point.longitude, closeTo(37.6173, .00005));
  });

  testWidgets('format picker provides the working distance and reverse bearing fields', (tester) async {
    Object? result;
    await openSearch(tester, fixture, onResult: (value) => result = value);
    await tester.tap(find.byKey(const Key('map_search_format_picker')));
    await tester.pumpAndSettle();
    final option = find.byKey(const Key('map_search_format_distanceReverseBearing'));
    await tester.ensureVisible(option);
    await tester.tap(option);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('map_search_distance')), '1250');
    await tester.enterText(find.byKey(const Key('map_search_bearing')), '90');
    await tester.tap(find.byKey(const Key('map_search_single')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('map_search_coordinates')), '2 km / 270°');
    await tester.tap(find.byKey(const Key('map_search_go')));
    await tester.pumpAndSettle();
    final projection = (result! as MapSearchProjection).value;
    expect(projection.mode, ProjectionMode.distanceReverseBearing);
    expect(projection.distanceMeters, 2000);
    expect(projection.direction, 90);
  });

  testWidgets('on-screen name search excludes hidden landmarks and clear removes results', (tester) async {
    final paths = <String>[];
    for (final name in ['QA visible', 'QA hidden']) {
      paths.add(
        (await tester.runAsync(
          () => fixture.services.repository.save(
            LandmarkFile.of(
              WaypointObject(
                location: const LandmarkLocation(latitude: 51.5, longitude: 0),
                userMetadata: LandmarkMetadata(entries: {LandmarkMetadata.nameKey: name}),
              ),
            ),
          ),
        ))!,
      );
    }
    fixture.services.onScreen.hide(paths.last);
    await openSearch(tester, fixture);
    await tester.tap(find.byKey(const Key('map_search_format_picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_search_format_onScreen')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('map_search_name')), 'QA');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Удалить'));
    await tester.pumpAndSettle();
    expect(find.text('QA visible'), findsNothing);
    await tester.enterText(find.byKey(const Key('map_search_name')), 'QA');
    await tester.tap(find.byKey(const Key('map_search_go')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_search_results')), findsOneWidget);
    expect(find.text('QA visible'), findsOneWidget);
    expect(find.text('QA hidden'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('reopening restores the last criterion and single-field choice', (tester) async {
    await openSearch(tester, fixture);
    await tester.tap(find.byKey(const Key('map_search_format_picker')));
    await tester.pumpAndSettle();
    final bearing = find.byKey(const Key('map_search_format_bearing'));
    await tester.ensureVisible(bearing);
    await tester.tap(bearing);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_search_single')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ОТМЕНА'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_search_coordinates')), findsOneWidget);
    expect(find.byKey(const Key('map_search_bearing')), findsNothing);
    expect(
      tester.widget<RadioGroup<MapSearchFormat>>(find.byType(RadioGroup<MapSearchFormat>)).groupValue,
      MapSearchFormat.bearing,
    );
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    expect(tester.takeException(), isNull);
  });
  testWidgets('rotation with the keyboard keeps the active input visible and preserves typed text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(374, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    await openSearch(tester, fixture);
    final input = find.byKey(const Key('map_search_first'));
    await tester.enterText(input, '12.5');
    tester.view.physicalSize = const Size(640, 360);
    tester.view.viewInsets = const FakeViewPadding(bottom: 155);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, '12.5');
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
    expect(tester.getRect(input).bottom, lessThan(tester.getRect(find.byKey(const Key('map_search_go'))).top));
    expect(tester.getRect(input).top, greaterThan(tester.getRect(find.text('Поиск на карте')).bottom));
    expect(tester.takeException(), isNull);
  });
  for (final secondary in [false, true]) {
    testWidgets('default catalog CRS from ${secondary ? 'secondary' : 'primary'} settings locates native coordinates', (
      tester,
    ) async {
      final catalog = await CrsCatalog.load();
      final crs = catalog.byId('EPSG:32633')!;
      catalog.dispose();
      Object? result;
      await openSearch(
        tester,
        fixture,
        coordinateCrs: secondary ? null : crs,
        additionalCrs: secondary ? crs : null,
        onResult: (value) => result = value,
      );
      expect(find.text('WGS 84 / UTM ZONE 33N'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('map_search_first')), '500000');
      await tester.enterText(find.byKey(const Key('map_search_second')), '4649776');
      await tester.tap(find.byKey(const Key('map_search_go')));
      await tester.pumpAndSettle();
      final point = result! as LatLng;
      expect(point.latitude, closeTo(42, .00001));
      expect(point.longitude, closeTo(15, .00001));
    });
  }

  testWidgets('national grid selection survives reopening and locates native coordinates', (tester) async {
    Object? result;
    await openSearch(tester, fixture, onResult: (value) => result = value);
    await tester.tap(find.byKey(const Key('map_search_format_picker')));
    await tester.pumpAndSettle();
    expect(find.byType(CoordinateFormatPicker), findsOneWidget);
    final scroll = find.descendant(of: find.byKey(const Key('crs_catalog_list')), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(find.byKey(const Key('crs_group_utm')), 200, scrollable: scroll);
    await tester.tap(find.byKey(const Key('crs_group_utm')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('crs_entry_EPSG:32633_utm')), 300, scrollable: scroll);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('crs_entry_EPSG:32633_utm')));
    await tester.pumpAndSettle();
    expect(find.text('WGS 84 / UTM ZONE 33N'), findsOneWidget);
    await tester.tap(find.text('ОТМЕНА'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    expect(find.text('WGS 84 / UTM ZONE 33N'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('map_search_first')), '500000');
    await tester.enterText(find.byKey(const Key('map_search_second')), '4649776');
    await tester.tap(find.byKey(const Key('map_search_go')));
    await tester.pumpAndSettle();
    final point = result! as LatLng;
    expect(point.latitude, closeTo(42, .00001));
    expect(point.longitude, closeTo(15, .00001));
  });

  testWidgets('WORLD expands its code formats and keeps name lookup available', (tester) async {
    await openSearch(tester, fixture);
    await tester.tap(find.byKey(const Key('map_search_format_picker')));
    await tester.pumpAndSettle();
    final scroll = find.descendant(of: find.byKey(const Key('crs_catalog_list')), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(find.byKey(const Key('crs_group_world')), 200, scrollable: scroll);
    await tester.tap(find.byKey(const Key('crs_group_world')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('map_search_format_geohash')), 150, scrollable: scroll);
    await tester.tap(find.byKey(const Key('map_search_format_geohash')));
    await tester.pumpAndSettle();
    expect(find.text('GEOHASH'), findsOneWidget);
    expect(find.byKey(const Key('map_search_code')), findsOneWidget);
  });
}
