import 'dart:async';
import 'dart:io';

import 'package:app/app_icons.dart';
import 'package:app/settings/settings_model.dart';
import 'package:app/settings/settings_service.dart';
import 'package:app/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app/app/landmark_services_provider.dart';
import 'package:app/compass/compass_source.dart';
import 'package:app/explorer/on_screen_landmarks_panel.dart';
import 'package:app/home/home_shell.dart';
import 'package:app/map/screens/on_screen/layer_opacity_sheet.dart';
import 'package:app/map/state/map_layers_controller.dart';
import 'package:app/map/map_bearing.dart';
import 'package:app/map/map_overlays.dart';
import 'package:app/widgets/app_icon.dart';
import 'package:app/map/screens/layers_panel.dart';
import 'package:app/landmarks/models/landmark_type.dart';
import 'package:app/landmarks/models/landmark_location.dart';
import 'package:app/navigation/measure/measure_segment.dart';
import 'package:app/navigation/measure/measure_state.dart';
import 'package:app/theme/app_theme.dart';
import 'package:app/map/map_screen.dart';
import 'package:app/map/point_info_sheet.dart';
import 'package:app/map/services/open_meteo_service.dart';
import 'package:app/maps/dem/dem_manager.dart';
import 'package:app/menu/menu_toggles.dart';
import 'package:app/map/map_touch_transform.dart';
import 'package:app/tracks/track_recording_controller.dart';
import 'package:app/tracks/track_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../compass/fakes.dart';
import '../explorer/landmark_test_helpers.dart' show createWaypoint, pumpUntil;
import '../landmarks/services/fixture.dart';
import '../tracks/fake_location_source.dart';

class _MemoryStore implements MenuTogglesStore {
  @override
  Future<Map<String, bool>> load() async => {};
  @override
  Future<void> save(Map<String, bool> values) async {}
}

void main() {
  // Карта рисует метки из индекса настоящих сервисов во временной папке.
  late ServicesFixture fixture;
  setUp(() async => fixture = await ServicesFixture.create());
  tearDown(() => fixture.root.deleteSync(recursive: true));

  Future<void> pumpShell(WidgetTester tester, {SettingsService? settings, FakeLocationSource? location, ThemeData? theme, bool mockMap = false}) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final mapChannels = <MethodChannel>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
      if (mockMap && call.method == 'create') {
        final id = (call.arguments as Map)['id'];
        final channel = MethodChannel('plugins.flutter.io/maplibre_gl_$id');
        mapChannels.add(channel);
        messenger.setMockMethodCallHandler(channel, (_) async => null);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
      for (final channel in mapChannels) { messenger.setMockMethodCallHandler(channel, null); }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (settings != null) settingsServiceProvider.overrideWithValue(settings),
          if (location != null) locationSourceProvider.overrideWithValue(location),
          compassSourceProvider.overrideWithValue(FakeUnavailableCompassSource()),
          menuTogglesStoreProvider.overrideWithValue(_MemoryStore()),
          landmarkServicesProvider.overrideWithValue(fixture.services),
          onScreenRegistryProvider.overrideWithValue(fixture.services.onScreen),
        ],
        child: MaterialApp(theme: theme, home: const HomeShell()),
      ),
    );
    await tester.pump();
  }

  testWidgets('information overlays the unchanged map in both orientations and restores navigation on close', (tester) async {
    tester.view.physicalSize = const Size(1024, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpShell(tester, theme: AppTheme.light);
    final map = tester.state(find.byType(MapLibreMap));
    final mapViewport = find.byKey(const Key('home_map_viewport'));
    final crosshair = find.byKey(const Key('map_crosshair'));
    final landscapeMapRect = tester.getRect(find.byType(MapLibreMap));
    final landscapeCrosshair = tester.getCenter(crosshair);
    final context = tester.element(find.byType(MapScreen));
    showPointInfoSheet(context, point: const LatLng(52.52, 13.405), sk42: false,
        additionalCoordinateSystem: 'sk42',
        fetchWeather: (_, _) async => const WeatherInfo(temperatureC: 7, humidityPercent: 70, windSpeedMs: 2));
    await tester.pumpAndSettle();
    final panel = find.byKey(const Key('point_info_panel'));
    expect(tester.getRect(panel), const Rect.fromLTWH(512, 0, 512, 640));
    expect(tester.getRect(mapViewport), const Rect.fromLTWH(0, 0, 1024, 640));
    expect(tester.getRect(find.byType(MapLibreMap)), landscapeMapRect);
    expect(tester.getCenter(crosshair), landscapeCrosshair);
    expect(find.byKey(const Key('nav_settings')), findsNothing);
    expect(tester.state(find.byType(MapLibreMap)), same(map));
    tester.view.physicalSize = const Size(640, 1024);
    await tester.pumpAndSettle();
    expect(tester.getRect(panel).left, 0);
    expect(tester.getRect(panel).bottom, 1024);
    expect(tester.getSize(panel).width, 640);
    expect(tester.getSize(panel).height, lessThan(1024 / 2));
    expect(find.text('ПОГОДА'), findsOneWidget);
    expect(find.byKey(const Key('point_info_weather_temp')), findsOneWidget);
    expect(tester.getRect(mapViewport), const Rect.fromLTWH(0, 0, 640, 1024));
    final portraitMapRect = tester.getRect(find.byType(MapLibreMap));
    final portraitCrosshair = tester.getCenter(crosshair);
    expect(portraitMapRect, const Rect.fromLTWH(0, 0, 640, 1024));
    expect(portraitCrosshair, const Offset(320, 512));
    expect(tester.state(find.byType(MapLibreMap)), same(map));
    await tester.tap(find.byKey(const Key('point_info_close')));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(find.byKey(const Key('nav_settings')), findsOneWidget);
    expect(tester.state(find.byType(MapLibreMap)), same(map));
    expect(tester.getRect(find.byType(MapLibreMap)), portraitMapRect);
    expect(tester.getCenter(crosshair), portraitCrosshair);
    showPointInfoSheet(tester.element(find.byType(MapScreen)), point: const LatLng(52.52, 13.405), sk42: false,
        additionalCoordinateSystem: 'sk42');
    await tester.pumpAndSettle();
    expect(panel, findsOneWidget);
    expect(tester.getRect(find.byType(MapLibreMap)), portraitMapRect);
    expect(tester.getCenter(crosshair), portraitCrosshair);
    await tester.tap(find.byKey(const Key('point_info_close')));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1024, 640);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(MapLibreMap)), landscapeMapRect);
    expect(tester.getCenter(crosshair), landscapeCrosshair);
    expect(tester.state(find.byType(MapLibreMap)), same(map));
  });

  testWidgets('information stays open on map gestures and ignores stale terrain for a previous point', (tester) async {
    tester.view.physicalSize = const Size(1024, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpShell(tester, theme: AppTheme.light, mockMap: true);
    const first = LatLng(52.52, 13.405), next = LatLng(52.53, 13.405);
    final point = ValueNotifier<LatLng?>(first);
    addTearDown(point.dispose);
    final oldTerrain = Completer<TerrainSample>(), newTerrain = Completer<TerrainSample>();
    const channel = MethodChannel('sabyrmap/map');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => call.method == 'getMagneticField'
        ? {'declination': 4.4, 'strength': 50123.8} : null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    showPointInfoSheet(tester.element(find.byType(MapScreen)), point: first, pointSource: point,
        sk42: false, additionalCoordinateSystem: 'sk42',
        terrainAt: (p) => p == first ? oldTerrain.future : newTerrain.future);
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(150, 200), const Offset(50, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('point_info_panel')), findsOneWidget);
    point.value = next;
    await tester.pump(const Duration(milliseconds: 200));
    newTerrain.complete(const TerrainSample(elevationMeters: 200, slopePercent: 3));
    await pumpUntil(tester, find.text('200 м'));
    expect(find.textContaining('52.530000'), findsOneWidget);
    expect(find.text('200 м'), findsOneWidget);
    oldTerrain.complete(const TerrainSample(elevationMeters: 99, slopePercent: 1));
    await tester.pumpAndSettle();
    expect(find.text('200 м'), findsOneWidget);
    expect(find.text('99 м'), findsNothing);
    await tester.tap(find.byKey(const Key('point_info_close')));
    await tester.pumpAndSettle();
    point.value = first;
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('point_info_panel')), findsNothing);
  });

  const navKeys = ['nav_settings', 'nav_map', 'nav_waypoints', 'nav_positioning', 'nav_compass'];
  const panelKeys = ['settings_panel', 'maps_panel', 'waypoints_panel', 'positioning_panel', 'orientation_panel'];

  // Index of the destination showing the selection indicator, or null.
  int? selectedIndex(WidgetTester tester) {
    final selected = [
      for (var i = 0; i < navKeys.length; i++)
        if (find
            .descendant(of: find.byKey(Key(navKeys[i])), matching: find.byKey(const Key('nav_indicator')))
            .evaluate()
            .isNotEmpty)
          i,
    ];
    expect(selected.length, lessThanOrEqualTo(1));
    return selected.isEmpty ? null : selected.single;
  }

  Future<void> tapNav(WidgetTester tester, int index) async {
    await tester.tap(find.byKey(Key(navKeys[index])));
    await tester.pumpAndSettle();
  }

  for (final viewport in [const Size(640, 1024), const Size(1024, 640)]) {
    testWidgets('trip computer docks next to the existing map at $viewport', (tester) async {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      for (var id = 0; id < 64; id++) {
        final channel = MethodChannel('plugins.flutter.io/maplibre_gl_$id');
        messenger.setMockMethodCallHandler(channel, (_) async => null);
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      }
      final location = FakeLocationSource();
      addTearDown(location.dispose);
      await pumpShell(tester, location: location);
      final map = tester.element(find.byType(MapScreen));
      final tripPanel = find.byKey(const Key('trip_computer_panel'));
      await tapNav(tester, 3);
      await tester.tap(find.text('Путевой компьютер'));
      await tester.pumpAndSettle();
      expect(tester.element(find.byType(MapScreen)), same(map));
      final rect = tester.getRect(tripPanel);
      expect(rect.right, viewport.width);
      expect(rect.bottom, viewport.height);
      if (viewport.width > viewport.height) {
        expect(rect.width, closeTo(viewport.width * .40, .01));
      } else {
        expect(rect.height, closeTo(viewport.height * .30, .01));
      }
      expect(location.lastDistanceFilterMeters, 0);
      location.emit(const TrackPoint(lat: 48, lng: 37, speedMetersPerSecond: 2.5));
      await tester.pumpAndSettle();
      expect(find.text('9.0 км/ч'), findsOneWidget);
      await tester.tap(find.text('Пройдено'));
      await tester.pump();
      expect(find.text('Записать трек'), findsOneWidget);
      await tester.tap(find.text('Записать трек'));
      await tester.pumpAndSettle();
      location.emit(const TrackPoint(lat: 48, lng: 37, elevationMeters: 80));
      location.emit(const TrackPoint(lat: 48.001, lng: 37, elevationMeters: 92));
      await tester.pumpAndSettle();
      expect(find.text('Расстояние'), findsOneWidget);
      expect(find.text('111 м'), findsOneWidget);
      await tester.tap(find.text('Профиль'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('details_profile_preview')), findsOneWidget);
      await tester.tap(find.byTooltip('Закрыть'));
      await tester.pumpAndSettle();
      expect(tripPanel, findsNothing);
      expect(tester.element(find.byType(MapScreen)), same(map));

      final gestures = tester.widget<MapTouchTransform>(find.byType(MapTouchTransform));
      gestures.onTripComputerSwipe!(true);
      await tester.pumpAndSettle();
      expect(tripPanel, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tripPanel, findsNothing);
    });
  }

  testWidgets('starts on the map with no tab selected and no panel', (tester) async {
    await pumpShell(tester);

    expect(find.byType(MapScreen), findsOneWidget);
    expect(selectedIndex(tester), isNull);
    for (final key in panelKeys) {
      expect(find.byKey(Key(key)), findsNothing);
    }
  });

  testWidgets('each icon opens its own panel over the map, arrow under that icon', (tester) async {
    await pumpShell(tester);

    for (var i = 0; i < navKeys.length; i++) {
      await tapNav(tester, i);
      expect(selectedIndex(tester), i);
      expect(find.byKey(Key(panelKeys[i])), findsOneWidget);
      expect(find.byType(MapScreen), findsOneWidget);

      final icon = find.descendant(of: find.byKey(Key(navKeys[i])), matching: find.byType(SvgPicture));
      final arrow = find.byKey(const Key('menu_panel_arrow'));
      expect(tester.getCenter(arrow).dx, tester.getCenter(icon).dx);
      expect(tester.getBottomLeft(arrow).dy, tester.getTopLeft(find.byKey(const Key('bottom_nav'))).dy);
    }
  });

  testWidgets('settings action collapses menu and the remaining icon restores it', (tester) async {
    await pumpShell(tester);
    await tapNav(tester, 0);
    final mapButtonX = tester.getCenter(find.byKey(const Key('nav_map'))).dx;
    await tester.tap(find.text('Скрыть кнопки меню'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    final movingButtonX = tester.getCenter(find.byKey(const Key('nav_map'))).dx;
    expect(movingButtonX, lessThan(mapButtonX));
    expect(movingButtonX, greaterThan(tester.getCenter(find.byKey(const Key('nav_settings'))).dx));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('settings_panel')), findsNothing);
    expect(find.byKey(const Key('nav_settings')), findsOneWidget);
    for (final key in navKeys.skip(1)) {
      expect(find.byKey(Key(key)), findsNothing);
    }
    expect(tester.getSize(find.byKey(const Key('bottom_nav'))).width, 50);

    await tester.tap(find.byKey(const Key('nav_settings')));
    await tester.pumpAndSettle();
    for (final key in navKeys) {
      expect(find.byKey(Key(key)), findsOneWidget);
    }
    expect(find.byKey(const Key('settings_panel')), findsNothing);
    await tapNav(tester, 1);
    expect(find.byKey(const Key('maps_panel')), findsOneWidget);
  });

  testWidgets('screen lock requires a volume hold and hides its hint after ten seconds', (tester) async {
    await pumpShell(tester);
    await tapNav(tester, 0);
    await tester.tap(find.text('Блокировка экрана'));
    await tester.pump();

    expect(find.byKey(const Key('screen_lock_barrier')), findsOneWidget);
    expect(find.byKey(const Key('screen_locked_icon')), findsOneWidget);
    expect(find.byKey(const Key('screen_lock_hint')), findsOneWidget);
    expect(find.byKey(const Key('bottom_nav')), findsNothing);
    expect(find.byType(MapLibreMap), findsOneWidget);

    await tester.tap(find.byKey(const Key('screen_locked_icon')), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 9));
    expect(find.byKey(const Key('screen_lock_barrier')), findsOneWidget);
    expect(find.byKey(const Key('screen_lock_hint')), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('screen_lock_hint')), findsNothing);

    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'sabyrmap/screen_lock',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('toggle')),
      (_) {},
    );
    await tester.pump();
    expect(find.byKey(const Key('screen_lock_barrier')), findsNothing);
    expect(find.byKey(const Key('bottom_nav')), findsOneWidget);
  });

  testWidgets('holding settings collapses navigation without locking the map', (tester) async {
    await pumpShell(tester);
    await tester.longPress(find.byKey(const Key('nav_settings')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('screen_lock_barrier')), findsNothing);
    expect(find.byKey(const Key('settings_panel')), findsNothing);
    expect(find.byKey(const Key('nav_settings')), findsOneWidget);
    expect(find.byKey(const Key('nav_map')), findsNothing);

    await tester.tap(find.byKey(const Key('nav_settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nav_map')), findsOneWidget);
    await tester.tap(find.byKey(const Key('nav_settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings_panel')), findsOneWidget);
  });

  testWidgets('phone settings cover the screen while keeping the map mounted', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpShell(tester);
    await tapNav(tester, 0);
    final menu = find.byKey(const Key('settings_panel'));
    await tester.tap(find.descendant(of: menu, matching: find.text('Настройки')));
    await tester.pump();
    expect(find.byKey(const Key('settings_overlay')), findsOneWidget);
    expect(find.byKey(const Key('bottom_nav')), findsNothing);
    expect(find.byType(MapLibreMap), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings_close')));
    await tester.pump();
    expect(find.byKey(const Key('bottom_nav')), findsOneWidget);
  });

  testWidgets('settings menu opens a non-modal overlay over the same map', (tester) async {
    await pumpShell(tester);
    final map = tester.element(find.byType(MapLibreMap));
    await tapNav(tester, 0);
    final menu = find.byKey(const Key('settings_panel'));
    await tester.tap(find.descendant(of: menu, matching: find.text('Настройки')));
    await tester.pump();
    expect(find.byKey(const Key('settings_panel')), findsNothing);
    expect(find.byKey(const Key('settings_overlay')), findsOneWidget);
    expect(tester.element(find.byType(MapLibreMap)), same(map));
  });

  testWidgets('options header gear opens settings while keeping the map mounted', (tester) async {
    await pumpShell(tester);
    final map = tester.element(find.byType(MapLibreMap));
    await tapNav(tester, 0);
    await tester.tap(find.byKey(const Key('menu_section_settings_ОПЦИИ')));
    await tester.pump();

    expect(find.byKey(const Key('settings_panel')), findsNothing);
    expect(find.byKey(const Key('settings_overlay')), findsOneWidget);
    expect(tester.element(find.byType(MapLibreMap)), same(map));
  });

  testWidgets('tapping the same icon again closes the panel', (tester) async {
    await pumpShell(tester);
    await tapNav(tester, 1);
    await tapNav(tester, 1);

    expect(find.byKey(const Key('maps_panel')), findsNothing);
    expect(selectedIndex(tester), isNull);
  });

  testWidgets('tapping the map closes the panel', (tester) async {
    await pumpShell(tester);
    await tapNav(tester, 2);

    await tester.tapAt(const Offset(300, 60));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('waypoints_panel')), findsNothing);
    expect(selectedIndex(tester), isNull);
  });

  testWidgets('another icon switches panels', (tester) async {
    await pumpShell(tester);
    await tapNav(tester, 0);
    await tapNav(tester, 4);

    expect(find.byKey(const Key('settings_panel')), findsNothing);
    expect(find.byKey(const Key('orientation_panel')), findsOneWidget);
    expect(selectedIndex(tester), 4);
  });

  testWidgets('compass icon is labelled Ориентирование', (tester) async {
    await pumpShell(tester);

    expect(find.bySemanticsLabel('Ориентирование'), findsOneWidget);
  });

  testWidgets('bottom nav is a 250x60 panel 5 dp from the left edge, icons 40 dp at a 10 dp gap', (tester) async {
    await pumpShell(tester);

    final bar = find.byKey(const Key('bottom_nav'));
    expect(tester.getSize(bar), const Size(250, 60));
    expect(tester.getTopLeft(bar).dx, 5);

    for (var i = 0; i < navKeys.length; i++) {
      final icon = find.descendant(of: find.byKey(Key(navKeys[i])), matching: find.byType(SvgPicture));
      expect(tester.getSize(icon), const Size(40, 40));
      expect(tester.getTopLeft(icon).dx, 10 + i * 50.0);
      expect(tester.getCenter(icon).dy, tester.getCenter(bar).dy);
    }
  });

  testWidgets('bottom nav defaults to no transparency and the body extends under it', (tester) async {
    await pumpShell(tester);

    final decoration = tester.widget<Container>(find.byKey(const Key('bottom_nav'))).decoration! as BoxDecoration;
    expect(decoration.color!.a, 1);
    expect(tester.widget<Scaffold>(find.byType(Scaffold).first).extendBody, isTrue);
  });

  testWidgets('selection indicator is 48 dp wide with a 6 dp bottom inset', (tester) async {
    await pumpShell(tester);
    await tapNav(tester, 1);

    final indicator = tester.getRect(find.byKey(const Key('nav_indicator')));
    final button = tester.getRect(find.byKey(const Key('nav_map')));
    expect(indicator.width, 48);
    expect(indicator.top, button.top);
    expect(button.bottom - indicator.bottom, 6);
  });

  testWidgets('exit confirmation only appears on map and handles both answers', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final file = File('${fixture.root.path}/confirm_exit.json');
    final settings = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    await tester.runAsync(settings.initialize);
    await tester.runAsync(() => settings.update((s) => s.copyWith(display: s.display.copyWith(confirmExit: true))));
    addTearDown(settings.dispose);
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpShell(tester, settings: settings);

    await tapNav(tester, 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('maps_panel')), findsNothing);
    expect(find.text('Выйти из приложения?'), findsNothing);

    final container = ProviderScope.containerOf(tester.element(find.byType(HomeShell)));
    container.read(settingsOverlayProvider.notifier).open();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(container.read(settingsOverlayProvider), isFalse);
    expect(find.text('Выйти из приложения?'), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Выйти из приложения?'), findsOneWidget);
    await tester.tap(find.text('НЕТ'));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'SystemNavigator.pop'), isEmpty);
    expect(find.byType(MapScreen), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('ДА'));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'SystemNavigator.pop'), hasLength(1));
  });

  testWidgets('system back closes an open panel instead of leaving the app', (tester) async {
    await pumpShell(tester);
    await tapNav(tester, 1);

    final handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(handled, isTrue);
    expect(find.byKey(const Key('maps_panel')), findsNothing);
    expect(find.byType(MapScreen), findsOneWidget);
  });

  testWidgets('panel and arrow respect a left system inset in landscape', (tester) async {
    tester.view.physicalSize = const Size(2400, 1080);
    tester.view.devicePixelRatio = 2.625;
    tester.view.padding = const FakeViewPadding(left: 126);
    addTearDown(tester.view.reset);
    await pumpShell(tester);
    await tapNav(tester, 3);

    final icon = find.descendant(of: find.byKey(const Key('nav_positioning')), matching: find.byType(SvgPicture));
    expect(tester.getCenter(find.byKey(const Key('menu_panel_arrow'))).dx, tester.getCenter(icon).dx);
    expect(tester.getTopLeft(find.byKey(const Key('menu_panel_card'))).dx, 126 / 2.625 + 5);
    expect(tester.takeException(), isNull);
  });

  for (final viewport in [const Size(360, 640), const Size(1024, 640)]) {
    testWidgets('restyled menu and its popup fit and align at $viewport', (tester) async {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      for (var id = 0; id < 64; id++) {
        final channel = MethodChannel('plugins.flutter.io/maplibre_gl_$id');
        messenger.setMockMethodCallHandler(channel, (_) async => null);
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      }
      SharedPreferences.setMockInitialValues({});
      final service = SettingsService(
        file: () async => File('${fixture.root.path}/settings.json'),
        preferences: SharedPreferences.getInstance,
      );
      addTearDown(service.dispose);
      await tester.runAsync(service.initialize);
      await pumpShell(tester, settings: service);

      final nav = find.byKey(const Key('bottom_nav'));
      final zoomIn = find.byKey(const Key('zoom_in_button'));
      final zoomOut = find.byKey(const Key('zoom_out_button'));
      final baseZoomSize = tester.getSize(zoomIn).width;
      expect(baseZoomSize, MapRoundButton.defaultSize);
      expect(tester.getRect(nav).left, 5);
      final settingsIcon = find.descendant(of: find.byKey(const Key('nav_settings')), matching: find.byType(AppIcon));
      final iconColor = tester.widget<AppIcon>(settingsIcon).color;
      expect(iconColor, isNot(Colors.white));
      expect(tester.widget<AppIcon>(settingsIcon).outlineColor, isNull);

      const style = MenuBarStyle(position: 1, size: 6, transparency: 6, rounding: 0);
      await tester.runAsync(
        () => service.update(
          (config) => config.copyWith(display: config.display.copyWith(menuBarStyle: style.copyWith(transparency: 5))),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<AppIcon>(settingsIcon).color, iconColor);
      expect(tester.widget<AppIcon>(settingsIcon).outlineColor, isNull);

      await tester.runAsync(
        () => service.update((config) => config.copyWith(display: config.display.copyWith(menuBarStyle: style))),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(nav).right, viewport.width - 5);
      expect(tester.getSize(nav).width, greaterThan(250));
      final tray = tester.widget<Container>(nav);
      final background = tray.decoration as BoxDecoration;
      expect(background.color!.a, 0);
      expect(background.borderRadius, BorderRadius.zero);
      expect(tray.foregroundDecoration, isNull);
      expect(tester.widget<AppIcon>(settingsIcon).color, Colors.white);
      expect(tester.widget<AppIcon>(settingsIcon).outlineColor?.a, closeTo(.9, .001));
      expect(tester.getSize(zoomIn).width, closeTo(baseZoomSize * style.scale, .001));
      expect(tester.getSize(zoomOut), tester.getSize(zoomIn));
      final zoomMaterial = find.descendant(of: zoomIn, matching: find.byType(Material)).first;
      expect(tester.widget<Material>(zoomMaterial).color, Colors.white);
      expect(tester.getRect(zoomOut).bottom, lessThan(tester.getRect(nav).top));

      final centers = [for (final key in navKeys) tester.getCenter(find.byKey(Key(key))).dx];
      expect(centers, orderedEquals([...centers]..sort((a, b) => b.compareTo(a))));
      for (var i = 0; i < navKeys.length; i++) {
        await tapNav(tester, i);
        expect(find.byKey(Key(panelKeys[i])), findsOneWidget);
        final arrow = find.byKey(const Key('menu_panel_arrow'));
        expect(tester.getCenter(arrow).dx, closeTo(centers[i], .001));
        await tapNav(tester, i);
      }
      await tapNav(tester, 0);
      BorderRadiusGeometry? indicatorRadius() {
        final indicator = tester.widget<Container>(find.byKey(const Key('nav_indicator')));
        return (indicator.decoration as BoxDecoration).borderRadius;
      }

      final initialRadius = indicatorRadius();
      expect(initialRadius, const BorderRadius.vertical(bottom: Radius.circular(12)));
      final rounded = style.copyWith(rounding: MenuBarStyle.steps);
      await tester.runAsync(
        () => service.update((config) => config.copyWith(display: config.display.copyWith(menuBarStyle: rounded))),
      );
      await tester.pumpAndSettle();
      final roundedBackground = tester.widget<Container>(nav).decoration as BoxDecoration;
      expect(roundedBackground.borderRadius, BorderRadius.circular(rounded.cornerRadius));
      expect(indicatorRadius(), initialRadius);

      await tester.tap(find.text('Скрыть кнопки меню'));
      await tester.pumpAndSettle();
      expect(tester.getRect(nav).right, viewport.width - 5);
      expect(tester.getCenter(settingsIcon).dx, closeTo(centers.first, .001));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('«Позиционирование» shows the geo-target icon', (tester) async {
    await pumpShell(tester);
    final picture = tester.widget<SvgPicture>(
      find.descendant(of: find.byKey(const Key('nav_positioning')), matching: find.byType(SvgPicture)),
    );
    expect((picture.bytesLoader as SvgAssetLoader).assetName, AppIcons.geoTarget);
  });

  testWidgets('opening a nav panel closes the crosshair card', (tester) async {
    await pumpShell(tester);
    await tester.tapAt(tester.getCenter(find.byType(MapLibreMap)));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('crosshair_menu')), findsOneWidget);

    await tapNav(tester, 1);
    expect(find.byKey(const Key('crosshair_menu')), findsNothing);
  });

  testWidgets('while a set is drawn its panel sits at the bottom edge and the nav goes above it', (tester) async {
    await pumpShell(tester);
    final screen = tester.getSize(find.byType(HomeShell));
    final navBottom = tester.getBottomLeft(find.byKey(const Key('bottom_nav'))).dy;

    fixture.services.editMode.startNew(LandmarkType.set);
    await tester.pump();
    await tester.pump();
    final panel = find.byKey(const Key('set_panel'));
    expect(panel, findsOneWidget);
    expect(tester.getBottomLeft(panel).dy, screen.height);
    expect(find.byKey(const Key('nav_map')), findsOneWidget);
    expect(
      tester.getBottomLeft(find.byKey(const Key('bottom_nav'))).dy,
      lessThanOrEqualTo(tester.getTopLeft(panel).dy),
    );

    fixture.services.editMode.close();
    await tester.pump();
    await tester.pump();
    expect(tester.getBottomLeft(find.byKey(const Key('bottom_nav'))).dy, navBottom);
  });

  for (final viewport in [const Size(374, 800), const Size(640, 360), const Size(1024, 640)]) {
    for (final mode in MeasureMode.values) {
      testWidgets('measurement $mode controls remain above the navigation at $viewport', (tester) async {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpShell(tester, theme: AppTheme.light);
        final nav = find.byKey(const Key('bottom_nav'));
        final originalBottom = tester.getBottomLeft(nav).dy;
        final controller = fixture.services.measureController;
        await controller.start(mode, withElevation(const LandmarkLocation(latitude: 10.5, longitude: 10.5), 0), name: 'QA measurement');
        await controller.addPosition(withElevation(const LandmarkLocation(latitude: 10.51, longitude: 10.5), 100));
        await tester.pump(); await tester.pump(); await tester.pumpAndSettle();
        final panel = find.byKey(const Key('measurement_panel'));
        expect(find.byKey(const Key('zoom_in_button')), findsOneWidget);
        expect(find.byKey(const Key('zoom_out_button')), findsOneWidget);
        expect(tester.getBottomLeft(nav).dy, lessThanOrEqualTo(tester.getTopLeft(panel).dy));
        expect(tester.getRect(find.byKey(const Key('nav_positioning'))).overlaps(tester.getRect(find.byKey(const Key('measurement_position')))), isFalse);
        if (mode == MeasureMode.distance) {
          expect(find.byKey(const Key('measurement_help')), findsOneWidget);
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(find.byKey(const Key('measurement_close')));
        }
        await tester.pump(); await tester.pump(); await tester.pumpAndSettle();
        expect(panel, findsNothing);
        expect(controller.state.points, hasLength(2));
        expect(tester.getBottomLeft(nav).dy, originalBottom);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('«Метки на экране» opens with the main menu above it; a tab there closes the sheet and opens the tab', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpShell(tester);
    await tester.tap(find.byKey(const Key('nav_waypoints')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Метки на экране'));
    await tester.pumpAndSettle();

    // Меню одно — над шторкой (внизу его нет), шторка у нижнего края.
    final sheetNav = find.byKey(const Key('bottom_nav'));
    expect(sheetNav, findsOneWidget);
    final panelTop = tester.getTopLeft(find.byType(OnScreenLandmarksPanel)).dy;
    expect(tester.getBottomLeft(sheetNav.last).dy, lessThanOrEqualTo(panelTop));
    // Кнопки «+» и «−» — тоже только над шторкой.
    final zoomIn = find.byKey(const Key('zoom_in_button'));
    expect(zoomIn, findsOneWidget);
    expect(tester.getBottomLeft(zoomIn).dy, lessThanOrEqualTo(panelTop));

    await tester.tap(find.descendant(of: sheetNav.last, matching: find.byKey(const Key('nav_map'))));
    await tester.pumpAndSettle();
    expect(find.byType(OnScreenLandmarksPanel), findsNothing);
    expect(find.byKey(const Key('maps_panel')), findsOneWidget);
  });

  testWidgets('«Метки на экране» docks on the right in landscape without resizing the map', (tester) async {
    const viewport = Size(1024, 640);
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpShell(tester);
    final map = find.byKey(const Key('home_map_viewport'));
    final mapRect = tester.getRect(map);
    await tapNav(tester, 2);
    await tester.tap(find.text('Метки на экране'));
    await tester.pumpAndSettle();
    final panel = find.byType(OnScreenLandmarksPanel);
    final rect = tester.getRect(panel);
    expect(rect.left, greaterThanOrEqualTo(viewport.width / 2));
    expect(rect.right, viewport.width);
    expect(rect.top, 0);
    expect(tester.getRect(map), mapRect);
    await tester.dragFrom(const Offset(200, 80), const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
  });

  testWidgets('removing a mark from the on-screen list leaves the panel and the file intact', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform_views, null));
    for (var id = 0; id < 64; id++) {
      final channel = MethodChannel('plugins.flutter.io/maplibre_gl_$id');
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
    final path = (await tester.runAsync(() => createWaypoint(fixture.services, 'Точка', fixture.paths.landmarks)))!;
    await pumpShell(tester);
    await tapNav(tester, 2);
    await tester.tap(find.text('Метки на экране'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Точка'));
    final menu = find.byKey(const Key('on_screen_item_menu'));
    await pumpUntil(tester, menu);
    expect(menu, findsOneWidget);
    await tester.tap(find.byKey(const Key('item_menu_remove_from_screen')));
    await tester.pumpAndSettle();
    expect(find.byType(OnScreenLandmarksPanel), findsOneWidget);
    expect(find.text('Точка'), findsNothing);
    expect(fixture.services.onScreen.isOnScreen(path), isFalse);
    expect(File(path).existsSync(), isTrue);
    await tester.tap(find.byKey(const Key('on_screen_close')));
    await tester.pumpAndSettle();
    expect(find.byType(OnScreenLandmarksPanel), findsNothing);
    expect(find.byType(HomeShell), findsOneWidget);
  });

  testWidgets('any touch on the map closes a map sheet and a menu panel — a drag too, not only a tap', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.byKey(const Key('nav_waypoints')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Метки на экране'));
    await tester.pumpAndSettle();
    expect(find.byType(OnScreenLandmarksPanel), findsOneWidget);

    // Шторка немодальная: касание карты над ней доходит до карты и
    // закрывает шторку.
    await tester.dragFrom(const Offset(200, 80), const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(find.byType(OnScreenLandmarksPanel), findsNothing);
    expect(find.byKey(const Key('bottom_nav')), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav_map')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('maps_panel')), findsOneWidget);
    await tester.dragFrom(const Offset(300, 60), const Offset(80, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('maps_panel')), findsNothing);
  });

  testWidgets('a rotated map shows the compass with a lock; a tap turns the map north instead of opening the menu', (
    tester,
  ) async {
    await pumpShell(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(HomeShell)));
    expect(find.byKey(const Key('nav_compass_lock')), findsNothing);

    var northUps = 0;
    container.read(mapBearingProvider.notifier)
      ..attach(() => northUps++)
      ..update(37);
    await tester.pump();
    expect(find.byKey(const Key('nav_compass_lock')), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav_compass')));
    await tester.pumpAndSettle();
    expect(northUps, 1);
    expect(find.byKey(const Key('orientation_panel')), findsNothing);

    container.read(mapBearingProvider.notifier).update(0.2);
    await tester.pump();
    expect(find.byKey(const Key('nav_compass_lock')), findsNothing);
    await tester.tap(find.byKey(const Key('nav_compass')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('orientation_panel')), findsOneWidget);
  });

  for (final viewport in [const Size(640, 1024), const Size(1024, 640)]) {
    testWidgets('«Карты на экране» preserves map bounds and crosshair on open and close at $viewport', (tester) async {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpShell(tester, theme: AppTheme.light);
      final map = find.byType(MapLibreMap);
      final mapState = tester.state(map);
      final mapRect = tester.getRect(map);
      final crosshair = find.byKey(const Key('map_crosshair'));
      final center = tester.getCenter(crosshair);
      await tester.tap(find.byKey(const Key('nav_map')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Карты на экране'));
      await tester.pumpAndSettle();
      expect(find.byType(LayersPanel), findsOneWidget);
      final panel = tester.getRect(find.byKey(const Key('on_screen_layers_panel')));
      if (viewport.width > viewport.height) {
        expect(panel, Rect.fromLTWH(viewport.width / 2, 0, viewport.width / 2, viewport.height));
      } else {
        expect(panel.left, 0);
        expect(panel.right, viewport.width);
        expect(panel.bottom, viewport.height);
      }
      expect(tester.getRect(map), mapRect);
      expect(tester.getCenter(crosshair), center);
      expect(tester.state(map), same(mapState));
      await tester.tap(find.byKey(const Key('layer_menu_world')));
      await tester.pumpAndSettle();
      expect(find.text('Детали'), findsOneWidget);
      expect(tester.getRect(map), mapRect);
      expect(tester.getCenter(crosshair), center);
      await tester.tap(find.byKey(const Key('layer_menu_cancel')));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(const Key('on_screen_layers_panel'))), panel);
      await tester.tap(find.byKey(const Key('layers_header_close')));
      await tester.pumpAndSettle();
      expect(find.byType(LayersPanel), findsNothing);
      expect(tester.getRect(map), mapRect);
      expect(tester.getCenter(crosshair), center);
      expect(tester.state(map), same(mapState));
    });
  }

  testWidgets('every sheet over the map is non-modal: «Карты на экране» too closes on a map drag', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.byKey(const Key('nav_map')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Карты на экране'));
    await tester.pumpAndSettle();
    expect(find.byType(LayersPanel), findsOneWidget);
    // Барьер только у самого экрана — у шторки своего нет: карта под ней
    // принимает касания.
    expect(find.byType(ModalBarrier), findsOneWidget);
    await tester.dragFrom(const Offset(200, 80), const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(find.byType(LayersPanel), findsNothing);
  });
  for (final viewport in [const Size(640, 1024), const Size(1024, 640), const Size(360, 800), const Size(800, 360)]) {
    testWidgets('opacity uses the full width and temporarily compacts navigation at $viewport', (tester) async {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpShell(tester, theme: AppTheme.light);
      await tester.pumpAndSettle();
      final map = find.byType(MapLibreMap);
      final beforeMap = tester.getRect(map);
      final crosshair = find.byKey(const Key('map_crosshair'));
      final beforeCenter = tester.getCenter(crosshair);
      final beforeNav = tester.getRect(find.byKey(const Key('bottom_nav')));
      LayerOpacitySheet.show(tester.element(find.byType(MapScreen)), MapStateNotifier.worldKey);
      await tester.pumpAndSettle();
      final panel = tester.getRect(find.byKey(const Key('opacity_panel')));
      expect(panel.left, 0);
      expect(panel.right, viewport.width);
      expect(panel.bottom, viewport.height);
      expect(panel.height, 100);
      expect(find.byKey(const Key('nav_map')), findsNothing);
      expect(find.byKey(const Key('nav_waypoints')), findsNothing);
      expect(find.byKey(const Key('nav_positioning')), findsNothing);
      expect(find.byKey(const Key('nav_settings')), findsOneWidget);
      expect(find.byKey(const Key('nav_compass')), findsOneWidget);
      final nav = tester.getRect(find.byKey(const Key('bottom_nav')));
      expect(nav.width, beforeNav.width * 2 / 5);
      expect(nav.bottom, panel.top - 4);
      final zoomOut = find.byKey(const Key('zoom_out_button'));
      expect(zoomOut, findsOneWidget);
      expect(tester.getRect(zoomOut).bottom, lessThanOrEqualTo(panel.top - 8));
      expect(tester.getRect(map), beforeMap);
      expect(tester.getCenter(crosshair), beforeCenter);
      await tester.tap(find.byKey(const Key('opacity_done')));
      await tester.pumpAndSettle();
      expect(find.byType(LayerOpacitySheet), findsNothing);
      expect(find.byKey(const Key('nav_map')), findsOneWidget);
      expect(tester.getRect(find.byKey(const Key('bottom_nav'))), beforeNav);
      expect(tester.getRect(map), beforeMap);
      expect(tester.getCenter(crosshair), beforeCenter);
    });
  }

  testWidgets('opacity and compact navigation move together during open and close', (tester) async {
    tester.view.physicalSize = const Size(1024, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpShell(tester, theme: AppTheme.light);
    await tester.pumpAndSettle();
    LayerOpacitySheet.show(tester.element(find.byType(MapScreen)), MapStateNotifier.worldKey);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final panel = find.byKey(const Key('opacity_panel'));
    final nav = find.byKey(const Key('bottom_nav'));
    expect(tester.getRect(nav).bottom, closeTo(tester.getRect(panel).top - 4, .5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('opacity_done')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.getRect(nav).bottom, closeTo(tester.getRect(panel).top - 4, .5));
    expect(find.byKey(const Key('nav_map')), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(LayerOpacitySheet), findsNothing);
    expect(find.byKey(const Key('nav_map')), findsOneWidget);
  });

}
