import 'dart:async';
import 'dart:convert';
import 'package:app/app/landmark_services_provider.dart';
import 'package:app/landmarks/models/landmark_metadata.dart';
import 'package:app/landmarks/models/landmark_type.dart';
import 'package:app/landmarks/models/landmark_location.dart';
import 'package:app/navigation/measure/measure_state.dart';
import 'package:app/map/map_crosshair.dart';
import 'package:app/map/routing/auto_routing_controller.dart';
import 'package:app/map/map_focus.dart';
import 'package:app/home/home_nav_scope.dart';
import 'package:app/map/map_overlays.dart';
import 'package:app/map/map_screen.dart';
import 'package:app/map/map_target.dart';
import 'package:app/map/map_touch_transform.dart';
import 'package:app/menu/menu_toggles.dart';
import 'package:app/settings/settings_model.dart';
import 'package:app/settings/settings_service.dart';
import 'package:app/settings/settings_screen.dart';
import 'package:app/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';
import 'package:app/tracks/track_models.dart';
import 'package:app/tracks/track_recording_controller.dart';
import 'package:app/waypoints/waypoint_edits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../landmarks/services/fixture.dart';
import '../tracks/fake_location_source.dart';

class _NoopTogglesStore implements MenuTogglesStore {
  @override
  Future<Map<String, bool>> load() async => {};
  @override
  Future<void> save(Map<String, bool> values) async {}
}

class _RecordingWaypointEdits extends WaypointEdits {
  _RecordingWaypointEdits(super.services);

  final points = <LatLng>[];
  final metadata = <Map<String, Object>>[];
  Completer<String>? pending;

  @override
  Future<String> create({
    required String name,
    required String type,
    required String note,
    required String? color,
    required double lat,
    required double lng,
    String? iconFileName,
    String? folder,
    Map<String, Object> extra = const {},
  }) async {
    points.add(LatLng(lat, lng));
    metadata.add(extra);
    return pending?.future ?? '/waypoint.wpt';
  }
}

// riverpod 3.x's `Override` type isn't part of the package's public export
// surface (package:riverpod/riverpod.dart and package:flutter_riverpod
// don't `show` it), so this helper can't name it as an explicit return
// type the way earlier riverpod versions allowed. Returning the list
// literal without an explicit annotation lets the compiler infer it as
// `List<Override>` from the `.overrideWithValue()` calls inside, which is
// assignable everywhere `ProviderContainer`/`ProviderScope` expect one.
// Метки карты — из индекса настоящих сервисов во временной папке.
late ServicesFixture _fixture;
late SettingsService _testSettings;

_baseOverrides() {
  return [
    menuTogglesStoreProvider.overrideWithValue(_NoopTogglesStore()),
    settingsServiceProvider.overrideWithValue(_testSettings),
    landmarkServicesProvider.overrideWithValue(_fixture.services),
    onScreenRegistryProvider.overrideWithValue(_fixture.services.onScreen),
  ];
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _fixture = await ServicesFixture.create();
    _testSettings = SettingsService(
      file: () async => File('${_fixture.root.path}/settings.json'),
      preferences: SharedPreferences.getInstance,
    );
    await _testSettings.initialize();
  });
  tearDown(() {
    _testSettings.dispose();
    _fixture.root.deleteSync(recursive: true);
  });

  testWidgets('MapScreen builds without throwing', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: _baseOverrides(),
        child: MaterialApp(theme: AppTheme.light, home: const MapScreen()),
      ),
    );
    await tester.pump();

    expect(find.byType(MapScreen), findsOneWidget);
  });

  Offset screenCenter(WidgetTester tester) => tester.getCenter(find.byType(MapLibreMap));

  Future<ProviderContainer> pumpMap(
    WidgetTester tester, {
    WaypointEdits? waypointEdits,
    MarkerGroupFolders? markerFolders,
    bool enableAutoRouting = false,
  }) async {
    final container = ProviderContainer(
      overrides: [
        ..._baseOverrides(),
        if (enableAutoRouting) autoRoutingEnabledProvider.overrideWithValue(true),
        if (waypointEdits != null) waypointEditsProvider.overrideWithValue(waypointEdits),
        if (markerFolders != null) markerGroupFoldersProvider.overrideWithValue(markerFolders),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const MapScreen()),
      ),
    );
    await tester.pump();
    return container;
  }

  testWidgets('the mounted map applies pinch, rotation and perspective settings independently', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform_views, null));
    for (var id = 0; id < 32; id++) {
      final channel = MethodChannel('plugins.flutter.io/maplibre_gl_$id');
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
    await pumpMap(tester);
    final gestures = find.byType(MapTouchTransform);
    expect(tester.widget<MapTouchTransform>(gestures).pinchZoomEnabled, isTrue);
    await tester.runAsync(
      () => _testSettings.update((s) => s.copyWith(display: s.display.copyWith(pinchZoomEnabled: false))),
    );
    await tester.pump();
    final updated = tester.widget<MapTouchTransform>(gestures);
    expect(updated.pinchZoomEnabled, isFalse);
    expect(updated.rotationEnabled, isTrue);
    await tester.runAsync(
      () => _testSettings.update(
        (settings) =>
            settings.copyWith(display: settings.display.copyWith(pinchZoomEnabled: true, rotateGesture: false)),
      ),
    );
    await tester.pump();
    final rotationDisabled = tester.widget<MapTouchTransform>(gestures);
    expect(rotationDisabled.pinchZoomEnabled, isTrue);
    expect(rotationDisabled.rotationEnabled, isFalse);
    expect(rotationDisabled.perspectiveEnabled, isTrue);
    await tester.runAsync(
      () => _testSettings.update(
        (settings) =>
            settings.copyWith(display: settings.display.copyWith(rotateGesture: true, perspectiveEnabled: false)),
      ),
    );
    await tester.pump();
    final flatMap = tester.widget<MapTouchTransform>(gestures);
    expect(flatMap.pinchZoomEnabled, isTrue);
    expect(flatMap.rotationEnabled, isTrue);
    expect(flatMap.perspectiveEnabled, isFalse);
  });

  for (final size in [const Size(360, 640), const Size(640, 360)]) {
    testWidgets('map zoom buttons and slider can each be shown or hidden at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform_views, null));
      for (var id = 0; id < 32; id++) {
        final channel = MethodChannel('plugins.flutter.io/maplibre_gl_$id');
        messenger.setMockMethodCallHandler(channel, (_) async => null);
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      }
      await pumpMap(tester);
      final buttons = find.byKey(const Key('zoom_in_button'));
      final slider = find.byKey(const Key('map_zoom_slider'));
      for (final (showButtons, showSlider) in [(true, false), (true, true), (false, true), (false, false)]) {
        await tester.runAsync(
          () => _testSettings.update(
            (current) => current.copyWith(
              display: current.display.copyWith(
                zoomControls: ZoomControlSettings(buttons: showButtons, slider: showSlider),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(buttons, showButtons ? findsOneWidget : findsNothing);
        expect(slider, showSlider ? findsOneWidget : findsNothing);
        if (showSlider && showButtons) {
          expect(tester.getCenter(buttons).dy - tester.getCenter(slider).dy, closeTo(160, 0.1));
          final grip = find.byType(MapZoomSlider);
          final state = tester.state(grip);
          tester.widget<MapLibreMap>(find.byType(MapLibreMap)).onCameraMove!(
            const CameraPosition(target: LatLng(48, 38), zoom: 12),
          );
          await tester.pump();
          expect(find.byKey(const Key('map_loading_bar')), findsOneWidget);
          expect(tester.state(grip), same(state));
        } else if (showSlider) {
          expect(size.height - tester.getCenter(slider).dy, closeTo(120, 0.1));
        }
        if (showSlider) expect(tester.getRect(slider).top, greaterThanOrEqualTo(0));
      }
    });
  }

  testWidgets('circular scale follows settings without replacing map or moving crosshair', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform_views, (_) async => null);
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform_views, null),
    );
    for (var id = 0; id < 32; id++) {
      final channel = MethodChannel('plugins.flutter.io/maplibre_gl_$id');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async => null);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    }
    await pumpMap(tester);
    final map = tester.element(find.byType(MapLibreMap));
    final crosshair = tester.getCenter(find.byKey(const Key('map_crosshair')));
    expect(find.byKey(const Key('circular_scale')), findsNothing);

    await tester.runAsync(
      () => _testSettings.update((current) => current.copyWith(display: current.display.copyWith(circularScale: true))),
    );
    await tester.pump();
    expect(find.byKey(const Key('circular_scale')), findsOneWidget);
    expect(tester.element(find.byType(MapLibreMap)), same(map));
    expect(tester.getCenter(find.byKey(const Key('map_crosshair'))), crosshair);

    await tester.runAsync(
      () =>
          _testSettings.update((current) => current.copyWith(display: current.display.copyWith(circularScale: false))),
    );
    await tester.pump();
    expect(find.byKey(const Key('circular_scale')), findsNothing);
    expect(tester.getCenter(find.byKey(const Key('map_crosshair'))), crosshair);
  });

  testWidgets('tablet settings cover the screen while keeping the map mounted', (tester) async {
    final container = await pumpMap(tester);
    final mapBefore = tester.element(find.byType(MapLibreMap));
    container.read(settingsOverlayProvider.notifier).open();
    await tester.pump();
    expect(tester.element(find.byType(MapLibreMap)), same(mapBefore));
    expect(tester.getRect(find.byKey(const Key('settings_overlay'))).size, tester.getSize(find.byType(MapLibreMap)));
    expect(find.byKey(const Key('map_crosshair')), findsNothing);
    await tester.tap(find.byKey(const Key('settings_close')));
    await tester.pump();
    expect(find.byKey(const Key('map_crosshair')), findsOneWidget);
  });

  for (final screenSize in [const Size(390, 844), const Size(844, 390)]) {
    testWidgets('phone settings cover the screen at ${screenSize.width}x${screenSize.height}', (tester) async {
      tester.view.physicalSize = screenSize;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = await pumpMap(tester);
      final map = tester.element(find.byType(MapLibreMap));
      container.read(settingsOverlayProvider.notifier).open();
      await tester.pump();
      final settings = tester.getRect(find.byKey(const Key('settings_overlay')));
      expect(settings.size, screenSize);
      expect(settings.topLeft, Offset.zero);
      expect(tester.element(find.byType(MapLibreMap)), same(map));
      expect(find.byKey(const Key('map_crosshair')), findsNothing);
      expect(tester.widget<Material>(find.byKey(const Key('settings_overlay'))).color, Colors.white);
      await tester.tap(find.byKey(const Key('settings_close')));
      await tester.pump();
      expect(find.byKey(const Key('map_crosshair')), findsOneWidget);
    });
  }

  testWidgets('system back dismisses the phone choice dialog before the settings screen', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = await pumpMap(tester);
    container.read(settingsOverlayProvider.notifier).open();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_distance_unit')),
      80,
      scrollable: find.descendant(of: find.byKey(const Key('settings_list')), matching: find.byType(Scrollable)),
    );
    await tester.ensureVisible(find.byKey(const Key('settings_distance_unit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings_distance_unit')));
    await tester.pump();
    expect(find.byKey(const Key('settings_mobile_dialog')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(const Key('settings_mobile_dialog')), findsNothing);
    expect(find.byKey(const Key('settings_overlay')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(const Key('settings_overlay')), findsNothing);
  });

  testWidgets('crosshair, zoom buttons, no «Метка здесь» button, no long-press wiring', (tester) async {
    await pumpMap(tester);

    expect(find.byKey(const Key('map_crosshair')), findsOneWidget);
    expect(find.byKey(const Key('info_settings_button')), findsNothing);
    expect(find.byKey(const Key('zoom_in_button')), findsOneWidget);
    expect(find.byKey(const Key('zoom_out_button')), findsOneWidget);
    expect(find.text('Метка здесь'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(tester.widget<MapLibreMap>(find.byType(MapLibreMap)).onMapLongClick, isNull);
    // Ортофотопланы включаются из «Карт на экране», своей кнопки над картой нет.
    expect(find.byKey(const Key('orthophoto_button')), findsNothing);
  });

  testWidgets('native map gestures are configured on initial style load and reload', (tester) async {
    final calls = <String>[];
    const channel = MethodChannel('sabyrmap/map');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return 1;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await pumpMap(tester);

    final map = tester.widget<MapLibreMap>(find.byType(MapLibreMap));
    map.onStyleLoadedCallback!();
    await tester.pump();
    expect(calls.where((method) => method == 'configureMapGestures'), hasLength(1));

    map.onStyleLoadedCallback!();
    await tester.pump();
    expect(calls.where((method) => method == 'configureMapGestures'), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping the crosshair opens the card above it; tapping again closes it', (tester) async {
    await pumpMap(tester);

    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    final card = find.byKey(const Key('crosshair_menu'));
    expect(card, findsOneWidget);
    expect(
      tester.getBottomLeft(find.byKey(const Key('crosshair_menu_triangle'))).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.byKey(const Key('map_crosshair'))).dy),
    );
    // Close to it: the tip is a few dp above the crosshair, not far off.
    expect(
      tester.getTopLeft(find.byKey(const Key('map_crosshair'))).dy -
          tester.getBottomLeft(find.byKey(const Key('crosshair_menu_triangle'))).dy,
      lessThan(6),
    );
    expect(
      tester.getCenter(find.byKey(const Key('crosshair_menu_triangle'))).dx,
      closeTo(tester.getCenter(find.byKey(const Key('map_crosshair'))).dx, 0.5),
    );

    // A second tap on the crosshair lands on the card's barrier.
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
  });

  testWidgets('system back closes the open card instead of leaving the map', (tester) async {
    await pumpMap(tester);
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('crosshair_menu')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('crosshair_menu')), findsNothing);
    expect(find.byType(MapScreen), findsOneWidget);
  });

  testWidgets('tapping outside the card closes it', (tester) async {
    await pumpMap(tester);
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(20, 300));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('crosshair_menu')), findsNothing);
  });

  testWidgets('«Задать цель» makes the point under the crosshair the target, right away', (tester) async {
    final container = await pumpMap(tester);
    container.read(mapCrosshairProvider.notifier).set(const LatLng(48, 37.8));
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Задать цель'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('crosshair_menu')), findsNothing);
    expect(container.read(mapTargetProvider).point, const LatLng(48, 37.8));
    expect(find.textContaining('Коснитесь карты'), findsNothing);
  });

  testWidgets('the target line and dot are handed to the native map; «Линия к цели» off hides them', (tester) async {
    final calls = <Object?>[];
    // A widget test has no Android MapLibre platform view. Keep its asynchronous
    // initialization pending while the settings service performs real file I/O.
    for (var id = 0; id < 100; id++) {
      final channel = MethodChannel('plugins.flutter.io/maplibre_gl_$id');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) => Completer<Object?>().future);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    }
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform_views, (call) async => null);
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform_views, null),
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sabyrmap/map'), (call) async {
      if (call.method == 'setTarget') calls.add(call.arguments);
      return 1;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sabyrmap/map'), null),
    );
    final container = await pumpMap(tester);

    container.read(mapTargetProvider.notifier).setAt(const LatLng(48.1, 37.8));
    await tester.pump();
    expect(calls.last, {'lat': closeTo(48.1, 1e-9), 'lng': closeTo(37.8, 1e-9), 'showLine': true, 'showLabel': true});

    await tester.runAsync(() => _testSettings.update((s) => s.copyWith(line: s.line.copyWith(visible: false))));
    await tester.pump();
    expect(calls.last, {'lat': closeTo(48.1, 1e-9), 'lng': closeTo(37.8, 1e-9), 'showLine': false, 'showLabel': true});

    await tester.runAsync(
      () => _testSettings.update((s) => s.copyWith(display: s.display.copyWith(targetStatus: false))),
    );
    await tester.pump();
    expect(calls.last, {'lat': closeTo(48.1, 1e-9), 'lng': closeTo(37.8, 1e-9), 'showLine': false, 'showLabel': false});

    await tester.runAsync(() => _testSettings.update((s) => s.copyWith(line: s.line.copyWith(visible: true))));
    await tester.pump();
    expect(calls.last, {'lat': closeTo(48.1, 1e-9), 'lng': closeTo(37.8, 1e-9), 'showLine': true, 'showLabel': false});

    container.read(mapTargetProvider.notifier).clear();
    await tester.pump();
    expect(calls.last, {'showLine': true, 'showLabel': false});
  });

  testWidgets('with a target the crosshair opens «Убрать цель» / «Путевая точка»; «Убрать цель» resets it', (
    tester,
  ) async {
    final container = await pumpMap(tester);
    container.read(mapCrosshairProvider.notifier).set(const LatLng(48, 37.8));
    container.read(mapTargetProvider.notifier).setAt(const LatLng(48.1, 37.8));
    await tester.pump();

    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    expect(find.text('Путевая точка'), findsOneWidget);
    expect(find.text('Задать цель'), findsNothing);

    await tester.tap(find.text('Убрать цель'));
    await tester.pumpAndSettle();
    expect(container.read(mapTargetProvider), isA<MapTargetNone>());
    expect(find.byKey(const Key('crosshair_menu')), findsNothing);
    expect(find.byKey(const Key('target_distance_label')), findsNothing);
  });

  testWidgets('«Путевая точка» opens the waypoint dialog for the target and keeps the target', (tester) async {
    final container = await pumpMap(tester);
    container.read(mapCrosshairProvider.notifier).set(const LatLng(48, 37.8));
    container.read(mapTargetProvider.notifier).setAt(const LatLng(48.1, 37.8));
    await tester.pump();

    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Путевая точка'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('crosshair_menu')), findsNothing);
    expect(find.byKey(const Key('waypoint_dialog')), findsOneWidget);
    expect(find.text('Координаты цели'), findsOneWidget);
    expect(container.read(mapTargetProvider).point, const LatLng(48.1, 37.8));
  });

  testWidgets('«Задать цель» before the map has settled reports the map is not ready', (tester) async {
    final container = await pumpMap(tester);
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Задать цель'));
    await tester.pumpAndSettle();
    expect(find.text('Карта ещё не готова'), findsOneWidget);
    expect(container.read(mapTargetProvider), isA<MapTargetNone>());
  });

  testWidgets('show map only restores controls on release without creating a point', (tester) async {
    await tester.runAsync(
      () => _testSettings.update((s) => s.copyWith(display: s.display.copyWith(longPressMapOnly: true))),
    );
    final waypoints = _RecordingWaypointEdits(_fixture.services);
    final container = await pumpMap(tester, waypointEdits: waypoints);
    container.read(mapCrosshairProvider.notifier).set(const LatLng(48, 37.8));
    final zoomButton = find.byKey(const Key('zoom_in_button'));
    final touch = await tester.startGesture(const Offset(600, 300));
    await tester.pump(const Duration(milliseconds: 450));
    expect(container.read(mapTemporaryHudHiddenProvider), isTrue);
    expect(zoomButton.hitTestable(), findsNothing);
    expect(find.byKey(const Key('map_crosshair_during_hold')), findsOneWidget);
    expect(tester.getCenter(find.byKey(const Key('map_crosshair_during_hold'))), screenCenter(tester));
    await touch.up();
    await tester.pump();
    expect(container.read(mapTemporaryHudHiddenProvider), isFalse);
    expect(zoomButton.hitTestable(), findsOneWidget);
    expect(container.read(mapTargetProvider).point, isNull);
    expect(waypoints.points, isEmpty);
    expect(find.byKey(const Key('map_long_press_menu')), findsNothing);
  });

  testWidgets('show map only hides both grids and restores their layers without rebuilding their data', (tester) async {
    await tester.runAsync(
      () => _testSettings.update(
        (s) => s.copyWith(
          display: s.display.copyWith(
            coordinateGridVisible: true,
            secondaryCoordinateGridVisible: true,
            additionalCoordinateSystem: 'sk42',
          ),
        ),
      ),
    );
    const channel = MethodChannel('plugins.flutter.io/maplibre_gl_999');
    final counts = <String, int>{};
    final visibility = <String, bool>{};
    var gridWrites = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'style#getLayerIds':
          return {'layers': <String>[]};
        case 'style#getSourceIds':
          return {'sources': <String>[]};
        case 'map#getVisibleRegion':
          return {
            'sw': [47.99, 37.79],
            'ne': [48.01, 37.81],
          };
        case 'map#toLatLng':
          fail('Show map only must not start a measurement');
        case 'source#setGeoJson':
          final id = call.arguments['sourceId'] as String;
          if (id.startsWith('sabyr-coordinate-grid-')) {
            counts[id] = (jsonDecode(call.arguments['geojson'] as String)['features'] as List).length;
            gridWrites++;
          }
        case 'layer#setVisibility':
          final id = call.arguments['layerId'] as String;
          if (id.startsWith('sabyr-coordinate-grid-')) visibility[id] = call.arguments['visible'] as bool;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final platform = MapLibreMethodChannel();
    await platform.initPlatform(999);
    final controller = MapLibreMapController(
      maplibrePlatform: platform,
      initialCameraPosition: const CameraPosition(target: LatLng(48, 37.8), zoom: 13),
      annotationOrder: const [],
      annotationConsumeTapEvents: const [],
    );
    addTearDown(controller.dispose);
    await pumpMap(tester);
    final map = tester.widget<MapLibreMap>(find.byType(MapLibreMap));
    map.onMapCreated!(controller);
    map.onStyleLoadedCallback!();
    await tester.pump();
    expect(counts.values, hasLength(2));
    expect(counts.values, everyElement(greaterThan(0)));
    final initialGridWrites = gridWrites;

    for (final cancel in [false, true]) {
      final gesture = await tester.startGesture(const Offset(600, 300));
      await tester.pump(const Duration(milliseconds: 450));
      expect(visibility.values, hasLength(10));
      expect(visibility.values, everyElement(isFalse));
      await gesture.moveBy(const Offset(-12, 0));
      if (cancel) {
        await gesture.cancel();
      } else {
        await gesture.up();
      }
      await tester.pump();
      expect(visibility.values, everyElement(isTrue));
      expect(gridWrites, initialGridWrites);
    }
    expect(_testSettings.value.display.coordinateGridVisible, isTrue);
    expect(_testSettings.value.display.secondaryCoordinateGridVisible, isTrue);
  });

  testWidgets('map-only hold can set the target and save a single photo waypoint', (tester) async {
    const mediaChannel = MethodChannel('sabyrmap/waypoint_media');
    final cameraResult = Completer<Uint8List?>();
    final messenger = tester.binding.defaultBinaryMessenger;
    final zoomButton = find.byKey(const Key('zoom_in_button'));
    var cameraOpened = false;
    messenger.setMockMethodCallHandler(mediaChannel, (call) {
      expect(call.method, 'takePhoto');
      expect(zoomButton.hitTestable(), findsOneWidget);
      cameraOpened = true;
      return cameraResult.future;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(mediaChannel, null));
    await tester.runAsync(
      () => _testSettings.update(
        (s) => s.copyWith(
          display: s.display
              .setLongPressAction(LongPressMapAction.target, true)
              .setLongPressAction(LongPressMapAction.photo, true),
        ),
      ),
    );
    final waypoints = _RecordingWaypointEdits(_fixture.services);
    final container = await pumpMap(tester, waypointEdits: waypoints);
    const center = LatLng(48, 37.8);
    container.read(mapCrosshairProvider.notifier).set(center);
    final gesture = await tester.startGesture(const Offset(600, 300));
    await tester.pump(const Duration(milliseconds: 450));
    expect(container.read(mapTemporaryHudHiddenProvider), isTrue);
    expect(container.read(mapTargetProvider).point, isNull);
    await gesture.up();
    expect(container.read(mapTemporaryHudHiddenProvider), isFalse);
    expect(cameraOpened, isFalse);
    await tester.pumpAndSettle();
    expect(container.read(mapTargetProvider).point, center);
    expect(waypoints.points, isEmpty);
    expect(cameraOpened, isTrue);

    cameraResult.complete(Uint8List.fromList([255, 216, 255, 217]));
    await tester.pumpAndSettle();
    expect(waypoints.points, [center]);
    expect(find.byKey(const Key('map_screensaver')), findsNothing);
  });

  testWidgets('map-only hold restores controls before setting the target and saving a quick waypoint', (tester) async {
    await tester.runAsync(
      () => _testSettings.update(
        (s) => s.copyWith(
          display: s.display
              .setLongPressAction(LongPressMapAction.target, true)
              .setLongPressAction(LongPressMapAction.waypoint, true),
        ),
      ),
    );
    final save = Completer<String>();
    final waypoints = _RecordingWaypointEdits(_fixture.services)..pending = save;
    final container = await pumpMap(tester, waypointEdits: waypoints);
    const center = LatLng(48, 37.8);
    container.read(mapCrosshairProvider.notifier).set(center);
    final zoomButton = find.byKey(const Key('zoom_in_button'));
    final gesture = await tester.startGesture(const Offset(600, 300));
    await tester.pump(const Duration(milliseconds: 450));
    expect(zoomButton.hitTestable(), findsNothing);

    await gesture.up();
    expect(container.read(mapTemporaryHudHiddenProvider), isFalse);
    expect(container.read(mapTargetProvider).point, isNull);
    expect(waypoints.points, isEmpty);

    await tester.pump();
    expect(zoomButton.hitTestable(), findsOneWidget);
    expect(container.read(mapTargetProvider).point, center);
    expect(waypoints.points, [center]);
    expect(save.isCompleted, isFalse);
    save.complete('/waypoint.wpt');
    await tester.pump();
  });

  testWidgets('screensaver can follow setting the target and saving a quick waypoint', (tester) async {
    await tester.runAsync(
      () => _testSettings.update(
        (s) => s.copyWith(
          display: s.display
              .setLongPressAction(LongPressMapAction.target, true)
              .setLongPressAction(LongPressMapAction.waypoint, true)
              .setLongPressAction(LongPressMapAction.screensaver, true),
        ),
      ),
    );
    final waypoints = _RecordingWaypointEdits(_fixture.services);
    final container = await pumpMap(tester, waypointEdits: waypoints);
    const center = LatLng(48, 37.8);
    container.read(mapCrosshairProvider.notifier).set(center);
    final gesture = await tester.startGesture(const Offset(600, 300));
    await tester.pump(const Duration(milliseconds: 450));
    expect(container.read(mapTemporaryHudHiddenProvider), isFalse);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(container.read(mapTargetProvider).point, center);
    expect(waypoints.points, [center]);
    final screensaver = find.byKey(const Key('map_screensaver'));
    expect(screensaver, findsOneWidget);

    await tester.tap(screensaver);
    await tester.pumpAndSettle();
    expect(screensaver, findsNothing);
    expect(find.byType(MapLibreMap), findsOneWidget);
  });

  testWidgets('map taps are not handled by the app', (tester) async {
    await pumpMap(tester);
    expect(tester.widget<MapLibreMap>(find.byType(MapLibreMap)).onMapClick, isNull);
  });

  testWidgets('single tap on empty map preserves HUD and crosshair', (tester) async {
    final container = await pumpMap(tester);
    final center = screenCenter(tester);
    final map = tester.element(find.byType(MapLibreMap));
    expect(container.read(mapHudVisibleProvider), isTrue);
    await tester.tapAt(const Offset(100, 100));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pump();
    expect(container.read(mapHudVisibleProvider), isTrue);
    expect(find.byKey(const Key('zoom_in_button')), findsOneWidget);
    expect(tester.getCenter(find.byKey(const Key('map_crosshair'))), center);

    await tester.tapAt(const Offset(100, 100));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pump();
    expect(container.read(mapHudVisibleProvider), isTrue);
    expect(find.byKey(const Key('zoom_in_button')), findsOneWidget);
    expect(tester.element(find.byType(MapLibreMap)), same(map));
  });

  testWidgets('double tap on crosshair requests zoom and does not open a card', (tester) async {
    final methods = <String>[];
    const channel = MethodChannel('sabyrmap/map');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await pumpMap(tester);
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 300));
    expect(methods.where((method) => method == 'animateMapZoomIn'), hasLength(1));
    expect(find.byKey(const Key('crosshair_menu')), findsNothing);
  });

  testWidgets('the crosshair is a white dot 10 dp across, in a 1 dp dark border', (tester) async {
    await pumpMap(tester);
    final dot = tester.widget<Container>(find.byKey(const Key('map_crosshair')));
    final decoration = dot.decoration! as BoxDecoration;
    expect(decoration.color, Colors.white);
    final border = decoration.border! as Border;
    expect(border.top.width, 1);
    expect(border.top.color, Theme.of(tester.element(find.byKey(const Key('map_crosshair')))).colorScheme.onSurface);
    expect(tester.getSize(find.byKey(const Key('map_crosshair'))), const Size(10, 10));
    expect(tester.getCenter(find.byKey(const Key('map_crosshair'))), screenCenter(tester));
    expect(
      find.ancestor(of: find.byKey(const Key('map_crosshair')), matching: find.byType(IgnorePointer)),
      findsWidgets,
    );
    final map = tester.widget<MapLibreMap>(find.byType(MapLibreMap));
    expect(map.scrollGesturesEnabled, isFalse);
    expect(map.rotateGesturesEnabled, isFalse);
    expect(map.zoomGesturesEnabled, isFalse);
    expect(map.tiltGesturesEnabled, isFalse);
  });

  testWidgets('«Новая метка...» opens the «Новая метка» sheet; «ОТМЕНА» does nothing else', (tester) async {
    await pumpMap(tester);
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Новая метка...'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('crosshair_menu')), findsNothing);
    expect(find.byKey(const Key('new_marker_sheet')), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('new_marker_cancel')),
      200,
      scrollable: find.descendant(of: find.byKey(const Key('new_marker_sheet')), matching: find.byType(Scrollable)),
    );
    await tester.tap(find.byKey(const Key('new_marker_cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new_marker_sheet')), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('tools replaces the crosshair card and cancel preserves the mounted map', (tester) async {
    await pumpMap(tester);
    final map = tester.state(find.byType(MapLibreMap));
    final center = screenCenter(tester);
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Инструменты...'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('crosshair_menu')), findsNothing);
    expect(find.byKey(const Key('map_tools_sheet')), findsOneWidget);
    expect(tester.state(find.byType(MapLibreMap)), same(map));
    await tester.tap(find.byKey(const Key('map_tools_cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_tools_sheet')), findsNothing);
    expect(tester.state(find.byType(MapLibreMap)), same(map));
    expect(screenCenter(tester), center);
  });

  testWidgets('search in map tools moves the camera to the requested point', (tester) async {
    final container = await pumpMap(tester);
    final map = tester.state(find.byType(MapLibreMap));
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Инструменты...'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_tool_mapSearch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_search_mode_wgs84')));
    await tester.tap(find.byKey(const Key('map_search_single')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('map_search_coordinates')), '51.5, -0.125');
    await tester.tap(find.byKey(const Key('map_search_go')));
    await tester.pumpAndSettle();
    expect(container.read(mapFocusProvider)?.point, const LatLng(51.5, -0.125));
    expect(find.byKey(const Key('map_search_dialog')), findsNothing);
    expect(tester.state(find.byType(MapLibreMap)), same(map));
  });

  testWidgets('project location in tools opens the form without replacing the mounted map', (tester) async {
    final container = await pumpMap(tester);
    container.read(mapCrosshairProvider.notifier).set(const LatLng(51.5, 0));
    final map = tester.state(find.byType(MapLibreMap));
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Инструменты...'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_tool_projectLocation')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('location_projection_dialog')), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('location_projection_dialog')), findsNothing);
    expect(tester.state(find.byType(MapLibreMap)), same(map));
  });

  testWidgets('deferred auto routing in tools reports not implemented without opening a draft', (tester) async {
    final container = await pumpMap(tester);
    container.read(mapCrosshairProvider.notifier).set(const LatLng(52.5, 13.4));
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Инструменты...'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_tool_autoRouting')));
    await tester.pumpAndSettle();
    expect(find.text('Автомаршрутизация пока не реализована.'), findsOneWidget);
    expect(_fixture.services.editMode.state.target, isNull);
    expect(container.read(autoRoutingProvider).active, isFalse);
    expect(find.byKey(const Key('waypoint_dialog_name_field')), findsNothing);
  });

  testWidgets('auto routing in tools starts only after properties and preserves the mounted map', (tester) async {
    final container = await pumpMap(tester, enableAutoRouting: true);
    container.read(mapCrosshairProvider.notifier).set(const LatLng(52.5, 13.4));
    final map = tester.state(find.byType(MapLibreMap));
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Инструменты...'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_tool_autoRouting')));
    await tester.pumpAndSettle();
    expect(container.read(autoRoutingProvider).active, isFalse);
    await tester.enterText(find.byKey(const Key('waypoint_dialog_name_field')), 'QA_AUTO_TOOLS');
    await tester.tap(find.byKey(const Key('waypoint_dialog_ok')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auto_routing_panel')), findsOneWidget);
    expect(container.read(autoRoutingProvider).anchors, hasLength(1));
    await tester.tap(find.byKey(const Key('routing_cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('drawing_discard')));
    await tester.pumpAndSettle();
    expect(container.read(autoRoutingProvider).active, isFalse);
    expect(_fixture.services.index.items, isEmpty);
    expect(tester.state(find.byType(MapLibreMap)), same(map));
  });

  testWidgets('measurement previews the live leg, searches on the map, and keeps the draft on Back', (tester) async {
    const channel = MethodChannel('sabyrmap/map');
    final nativeAnchors = <Map<Object?, Object?>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'setDrawingLeg') return null;
      nativeAnchors.add(call.arguments as Map<Object?, Object?>);
      return 1;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    final container = await pumpMap(tester);
    container.read(mapCrosshairProvider.notifier).set(const LatLng(10.5, 10.5));
    final services = _fixture.services;
    services.editMode.startNew(LandmarkType.area);
    final draft = services.editMode.state.target;
    final map = tester.state(find.byType(MapLibreMap));
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Инструменты...'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('map_tool_measure')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('measurement_panel')), findsOneWidget);
    expect(services.editMode.state.target, same(draft));
    expect(nativeAnchors.last, {'lat': 10.5, 'lng': 10.5});

    await tester.tap(find.byKey(const Key('measurement_search')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_search_dialog')), findsOneWidget);
    expect(find.byKey(const Key('map_search_mode_wgs84')), findsOneWidget);
    await tester.tap(find.text('ОТМЕНА'));
    await tester.pumpAndSettle();

    const cameraTarget = LatLng(10.51, 10.5);
    tester.widget<MapLibreMap>(find.byType(MapLibreMap)).onCameraMove!(
      const CameraPosition(target: cameraTarget, zoom: 12),
    );
    await tester.pump();
    final preview = find.byKey(const Key('measurement_leg_label'));
    expect(tester.widget<DrawingLegLabel>(preview).to, cameraTarget);
    expect(find.descendant(of: preview, matching: find.byType(Text)), findsOneWidget);
    expect(services.measureController.state.points, hasLength(1));

    final position = find.byKey(const Key('measurement_position'));
    await tester.tap(position);
    await tester.pump();
    expect(services.measureController.state.points.last.latitude, cameraTarget.latitude);
    expect(services.measureController.state.totalDistanceMeters, closeTo(1106.111949579, .001));
    expect(nativeAnchors.last, {'lat': 10.51, 'lng': 10.5});
    expect(find.descendant(of: preview, matching: find.byType(Text)), findsNothing);

    await tester.tap(find.byKey(const Key('measurement_delete')));
    await tester.pump();
    expect(services.measureController.state.points, hasLength(1));
    expect(services.measureController.state.totalDistanceMeters, 0);
    expect(nativeAnchors.last, {'lat': 10.5, 'lng': 10.5});
    await tester.tap(position);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(const Key('measurement_panel')), findsNothing);
    expect(services.measureController.state.points, hasLength(2));
    expect(services.index.items, isEmpty);
    expect(services.editMode.state.target, same(draft));
    expect(tester.state(find.byType(MapLibreMap)), same(map));
    expect(nativeAnchors.last, isEmpty);
  });

  testWidgets('distance measurement saves confirmed points and closes directly', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final mapChannels = <MethodChannel>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
      if (call.method == 'create') {
        final id = (call.arguments as Map<Object?, Object?>)['id'];
        final channel = MethodChannel('plugins.flutter.io/maplibre_gl_$id');
        mapChannels.add(channel);
        messenger.setMockMethodCallHandler(channel, (_) async => null);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
      for (final channel in mapChannels) {
        messenger.setMockMethodCallHandler(channel, null);
      }
    });
    await pumpMap(
      tester,
      markerFolders: MarkerGroupFolders(unsorted: _fixture.paths.landmarks, myMarkers: _fixture.paths.landmarks),
    );
    final services = _fixture.services;
    final controller = services.measureController;
    await controller.start(
      MeasureMode.distance,
      const LandmarkLocation(latitude: 10.5, longitude: 10.5),
      name: 'Измерение 1',
    );
    await controller.addPosition(const LandmarkLocation(latitude: 10.51, longitude: 10.5));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('measurement_help')));
    await tester.pumpAndSettle();
    expect(find.text('Помощь с измерением'), findsOneWidget);
    await tester.tap(find.text('Закрыть'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('measurement_save')));
    await tester.pump();
    expect(find.byKey(const Key('measurement_name')), findsNothing);
    for (var i = 0; i < 80 && controller.state.saving; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    }
    await tester.pumpAndSettle();

    final saved = services.index.byType(LandmarkType.track).single;
    expect(saved.name, 'Измерение 1');
    expect(services.onScreen.isVisible(saved.path), isTrue);
    expect(controller.state.hasMeasurement, isFalse);
    expect(find.byKey(const Key('measurement_panel')), findsNothing);
  });

  for (final size in [const Size(640, 1024), const Size(1024, 640)]) {
    testWidgets('copy in tools uses configured formats and leaves the map unchanged at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.runAsync(() => _testSettings.update((s) => s.copyWith(
          display: s.display.copyWith(coordinateSystem: 'wgs84_dms', additionalCoordinateSystem: 'utm'))));
      final container = await pumpMap(tester);
      container.read(mapCrosshairProvider.notifier).set(const LatLng(52.52, 13.405));
      final map = find.byType(MapLibreMap);
      final mapState = tester.state(map);
      final mapRect = tester.getRect(map);
      final center = screenCenter(tester);
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 261));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Инструменты...'));
      await tester.pumpAndSettle();
      final tool = find.byKey(const Key('map_tool_copy'));
      await tester.ensureVisible(tool);
      await tester.tap(tool);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('copy_coordinates_dialog')), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('copy_value_primary'))).controller!.text,
          '52°31′12.00″\u202fN 13°24′18.00″\u202fE');
      expect(tester.widget<TextField>(find.byKey(const Key('copy_value_secondary'))).controller!.text, startsWith('33U'));
      expect(tester.widget<TextField>(find.byKey(const Key('copy_value_latitude_longitude'))).controller!.text,
          '52.5200000, 13.4050000');
      expect(tester.getRect(map), mapRect);
      expect(tester.state(map), same(mapState));
      await tester.tap(find.byKey(const Key('copy_coordinates_close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('copy_coordinates_dialog')), findsNothing);
      expect(tester.getRect(map), mapRect);
      expect(tester.state(map), same(mapState));
      expect(screenCenter(tester), center);
    });
  }

  testWidgets('copy in tools waits for a known map position', (tester) async {
    await pumpMap(tester);
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Инструменты...'));
    await tester.pumpAndSettle();
    final tool = find.byKey(const Key('map_tool_copy'));
    await tester.ensureVisible(tool);
    await tester.tap(tool);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('copy_coordinates_dialog')), findsNothing);
    expect(find.text('Карта ещё не готова'), findsOneWidget);
  });

  testWidgets('information in tools uses the existing point info workflow', (tester) async {
    final container = await pumpMap(tester);
    container.read(mapCrosshairProvider.notifier).set(const LatLng(47.9958, 37.81465));
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Инструменты...'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('map_tool_info')),
      200,
      scrollable: find.descendant(of: find.byKey(const Key('map_tools_list')), matching: find.byType(Scrollable)),
    );
    await tester.tap(find.byKey(const Key('map_tool_info')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_tools_sheet')), findsNothing);
    expect(find.text('Информация'), findsOneWidget);
    expect(find.text('47.995800° N 37.814650° E'), findsOneWidget);
  });

  testWidgets('«Путевая точка» in the sheet goes on to the waypoint form (map not ready yet here)', (tester) async {
    await pumpMap(tester);
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Новая метка...'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Путевая точка'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new_marker_sheet')), findsNothing);
    expect(find.text('Карта ещё не готова'), findsOneWidget);
  });

  for (final (title, photo) in [('Фототочка', true), ('Аудиоточка', false)]) {
    testWidgets('$title in the marker picker saves a waypoint with its media', (tester) async {
      const mediaChannel = MethodChannel('sabyrmap/waypoint_media');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <String>[];
      final bytes = Uint8List.fromList([1, 2, 3]);
      messenger.setMockMethodCallHandler(mediaChannel, (call) async {
        calls.add(call.method);
        return call.method == 'startRecording' ? null : bytes;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(mediaChannel, null));
      final edits = _RecordingWaypointEdits(_fixture.services);
      final container = await pumpMap(tester, waypointEdits: edits);
      const center = LatLng(48, 38);
      container.read(mapCrosshairProvider.notifier).set(center);

      await tester.tapAt(screenCenter(tester));
      await tester.pump(const Duration(milliseconds: 261));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Новая метка...'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      if (!photo) {
        final recording = find.text('Запись аудио');
        expect(recording, findsOneWidget);
        expect(edits.points, isEmpty);
        Navigator.of(tester.element(recording)).pop(true);
        await tester.pumpAndSettle();
      }
      expect(calls, photo ? ['takePhoto'] : ['startRecording', 'finishRecording']);
      expect(edits.points, [center]);
      final key = photo ? LandmarkMetadata.waypointPhotoKey : LandmarkMetadata.waypointAudioKey;
      expect(edits.metadata.single[key], bytes);
    });
  }

  testWidgets('a drag that starts on the crosshair does not open the card', (tester) async {
    await pumpMap(tester);
    await tester.dragFrom(screenCenter(tester), const Offset(120, 40));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('crosshair_menu')), findsNothing);
  });

  testWidgets('a touch on the crosshair still reaches the map', (tester) async {
    await pumpMap(tester);
    final mapObjects = find
        .descendant(of: find.byType(MapLibreMap), matching: find.byWidgetPredicate((_) => true))
        .evaluate()
        .map((e) => e.renderObject)
        .toSet();
    final hitTargets = tester.hitTestOnBinding(screenCenter(tester)).path.map((e) => e.target).toSet();
    expect(hitTargets.intersection(mapObjects), isNotEmpty);
  });

  testWidgets('crosshair visual lets map gestures through', (tester) async {
    await pumpMap(tester);
    final ignoring = tester
        .widgetList<IgnorePointer>(
          find.ancestor(of: find.byKey(const Key('map_crosshair')), matching: find.byType(IgnorePointer)),
        )
        .any((w) => w.ignoring);
    expect(ignoring, isTrue);
  });

  testWidgets('lines do not swallow taps, so the crosshair still opens the card over the target line', (tester) async {
    await pumpMap(tester);
    final consumed = tester.widget<MapLibreMap>(find.byType(MapLibreMap)).annotationConsumeTapEvents;
    // Метки нажимаются через свои слои (LandmarkLayer), аннотации — никогда.
    expect(consumed, [AnnotationType.fill]);
  });

  testWidgets("MapLibre's own compass is off: the menu compass with a lock turns the map north", (tester) async {
    await pumpMap(tester);
    expect(tester.widget<MapLibreMap>(find.byType(MapLibreMap)).compassEnabled, isFalse);
  });

  testWidgets('the map is capped at zoom 22 and the old coordinate HUD is gone', (tester) async {
    await pumpMap(tester);
    final map = tester.widget<MapLibreMap>(find.byType(MapLibreMap));
    expect(map.minMaxZoomPreference.maxZoom, 22);
    expect(find.byKey(const Key('coordinate_hud')), findsNothing);
  });

  testWidgets('«i» opens the ИНФОРМАЦИЯ sheet for the point under the crosshair', (tester) async {
    final container = await pumpMap(tester);
    container.read(mapCrosshairProvider.notifier).set(const LatLng(47.9958, 37.81465));
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('crosshair_menu_info')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('crosshair_menu')), findsNothing);
    expect(find.text('Информация'), findsOneWidget);
    expect(find.text('47.995800° N 37.814650° E'), findsOneWidget);
  });

  testWidgets('«i» before the map has settled reports the map is not ready', (tester) async {
    await pumpMap(tester);
    await tester.tapAt(screenCenter(tester));
    await tester.pump(const Duration(milliseconds: 261));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('crosshair_menu_info')));
    await tester.pumpAndSettle();
    expect(find.text('Карта ещё не готова'), findsOneWidget);
    expect(find.text('Информация'), findsNothing);
  });

  testWidgets('builds without throwing when the location source has no position available', (tester) async {
    final locationSource = FakeLocationSource(permissionGranted: false);
    final container = ProviderContainer(
      overrides: [..._baseOverrides(), locationSourceProvider.overrideWithValue(locationSource)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MapScreen()),
      ),
    );
    await tester.pump();

    expect(find.byType(MapScreen), findsOneWidget);
  });

  testWidgets('builds without throwing when the location source resolves a position', (tester) async {
    // MapLibreMap has no real platform view under flutter test, so
    // onMapCreated/onStyleLoadedCallback never fire and the camera-centering
    // / "my location" circle code path (which requires a live controller)
    // is never reached here -- that behavior is covered by manual device
    // verification, same precedent as long-press waypoint creation. This
    // test guards the wiring: fetching a resolved position must not throw
    // or leave the screen in a broken state.
    final locationSource = FakeLocationSource(currentPosition: const TrackPoint(lat: 45.9, lng: 7.6));
    final container = ProviderContainer(
      overrides: [..._baseOverrides(), locationSourceProvider.overrideWithValue(locationSource)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MapScreen()),
      ),
    );
    await tester.pump();

    expect(find.byType(MapScreen), findsOneWidget);
  });
}
