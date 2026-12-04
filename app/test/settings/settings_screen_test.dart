import 'package:app/map/tools/crs_catalog.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:app/app_icons.dart';
import 'package:app/settings/settings_screen.dart';
import 'package:app/widgets/app_icon.dart';
import 'package:app/theme/app_text_scaler.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/map/info_panel.dart';
import 'package:app/menu/menu_toggles.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:app/menu/menu_widgets.dart';
import 'package:app/settings/settings_model.dart';
import 'package:app/settings/settings_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    (await CrsCatalog.load()).dispose();
  });

  test('panel stays bottom aligned even when the target overlaps it', () {
    for (final size in [const Size(390, 844), const Size(800, 600), const Size(1200, 800)]) {
      final margin = size.width >= 600 ? 16 : 8;
      final defaultPanel = settingsPanelBounds(size, EdgeInsets.zero, null);
      expect(defaultPanel.left, margin);
      expect(defaultPanel.bottom, size.height - margin);
      expect(defaultPanel.contains(size.center(Offset.zero)), isFalse);
      for (final target in [Offset(size.width * .2, size.height * .2), Offset(size.width * .2, size.height * .8)]) {
        final panel = settingsPanelBounds(size, EdgeInsets.zero, target);
        expect(panel.contains(size.center(Offset.zero)), isFalse);
        expect(panel, defaultPanel);
      }
    }
    final tablet = settingsPanelBounds(const Size(1200, 800), EdgeInsets.zero, null);
    expect(tablet.width, 400);
    expect(tablet.height, 600);
    expect(tablet.bottom, 784);
    final narrow = settingsPanelBounds(const Size(600, 800), EdgeInsets.zero, null);
    expect(narrow.width, lessThan(300));
    final withInsets = settingsPanelBounds(const Size(390, 844), const EdgeInsets.only(bottom: 70), null);
    expect(withInsets.bottom, 766);
  });

  testWidgets('general section matches reference and config tools remain in advanced settings', (tester) async {
    tester.view.physicalSize = const Size(500, 10000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_general_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    await tester.pumpWidget(ProviderScope(overrides: [settingsServiceProvider.overrideWithValue(settings)], child: const MaterialApp(home: SettingsScreen(mobile: true))));
    final ordered = [
      'settings_cache_path', 'settings_hide_status_bar', 'settings_on_lock_screen',
      'settings_keep_screen_on', 'settings_confirm_exit', 'settings_circular_scale',
      'settings_config_file', 'settings_reset', 'settings_export',
    ];
    final positions = [for (final key in ordered) tester.getTopLeft(find.byKey(Key(key))).dy];
    for (var i = 1; i < positions.length; i++) {
      expect(positions[i], greaterThan(positions[i - 1]), reason: ordered[i]);
    }
    expect(find.text('Режим погружения'), findsNothing);
  });

  testWidgets('changing a line setting persists it and sends it to the native map channel', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_screen_channel_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(
      file: () async => File('${root.path}/target-settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(() => settings.initialize());
    addTearDown(settings.dispose);
    final calls = <MethodCall>[];
    final sent = Completer<void>();
    const lineChannel = MethodChannel('app/target_line');
    const mapChannel = MethodChannel('sabyrmap/map');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(lineChannel, (call) async {
      calls.add(call);
      if (call.method == 'updateStyle' && (call.arguments as Map)['visible'] == false && !sent.isCompleted) {
        sent.complete();
      }
      return null;
    });
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(mapChannel, (_) async => 1);
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(lineChannel, null);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(mapChannel, null);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('settings_coordinate_system')), findsOneWidget);
    expect(find.byKey(const Key('settings_additional_location')), findsOneWidget);
    expect(find.byKey(const Key('settings_distance_unit')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('settings_coordinate_system'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('settings_distance_unit'))).dy),
    );
    expect(tester.widget<ListTile>(find.byKey(const Key('settings_additional_location'))).onTap, isNotNull);
    await tester.tap(find.byKey(const Key('settings_additional_location')));
    await tester.pump();
    expect(find.byKey(const Key('settings_reference_options')), findsOneWidget);
    expect(find.text('Нет'), findsOneWidget);
    final before = settings.value.toJson();
    expect(tester.widget<InkWell>(find.byKey(const Key('crs_none'))).onTap, isNotNull);
    await tester.tap(find.byKey(const Key('settings_options_cancel')));
    await tester.pump();
    expect(settings.value.toJson(), before);
    await tester.tap(find.byKey(const Key('settings_search_toggle')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('settings_search')), 'line_visible');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('settings_line_visible')));
    await tester.tap(find.byKey(const Key('settings_line_visible')));
    await tester.pump();
    for (var i = 0; i < 30 && !sent.isCompleted; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(sent.isCompleted, isTrue);
    expect(settings.value.line.visible, isFalse);
    expect(calls.where((c) => c.method == 'updateStyle'), isNotEmpty);
    expect(find.byKey(const Key('settings_preview')), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    await tester.enterText(find.byKey(const Key('settings_search')), 'line_width');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('settings_line_width')));
    await tester.tap(find.byKey(const Key('settings_line_width')));
    await tester.pump();
    final slider = find.byKey(const Key('settings_live_slider'));
    expect(slider, findsOneWidget);
    final track = tester.getRect(slider);
    final gesture = await tester.startGesture(Offset(track.center.dx, track.center.dy));
    await gesture.moveTo(Offset(track.right - 30, track.center.dy));
    await tester.pump(const Duration(milliseconds: 90));
    for (var i = 0; i < 30 && settings.value.line.widthDp <= 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    // The persisted setting changes while the pointer is still down.
    expect(settings.value.line.widthDp, greaterThan(3));
    await gesture.up();
    await tester.pump();
    expect(settings.quickOptions, isNot(contains('line_width')));
    await tester.pumpWidget(ProviderScope(
      overrides: [settingsServiceProvider.overrideWithValue(settings)],
      child: const MaterialApp(home: Scaffold(body: SettingsScreen(quickOptions: true))),
    ));
    await tester.pump();
    expect(find.byKey(const Key('settings_line_visible')), findsNothing);
    expect(find.byKey(const Key('quick_option_line_width')), findsNothing);
  });

  testWidgets('choosing a format updates the live map coordinates', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_live_coordinates_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(
      file: () async => File('${root.path}/settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ListenableBuilder(
                  listenable: settings,
                  builder: (context, _) => InfoPanel(
                    center: const LatLng(59.93428, 30.33510),
                    zoom: 10,
                    recording: false,
                    coordinateSystem: settings.value.display.coordinateSystem,
                    additionalCoordinateSystem: settings.value.display.additionalCoordinateSystem,
                    additionalCoordinatesVisible: settings.value.display.additionalCoordinatesVisible,
                    toggles: {MenuToggle.settingsCenterCoordinates: settings.value.display.centerCoordinates},
                  ),
                ),
                const Expanded(child: SettingsScreen()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('settings_search_toggle')));
    await tester.pump();
    for (final query in ['формат', 'местоположение', 'дополнительный', 'координаты', 'UTM', 'MGRS', 'СК-42']) {
      await tester.enterText(find.byKey(const Key('settings_search')), query);
      await tester.pump();
      expect(find.byKey(const Key('settings_coordinate_system')), findsOneWidget, reason: query);
      expect(find.byKey(const Key('settings_additional_location')), findsOneWidget, reason: query);
    }
    await tester.enterText(find.byKey(const Key('settings_search')), '');
    await tester.pump();
    await tester.tap(find.byKey(const Key('settings_coordinate_system')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('map_search_format_degreesMinutes')));
    for (var i = 0; i < 30 && settings.value.display.coordinateSystem != 'wgs84_dm'; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.coordinateSystem, 'wgs84_dm');
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('info_line_coordinates'))).data, '59°56.057′ N 30°20.106′ E');
    await tester.tap(find.byKey(const Key('settings_additional_location')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('map_search_format_utm')));
    for (var i = 0; i < 30 && settings.value.display.secondaryLocationFormat != LocationFormat.utm; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    final extra = tester.widget<Text>(find.byKey(const Key('info_line_additional_coordinates')));
    expect(extra.data, startsWith('36V'));
    expect(extra.style!.color, const Color(0xFF1976D2));
    await tester.tap(find.byKey(const Key('settings_additional_location')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('crs_none')));
    for (var i = 0; i < 30 && settings.value.display.secondaryLocationFormat != null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('info_line_additional_coordinates')), findsNothing);
  });

  testWidgets('coordinate selection applies a supported option and keeps unsupported options disabled', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_reference_choices_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(
      file: () async => File('${root.path}/settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(
      () => File(
        '${root.path}/settings.json',
      ).writeAsString('{"schema_version":1,"display":{"coordinate_system":"sk42"}}'),
    );
    await tester.runAsync(() => settings.initialize());
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.tap(find.byKey(const Key('settings_coordinate_system')));
    await tester.pump();
    final unavailable = find.byKey(const Key('map_search_format_utm'));
    expect(tester.widget<InkWell>(unavailable).onTap, isNotNull);
    const selectedTitle = 'Широта/Долгота (Град.)';
    const selectedSubtitle = 'WGS84';
    await tester.tap(find.byKey(const Key('map_search_format_wgs84')));
    await tester.pump();
    for (var i = 0; i < 30 && settings.value.display.coordinateSystem != 'wgs84'; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.coordinateSystem, 'wgs84');
    for (var i = 0; i < 30 && !settings.quickOptions.contains('coordinate_wgs84'); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.quickOptions, contains('coordinate_wgs84'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen(quickOptions: true))),
      ),
    );
    await tester.pump();
    expect(find.text('Координатная сетка: Широта/Долгота (Град.)'), findsOneWidget);
    expect(find.text('Координатная сетка: СК-42 (Gauss-Kruger zones)'), findsNothing);
    final wgsRow = find.byKey(const Key('quick_option_coordinate_wgs84'));
    final quick = tester.widget<ReferenceCheckboxItem>(wgsRow);
    expect(quick.label, 'Координатная сетка: $selectedTitle');
    expect(quick.subtitle, selectedSubtitle);
    await tester.tap(find.descendant(of: wgsRow, matching: find.byKey(const Key('quick_option_settings'))));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick_settings_dialog')), findsOneWidget);
    expect(find.byKey(const Key('settings_reference_options')), findsOneWidget);
    expect(find.byKey(wgsRow.evaluate().single.widget.key!), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings_options_cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick_settings_dialog')), findsNothing);
    expect(settings.value.display.centerCoordinates, isTrue);
    expect(settings.value.display.coordinateGridVisible, isTrue);
    expect(tester.widget<Checkbox>(find.descendant(of: wgsRow, matching: find.byType(Checkbox))).value, isTrue);
    await tester.tap(find.text('Координатная сетка: Широта/Долгота (Град.)'));
    await tester.pump();
    for (var i = 0; i < 30 && settings.value.display.coordinateGridVisible; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.coordinateGridVisible, isFalse);
    expect(settings.value.display.centerCoordinates, isTrue);
    await tester.tap(find.text('Координатная сетка: Широта/Долгота (Град.)'));
    await tester.pump();
    for (var i = 0; i < 30 && !settings.value.display.coordinateGridVisible; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.coordinateGridVisible, isTrue);
    expect(settings.value.display.centerCoordinates, isTrue);
    expect(settings.value.display.coordinateSystem, 'wgs84');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.tap(find.byKey(const Key('settings_coordinate_system')));
    await tester.pump();
    final russian = find.byKey(const Key('crs_group_RU'));
    await tester.scrollUntilVisible(
      russian,
      500,
      maxScrolls: 60,
      scrollable: find.descendant(
        of: find.byKey(const Key('settings_reference_options')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(russian);
    await tester.pumpAndSettle();
    final skChoice = find.byKey(const Key('map_search_format_sk42'));
    await tester.scrollUntilVisible(
      skChoice,
      250,
      scrollable: find.descendant(
        of: find.byKey(const Key('settings_reference_options')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.ensureVisible(skChoice);
    await tester.pumpAndSettle();
    const skTitle = 'СК-42 (Gauss-Kruger zones)';
    const skSubtitle = 'Pulkovo 1942';
    await tester.tap(skChoice);
    await tester.pump();
    for (var i = 0; i < 30 && settings.value.display.coordinateSystem != 'sk42'; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.coordinateSystem, 'sk42');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen(quickOptions: true))),
      ),
    );
    await tester.pump();
    final quickSk = tester.widget<ReferenceCheckboxItem>(find.byKey(const Key('quick_option_coordinate_sk42')));
    expect(quickSk.label, 'Координатная сетка: $skTitle');
    expect(quickSk.subtitle, skSubtitle);
    expect(find.byKey(const Key('quick_option_coordinate_wgs84')), findsNothing);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('quick_option_coordinate_sk42')),
        matching: find.byKey(const Key('quick_option_settings')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_search_format_wgs84')));
    await tester.pumpAndSettle();
    for (var i = 0; i < 30 && settings.value.display.coordinateSystem != 'wgs84'; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.coordinateSystem, 'wgs84');
    await tester.pump();
    expect(find.byKey(const Key('quick_settings_dialog')), findsNothing);
    expect(find.byKey(const Key('quick_option_coordinate_wgs84')), findsOneWidget);
    expect(find.byKey(const Key('quick_option_coordinate_sk42')), findsNothing);
  });

  testWidgets('additional format supports the same systems and can be cleared', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_extra_coords_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final file = File('${root.path}/settings.json');
    final settings = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.tap(find.byKey(const Key('settings_additional_location')));
    await tester.pump();
    final russian = find.byKey(const Key('crs_group_RU'));
    await tester.scrollUntilVisible(
      russian,
      500,
      maxScrolls: 60,
      scrollable: find.descendant(
        of: find.byKey(const Key('settings_reference_options')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(russian);
    await tester.pumpAndSettle();
    final skOption = find.byKey(const Key('map_search_format_sk42'));
    await tester.scrollUntilVisible(
      skOption,
      250,
      scrollable: find.descendant(
        of: find.byKey(const Key('settings_reference_options')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.ensureVisible(skOption);
    await tester.pumpAndSettle();
    await tester.tap(skOption);
    await tester.pump();
    for (var i = 0; i < 30 && settings.value.display.additionalCoordinateSystem != 'sk42'; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.additionalCoordinateSystem, 'sk42');
    expect(settings.value.display.coordinateSystem, 'wgs84');

    final restored = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    await tester.runAsync(restored.initialize);
    expect(restored.value.display.additionalCoordinateSystem, 'sk42');
    restored.dispose();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: Scaffold(body: SettingsScreen(quickOptions: true))),
      ),
    );
    await tester.pump();
    final quickExtra = find.byKey(const Key('quick_option_additional_location'));
    final row = tester.widget<ReferenceCheckboxItem>(quickExtra);
    expect(row.label, 'Координатная сетка: СК-42 (Gauss-Kruger zones)');
    expect(row.subtitle, 'Pulkovo 1942');
    expect(row.value, isTrue);
    await tester.tap(find.text(row.label));
    await tester.pump();
    for (var i = 0; i < 30 && settings.value.display.secondaryCoordinateGridVisible; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.secondaryCoordinateGridVisible, isFalse);
    expect(settings.value.display.additionalCoordinatesVisible, isTrue);
    expect(settings.value.display.coordinateSystem, 'wgs84');
    await tester.tap(find.descendant(of: quickExtra, matching: find.byKey(const Key('quick_option_settings'))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_search_format_wgs84')));
    await tester.pumpAndSettle();
    for (var i = 0; i < 30 && settings.value.display.additionalCoordinateSystem != 'wgs84'; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.additionalCoordinateSystem, 'wgs84');
    await tester.pump();
    expect(tester.widget<ReferenceCheckboxItem>(quickExtra).label, 'Координатная сетка: Широта/Долгота (Град.)');
    expect(settings.value.display.additionalCoordinatesVisible, isTrue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('settings_additional_location')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('crs_none')));
    await tester.pump();
    for (var i = 0; i < 30 && settings.value.display.additionalCoordinateSystem != 'none'; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.additionalCoordinateSystem, 'none');
    expect(settings.value.display.coordinateSystem, 'wgs84');
  });

  testWidgets('all nine azimuth formats are selectable and persist', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_bearings_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(
      file: () async => File('${root.path}/settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(() => settings.initialize());
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.tap(find.byKey(const Key('settings_bearing_unit')));
    await tester.pump();
    final selected = find.byKey(const Key('settings_option_Градусы (±180°)'));
    expect(tester.widget<ListTile>(selected).onTap, isNotNull);
    await tester.tap(selected);
    await tester.pump();
    for (var i = 0; i < 30 && settings.value.units.bearing != BearingUnit.degreesSigned; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.units.bearing, BearingUnit.degreesSigned);
    await tester.tap(find.byKey(const Key('settings_bearing_unit')));
    await tester.pump();
    final options = find.byKey(const Key('settings_reference_options'));
    for (final title in [
      'Градусы (360°)',
      'Градусы (±180°)',
      'Градусы (Румбы)',
      'Грады (400 g)',
      'Грады (±200 g)',
      'Тысячные (Exact, 6283 m)',
      'Тысячные (NATO, 6400 m)',
      'Тысячные (Warsaw Pact, 6000 m)',
      'Тысячные (Swedish “Streck”, 6300 m)',
    ]) {
      final option = find.byKey(Key('settings_option_$title'));
      await tester.scrollUntilVisible(
        option,
        150,
        scrollable: find.descendant(of: options, matching: find.byType(Scrollable)),
      );
      expect(tester.widget<ListTile>(option).onTap, isNotNull);
    }
  });

  testWidgets('mobile choices open in a centered dialog and cancel returns to the list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_mobile_choices_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(
      file: () async => File('${root.path}/settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(() => settings.initialize());
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: SettingsScreen(mobile: true)),
      ),
    );
    await tester.tap(find.byKey(const Key('settings_distance_unit')));
    await tester.pump();
    expect(find.byKey(const Key('settings_mobile_barrier')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 140));
    final dialog = tester.getRect(find.byKey(const Key('settings_mobile_dialog')));
    expect(dialog.center.dx, closeTo(195, 1));
    expect(dialog.center.dy, closeTo(422, 1));
    expect(find.byKey(const Key('settings_list')), findsOneWidget);
    expect(find.byKey(const Key('settings_option_Метрический (м, км)')), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings_options_cancel')));
    await tester.pump();
    expect(find.byKey(const Key('settings_mobile_dialog')), findsNothing);
    expect(find.byKey(const Key('settings_list')), findsOneWidget);
  });

  testWidgets('distance choices adapt to phones and tablets and persist selection', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_distance_layout_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final file = File('${root.path}/settings.json');
    final settings = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final size in [const Size(390, 844), const Size(844, 390), const Size(640, 1024), const Size(1024, 640)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: SettingsScreen(mobile: true)),
      ));
      await tester.tap(find.byKey(const Key('settings_distance_unit')));
      await tester.pumpAndSettle();
      final dialog = tester.getRect(find.byKey(const Key('settings_mobile_dialog')));
      expect(dialog.width, closeTo((size.width * .86).clamp(0.0, 548.0), .1));
      expect(dialog.height, closeTo((size.height * .92).clamp(0.0, 584.0), .1));
      expect(dialog.center.dx, closeTo(size.width / 2, .1));
      expect(dialog.center.dy, closeTo(size.height / 2, .1));
      final options = find.byKey(const Key('settings_reference_options'));
      final target = find.byKey(const Key('settings_option_Морской (м, nmi)'));
      await tester.scrollUntilVisible(target, 160, scrollable: find.descendant(of: options, matching: find.byType(Scrollable)));
      await tester.tap(target);
      await tester.pump();
      for (var i = 0; i < 50 && settings.value.units.distance != DistanceUnit.nautical; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(settings.value.units.distance, DistanceUnit.nautical);
      expect((await tester.runAsync(file.readAsString))!, contains('nautical'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('enlarged text fits settings and choices on phone and tablet', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_text_scale_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final size in [const Size(390, 844), const Size(844, 390), const Size(640, 1024), const Size(1024, 640)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: MaterialApp(
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(data: media.copyWith(textScaler: AppTextScaler(media.textScaler)), child: child!);
          },
          home: const SettingsScreen(mobile: true),
        ),
      ));
      await tester.tap(find.byKey(const Key('settings_distance_unit')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
      expect(find.byKey(const Key('settings_option_Метрический (м, км)')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('each azimuth choice is saved and checked when reopened', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_azimuth_choice_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.physicalSize = const Size(640, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides: [settingsServiceProvider.overrideWithValue(settings)], child: const MaterialApp(home: SettingsScreen(mobile: true))));
    const options = <String, BearingUnit>{
      'Градусы (360°)': BearingUnit.degrees,
      'Градусы (±180°)': BearingUnit.degreesSigned,
      'Градусы (Румбы)': BearingUnit.quadrants,
      'Грады (400 g)': BearingUnit.gradians,
      'Грады (±200 g)': BearingUnit.gradiansSigned,
      'Тысячные (Exact, 6283 m)': BearingUnit.milsExact,
      'Тысячные (NATO, 6400 m)': BearingUnit.mils,
      'Тысячные (Warsaw Pact, 6000 m)': BearingUnit.milsWarsaw,
      'Тысячные (Swedish “Streck”, 6300 m)': BearingUnit.milsSwedish,
    };
    for (final entry in options.entries) {
      await tester.tap(find.byKey(const Key('settings_bearing_unit')));
      await tester.pumpAndSettle();
      final option = find.byKey(Key('settings_option_${entry.key}'));
      await tester.scrollUntilVisible(option, 120, scrollable: find.descendant(of: find.byKey(const Key('settings_reference_options')), matching: find.byType(Scrollable)));
      await tester.tap(option);
      for (var i = 0; i < 60 && settings.value.units.bearing != entry.value; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(settings.value.units.bearing, entry.value);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_bearing_unit')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(option, 120, scrollable: find.descendant(of: find.byKey(const Key('settings_reference_options')), matching: find.byType(Scrollable)));
      expect((tester.widget<ListTile>(option).leading as Icon).icon, Icons.radio_button_checked, reason: entry.key);
      await tester.tap(find.byKey(const Key('settings_options_cancel')));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('azimuth dialog follows reference dimensions on phones and tablets', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_azimuth_layout_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final size in [const Size(390, 844), const Size(844, 390), const Size(640, 1024), const Size(1024, 640)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: MaterialApp(
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(data: media.copyWith(textScaler: AppTextScaler(media.textScaler)), child: child!);
          },
          home: const SettingsScreen(mobile: true),
        ),
      ));
      await tester.tap(find.byKey(const Key('settings_bearing_unit')));
      await tester.pumpAndSettle();
      final dialog = tester.getRect(find.byKey(const Key('settings_mobile_dialog')));
      expect(dialog.width, closeTo((size.width * .86).clamp(0.0, 548.0), .1));
      expect(dialog.height, closeTo((size.height * .92).clamp(0.0, 552.0), .1));
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('slope dialog follows reference dimensions on phones and tablets', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_slope_layout_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final size in [const Size(390, 844), const Size(844, 390), const Size(640, 1024), const Size(1024, 640)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: MaterialApp(
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(data: media.copyWith(textScaler: AppTextScaler(media.textScaler)), child: child!);
          },
          home: const SettingsScreen(mobile: true),
        ),
      ));
      await tester.scrollUntilVisible(find.byKey(const Key('settings_slope')), 150, scrollable: find.descendant(of: find.byKey(const Key('settings_list')), matching: find.byType(Scrollable)).first);
      await tester.tap(find.byKey(const Key('settings_slope')));
      await tester.pumpAndSettle();
      final dialog = tester.getRect(find.byKey(const Key('settings_mobile_dialog')));
      expect(dialog.width, closeTo((size.width * .86).clamp(0.0, 548.0), .1));
      expect(dialog.height, closeTo((size.height * .92).clamp(0.0, 448.0), .1));
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('each slope choice is saved and checked when reopened', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_slope_choice_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.physicalSize = const Size(640, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides: [settingsServiceProvider.overrideWithValue(settings)], child: const MaterialApp(home: SettingsScreen(mobile: true))));
    const options = <String, SlopeUnit>{
      'Проценты (%)': SlopeUnit.percent,
      'Градусы (°)': SlopeUnit.degrees,
      'Тысячные (Exact, 6283 m)': SlopeUnit.milsExact,
      'Тысячные (NATO, 6400 m)': SlopeUnit.milsNato,
      'Тысячные (Warsaw Pact, 6000 m)': SlopeUnit.milsWarsaw,
      'Тысячные (Swedish “Streck”, 6300 m)': SlopeUnit.milsSwedish,
      'Коэффициент планирования (LD)': SlopeUnit.glideRatio,
    };
    for (final entry in options.entries) {
      await tester.tap(find.byKey(const Key('settings_slope')));
      await tester.pumpAndSettle();
      final option = find.byKey(Key('settings_option_${entry.key}'));
      await tester.scrollUntilVisible(option, 120, scrollable: find.descendant(of: find.byKey(const Key('settings_reference_options')), matching: find.byType(Scrollable)));
      await tester.tap(option);
      for (var i = 0; i < 60 && settings.value.units.slope != entry.value; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(settings.value.units.slope, entry.value);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_slope')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(option, 120, scrollable: find.descendant(of: find.byKey(const Key('settings_reference_options')), matching: find.byType(Scrollable)));
      expect((tester.widget<ListTile>(option).leading as Icon).icon, Icons.radio_button_checked, reason: entry.key);
      await tester.tap(find.byKey(const Key('settings_options_cancel')));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('pressure dialog follows reference dimensions on phones and tablets', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_pressure_layout_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final size in [const Size(390, 844), const Size(844, 390), const Size(640, 1024), const Size(1024, 640)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: MaterialApp(
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(data: media.copyWith(textScaler: AppTextScaler(media.textScaler)), child: child!);
          },
          home: const SettingsScreen(mobile: true),
        ),
      ));
      await tester.scrollUntilVisible(find.byKey(const Key('settings_pressure')), 150, scrollable: find.descendant(of: find.byKey(const Key('settings_list')), matching: find.byType(Scrollable)).first);
      await tester.tap(find.byKey(const Key('settings_pressure')));
      await tester.pumpAndSettle();
      final dialog = tester.getRect(find.byKey(const Key('settings_mobile_dialog')));
      expect(dialog.width, closeTo((size.width * .86).clamp(0.0, 548.0), .1));
      expect(dialog.height, closeTo((size.height * .92).clamp(0.0, 264.0), .1));
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('each pressure choice is saved and checked when reopened', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_pressure_choice_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.physicalSize = const Size(640, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides: [settingsServiceProvider.overrideWithValue(settings)], child: const MaterialApp(home: SettingsScreen(mobile: true))));
    const options = <String, PressureUnit>{
      'Гектопаскали/Миллибары (гПа)': PressureUnit.hectopascals,
      'Миллиметры ртутного столба (мм рт. ст.)': PressureUnit.millimetersMercury,
      'Дюймы ртутного столба (дюйм рт. ст.)': PressureUnit.inchesMercury,
    };
    for (final entry in options.entries) {
      await tester.tap(find.byKey(const Key('settings_pressure')));
      await tester.pumpAndSettle();
      final option = find.byKey(Key('settings_option_${entry.key}'));
      await tester.scrollUntilVisible(option, 120, scrollable: find.descendant(of: find.byKey(const Key('settings_reference_options')), matching: find.byType(Scrollable)));
      await tester.tap(option);
      for (var i = 0; i < 60 && settings.value.units.pressure != entry.value; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(settings.value.units.pressure, entry.value);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_pressure')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(option, 120, scrollable: find.descendant(of: find.byKey(const Key('settings_reference_options')), matching: find.byType(Scrollable)));
      expect((tester.widget<ListTile>(option).leading as Icon).icon, Icons.radio_button_checked, reason: entry.key);
      await tester.tap(find.byKey(const Key('settings_options_cancel')));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('north direction dialog follows reference dimensions on phones and tablets', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_north_layout_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final size in [const Size(390, 844), const Size(844, 390), const Size(640, 1024), const Size(1024, 640)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: MaterialApp(
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(data: media.copyWith(textScaler: AppTextScaler(media.textScaler)), child: child!);
          },
          home: const SettingsScreen(mobile: true),
        ),
      ));
      await tester.scrollUntilVisible(find.byKey(const Key('settings_north_reference')), 150, scrollable: find.descendant(of: find.byKey(const Key('settings_list')), matching: find.byType(Scrollable)).first);
      await tester.tap(find.byKey(const Key('settings_north_reference')));
      await tester.pumpAndSettle();
      final dialog = tester.getRect(find.byKey(const Key('settings_mobile_dialog')));
      expect(dialog.width, closeTo((size.width * .86).clamp(0.0, 548.0), .1));
      expect(dialog.height, closeTo((size.height * .92).clamp(0.0, 264.0), .1));
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('each north direction choice is saved and checked when reopened', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_north_choice_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.physicalSize = const Size(640, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides: [settingsServiceProvider.overrideWithValue(settings)], child: const MaterialApp(home: SettingsScreen(mobile: true))));
    const options = <String, NorthReference>{
      'Истинный (географический) север': NorthReference.trueNorth,
      'Координатный север': NorthReference.gridNorth,
      'Магнитный север': NorthReference.magneticNorth,
    };
    for (final entry in options.entries) {
      await tester.tap(find.byKey(const Key('settings_north_reference')));
      await tester.pumpAndSettle();
      final option = find.byKey(Key('settings_option_${entry.key}'));
      await tester.scrollUntilVisible(option, 120, scrollable: find.descendant(of: find.byKey(const Key('settings_reference_options')), matching: find.byType(Scrollable)));
      await tester.tap(option);
      for (var i = 0; i < 60 && settings.value.units.northReference != entry.value; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(settings.value.units.northReference, entry.value);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_north_reference')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(option, 120, scrollable: find.descendant(of: find.byKey(const Key('settings_reference_options')), matching: find.byType(Scrollable)));
      expect((tester.widget<ListTile>(option).leading as Icon).icon, Icons.radio_button_checked, reason: entry.key);
      await tester.tap(find.byKey(const Key('settings_options_cancel')));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('ordinary settings saved in older quick options are not shown', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_options_filter_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    for (final key in ['hide_status_bar', 'format_area', 'bearing_unit', 'distance_unit', 'line_width']) {
      await tester.runAsync(() => settings.rememberQuickOption(key));
    }
    addTearDown(settings.dispose);
    await tester.pumpWidget(ProviderScope(overrides: [settingsServiceProvider.overrideWithValue(settings)], child: const MaterialApp(home: Scaffold(body: SettingsScreen(quickOptions: true)))));
    for (final key in ['hide_status_bar', 'format_area', 'bearing_unit', 'distance_unit', 'line_width']) {
      expect(find.byKey(Key('quick_option_$key')), findsNothing);
      expect(find.byKey(Key('settings_$key')), findsNothing);
    }
  });

  testWidgets('status bar switch selects and persists both states', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_status_bar_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    await tester.pumpWidget(ProviderScope(overrides: [settingsServiceProvider.overrideWithValue(settings)], child: const MaterialApp(home: SettingsScreen(mobile: true))));
    final row = find.byKey(const Key('settings_hide_status_bar'));
    await tester.scrollUntilVisible(row, 150, scrollable: find.descendant(of: find.byKey(const Key('settings_list')), matching: find.byType(Scrollable)).first);
    expect(tester.widget<Checkbox>(find.descendant(of: row, matching: find.byType(Checkbox))).value, isTrue);
    await tester.tap(row);
    for (var i = 0; i < 60 && settings.value.display.hideStatusBar; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.hideStatusBar, isFalse);
    expect(tester.widget<Checkbox>(find.descendant(of: row, matching: find.byType(Checkbox))).value, isFalse);
    await tester.tap(row);
    for (var i = 0; i < 60 && !settings.value.display.hideStatusBar; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.hideStatusBar, isTrue);
  });

  testWidgets('lock screen switch selects and persists both states', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_lock_screen_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    await tester.pumpWidget(ProviderScope(overrides: [settingsServiceProvider.overrideWithValue(settings)], child: const MaterialApp(home: SettingsScreen(mobile: true))));
    final row = find.byKey(const Key('settings_on_lock_screen'));
    await tester.scrollUntilVisible(row, 150, scrollable: find.descendant(of: find.byKey(const Key('settings_list')), matching: find.byType(Scrollable)).first);
    expect(tester.widget<Checkbox>(find.descendant(of: row, matching: find.byType(Checkbox))).value, isFalse);
    await tester.tap(row);
    for (var i = 0; i < 60 && !settings.value.display.showOnLockScreen; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.showOnLockScreen, isTrue);
    expect(tester.widget<Checkbox>(find.descendant(of: row, matching: find.byType(Checkbox))).value, isTrue);
    await tester.tap(row);
    for (var i = 0; i < 60 && settings.value.display.showOnLockScreen; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.showOnLockScreen, isFalse);
  });

  testWidgets('keep-screen-on switch selects and persists both states', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_keep_screen_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    await tester.pumpWidget(ProviderScope(overrides: [settingsServiceProvider.overrideWithValue(settings)], child: const MaterialApp(home: SettingsScreen(mobile: true))));
    final row = find.byKey(const Key('settings_keep_screen_on'));
    await tester.scrollUntilVisible(row, 150, scrollable: find.descendant(of: find.byKey(const Key('settings_list')), matching: find.byType(Scrollable)).first);
    expect(tester.widget<Checkbox>(find.descendant(of: row, matching: find.byType(Checkbox))).value, isFalse);
    await tester.tap(row);
    for (var i = 0; i < 60 && !settings.value.display.keepScreenOn; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.keepScreenOn, isTrue);
    expect(tester.widget<Checkbox>(find.descendant(of: row, matching: find.byType(Checkbox))).value, isTrue);
    await tester.tap(row);
    for (var i = 0; i < 60 && settings.value.display.keepScreenOn; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.keepScreenOn, isFalse);
  });

  testWidgets('confirm-exit switch selects and persists both states', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_confirm_exit_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    await tester.pumpWidget(ProviderScope(overrides: [settingsServiceProvider.overrideWithValue(settings)], child: const MaterialApp(home: SettingsScreen(mobile: true))));
    final row = find.byKey(const Key('settings_confirm_exit'));
    await tester.scrollUntilVisible(row, 150, scrollable: find.descendant(of: find.byKey(const Key('settings_list')), matching: find.byType(Scrollable)).first);
    expect(tester.widget<Checkbox>(find.descendant(of: row, matching: find.byType(Checkbox))).value, isFalse);
    await tester.tap(row);
    for (var i = 0; i < 60 && !settings.value.display.confirmExit; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.confirmExit, isTrue);
    expect(tester.widget<Checkbox>(find.descendant(of: row, matching: find.byType(Checkbox))).value, isTrue);
    await tester.tap(row);
    for (var i = 0; i < 60 && settings.value.display.confirmExit; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.confirmExit, isFalse);
  });

  testWidgets('area dialog matches reference layout and all seven choices persist', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_area_layout_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const labels = [
      'Метрический (м², км²)', 'Метрический (м², а, км²)', 'Метрический (м², а, га, км²)',
      'Английский (ft², acre, mi²)', 'Английский (ft², yd², acre, mi²)',
      'Морской (м², nmi²)', 'Морской (ft², nmi²)',
    ];
    for (final size in [const Size(390, 844), const Size(844, 390), const Size(640, 1024), const Size(1024, 640)]) {
      await tester.runAsync(() => settings.update((s) => s.copyWith(units: s.units.copyWith(area: AreaUnit.metric))));
      tester.view.physicalSize = size;
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: MaterialApp(
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(data: media.copyWith(textScaler: AppTextScaler(media.textScaler)), child: child!);
          },
          home: const SettingsScreen(mobile: true),
        ),
      ));
      await tester.tap(find.byKey(const Key('settings_format_area')));
      await tester.pumpAndSettle();
      final dialog = tester.getRect(find.byKey(const Key('settings_mobile_dialog')));
      expect(dialog.width, closeTo((size.width * .86).clamp(0.0, 548.0), .1));
      expect(dialog.height, closeTo((size.height * .92).clamp(0.0, 448.0), .1));
      final options = find.byKey(const Key('settings_reference_options'));
      for (final label in labels) {
        final target = find.byKey(Key('settings_option_$label'));
        await tester.scrollUntilVisible(target, 120, scrollable: find.descendant(of: options, matching: find.byType(Scrollable)));
        expect(tester.widget<ListTile>(target).onTap, isNotNull, reason: '$size $label');
      }
      final target = find.byKey(Key('settings_option_${labels.last}'));
      await tester.drag(options, const Offset(0, -200));
      await tester.pumpAndSettle();
      await tester.tap(target);
      for (var i = 0; i < 60 && settings.value.units.area != AreaUnit.nauticalFeet; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(settings.value.units.area, AreaUnit.nauticalFeet);
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('each area choice can be selected and is shown when reopened', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_area_choice_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(file: () async => File('${root.path}/settings.json'), preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.physicalSize = const Size(640, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      overrides: [settingsServiceProvider.overrideWithValue(settings)],
      child: const MaterialApp(home: SettingsScreen(mobile: true)),
    ));
    const options = <String, AreaUnit>{
      'Метрический (м², км²)': AreaUnit.metric,
      'Метрический (м², а, км²)': AreaUnit.metricAres,
      'Метрический (м², а, га, км²)': AreaUnit.metricHectares,
      'Английский (ft², acre, mi²)': AreaUnit.english,
      'Английский (ft², yd², acre, mi²)': AreaUnit.englishYards,
      'Морской (м², nmi²)': AreaUnit.nauticalMetric,
      'Морской (ft², nmi²)': AreaUnit.nauticalFeet,
    };
    for (final entry in options.entries) {
      await tester.tap(find.byKey(const Key('settings_format_area')));
      await tester.pumpAndSettle();
      final option = find.byKey(Key('settings_option_${entry.key}'));
      await tester.scrollUntilVisible(option, 120, scrollable: find.descendant(of: find.byKey(const Key('settings_reference_options')), matching: find.byType(Scrollable)));
      await tester.tap(option);
      for (var i = 0; i < 60 && settings.value.units.area != entry.value; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(settings.value.units.area, entry.value);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_format_area')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(option, 120, scrollable: find.descendant(of: find.byKey(const Key('settings_reference_options')), matching: find.byType(Scrollable)));
      final tile = tester.widget<ListTile>(option);
      expect((tile.leading as Icon).icon, Icons.radio_button_checked, reason: entry.key);
      await tester.tap(find.byKey(const Key('settings_options_cancel')));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('coordinate dialog scales and groups remain expandable', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_coordinate_layout_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(
      file: () async => File('${root.path}/settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final size in [const Size(390, 844), const Size(640, 1024), const Size(1200, 800)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [settingsServiceProvider.overrideWithValue(settings)],
          child: const MaterialApp(home: SettingsScreen(mobile: true)),
        ),
      );
      await tester.tap(find.byKey(const Key('settings_coordinate_system')));
      await tester.pumpAndSettle();
      final dialog = tester.getRect(find.byKey(const Key('settings_mobile_dialog')));
      expect(dialog.width, closeTo((size.width * .86).clamp(0.0, 560.0), .1));
      expect(dialog.height, closeTo(size.height * .94, .1));
      expect(dialog.center.dx, closeTo(size.width / 2, .1));
      expect(dialog.center.dy, closeTo(size.height / 2, .1));
      expect(find.text('КООРДИНАТЫ'), findsOneWidget);
      expect(find.byKey(const Key('crs_group_world')), findsOneWidget);
      expect(find.byKey(const Key('crs_group_utm')), findsOneWidget);
      expect(find.byKey(const Key('map_search_format_worldMercator')), findsNothing);
      await tester.tap(find.byKey(const Key('crs_group_world')));
      await tester.pumpAndSettle();
      final mercator = find.byKey(const Key('map_search_format_worldMercator'));
      await tester.scrollUntilVisible(
        mercator,
        200,
        scrollable: find.descendant(
          of: find.byKey(const Key('settings_reference_options')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(mercator, findsOneWidget);
      await tester.tap(find.byKey(const Key('settings_options_cancel')));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('map detail settings show the default and persist the selected image scale', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_map_detail_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final file = File('${root.path}/settings.json');
    final settings = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    tester.view.physicalSize = const Size(640, 1024);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 30);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [settingsServiceProvider.overrideWithValue(settings)],
      child: MaterialApp(theme: AppTheme.light, home: const SettingsScreen(mobile: true)),
    ));
    await tester.tap(find.byKey(const Key('settings_search_toggle')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('settings_search')), 'detail_level');
    await tester.pump();
    final row = find.byKey(const Key('settings_detail_level'));
    await tester.tap(row);
    await tester.pumpAndSettle();
    final dialog = find.byKey(const Key('settings_mobile_dialog'));
    final options = find.byKey(const Key('settings_reference_options'));
    const labels = [
      'Очень низкий (1:4)',
      'Низкий (1:3)',
      'Средний (1:2)',
      'Высокий (1:1.5, по умолчанию)',
      'Очень высокий (1:1)',
    ];
    for (final viewport in [const Size(640, 1024), const Size(1024, 640), const Size(700, 360)]) {
      tester.view.physicalSize = viewport;
      await tester.pumpAndSettle();
      final scroll = find.descendant(of: options, matching: find.byType(Scrollable));
      expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, 0, reason: '$viewport');
      final tiles = find.descendant(of: options, matching: find.byType(ListTile));
      expect(tester.widgetList<ListTile>(tiles).map((tile) => (tile.title as Text).data), labels);
      expect(tester.getRect(dialog).width, 548);
    }
    final defaultOption = find.byKey(const Key('settings_option_Высокий (1:1.5, по умолчанию)'));
    expect((tester.widget<ListTile>(defaultOption).leading as Icon).icon, Icons.radio_button_checked);
    final option = find.byKey(const Key('settings_option_Очень низкий (1:4)'));
    await tester.tap(option);
    for (var i = 0; i < 60 && settings.value.display.mapDetailLevel != MapDetailLevel.veryLow; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(settings.value.display.mapDetailLevel, MapDetailLevel.veryLow);
    final stored = await tester.runAsync(file.readAsString);
    expect(stored, contains('"map_detail_level": "veryLow"'));
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect((tester.widget<ListTile>(option).leading as Icon).icon, Icons.radio_button_checked);
  });

  testWidgets('status panel style applies size, confirms color and restores defaults', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_previews_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(
      file: () async => File('${root.path}/settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(() => settings.initialize());
    addTearDown(settings.dispose);
    Future<void> waitForStyle(bool Function(DisplaySettings) applied) async {
      for (var i = 0; i < 60 && !applied(settings.value.display); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(applied(settings.value.display), isTrue);
    }
    tester.view.physicalSize = const Size(1024, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: SettingsScreen(mobile: true)),
      ),
    );
    await tester.tap(find.byKey(const Key('settings_search_toggle')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('settings_search')), 'panel_status_style');
    await tester.pump();
    final row = find.byKey(const Key('settings_panel_status_style'));
    await tester.tap(row);
    await tester.pumpAndSettle();
    final dialog = find.byKey(const Key('settings_mobile_dialog'));
    expect(tester.getRect(dialog).center, const Offset(512, 320));
    expect(tester.getSize(dialog), const Size(548, 478));
    final medium = find.widgetWithText(ListTile, 'Средний');
    expect(tester.widget<ListTile>(medium).selected, isTrue);
    await tester.tap(find.text('Крупный'));
    await waitForStyle((display) => display.statusPanelSize == StatusPanelSize.large);
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'Крупный')).selected, isTrue);
    final color = find.byKey(const Key('settings_status_color'));
    await tester.scrollUntilVisible(
      color,
      120,
      scrollable: find.descendant(of: dialog, matching: find.byType(Scrollable)),
    );
    await tester.tap(color);
    await tester.pump();
    expect(find.text('100% Непрозрачность'), findsOneWidget);
    expect(find.text('Было'), findsOneWidget);
    expect(find.text('Стало'), findsOneWidget);
    Color? sampleColor(String sample) => (tester
        .widget<DecoratedBox>(find.byKey(Key('settings_status_color_$sample')))
        .decoration as BoxDecoration).color;
    expect(sampleColor('before'), Colors.white);
    expect(sampleColor('after'), Colors.white);
    await tester.tap(find.byKey(const ValueKey<Color>(Colors.red)));
    await tester.pump();
    expect(sampleColor('before'), Colors.white);
    expect(sampleColor('after'), isSameColorAs(Colors.red));
    await tester.tap(find.byKey(const Key('settings_color_cancel')));
    await tester.pumpAndSettle();
    await tester.tap(color);
    await tester.pumpAndSettle();
    expect(sampleColor('before'), Colors.white);
    expect(sampleColor('after'), Colors.white);
    await tester.tap(find.byKey(const ValueKey<Color>(Colors.red)));
    final opacity = find.descendant(of: dialog, matching: find.byType(Slider)).last;
    tester.widget<Slider>(opacity).onChanged!(.5);
    await tester.pump();
    expect(sampleColor('after')!.a, closeTo(.5, .01));
    final selectedArgb = sampleColor('after')!.toARGB32();
    await tester.tap(find.byKey(const Key('settings_status_color_ok')));
    await waitForStyle((display) => display.statusPanelArgb == selectedArgb);
    final reopened = SettingsService(
      file: () async => File('${root.path}/settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    addTearDown(reopened.dispose);
    await tester.runAsync(reopened.initialize);
    expect(reopened.value.display.statusPanelArgb, selectedArgb);
    expect(reopened.value.display.statusPanelSize, StatusPanelSize.large);
    await tester.tap(find.byKey(const Key('settings_status_reset')));
    await waitForStyle((display) =>
        display.statusPanelSize == StatusPanelSize.medium && display.statusPanelArgb == 0xFFFFFFFF);
  });

  testWidgets('menu appearance saves the previewed style and resets to its defaults', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_menu_preview_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(
      file: () async => File('${root.path}/settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    final before = settings.value.toJson();
    tester.view.physicalSize = const Size(1024, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      overrides: [settingsServiceProvider.overrideWithValue(settings)],
      child: MaterialApp(theme: AppTheme.light, home: const SettingsScreen(mobile: true)),
    ));
    await tester.tap(find.byKey(const Key('settings_search_toggle')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('settings_search')), 'Вид панели меню');
    await tester.pump();
    await tester.tap(find.byKey(const Key('settings_menu_bar_appearance')));
    await tester.pumpAndSettle();
    final dialog = find.byKey(const Key('settings_mobile_dialog'));
    expect(tester.getRect(dialog).center, const Offset(512, 320));
    expect(tester.getSize(dialog), const Size(548, 500));
    final controls = find.byKey(const Key('menu_appearance_content'));
    for (final viewport in [const Size(640, 1024), const Size(700, 360), const Size(1024, 640)]) {
      tester.view.physicalSize = viewport;
      await tester.pumpAndSettle();
      final scroll = find.descendant(of: controls, matching: find.byType(Scrollable));
      expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, 0, reason: '$viewport');
    }
    Slider slider(String id) => tester.widget<Slider>(find.byKey(Key('menu_appearance_$id')));
    expect(slider('position').value, 0);
    expect(slider('position').divisions, 1);
    expect(slider('position').max, 1);
    expect(slider('size').value, 1);
    expect(slider('transparency').value, 0);
    expect(slider('rounding').value, 2);
    final icons = find.descendant(
      of: find.byKey(const Key('menu_appearance_sample')),
      matching: find.byType(AppIcon),
    );
    expect(tester.getCenter(icons.first).dx, lessThan(tester.getCenter(icons.last).dx));
    expect(tester.widget<AppIcon>(icons.first).asset, AppIcons.peakMark);
    final iconColor = tester.widget<AppIcon>(icons.first).color;
    slider('position').onChanged!(1);
    await tester.pump();
    final sample = tester.widget<Container>(find.byKey(const Key('menu_appearance_sample')));
    expect(sample.alignment, Alignment.centerRight);
    final sampleColor = (sample.decoration as BoxDecoration).color!;
    expect(ThemeData.estimateBrightnessForColor(sampleColor), Brightness.light);
    expect(tester.widget<AppIcon>(icons.last).asset, AppIcons.peakMark);
    expect(tester.getCenter(icons.first).dx, lessThan(tester.getCenter(icons.last).dx));
    slider('size').onChanged!(5);
    await tester.pump();
    for (final step in [1.0, 3.0, 5.0]) {
      slider('transparency').onChanged!(step);
      await tester.pump();
      expect(tester.widget<AppIcon>(icons.last).color, iconColor);
      expect(tester.widget<AppIcon>(icons.last).outlineColor, isNull);
    }
    slider('transparency').onChanged!(6);
    await tester.pump();
    final background = tester.widget<DecoratedBox>(
      find.byKey(const Key('menu_appearance_sample_background')),
    );
    expect((background.decoration as BoxDecoration).color!.a, 0);
    expect(tester.widget<AppIcon>(icons.last).color, Colors.white);
    expect(tester.widget<AppIcon>(icons.last).outlineColor?.a, closeTo(.9, .001));
    slider('rounding').onChanged!(6);
    await tester.pump();
    expect(settings.value.toJson(), before);
    await tester.tap(find.text('ОК'));
    for (var i = 0; i < 60 && settings.value.display.menuBarStyle.position != 1; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    expect(dialog, findsNothing);
    final saved = settings.value.toJson();
    final decoded = SettingsConfig.fromJson(Map<String, dynamic>.from(saved)).display.menuBarStyle;
    expect((decoded.position, decoded.size, decoded.transparency, decoded.rounding), (1, 5, 6, 6));
    await tester.tap(find.byKey(const Key('settings_menu_bar_appearance')));
    await tester.pumpAndSettle();
    expect(slider('position').value, 1);
    await tester.tap(find.byKey(const Key('menu_appearance_reset')));
    await tester.pump();
    expect((slider('position').value, slider('size').value, slider('transparency').value, slider('rounding').value),
        (0, 1, 0, 2));
  });

  testWidgets('target picker persists opacity and sends it to the existing native target line', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = (await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_target_color_')))!;
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(
      file: () async => File('${root.path}/settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(settings.initialize);
    addTearDown(settings.dispose);
    const channel = MethodChannel('app/target_line');
    final colors = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'updateStyle') colors.add((call.arguments as Map)['color'] as String);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(ProviderScope(
      overrides: [settingsServiceProvider.overrideWithValue(settings)],
      child: MaterialApp(theme: AppTheme.light, home: const SettingsScreen(mobile: true)),
    ));
    await tester.tap(find.byKey(const Key('settings_search_toggle')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('settings_search')), 'line_color');
    await tester.pump();
    final row = find.byKey(const Key('settings_line_color'));
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Цвет цели'), findsNWidgets(2));
    final before = find.byKey(const Key('map_color_before'));
    expect((tester.widget<Container>(before).decoration! as BoxDecoration).color, const Color(0xFFC82995));
    final opacity = find.byKey(const Key('waypoint_color_picker_opacity'));
    await tester.tapAt(tester.getCenter(opacity));
    await tester.pumpAndSettle();
    final after = tester.widget<Container>(find.byKey(const Key('map_color_after')));
    final selected = (after.decoration! as BoxDecoration).color!;
    expect(selected.a, closeTo(0.5, 0.02));
    await tester.tap(find.byKey(const Key('waypoint_color_picker_select_button')));
    await tester.pumpAndSettle();
    for (var i = 0; i < 35 && settings.value.line.colorArgb != selected.toARGB32(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    expect(settings.value.line.colorArgb, selected.toARGB32());
    expect(colors, contains(settings.value.line.color));
    expect(settings.value.display.markerColorArgb, DisplaySettings.defaultMarkerColorArgb);
  });

  for (final viewport in [const Size(640, 1024), const Size(1024, 640)]) {
    testWidgets('track style confirms independent checkboxes at $viewport', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final root = (await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_track_style_')))!;
      addTearDown(() => root.deleteSync(recursive: true));
      final settings = SettingsService(
        file: () async => File('${root.path}/settings.json'),
        preferences: SharedPreferences.getInstance,
      );
      await tester.runAsync(settings.initialize);
      addTearDown(settings.dispose);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: MaterialApp(theme: AppTheme.light, home: const SettingsScreen(mobile: true)),
      ));
      await tester.tap(find.byKey(const Key('settings_search_toggle')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('settings_search')), 'track_style');
      await tester.pump();
      await tester.tap(find.byKey(const Key('settings_track_style')));
      await tester.pumpAndSettle();

      final bounds = find.widgetWithText(CheckboxListTile, 'Границы времени записи трека');
      final events = find.widgetWithText(CheckboxListTile, 'Показать события');
      expect(tester.widget<CheckboxListTile>(bounds).value, isTrue);
      expect(tester.widget<CheckboxListTile>(events).value, isTrue);
      await tester.tap(bounds);
      await tester.pumpAndSettle();
      expect(settings.value.display.trackTimeBounds, isTrue);

      final dialog = find.byKey(const Key('track_style_dialog'));
      await tester.tap(find.descendant(of: dialog, matching: find.byType(TextButton)));
      await tester.pumpAndSettle();
      for (var i = 0; i < 35 && settings.value.display.trackTimeBounds; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump();
      }
      expect(dialog, findsNothing);
      expect(settings.value.display.trackTimeBounds, isFalse);
      expect(settings.value.display.trackEvents, isTrue);

      final saved = SettingsConfig.fromJson(jsonDecode(File('${root.path}/settings.json').readAsStringSync()) as Map<String, dynamic>);
      expect(saved.display.trackTimeBounds, isFalse);
      expect(saved.display.trackEvents, isTrue);
    });
  }

  for (final viewport in [const Size(640, 1024), const Size(1024, 640), const Size(700, 360)]) {
    testWidgets('landmark color previews, commits and resets at $viewport', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final root = (await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_marker_color_')))!;
      addTearDown(() => root.deleteSync(recursive: true));
      final settings = SettingsService(
        file: () async => File('${root.path}/settings.json'),
        preferences: SharedPreferences.getInstance,
      );
      await tester.runAsync(settings.initialize);
      addTearDown(settings.dispose);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: MaterialApp(theme: AppTheme.light, home: const SettingsScreen(mobile: true)),
      ));
      await tester.tap(find.byKey(const Key('settings_search_toggle')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('settings_search')), 'marker_color');
      await tester.pump();
      final row = find.byKey(const Key('settings_marker_color'));
      final dialog = find.byKey(const Key('map_color_dialog'));
      final before = find.byKey(const Key('map_color_before'));
      final after = find.byKey(const Key('map_color_after'));
      final green = find.byKey(const Key('waypoint_color_preset_6'));
      Color sample(Finder finder) => (tester.widget<Container>(finder).decoration! as BoxDecoration).color!;
      Future<void> open() async {
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(dialog, findsOneWidget);
      }
      Future<void> saved(int expected) async {
        for (var i = 0; i < 35 && settings.value.display.markerColorArgb != expected; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump();
        }
        expect(settings.value.display.markerColorArgb, expected);
      }

      await open();
      expect(sample(before), const Color(0xFF9145E7));
      await tester.ensureVisible(green);
      await tester.longPress(green);
      await tester.pumpAndSettle();
      expect(sample(before), const Color(0xFF9145E7));
      expect(sample(after), const Color(0xFF008000));
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(settings.value.display.markerColorArgb, 0xFF9145E7);

      await open();
      final opacity = find.byKey(const Key('waypoint_color_picker_opacity'));
      await tester.ensureVisible(opacity);
      await tester.tapAt(tester.getCenter(opacity));
      await tester.pumpAndSettle();
      expect(sample(after).a, closeTo(0.5, 0.02));
      final selected = sample(after).toARGB32();
      await tester.tap(find.byKey(const Key('waypoint_color_picker_select_button')));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      await saved(selected);

      await open();
      await tester.ensureVisible(green);
      final oldAlpha = selected >>> 24;
      await tester.tap(green);
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      await saved((oldAlpha << 24) | 0x008000);
      await open();
      await tester.tap(find.byKey(const Key('waypoint_color_picker_reset_button')));
      await tester.pumpAndSettle();
      await saved(0xFF9145E7);
    });
  }

  for (final viewport in [const Size(640, 1024), const Size(1024, 640)]) {
    testWidgets('landmark size chooser fits and applies a choice at $viewport', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_marker_size_'));
      addTearDown(() => root!.deleteSync(recursive: true));
      final settings = SettingsService(
        file: () async => File('${root!.path}/settings.json'),
        preferences: SharedPreferences.getInstance,
      );
      await tester.runAsync(settings.initialize);
      addTearDown(settings.dispose);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: MaterialApp(theme: AppTheme.light, home: const SettingsScreen(mobile: true)),
      ));
      await tester.tap(find.byKey(const Key('settings_search_toggle')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('settings_search')), 'marker_size');
      await tester.pump();
      final row = find.byKey(const Key('settings_marker_size'));
      final dialog = find.byKey(const Key('settings_mobile_dialog'));
      await tester.tap(row);
      await tester.pumpAndSettle();
      final bounds = tester.getRect(dialog);
      expect(bounds.center, viewport.center(Offset.zero));
      expect(bounds.size, const Size(520, 352));
      for (final size in MarkerSize.values) {
        final tile = find.byKey(Key('settings_choice_$size'));
        expect(tile.hitTestable(), findsOneWidget);
        final indicator = tester.widget<ListTile>(tile).leading as Icon;
        expect(indicator.icon, size == MarkerSize.medium ? Icons.radio_button_checked : Icons.radio_button_unchecked);
      }
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(settings.value.display.markerSize, MarkerSize.medium);
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Очень крупный'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      for (var i = 0; i < 30 && settings.value.display.markerSize != MarkerSize.veryLarge; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(settings.value.display.markerSize, MarkerSize.veryLarge);
    });
  }

  for (final viewport in [const Size(640, 1024), const Size(1024, 640)]) {
    testWidgets('zoom controls layout and draft at $viewport', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_zoom_preview_'));
      if (root == null) throw StateError('Could not create temp directory');
      addTearDown(() => root.deleteSync(recursive: true));
      final settings = SettingsService(
        file: () async => File('${root.path}/settings.json'),
        preferences: SharedPreferences.getInstance,
      );
      await tester.runAsync(settings.initialize);
      addTearDown(settings.dispose);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: SettingsScreen(mobile: true)),
      ));
      await tester.tap(find.byKey(const Key('settings_search_toggle')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('settings_search')), 'Управление масштабом');
      await tester.pump();
      await tester.tap(find.byKey(const Key('settings_zoom_controls')));
      await tester.pumpAndSettle();
      final dialog = find.byKey(const Key('settings_mobile_dialog'));
      final bounds = tester.getRect(dialog);
      expect(bounds.center, viewport.center(Offset.zero));
      expect(bounds.size, const Size(548, 436));
      final defaults = {'buttons': true, 'slider': false, 'volume': true, 'snap': true, 'hold_detail': false};
      for (final option in defaults.entries) {
        final tile = find.byKey(Key('zoom_preview_${option.key}'));
        expect(tester.widget<CheckboxListTile>(tile).value, option.value);
        expect(bounds.contains(tester.getCenter(tile)), isTrue);
      }
      final slider = find.byKey(const Key('zoom_preview_slider'));
      await tester.tap(slider);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(slider).value, isTrue);
      await tester.tap(find.text('ОК'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      for (var i = 0; i < 60 && !settings.value.display.zoomControls.slider; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(settings.value.display.zoomControls.slider, isTrue);
      expect(SettingsConfig.fromJson(Map<String, dynamic>.from(settings.value.toJson())).display.zoomControls.slider,
          isTrue);
    });
  }

  for (final viewport in [const Size(640, 1024), const Size(1024, 640)]) {
    testWidgets('grid style dialog fits and previews at $viewport', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_grid_preview_'));
      if (root == null) throw StateError('Could not create temp directory');
      addTearDown(() => root.deleteSync(recursive: true));
      final settings = SettingsService(
        file: () async => File('${root.path}/settings.json'),
        preferences: SharedPreferences.getInstance,
      );
      await tester.runAsync(settings.initialize);
      addTearDown(settings.dispose);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: SettingsScreen(mobile: true)),
      ));
      await tester.tap(find.byKey(const Key('settings_search_toggle')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('settings_search')), 'Вид координатных сеток');
      await tester.pump();
      await tester.tap(find.byKey(const Key('settings_grid_style')));
      await tester.pumpAndSettle();
      final dialog = find.byKey(const Key('settings_mobile_dialog'));
      expect(tester.getRect(dialog).center, viewport.center(Offset.zero));
      expect(tester.getSize(dialog), const Size(548, 380));
      final medium = find.byKey(const Key('grid_density_1'));
      final high = find.byKey(const Key('grid_density_2'));
      final labels = find.byKey(const Key('grid_auxiliary_labels'));
      expect(tester.widget<ListTile>(medium).selected, isTrue);
      expect(tester.widget<CheckboxListTile>(labels).value, isTrue);
      await tester.tap(labels);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(labels).value, isFalse);
      expect(settings.value.display.gridAuxiliaryLabels, isTrue);
      await tester.tap(high);
      await tester.pumpAndSettle();
      for (var i = 0; i < 60 && settings.value.display.gridDensity != GridDensity.high; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(settings.value.display.gridDensity, GridDensity.high);
      final saved = await tester.runAsync(() => File('${root.path}/settings.json').readAsString());
      expect(saved, contains('"grid_density": "high"'));
      expect(saved, contains('"grid_auxiliary_labels": false'));
      expect(dialog, findsNothing);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_grid_style')));
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(high).selected, isTrue);
      expect(tester.widget<CheckboxListTile>(labels).value, isFalse);
      await tester.tap(labels);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ОК'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      for (var i = 0; i < 60 && !settings.value.display.gridAuxiliaryLabels; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      expect(settings.value.display.gridAuxiliaryLabels, isTrue);
      expect(await tester.runAsync(() => File('${root.path}/settings.json').readAsString()), contains('"grid_auxiliary_labels": true'));
    });
  }

  for (final viewport in [const Size(640, 1024), const Size(1024, 640), const Size(700, 360)]) {
    testWidgets('long press dialog keeps actions and confirmation accessible at $viewport', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_long_press_'));
      if (root == null) throw StateError('Could not create temp directory');
      addTearDown(() => root.deleteSync(recursive: true));
      final settings = SettingsService(
        file: () async => File('${root.path}/settings.json'),
        preferences: SharedPreferences.getInstance,
      );
      await tester.runAsync(settings.initialize);
      addTearDown(settings.dispose);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [settingsServiceProvider.overrideWithValue(settings)],
          child: MaterialApp(theme: AppTheme.light, home: const SettingsScreen(mobile: true)),
        ),
      );
      final row = find.byKey(const Key('settings_long_press_map'));
      await tester.scrollUntilVisible(row, 120);
      await Scrollable.ensureVisible(tester.element(row), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();

      final dialog = find.byKey(const Key('settings_mobile_dialog'));
      final rect = tester.getRect(dialog);
      expect(rect.center, viewport.center(Offset.zero));
      expect(rect.width, 548);
      expect(rect.height, viewport.height < 520 ? viewport.height * .94 : 520);
      final ok = find.descendant(of: dialog, matching: find.widgetWithText(TextButton, 'ОК'));
      final list = find.byKey(const Key('long_press_actions'));
      final actionList = find.descendant(of: list, matching: find.byType(Scrollable));
      for (var i = 0; i < 8; i++) {
        final option = find.byKey(ValueKey('long_press_option_$i'));
        await tester.scrollUntilVisible(option, 90, scrollable: actionList);
        await tester.pumpAndSettle();
        expect(option.hitTestable(), findsOneWidget);
        final tile = tester.widget<CheckboxListTile>(option);
        expect(tile.value, i == 0);
        expect(tile.onChanged, isNotNull);
      }
      expect(ok.hitTestable(), findsOneWidget);
      await tester.tap(ok);
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
    });
  }

  testWidgets('search finds settings in the flat list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final root = await tester.runAsync(() => Directory.systemTemp.createTemp('sabyr_screen_'));
    if (root == null) throw StateError('Could not create temp directory');
    addTearDown(() => root.deleteSync(recursive: true));
    final settings = SettingsService(
      file: () async => File('${root.path}/settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await tester.runAsync(() => settings.initialize());
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsServiceProvider.overrideWithValue(settings)],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.tap(find.byKey(const Key('settings_search_toggle')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('settings_search')), 'units.bearing_precision');
    await tester.pump();
    expect(find.byKey(const Key('settings_bearing_precision')), findsOneWidget);
    expect(find.byKey(const Key('settings_line_visible')), findsNothing);
    await tester.enterText(find.byKey(const Key('settings_search')), 'cache_path');
    await tester.pump();
    expect(find.byKey(const Key('settings_cache_path')), findsOneWidget);
    expect(tester.widget<ListTile>(find.byKey(const Key('settings_cache_path'))).onTap, isNull);
    expect(find.text('Пока не реализовано'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('settings_search')), 'format_area');
    await tester.pump();
    await tester.tap(find.byKey(const Key('settings_format_area')));
    await tester.pump();
    final areaChoice = find.byKey(const Key('settings_option_Метрический (м², км²)'));
    expect(areaChoice, findsOneWidget);
    expect(tester.widget<ListTile>(areaChoice).onTap, isNotNull);
    await tester.tap(find.byKey(const Key('settings_options_cancel')));
    await tester.pump();
    expect(find.byKey(const Key('settings_format_area')), findsOneWidget);
  });
}
