import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:async';

import '../settings/settings_service.dart';

/// Every persisted checkbox/switch in the menu panels, with its default
/// from the mockup. Values are saved by [Enum.name], so renaming a value
/// resets it to its default.
enum MenuToggle {
  settingsSk42Grid(false),
  settingsNightMode(false),
  settingsCenterCoordinates(true),
  mapsCacheOnly(false),
  mapsLoadingIndicators(true),
  mapsMapName(false),
  mapsMapScale(true),
  mapsScaleBar(true),
  waypointsNames(true),
  waypointsTargetLine(true),
  waypointsTargetStatus(true),
  positioningGeolocation(false),
  positioningRotateByMovement(false),
  positioningDistanceLine(true),
  positioningStatus(true),
  positioningRecordingStatus(true),
  orientationRotateByCompass(true),
  orientationShowCompass(false),
  orientationCompassStatus(true);

  const MenuToggle(this.defaultValue);

  final bool defaultValue;
}

abstract class MenuTogglesStore {
  Future<Map<String, bool>> load();
  Future<void> save(Map<String, bool> values);
}

/// Local-only, like the map camera and waypoint icon assignments.
class SecureMenuTogglesStore implements MenuTogglesStore {
  SecureMenuTogglesStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'menu_toggles';

  final FlutterSecureStorage _storage;

  @override
  Future<Map<String, bool>> load() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return {};
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final entry in json.entries)
          if (entry.value is bool) entry.key: entry.value as bool,
      };
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> save(Map<String, bool> values) => _storage.write(key: _key, value: jsonEncode(values));
}

final menuTogglesStoreProvider = Provider<MenuTogglesStore>((ref) => SecureMenuTogglesStore());

/// Starts from the defaults and applies saved values once they are read. A
/// toggle the user changes before the read finishes keeps the user's value.
class MenuTogglesController extends Notifier<Map<MenuToggle, bool>> {
  final Set<MenuToggle> _changedBeforeLoad = {};
  static const _unified = {
    MenuToggle.waypointsTargetLine,
    MenuToggle.waypointsTargetStatus,
    MenuToggle.settingsCenterCoordinates,
    MenuToggle.settingsSk42Grid,
    MenuToggle.settingsNightMode,
  };

  Map<MenuToggle, bool> _unifiedValues(SettingsService settings) => {
    MenuToggle.waypointsTargetLine: settings.value.line.visible,
    MenuToggle.waypointsTargetStatus: settings.value.display.targetStatus,
    MenuToggle.settingsCenterCoordinates: settings.value.display.centerCoordinates,
    MenuToggle.settingsSk42Grid: settings.value.display.coordinateSystem == 'sk42',
    MenuToggle.settingsNightMode: settings.value.display.nightMode,
  };

  @override
  Map<MenuToggle, bool> build() {
    final settings = ref.read(settingsServiceProvider);
    void sync() {
      if (!ref.mounted) return;
      final values = _unifiedValues(settings);
      if (values.entries.any((entry) => state[entry.key] != entry.value)) {
        state = {...state, ...values};
      }
    }

    settings.addListener(sync);
    ref.onDispose(() => settings.removeListener(sync));
    _load();
    return {for (final toggle in MenuToggle.values) toggle: toggle.defaultValue, ..._unifiedValues(settings)};
  }

  Future<void> _load() async {
    final Map<String, bool> saved;
    try {
      saved = await ref.read(menuTogglesStoreProvider).load();
    } catch (_) {
      return;
    }
    if (!ref.mounted) return;
    final next = {...state};
    for (final toggle in MenuToggle.values) {
      final value = saved[toggle.name];
      if (value != null && !_unified.contains(toggle) && !_changedBeforeLoad.contains(toggle)) next[toggle] = value;
    }
    state = next;
    // A set() before the read saved defaults for every other toggle; save
    // again so the values just loaded are not lost from storage.
    if (_changedBeforeLoad.isNotEmpty) _save();
  }

  void set(MenuToggle toggle, bool value) {
    _changedBeforeLoad.add(toggle);
    state = {...state, toggle: value};
    _save();
    if (_unified.contains(toggle)) {
      final settings = ref.read(settingsServiceProvider);
      unawaited(
        settings
            .update(
              (current) => switch (toggle) {
                MenuToggle.waypointsTargetLine => current.copyWith(line: current.line.copyWith(visible: value)),
                MenuToggle.waypointsTargetStatus => current.copyWith(
                  display: current.display.copyWith(targetStatus: value),
                ),
                MenuToggle.settingsCenterCoordinates => current.copyWith(
                  display: current.display.copyWith(centerCoordinates: value),
                ),
                MenuToggle.settingsSk42Grid => current.copyWith(
                  display: current.display.copyWith(coordinateSystem: value ? 'sk42' : 'wgs84'),
                ),
                MenuToggle.settingsNightMode => current.copyWith(display: current.display.copyWith(nightMode: value)),
                _ => current,
              },
            )
            .catchError((Object _) {}),
      );
    }
  }

  void _save() {
    final store = ref.read(menuTogglesStoreProvider);
    final snapshot = {for (final entry in state.entries) entry.key.name: entry.value};
    unawaited(() async {
      try {
        // The original values stay intact for the one-time JSON migration.
        final saved = await store.load();
        for (final key in _unified) {
          if (saved.containsKey(key.name)) snapshot[key.name] = saved[key.name]!;
        }
        await store.save(snapshot);
      } catch (_) {}
    }());
  }
}

final menuTogglesProvider = NotifierProvider<MenuTogglesController, Map<MenuToggle, bool>>(MenuTogglesController.new);
