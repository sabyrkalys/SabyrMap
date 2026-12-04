import 'package:app/map/tools/crs_definition.dart';
import 'dart:convert';
import 'dart:io';

import 'package:app/settings/settings_model.dart';
import 'package:app/settings/settings_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late File file;
  late SettingsService service;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('sabyr_settings_');
    file = File('${dir.path}/settings.json');
    service = SettingsService(
      file: () async => file,
      preferences: SharedPreferences.getInstance,
      legacy: () async => {'waypointsTargetLine': false, 'waypointsTargetStatus': false},
    );
  });
  tearDown(() async {
    service.dispose();
    await dir.delete(recursive: true);
  });

  test('migrates existing visibility settings to a documented file and cache', () async {
    await service.initialize();
    expect(service.value.line.visible, isFalse);
    expect(service.value.display.targetStatus, isFalse);
    final json = jsonDecode(await file.readAsString()) as Map;
    expect(json['_documentation'], isA<Map>());
    expect((json['line'] as Map)['visible'], false);
    expect((await SharedPreferences.getInstance()).getString(SettingsService.cacheKey), isNotNull);
  });

  test('target color preserves legacy RGB and persists ARGB without changing the line style', () async {
    await file.writeAsString(jsonEncode({'line': {'color': '#E0218A', 'pattern': 'dashed'}}));
    await service.initialize();
    expect(service.value.line.colorArgb, 0xFFE0218A);
    await service.update((s) => s.copyWith(line: s.line.copyWith(color: '#8000FFFF')));
    final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect((saved['line'] as Map)['color'], '#8000FFFF');
    final line = SettingsConfig.fromJson(saved).line;
    expect(line.colorArgb, 0x8000FFFF);
    expect(line.pattern, LinePattern.dashed);
    expect(SettingsConfig.fromJson({'line': {'color': '#ABC'}}).line.colorArgb, 0xFFC82995);
  });

  test('landmark color persists with alpha, rejects invalid values and resets to purple', () async {
    await service.initialize();
    expect(service.value.display.markerColorArgb, 0xFF9145E7);
    await service.update((s) => s.copyWith(display: s.display.copyWith(markerColorArgb: 0x8042AD1B)));
    final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect((saved['display'] as Map)['marker_color'], '#8042AD1B');
    expect(SettingsConfig.fromJson(saved).display.markerColorArgb, 0x8042AD1B);
    final invalid = SettingsConfig.fromJson({'display': {'marker_color': '#42AD1B'}});
    expect(invalid.display.markerColorArgb, 0xFF9145E7);
    await service.reset();
    expect(service.value.display.markerColorArgb, 0xFF9145E7);
  });

  test('landmark size defaults to medium and validates saved values', () async {
    await service.initialize();
    expect(service.value.display.markerSize, MarkerSize.medium);
    for (final size in MarkerSize.values) {
      await service.update((s) => s.copyWith(display: s.display.copyWith(markerSize: size)));
      final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      expect((saved['display'] as Map)['marker_size'], size.name);
      expect(SettingsConfig.fromJson(saved).display.markerSize, size);
    }
    final invalid = SettingsConfig.fromJson({'display': {'marker_size': 'unknown'}});
    expect(invalid.display.markerSize, MarkerSize.medium);
    await service.reset();
    expect(service.value.display.markerSize, MarkerSize.medium);
  });

  test('map detail has five image scales and migrates the old full setting', () {
    expect(MapDetailLevel.values.map((level) => level.imageScale), [4, 3, 2, 1.5, 1]);
    expect(SettingsConfig.fromJson({}).display.mapDetailLevel, MapDetailLevel.high);
    final legacy = SettingsConfig.fromJson({'display': {'map_detail_level': 'full'}});
    expect(legacy.display.mapDetailLevel, MapDetailLevel.veryHigh);
    expect((legacy.toJson()['display'] as Map)['map_detail_level'], 'veryHigh');
  });

  test('legacy menu positions load and save at the nearest edge', () {
    for (final (saved, expected) in [(0, 0), (.25, 0), (.5, 1), (.75, 1), (1, 1)]) {
      final config = SettingsConfig.fromJson({'display': {'menu_bar_position': saved}});
      expect(config.display.menuBarStyle.position, expected);
      expect((config.toJson()['display'] as Map)['menu_bar_position'], expected);
    }
    expect(const MenuBarStyle(transparency: 0).opacity, 1);
    expect(const MenuBarStyle(transparency: 3).opacity, .5);
    expect(const MenuBarStyle(transparency: 6).opacity, 0);
  });

  test('landmark outlines and shadows default to enabled and persist independently', () async {
    await file.writeAsString(jsonEncode({'display': {'track_events': false}}));
    await service.initialize();
    expect(service.value.display.markerOutlines, isTrue);
    expect(service.value.display.markerShadows, isTrue);
    await service.update((s) => s.copyWith(display: s.display.copyWith(markerOutlines: false)));
    var saved = SettingsConfig.fromJson(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
    expect(saved.display.markerOutlines, isFalse);
    expect(saved.display.markerShadows, isTrue);

    await service.update((s) => s.copyWith(display: s.display.copyWith(markerOutlines: true, markerShadows: false)));
    saved = SettingsConfig.fromJson(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
    expect(saved.display.markerOutlines, isTrue);
    expect(saved.display.markerShadows, isFalse);
    expect(saved.display.trackEvents, isFalse);
  });

  test('migrates coordinate format, exports and resets without stale precision', () async {
    await file.writeAsString(
      jsonEncode({
        'display': {'coordinate_system': 'wgs84_dm', 'additional_coordinate_system': 'sk42', 'coordinate_precision': 4},
      }),
    );
    await service.initialize();
    expect(service.value.display.locationFormat, LocationFormat.degreesDecimalMinutes);
    expect(service.value.display.secondaryLocationFormat, LocationFormat.sk42);
    await service.update((s) => s.copyWith(display: s.display.copyWith(locationFormat: LocationFormat.mgrs)));
    var display = (jsonDecode(await service.exportJson()) as Map)['display'] as Map;
    expect(display['location_format'], 'mgrs');
    expect(display['secondary_location_format'], 'sk42');
    expect(display.containsKey('additional_coordinate_system'), isFalse);
    expect(display.containsKey('coordinate_system'), isFalse);
    expect(display['coordinate_precision'], 4);
    await service.reset();
    display = (jsonDecode(await service.exportJson()) as Map)['display'] as Map;
    expect(display['location_format'], 'dd');
    expect(display['secondary_location_format'], isNull);
    expect(service.value.display.secondaryLocationFormat, isNull);
    expect(display.containsKey('coordinate_precision'), isFalse);
    expect(service.value.display.locationFormat, LocationFormat.decimalDegrees);
  });

  test('catalog definitions persist, export and clear independently from built-in formats', () async {
    await service.initialize();
    final first = CrsDefinition(
      id: 'EPSG:32630',
      name: 'WGS 84 / UTM zone 30N',
      definition: '+proj=utm +zone=30 +datum=WGS84 +units=m',
    );
    final second = CrsDefinition(
      id: 'user:qa',
      name: 'QA grid',
      definition: '+proj=utm +zone=31 +datum=WGS84 +units=m',
      imported: true,
    );
    await service.update(
      (s) => s.copyWith(
        display: s.display.copyWith(coordinateCrs: first, additionalCoordinateCrs: second),
      ),
    );
    final raw = jsonDecode(await service.exportJson()) as Map<String, dynamic>;
    final restored = SettingsConfig.fromJson(raw).display;
    expect(restored.coordinateSystem, first.id);
    expect(restored.additionalCoordinateSystem, second.id);
    expect(restored.coordinateCrs!.definition, first.definition);
    expect(restored.additionalCoordinateCrs!.definition, second.definition);
    expect(restored.copyWith(nightMode: true).coordinateCrs!.id, first.id);
    expect(restored.copyWith(coordinateCrs: null).coordinateSystem, 'wgs84');
    final builtin = restored.copyWith(locationFormat: LocationFormat.mgrs);
    expect(builtin.coordinateCrs, isNull);
    expect(builtin.coordinateSystem, 'mgrs');
    expect(builtin.additionalCoordinateCrs!.id, second.id);
    await service.update((s) => s.copyWith(display: builtin));
    final switched = jsonDecode(await service.exportJson()) as Map;
    expect((switched['display'] as Map).containsKey('location_crs'), isFalse);
    expect((switched['display'] as Map).containsKey('secondary_location_crs'), isTrue);
    final cleared = builtin.copyWith(secondaryLocationFormat: null);
    expect(cleared.additionalCoordinateCrs, isNull);
    expect(cleared.additionalCoordinateSystem, 'none');
    final broken = Map<String, dynamic>.from(raw);
    broken['display'] = {
      ...raw['display'] as Map,
      'location_crs': {'id': 'bad'},
      'night_mode': true,
    };
    final fallback = SettingsConfig.fromJson(broken).display;
    expect(fallback.coordinateSystem, 'wgs84');
    expect(fallback.coordinateCrs, isNull);
    expect(fallback.additionalCoordinateCrs!.id, second.id);
    expect(fallback.nightMode, isTrue);
    await service.reset();
    expect(service.value.display.coordinateCrs, isNull);
    expect(service.value.display.additionalCoordinateCrs, isNull);
  });

  test('external format edits notify listeners and update both formats', () async {
    await service.initialize();
    var notifications = 0;
    service.addListener(() => notifications++);
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final display = json['display'] as Map;
    display['location_format'] = 'dms';
    display['secondary_location_format'] = 'utm';
    await file.writeAsString(jsonEncode(json));
    for (var i = 0; i < 60 && service.value.display.locationFormat != LocationFormat.degreesMinutesSeconds; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(service.value.display.locationFormat, LocationFormat.degreesMinutesSeconds);
    expect(service.value.display.secondaryLocationFormat, LocationFormat.utm);
    expect(notifications, greaterThan(0));
  });

  test('slope choices persist, validate, reload and reset', () async {
    await file.writeAsString(jsonEncode({'units': {'slope': 'invalid'}}));
    await service.initialize();
    expect(service.value.units.slope, SlopeUnit.percent);
    for (final option in SlopeUnit.values) {
      await service.update((s) => s.copyWith(units: s.units.copyWith(slope: option)));
      expect((jsonDecode(await service.exportJson()) as Map)['units']['slope'], option.name);
    }
    var notifications = 0;
    service.addListener(() => notifications++);
    final config = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    (config['units'] as Map)['slope'] = SlopeUnit.degrees.name;
    await file.writeAsString(jsonEncode(config));
    for (var i = 0; i < 60 && service.value.units.slope != SlopeUnit.degrees; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(service.value.units.slope, SlopeUnit.degrees);
    expect(notifications, greaterThan(0));
    await service.reset();
    expect(service.value.units.slope, SlopeUnit.percent);
  });

  test('pressure choices persist, validate, reload and reset', () async {
    await file.writeAsString(jsonEncode({'units': {'pressure': 'invalid'}}));
    await service.initialize();
    expect(service.value.units.pressure, PressureUnit.hectopascals);
    for (final option in PressureUnit.values) {
      await service.update((s) => s.copyWith(units: s.units.copyWith(pressure: option)));
      expect((jsonDecode(await service.exportJson()) as Map)['units']['pressure'], option.name);
    }
    var notifications = 0;
    service.addListener(() => notifications++);
    final config = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    (config['units'] as Map)['pressure'] = PressureUnit.millimetersMercury.name;
    await file.writeAsString(jsonEncode(config));
    for (var i = 0; i < 60 && service.value.units.pressure != PressureUnit.millimetersMercury; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(service.value.units.pressure, PressureUnit.millimetersMercury);
    expect(notifications, greaterThan(0));
    await service.reset();
    expect(service.value.units.pressure, PressureUnit.hectopascals);
  });

  test('northReference choices persist, validate, reload and reset', () async {
    await file.writeAsString(jsonEncode({'units': {'north_reference': 'invalid'}}));
    await service.initialize();
    expect(service.value.units.northReference, NorthReference.trueNorth);
    for (final option in NorthReference.values) {
      await service.update((s) => s.copyWith(units: s.units.copyWith(northReference: option)));
      expect((jsonDecode(await service.exportJson()) as Map)['units']['north_reference'], option.name);
    }
    var notifications = 0;
    service.addListener(() => notifications++);
    final config = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    (config['units'] as Map)['north_reference'] = NorthReference.gridNorth.name;
    await file.writeAsString(jsonEncode(config));
    for (var i = 0; i < 60 && service.value.units.northReference != NorthReference.gridNorth; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(service.value.units.northReference, NorthReference.gridNorth);
    expect(notifications, greaterThan(0));
    await service.reset();
    expect(service.value.units.northReference, NorthReference.trueNorth);
  });

  test('status bar preference validates, persists, reloads and resets', () async {
    await file.writeAsString(jsonEncode({'display': {'hide_status_bar': 'invalid'}}));
    await service.initialize();
    expect(service.value.display.hideStatusBar, isTrue);
    await service.update((s) => s.copyWith(display: s.display.copyWith(hideStatusBar: false)));
    expect((jsonDecode(await service.exportJson()) as Map)['display']['hide_status_bar'], isFalse);
    final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    (data['display'] as Map)['hide_status_bar'] = true;
    await file.writeAsString(jsonEncode(data));
    for (var i = 0; i < 60 && !service.value.display.hideStatusBar; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(service.value.display.hideStatusBar, isTrue);
    await service.update((s) => s.copyWith(display: s.display.copyWith(hideStatusBar: false)));
    await service.reset();
    expect(service.value.display.hideStatusBar, isTrue);
  });

  test('lock screen preference validates, persists, reloads and resets', () async {
    await file.writeAsString(jsonEncode({'display': {'show_on_lock_screen': 'invalid'}}));
    await service.initialize();
    expect(service.value.display.showOnLockScreen, isFalse);
    await service.update((s) => s.copyWith(display: s.display.copyWith(showOnLockScreen: true)));
    expect((jsonDecode(await service.exportJson()) as Map)['display']['show_on_lock_screen'], isTrue);
    final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    (data['display'] as Map)['show_on_lock_screen'] = false;
    await file.writeAsString(jsonEncode(data));
    for (var i = 0; i < 60 && service.value.display.showOnLockScreen; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(service.value.display.showOnLockScreen, isFalse);
    await service.update((s) => s.copyWith(display: s.display.copyWith(showOnLockScreen: true)));
    await service.reset();
    expect(service.value.display.showOnLockScreen, isFalse);
  });

  test('keep-screen-on preference validates, persists, reloads and resets', () async {
    await file.writeAsString(jsonEncode({'display': {'keep_screen_on': 'invalid'}}));
    await service.initialize();
    expect(service.value.display.keepScreenOn, isFalse);
    await service.update((s) => s.copyWith(display: s.display.copyWith(keepScreenOn: true)));
    expect((jsonDecode(await service.exportJson()) as Map)['display']['keep_screen_on'], isTrue);
    final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    (data['display'] as Map)['keep_screen_on'] = false;
    await file.writeAsString(jsonEncode(data));
    for (var i = 0; i < 60 && service.value.display.keepScreenOn; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(service.value.display.keepScreenOn, isFalse);
    await service.update((s) => s.copyWith(display: s.display.copyWith(keepScreenOn: true)));
    await service.reset();
    expect(service.value.display.keepScreenOn, isFalse);
  });

  test('confirm-exit preference validates, persists, reloads and resets', () async {
    await file.writeAsString(jsonEncode({'display': {'confirm_exit': 'invalid'}}));
    await service.initialize();
    expect(service.value.display.confirmExit, isFalse);
    await service.update((s) => s.copyWith(display: s.display.copyWith(confirmExit: true)));
    expect((jsonDecode(await service.exportJson()) as Map)['display']['confirm_exit'], isTrue);
    final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    (data['display'] as Map)['confirm_exit'] = false;
    await file.writeAsString(jsonEncode(data));
    for (var i = 0; i < 60 && service.value.display.confirmExit; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(service.value.display.confirmExit, isFalse);
    await service.update((s) => s.copyWith(display: s.display.copyWith(confirmExit: true)));
    await service.reset();
    expect(service.value.display.confirmExit, isFalse);
  });

  test('distance settings persist, reload externally, export and reset', () async {
    await file.writeAsString('{}');
    await service.initialize();
    expect(service.value.units.distance, DistanceUnit.metricAuto);
    final choices = {
      DistanceUnit.metricAuto: 'metric_auto',
      DistanceUnit.imperial: 'imperial',
      DistanceUnit.nautical: 'nautical',
    };
    for (final entry in choices.entries) {
      await service.update((s) => s.copyWith(units: s.units.copyWith(distance: entry.key)));
      expect((jsonDecode(await service.exportJson()) as Map)['units']['distance'], entry.value);
    }
    var notifications = 0;
    service.addListener(() => notifications++);
    final config = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    (config['units'] as Map)['distance'] = 'imperial';
    await file.writeAsString(jsonEncode(config));
    for (var i = 0; i < 60 && service.value.units.distance != DistanceUnit.imperial; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(service.value.units.distance, DistanceUnit.imperial);
    expect(notifications, greaterThan(0));
    await service.reset();
    expect(service.value.units.distance, DistanceUnit.metricAuto);
  });

  test('obsolete metres-only values migrate to the metric default', () async {
    for (final old in ['metric_m', 'meters']) {
      await file.writeAsString(jsonEncode({'units': {'distance': old}, 'custom': 'preserved'}));
      final restored = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
      await restored.initialize();
      expect(restored.value.units.distance, DistanceUnit.metricAuto);
      final json = jsonDecode(await file.readAsString()) as Map;
      expect(json['units']['distance'], 'metric_auto');
      expect(json['custom'], 'preserved');
      restored.dispose();
    }
  });

  test('area format persists, reloads externally and resets independently of distance', () async {
    await file.writeAsString(jsonEncode({'units': {'distance': 'imperial'}}));
    await service.initialize();
    expect(service.value.units.area, AreaUnit.metric);
    expect(service.value.units.distance, DistanceUnit.imperial);
    for (final unit in AreaUnit.values) {
      await service.update((s) => s.copyWith(units: s.units.copyWith(area: unit)));
      expect((jsonDecode(await service.exportJson()) as Map)['units']['area'], unit.name);
      expect(service.value.units.distance, DistanceUnit.imperial);
    }
    var notifications = 0;
    service.addListener(() => notifications++);
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    (json['units'] as Map)['area'] = 'metricHectares';
    await file.writeAsString(jsonEncode(json));
    for (var i = 0; i < 60 && service.value.units.area != AreaUnit.metricHectares; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(service.value.units.area, AreaUnit.metricHectares);
    expect(notifications, greaterThan(0));
    await service.reset();
    expect(service.value.units.area, AreaUnit.metric);
  });

  test('quick options persist without duplicates across service restarts', () async {
    await service.initialize();
    await service.rememberQuickOption('line_width');
    await service.rememberQuickOption('line_width');
    await service.rememberQuickOption('bearing_unit');
    final restored = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    await restored.initialize();
    expect(restored.quickOptions, ['line_width', 'bearing_unit']);
    restored.dispose();
  });

  test('circular scale is off by default and persists independently', () async {
    await service.initialize();
    expect(service.value.display.circularScale, isFalse);
    await service.update((s) => s.copyWith(display: s.display.copyWith(circularScale: true)));
    final restored = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    await restored.initialize();
    expect(restored.value.display.circularScale, isTrue);
    restored.dispose();
  });

  test('rotation gesture preference persists and defaults to enabled', () async {
    await service.initialize();
    expect(service.value.display.rotateGesture, isTrue);
    await service.update((s) => s.copyWith(display: s.display.copyWith(rotateGesture: false)));
    final restored = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    await restored.initialize();
    expect(restored.value.display.rotateGesture, isFalse);
    restored.dispose();
  });

  test('pinch zoom defaults on and persists independently of rotation', () async {
    await service.initialize();
    expect(service.value.display.pinchZoomEnabled, isTrue);
    await service.update((current) => current.copyWith(
      display: current.display.copyWith(pinchZoomEnabled: false),
    ));
    final restored = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    addTearDown(restored.dispose);
    await restored.initialize();
    expect(restored.value.display.pinchZoomEnabled, isFalse);
    expect(restored.value.display.rotateGesture, isTrue);
  });

  test('perspective defaults on and persists independently of pinch and rotation', () async {
    await service.initialize();
    expect(service.value.display.perspectiveEnabled, isTrue);
    await service.update((current) => current.copyWith(
      display: current.display.copyWith(perspectiveEnabled: false),
    ));
    final restored = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    addTearDown(restored.dispose);
    await restored.initialize();
    expect(restored.value.display.perspectiveEnabled, isFalse);
    expect(restored.value.display.pinchZoomEnabled, isTrue);
    expect(restored.value.display.rotateGesture, isTrue);
  });

  test('trip computer autostart persists independently of map perspective', () async {
    await service.initialize();
    expect(service.value.display.tripComputerAutoStart, isTrue);
    await service.update((s) => s.copyWith(display: s.display.copyWith(tripComputerAutoStart: false)));
    expect(service.value.display.perspectiveEnabled, isTrue);
    final restarted = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    addTearDown(restarted.dispose);
    await restarted.initialize();
    expect(restarted.value.display.tripComputerAutoStart, isFalse);
    expect(restarted.value.display.perspectiveEnabled, isTrue);
  });

  test('long press target and waypoint choices survive restart', () async {
    await service.initialize();
    await service.update(
      (s) => s.copyWith(
        display: s.display.copyWith(longPressMapOnly: true, longPressTarget: true, longPressWaypoint: true),
      ),
    );
    final restored = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    await restored.initialize();
    expect(restored.value.display.longPressMapOnly, isTrue);
    expect(restored.value.display.longPressTarget, isTrue);
    expect(restored.value.display.longPressWaypoint, isTrue);
    restored.dispose();
  });

  test('long press replaces conflicts and saves compatible actions across restart', () async {
    await service.initialize();
    Future<void> choose(LongPressMapAction action) =>
        service.update((s) => s.copyWith(display: s.display.setLongPressAction(action, true)));
    const mapAndTarget = {LongPressMapAction.mapOnly, LongPressMapAction.target};
    await choose(LongPressMapAction.target);
    await choose(LongPressMapAction.waypoint);
    await choose(LongPressMapAction.screensaver);
    expect(service.value.display.longPressActions, {
      LongPressMapAction.target, LongPressMapAction.waypoint, LongPressMapAction.screensaver,
    });
    await choose(LongPressMapAction.mapOnly);
    expect(service.value.display.longPressActions, {...mapAndTarget, LongPressMapAction.waypoint});
    await choose(LongPressMapAction.photo);
    expect(service.value.display.longPressActions, {...mapAndTarget, LongPressMapAction.photo});
    await choose(LongPressMapAction.detailUp);
    expect(service.value.display.longPressActions, {
      ...mapAndTarget, LongPressMapAction.detailUp, LongPressMapAction.photo,
    });
    await choose(LongPressMapAction.audio);
    await choose(LongPressMapAction.detailDown);
    expect(service.value.display.longPressActions, {
      ...mapAndTarget, LongPressMapAction.detailDown, LongPressMapAction.audio,
    });
    await choose(LongPressMapAction.waypoint);
    expect(service.value.display.longPressActions, {
      ...mapAndTarget, LongPressMapAction.detailDown, LongPressMapAction.waypoint,
    });
    await choose(LongPressMapAction.screensaver);
    await choose(LongPressMapAction.audio);
    final restarted = SettingsService(file: () async => file, preferences: SharedPreferences.getInstance);
    addTearDown(restarted.dispose);
    await restarted.initialize();
    expect(restarted.value.display.longPressActions, {
      LongPressMapAction.target,
      LongPressMapAction.screensaver,
      LongPressMapAction.audio,
    });
  });

  test('old long press configurations retain compatible choices and normalize conflicts', () {
    final errors = <String>[];
    const conflicting = DisplaySettings(
      longPressTarget: true, longPressWaypoint: true,
      longPressScreensaver: true, longPressDetailUp: true, longPressDetailDown: true,
      longPressPhoto: true, longPressAudio: true,
    );
    final config = SettingsConfig.fromJson({'display': conflicting.toJson()}, onInvalid: errors.add);
    expect(config.display.longPressActions, {
      LongPressMapAction.mapOnly,
      LongPressMapAction.target,
      LongPressMapAction.detailUp,
      LongPressMapAction.waypoint,
    });
    expect(errors, contains('display.long_press_actions'));
  });

  test('long press actions always have a selected default, including invalid config and reset', () async {
    await service.initialize();
    expect(service.value.display.longPressMapOnly, isTrue);
    await service.update(
      (s) => s.copyWith(
        display: s.display.copyWith(longPressMapOnly: false, longPressTarget: false, longPressWaypoint: false),
      ),
    );
    expect(service.value.display.longPressMapOnly, isTrue);
    final errors = <String>[];
    final invalid = SettingsConfig.fromJson({
      'display': {'long_press_map_only': false, 'long_press_target': false, 'long_press_waypoint': false},
    }, onInvalid: errors.add);
    expect(invalid.display.longPressMapOnly, isTrue);
    expect(errors, contains('display.long_press_actions'));
    await service.reset();
    expect(service.value.display.longPressMapOnly, isTrue);
  });

  test('validates individual values and reports unknown fields', () {
    final unknown = <String>[];
    final invalid = <String>[];
    final config = SettingsConfig.fromJson(
      {
        'line': {'width_dp': -5, 'color': '#11aaBB', 'future': 3},
        'units': {'short_precision': 9, 'bearing_precision': 2},
      },
      onUnknown: unknown.add,
      onInvalid: invalid.add,
    );
    expect(config.line.widthDp, 2.5);
    expect(config.line.color, '#11AABB');
    expect(config.units.shortPrecision, 1);
    expect(config.units.bearingPrecision, 2);
    expect(unknown, ['line.future']);
    expect(invalid, containsAll(['line.width_dp', 'units.short_precision']));
  });

  test('preserves unknown keys when changing and resetting settings', () async {
    await file.writeAsString(
      jsonEncode({
        'schema_version': 1,
        'line': {'visible': true, 'future': 123},
        'plugin': 7,
      }),
    );
    await service.initialize();
    await service.update((s) => s.copyWith(line: s.line.copyWith(widthDp: 4)));
    var json = jsonDecode(await file.readAsString()) as Map;
    expect(json['plugin'], 7);
    expect((json['line'] as Map)['future'], 123);
    expect((json['line'] as Map)['width_dp'], 4);
    expect((jsonDecode(await service.exportJson()) as Map)['plugin'], 7);
    await service.reset();
    json = jsonDecode(await file.readAsString()) as Map;
    expect((json['line'] as Map)['width_dp'], 2.5);
    expect(json['plugin'], 7);
  });

  test('keeps invalid file intact until explicit reset and saves a backup', () async {
    await file.writeAsString('{broken');
    await service.initialize();
    expect(service.value.line.widthDp, 2.5);
    expect(await file.readAsString(), '{broken');
    await expectLater(service.update((s) => s.copyWith(line: s.line.copyWith(widthDp: 4))), throwsFormatException);
    expect(await file.readAsString(), '{broken');
    await service.reset();
    expect(jsonDecode(await file.readAsString()), isA<Map>());
    final backups = dir.listSync().whereType<File>().where((f) => f.path.contains('.invalid.')).toList();
    expect(backups, hasLength(1));
    expect(await backups.single.readAsString(), '{broken');
  });

  test('reloads external edits and serializes rapid changes', () async {
    await service.initialize();
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    (json['line'] as Map)['width_dp'] = 5;
    await file.writeAsString(jsonEncode(json));
    for (var i = 0; i < 60 && service.value.line.widthDp != 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(service.value.line.widthDp, 5);
    await Future.wait([
      service.update((s) => s.copyWith(line: s.line.copyWith(widthDp: 6))),
      service.update((s) => s.copyWith(display: s.display.copyWith(targetStatus: true))),
    ]);
    expect(service.value.line.widthDp, 6);
    expect(service.value.display.targetStatus, isTrue);
  });

  test('config serialization round trips', () {
    const config = SettingsConfig(
      line: TargetLineSettings(pattern: LinePattern.dashed, widthDp: 4),
      units: UnitSettings(distance: DistanceUnit.miles),
      display: DisplaySettings(labelPosition: LabelPosition.top, labelFontSize: 20),
    );
    final parsed = SettingsConfig.fromJson(jsonDecode(jsonEncode(config.toJson())) as Map<String, dynamic>);
    expect(parsed.toJson(), config.toJson());
  });
}
