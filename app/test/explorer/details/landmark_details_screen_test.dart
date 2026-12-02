import 'dart:io';
import 'dart:convert';

import 'package:app/app/landmark_services_provider.dart';
import 'package:app/explorer/details/landmark_details_screen.dart';
import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/landmarks/explorer/listing/landmark_item.dart';
import 'package:app/landmarks/models/landmark_hierarchy.dart';
import 'package:app/map/map_focus.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/settings/settings_model.dart';
import 'package:app/settings/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../landmarks/services/fixture.dart';
import '../landmark_test_helpers.dart';

void main() {
  late ServicesFixture f;
  late Map<LandmarkType, String> paths;
  late ProviderContainer container;

  Future<void> pumpDetails(WidgetTester tester, LandmarkType type) async {
    await tester.runAsync(() async {
      f = await ServicesFixture.create();
      paths = await createOneOfEach(f.services, f.paths.landmarks);
    });
    container = ProviderContainer(overrides: [landmarkServicesProvider.overrideWithValue(f.services)]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: LandmarkDetailsScreen(path: paths[type]!)),
      ),
    );
    await pumpUntil(tester, find.byKey(const Key('details_body')));
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.runAsync(() async => f.root.deleteSync(recursive: true));
  }

  String value(WidgetTester tester, String label) => tester
      .widgetList<Text>(find.descendant(of: find.byKey(Key('details_field_$label')), matching: find.byType(Text)))
      .last
      .data!;

  Finder section(String title) => find.byKey(Key('details_section_$title'));

  testWidgets('nested area asks before replacing a draft and saves into the same collection', (tester) async {
    final path = (await tester.runAsync(() async {
      f = await ServicesFixture.create();
      return f.services.repository.save(
        LandmarkFile.of(
          LdkFileObject(
            objects: [
              AreaObject(
                polygons: const [
                  AreaPolygon(
                    outline: [
                      LandmarkLocation(latitude: 1, longitude: 2),
                      LandmarkLocation(latitude: 1.1, longitude: 2),
                      LandmarkLocation(latitude: 1, longitude: 2.1),
                    ],
                  ),
                ],
                userMetadata: named('Проверочная область'),
              ),
              wpt('Сосед', 3, 4),
            ],
          ),
        ),
        directory: f.paths.landmarks,
      );
    }))!;
    container = ProviderContainer(overrides: [landmarkServicesProvider.overrideWithValue(f.services)]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: LandmarkDetailsScreen(path: path),
        ),
      ),
    );
    await pumpUntil(tester, find.text('Проверочная область'));
    final mode = f.services.editMode;
    mode.startNew(LandmarkType.area, folder: f.paths.importDefault);
    mode.addPoint(loc(5, 6));
    final draft = mode.state.target;
    Future<void> open() async {
      await tester.longPress(find.text('Проверочная область'));
      await tester.pumpAndSettle();
      final action = find.byKey(const Key('ldk_entry_area_tools'));
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
    }

    await open();
    expect(find.text('Закрыть без сохранения?'), findsOneWidget);
    await tester.tap(find.text('Рисовать дальше'));
    await tester.pumpAndSettle();
    expect(mode.state.target, same(draft));
    await open();
    await tester.tap(find.byKey(const Key('drawing_discard')));
    await tester.pumpAndSettle();
    expect(mode.state.target!.filePath, LandmarkItem.nestedPath(path, 0));
    mode.addPoint(loc(1.1, 2.1));
    await tester.runAsync(mode.saveAndClose);
    final saved = (await tester.runAsync(() => f.services.repository.load(path)))!.content as LdkFileObject;
    expect((saved.objects.first as AreaObject).polygons.single.outline.length, 4);
    expect(saved.objects.last.userMetadata.name, 'Сосед');
    await dispose(tester);
  });

  testWidgets('imported folders show descriptions and their points open the details screen', (tester) async {
    final path = await tester.runAsync(() async {
      f = await ServicesFixture.create();
      const tree = LandmarkTreeFolder(
        children: [
          LandmarkTreeFolder(
            name: 'Прогулки',
            description: 'Указатели у входа',
            children: [
              LandmarkTreeFolder(name: 'Тропа', children: [LandmarkTreeItem(0)]),
            ],
          ),
        ],
      );
      final path = await f.services.repository.save(
        LandmarkFile.of(
          LdkFileObject(
            userMetadata: const LandmarkMetadata(entries: {'name': 'Маршрут.kmz'}),
            technicalMetadata: LandmarkMetadata(entries: {LandmarkTreeFolder.metadataKey: jsonEncode(tree.toJson())}),
            objects: const [
              WaypointObject(
                location: LandmarkLocation(latitude: 1, longitude: 2),
                userMetadata: LandmarkMetadata(entries: {'name': 'Скамейка', 'description': 'Конец<br>тропы'}),
              ),
            ],
          ),
        ),
        directory: f.paths.landmarks,
      );
      f.services.onScreen.removeAll([path]);
      return path;
    });
    container = ProviderContainer(overrides: [landmarkServicesProvider.overrideWithValue(f.services)]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: LandmarkDetailsScreen(path: path!)),
      ),
    );
    await pumpUntil(tester, find.text('Прогулки'));
    expect(find.text('Указатели у входа'), findsOneWidget);
    expect(find.text('Скамейка'), findsNothing);

    const visibility = Key('details_visibility');
    const focus = Key('details_center');
    expect(find.text('ПОКАЗАТЬ'), findsOneWidget);
    await tester.tap(find.byKey(visibility));
    await tester.pump();
    expect(f.services.onScreen.isVisible(path), isTrue);
    expect(find.text('ЦЕНТРИРОВАТЬ'), findsOneWidget);

    await tester.tap(find.byKey(const Key('maps_more_button')));
    await tester.pumpAndSettle();
    expect(find.text('Фильтр'), findsOneWidget);
    expect(find.text('Настройки'), findsOneWidget);
    expect(find.text('Помощь'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Прогулки'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ldk_entry_open')), findsOneWidget);
    expect(find.byKey(const Key('ldk_entry_properties')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Прогулки'));
    await pumpUntil(tester, find.text('Тропа'));
    expect(section('ПАПКА'), findsOneWidget);
    await tester.tap(find.text('Тропа'));
    await pumpUntil(tester, find.text('Скамейка'));

    await tester.tap(find.byKey(const Key('details_fab')));
    await tester.pumpAndSettle();
    expect(find.text('Путевая точка'), findsOneWidget);
    expect(find.text('Фототочка'), findsOneWidget);
    expect(find.text('Аудиоточка'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Скамейка'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ldk_entry_open')), findsOneWidget);
    expect(find.byKey(const Key('ldk_entry_color')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ldk_entry_open')));
    await pumpUntil(tester, section('КООРДИНАТЫ'));
    expect(find.text('Конец\nтропы'), findsOneWidget);
    expect(section('ИНФОРМАЦИЯ'), findsOneWidget);
    expect(find.byKey(const Key('details_fab')), findsNothing);

    await tester.tap(find.byKey(visibility));
    await tester.pump();
    expect(f.services.onScreen.isVisible(LandmarkItem.nestedPath(path, 0)), isFalse);
    expect(find.text('ПОКАЗАТЬ'), findsOneWidget);
    await tester.tap(find.byKey(focus));
    await tester.pumpAndSettle();
    expect(f.services.onScreen.isVisible(LandmarkItem.nestedPath(path, 0)), isTrue);
    expect(container.read(mapFocusProvider)?.point.latitude, 1);
    expect(container.read(mapFocusProvider)?.point.longitude, 2);
    await dispose(tester);
  });

  testWidgets('track: ФАЙЛ, СТАТИСТИКА, СЕГМЕНТЫ, СОБЫТИЯ and the profile', (tester) async {
    await pumpDetails(tester, LandmarkType.track);
    for (final title in ['ФАЙЛ', 'СТАТИСТИКА', 'СЕГМЕНТЫ', 'СОБЫТИЯ']) {
      expect(section(title), findsOneWidget, reason: title);
    }
    expect(find.byKey(const Key('details_profile_preview')), findsOneWidget);
    expect(value(tester, 'Имя'), 'Подъём');
    expect(value(tester, 'Подъём'), '200 м');
    expect(value(tester, 'Спуск'), '50 м');
    expect(value(tester, 'Мин/Макс высота'), '1500 м / 1700 м');
    expect(value(tester, 'Калории'), startsWith('≈ '));
    expect(find.text('Сегмент 1'), findsOneWidget);
    expect(find.text('Сегмент 2'), findsOneWidget);
    expect(find.text('Привал'), findsOneWidget);
    expect(find.text('Наибольшая высота'), findsOneWidget);
    await dispose(tester);
  });

  testWidgets('waypoint: ФАЙЛ, КООРДИНАТЫ, АВТОР И ВРЕМЯ', (tester) async {
    await pumpDetails(tester, LandmarkType.waypoint);
    for (final title in ['ФАЙЛ', 'КООРДИНАТЫ', 'АВТОР И ВРЕМЯ']) {
      expect(section(title), findsOneWidget, reason: title);
    }
    expect(value(tester, 'Широта'), '42.870000°N');
    expect(value(tester, 'Долгота'), '74.600000°E');
    expect(value(tester, 'X'), matches(RegExp(r'^\d+$')));
    expect(value(tester, 'Y'), matches(RegExp(r'^\d+$')));
    expect(value(tester, 'Высота'), '—');
    expect(value(tester, 'Дата создания'), matches(RegExp(r'^\d\d\.\d\d\.\d{4} \d\d:\d\d:\d\d$')));
    final size = await tester.runAsync(() => File(paths[LandmarkType.waypoint]!).length());
    expect(value(tester, 'Размер'), '$size Б');
    expect(value(tester, 'Папка'), f.paths.landmarks);
    await dispose(tester);
  });

  testWidgets('area: ФАЙЛ, СТАТИСТИКА with area and perimeter', (tester) async {
    await pumpDetails(tester, LandmarkType.area);
    expect(section('ФАЙЛ'), findsOneWidget);
    expect(section('СТАТИСТИКА'), findsOneWidget);
    expect(value(tester, 'Площадь'), isNot('—'));
    expect(value(tester, 'Периметр'), isNot('—'));
    expect(find.byKey(const Key('details_geometry_preview')), findsOneWidget);
    await dispose(tester);
  });

  testWidgets('area details react to the selected area format', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      f = await ServicesFixture.create();
      paths = await createOneOfEach(f.services, f.paths.landmarks);
    });
    final settings = SettingsService(
      file: () async => File('${f.root.path}/area-settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(settings.initialize);
    container = ProviderContainer(
      overrides: [
        landmarkServicesProvider.overrideWithValue(f.services),
        settingsServiceProvider.overrideWithValue(settings),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: LandmarkDetailsScreen(path: paths[LandmarkType.area]!)),
      ),
    );
    await pumpUntil(tester, find.byKey(const Key('details_body')));
    expect(value(tester, 'Площадь'), endsWith('м²'));
    await tester.runAsync(() => settings.update((s) => s.copyWith(units: s.units.copyWith(area: AreaUnit.english))));
    await tester.pump();
    expect(value(tester, 'Площадь'), anyOf(endsWith('acre'), endsWith('mi²'), endsWith('ft²')));
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
    await dispose(tester);
  });

  testWidgets('route leg bearing reacts to the selected format', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      f = await ServicesFixture.create();
      paths = await createOneOfEach(f.services, f.paths.landmarks);
    });
    final settings = SettingsService(
      file: () async => File('${f.root.path}/bearing-settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(settings.initialize);
    container = ProviderContainer(
      overrides: [
        landmarkServicesProvider.overrideWithValue(f.services),
        settingsServiceProvider.overrideWithValue(settings),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: LandmarkDetailsScreen(path: paths[LandmarkType.route]!)),
      ),
    );
    await pumpUntil(tester, find.byKey(const Key('details_body')));
    expect(find.textContaining('азимут', findRichText: false), findsOneWidget);
    expect(tester.widget<Text>(find.textContaining('азимут')).data, contains('°'));
    await tester.runAsync(() => settings.update((s) => s.copyWith(units: s.units.copyWith(bearing: BearingUnit.mils))));
    await tester.pump();
    expect(tester.widget<Text>(find.textContaining('азимут')).data, contains('mil'));
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
    await dispose(tester);
  });

  testWidgets('route legs and set points are listed', (tester) async {
    await pumpDetails(tester, LandmarkType.route);
    expect(section('ПЛЕЧИ'), findsOneWidget);
    expect(find.text('Старт → Финиш'), findsOneWidget);
    expect(value(tester, 'Количество точек'), '2');
    await dispose(tester);

    await pumpDetails(tester, LandmarkType.set);
    expect(section('ТОЧКИ'), findsOneWidget);
    expect(find.text('Родник 1'), findsOneWidget);
    await dispose(tester);
  });

  testWidgets('landmark file: no ЦЕНТРИРОВАТЬ, a СОДЕРЖИМОЕ section', (tester) async {
    await pumpDetails(tester, LandmarkType.ldkFile);
    expect(find.byKey(const Key('details_center')), findsNothing);
    expect(section('СОДЕРЖИМОЕ'), findsOneWidget);
    expect(find.text('В файле нет объектов'), findsOneWidget);
    await dispose(tester);
  });

  testWidgets('a section collapses and expands', (tester) async {
    await pumpDetails(tester, LandmarkType.track);
    expect(find.byKey(const Key('details_field_Длина')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('details_toggle_СТАТИСТИКА')));
    await tester.tap(find.byKey(const Key('details_toggle_СТАТИСТИКА')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('details_field_Длина')), findsNothing);
    await tester.tap(find.byKey(const Key('details_toggle_СТАТИСТИКА')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('details_field_Длина')), findsOneWidget);
    await dispose(tester);
  });

  for (final key in ['maps_more_button', 'details_more', 'details_more_ФАЙЛ']) {
    testWidgets('⋮ ($key) opens the compact item menu', (tester) async {
      await pumpDetails(tester, LandmarkType.track);
      await tester.tap(find.byKey(Key(key)));
      await pumpUntil(tester, find.byKey(const Key('item_context_menu_compact')));
      final menu = find.byKey(const Key('item_context_menu_compact'));
      expect(menu, findsOneWidget);
      for (final label in ['Поделиться', 'Экспортировать как…', 'Изменить цвет', 'Удалить']) {
        expect(
          find.descendant(of: menu, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      for (final label in ['Детали', 'Копировать', 'Вырезать', 'Выбрать', 'БУФЕР ОБМЕНА', 'МУЛЬТИВЫБОР']) {
        expect(
          find.descendant(of: menu, matching: find.text(label)),
          findsNothing,
          reason: label,
        );
      }
      await dispose(tester);
    });
  }

  testWidgets('the eye toggles the map display', (tester) async {
    await pumpDetails(tester, LandmarkType.track);
    final path = paths[LandmarkType.track]!;
    await tester.tap(find.byKey(const Key('details_visibility')));
    await tester.pump();
    expect(f.services.displayRegistry.isDisplayed(path), isTrue);
    expect(find.byIcon(Icons.visibility), findsOneWidget);
    await tester.tap(find.byKey(const Key('details_visibility')));
    await tester.pump();
    expect(f.services.displayRegistry.isDisplayed(path), isFalse);
    await dispose(tester);
  });

  testWidgets('ЦЕНТРИРОВАТЬ asks the map to move to the object', (tester) async {
    await pumpDetails(tester, LandmarkType.route);
    expect(container.read(mapFocusProvider), isNull);
    await tester.tap(find.byKey(const Key('details_center')));
    await tester.pump();
    final focus = container.read(mapFocusProvider)!;
    expect(focus.point.latitude, closeTo(42.81, 1e-9));
    expect(focus.point.longitude, closeTo(74.515, 1e-9));
    await dispose(tester);
  });

  testWidgets('renaming a landmark file from the compact menu updates the screen', (tester) async {
    await pumpDetails(tester, LandmarkType.ldkFile);
    await tester.tap(find.byKey(const Key('details_more')));
    await pumpUntil(tester, find.byKey(const Key('item_context_menu_compact')));
    await tester.tap(find.byKey(const Key('item_menu_rename')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ldk_rename_field')), 'Сборы');
    await tester.runAsync(() => tester.tap(find.byKey(const Key('ldk_rename_ok'))));
    await pumpUntil(tester, find.text('Файл переименован'));
    await pumpUntil(
      tester,
      find.descendant(of: find.byKey(const Key('details_field_Имя')), matching: find.text('Сборы')),
    );
    await tester.tap(find.byKey(const Key('details_toggle_ФАЙЛ')));
    await tester.pumpAndSettle();
    expect(value(tester, 'Имя'), 'Сборы');
    expect(find.text('Поход'), findsNothing);
    await dispose(tester);
  });

  testWidgets('deleting from the compact menu closes the details', (tester) async {
    await tester.runAsync(() async {
      f = await ServicesFixture.create();
      paths = await createOneOfEach(f.services, f.paths.landmarks);
    });
    container = ProviderContainer(overrides: [landmarkServicesProvider.overrideWithValue(f.services)]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                key: const Key('host_button'),
                onPressed: () => LandmarkDetailsScreen.open(context, paths[LandmarkType.area]!),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('host_button')));
    await pumpUntil(tester, find.byKey(const Key('details_body')));
    await tester.tap(find.byKey(const Key('details_more')));
    await pumpUntil(tester, find.byKey(const Key('item_context_menu_compact')));
    await tester.ensureVisible(find.byKey(const Key('item_menu_delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('item_menu_delete')));
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.byKey(const Key('confirm_dialog_ok'))));
    await pumpUntil(tester, find.byKey(const Key('host_button')));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(find.byKey(const Key('landmark_details_screen')), findsNothing);
    expect(await tester.runAsync(() => File(paths[LandmarkType.area]!).exists()), isFalse);
    await dispose(tester);
  });
}
