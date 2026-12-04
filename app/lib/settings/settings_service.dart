import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:app/menu/menu_toggles.dart';
import 'package:app/storage/storage_paths.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'settings_model.dart';

/// Persists the settings file as the authoritative source and mirrors it to preferences.
class SettingsService extends ChangeNotifier {
  SettingsService({
    required Future<File> Function() file,
    required Future<SharedPreferences> Function() preferences,
    Future<Map<String, bool>> Function()? legacy,
  }) : _fileProvider = file,
       _preferencesProvider = preferences,
       _legacy = legacy;

  final Future<File> Function() _fileProvider;
  final Future<SharedPreferences> Function() _preferencesProvider;
  final Future<Map<String, bool>> Function()? _legacy;
  static const cacheKey = 'target_settings_cache_v1';
  static const quickOptionsKey = 'settings_quick_options_v1';
  List<String> _quickOptions = [];
  List<String> get quickOptions => List.unmodifiable(_quickOptions);
  final _encoder = const JsonEncoder.withIndent('  ');
  SettingsConfig _value = const SettingsConfig();
  SettingsConfig get value => _value;
  final ValueNotifier<bool> nightMode = ValueNotifier(false);

  void _publish(SettingsConfig next) {
    _value = next;
    if (_disposed) return;
    if (nightMode.value != next.display.nightMode) nightMode.value = next.display.nightMode;
    notifyListeners();
  }

  File? _file;
  File? get configFile => _file;
  StreamSubscription<FileSystemEvent>? _watcher;
  Timer? _debounce;
  Future<void>? _initialization;
  Future<void> _writes = Future.value();
  String? _lastRead;
  bool _disposed = false;

  Future<void> initialize() => _initialization ??= _initialize();

  void _log(String message, {int level = 500, Object? error}) =>
      developer.log(message, name: 'SabyrMap.Settings', level: level, error: error);

  SettingsConfig _parse(Map<String, dynamic> json) => SettingsConfig.fromJson(
    json,
    onUnknown: (key) => _log('Unknown setting: $key', level: 900),
    onInvalid: (key) => _log('Invalid setting: $key', level: 1000),
  );

  Future<void> _initialize() async {
    try {
      try {
        final preferences = await _preferencesProvider();
        _quickOptions = preferences.getStringList(quickOptionsKey) ?? [];
      } catch (error) {
        _log('Cannot load quick options', level: 900, error: error);
      }
      final file = await _fileProvider();
      await file.parent.create(recursive: true);
      _file = file;
      if (await file.exists()) {
        await _reload();
      } else {
        final legacy = await _legacy?.call() ?? {};
        _value = _value.copyWith(
          line: _value.line.copyWith(visible: legacy[MenuToggle.waypointsTargetLine.name]),
          display: _value.display.copyWith(
            targetStatus: legacy[MenuToggle.waypointsTargetStatus.name],
            centerCoordinates: legacy[MenuToggle.settingsCenterCoordinates.name],
            coordinateSystem: legacy[MenuToggle.settingsSk42Grid.name] == true ? 'sk42' : 'wgs84',
            nightMode: legacy[MenuToggle.settingsNightMode.name],
          ),
        );
        await _write(_value, preserveExisting: false);
        _publish(_value);
      }
      if (!_disposed) {
        _watcher = file.parent.watch().listen((event) {
          if (p.basename(event.path) != p.basename(file.path)) return;
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 200), () {
            final pending = _writes.then((_) => _reload());
            _writes = pending.catchError((Object e) => _log('Cannot reload settings', level: 1000, error: e));
          });
        }, onError: (Object e) => _log('Unable to watch config', level: 1000, error: e));
      }
      _log('Settings loaded from ${file.path}');
    } catch (e) {
      _log('Unable to initialize settings; defaults remain active', level: 1000, error: e);
    }
  }

  Future<void> _reload() async {
    final file = _file;
    if (file == null) return;
    try {
      if (!await file.exists()) return; // Editors can replace a file atomically.
      final raw = await file.readAsString();
      if (raw == _lastRead) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) throw const FormatException('Config root must be an object');
      if (decoded['schema_version'] != null && decoded['schema_version'] != 1) {
        throw const FormatException('Unsupported config schema');
      }
      final next = _parse(decoded);
      final units = decoded['units'];
      final oldDistance = units is Map ? units['distance'] : null;
      if (oldDistance == 'metric_m' || oldDistance == 'meters') {
        await _write(next);
      } else {
        _lastRead = raw;
      }
      _publish(next);
      await _mirror(next);
    } catch (e) {
      // Keep the last valid settings; never replace a damaged user file on reload.
      _log('Invalid config; keeping last valid settings', level: 1000, error: e);
    }
  }

  Future<void> update(SettingsConfig Function(SettingsConfig current) change) {
    final result = _writes.then((_) async {
      await initialize();
      await _reload();
      var next = change(_value);
      final display = next.display.normalizeLongPressActions();
      if (!identical(display, next.display)) {
        next = next.copyWith(display: display);
      }
      await _write(next);
      _publish(next);
    });
    _writes = result.catchError((Object _) {});
    return result;
  }

  Future<void> rememberQuickOption(String key) async {
    await initialize();
    if (_quickOptions.contains(key)) return;
    final prefs = await _preferencesProvider();
    _quickOptions = [..._quickOptions, key];
    await prefs.setStringList(quickOptionsKey, _quickOptions);
    if (!_disposed) notifyListeners();
  }

  Future<void> reset() {
    final result = _writes.then((_) async {
      await initialize();
      final file = _file;
      if (file == null) throw StateError('Settings file is unavailable');
      if (await file.exists()) {
        try {
          final json = jsonDecode(await file.readAsString());
          if (json is! Map<String, dynamic> || (json['schema_version'] != null && json['schema_version'] != 1)) {
            throw const FormatException('Invalid or unsupported config');
          }
        } catch (_) {
          // Reset is explicit; retain the original file as a backup.
          final backup = File('${file.path}.invalid.${DateTime.now().microsecondsSinceEpoch}');
          await file.copy(backup.path);
          await _write(const SettingsConfig(), preserveExisting: false);
          _publish(const SettingsConfig());
          return;
        }
      }
      await _write(const SettingsConfig());
      _publish(const SettingsConfig());
    });
    _writes = result.catchError((Object _) {});
    return result;
  }

  Future<String> exportJson() async {
    await initialize();
    await _writes;
    final file = _file;
    if (file != null && await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic> && (decoded['schema_version'] == null || decoded['schema_version'] == 1)) {
          return '${_encoder.convert(decoded)}\n';
        }
      } on FormatException {
        // Export the last valid settings if a manually edited file is malformed.
      }
    }
    return '${_encoder.convert(_value.toJson())}\n';
  }

  Future<void> _write(SettingsConfig value, {bool preserveExisting = true}) async {
    final file = _file;
    if (file == null) throw StateError('Settings file is unavailable');
    final Map<String, dynamic> merged = {};
    if (preserveExisting && await file.exists()) {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic> || (decoded['schema_version'] != null && decoded['schema_version'] != 1)) {
        throw const FormatException('Cannot overwrite an invalid or unsupported config');
      }
      merged.addAll(decoded);
    }
    // The legacy field is consumed on read; avoid retaining two competing values.
    final oldDisplay = merged['display'];
    if (oldDisplay is Map) {
      merged['display'] = Map<String, dynamic>.from(oldDisplay)
        ..remove('coordinate_system')
        ..remove('additional_coordinate_system');
    }
    if (value.display.coordinatePrecision == null && merged['display'] is Map) {
      merged['display'] = Map<String, dynamic>.from(merged['display'] as Map)..remove('coordinate_precision');
    }
    if (merged['display'] is Map) {
      final display = Map<String, dynamic>.from(merged['display'] as Map);
      if (value.display.coordinateCrs == null) display.remove('location_crs');
      if (value.display.additionalCoordinateCrs == null) display.remove('secondary_location_crs');
      merged['display'] = display;
    }
    // Preserve unknown keys for forward compatibility.
    for (final entry in value.toJson().entries) {
      final old = merged[entry.key];
      final next = entry.value;
      merged[entry.key] = old is Map && next is Map ? {...old.map((k, v) => MapEntry(k.toString(), v)), ...next} : next;
    }
    final raw = '${_encoder.convert(merged)}\n';
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(raw, flush: true);
    await temporary.rename(file.path);
    _lastRead = raw;
    await _mirror(value);
  }

  Future<void> _mirror(SettingsConfig value) async {
    try {
      final prefs = await _preferencesProvider();
      await prefs.setString(cacheKey, jsonEncode(value.toJson()));
    } catch (e) {
      _log('Cannot update settings cache', level: 900, error: e);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    unawaited(_watcher?.cancel());
    nightMode.dispose();
    super.dispose();
  }
}

final settingsServiceProvider = Provider<SettingsService>((ref) {
  final service = SettingsService(
    file: () async => File(p.join((await StoragePaths.resolve()).appRoot, 'settings.json')),
    preferences: SharedPreferences.getInstance,
    legacy: () => ref.read(menuTogglesStoreProvider).load(),
  );
  unawaited(service.initialize());
  ref.onDispose(service.dispose);
  return service;
});
