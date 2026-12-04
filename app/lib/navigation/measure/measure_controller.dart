import 'package:app/landmarks/models/landmark_location.dart';
import 'package:flutter/foundation.dart';

import 'measure_calculator.dart';
import 'measure_segment.dart';
import 'measure_state.dart';

/// Local draft: missing elevation is never treated as zero.
class MeasureController extends ChangeNotifier {
  MeasureController({Future<double?> Function(LandmarkLocation)? elevationAt}) : _elevationAt = elevationAt;
  static const maxPoints = 500;
  final Future<double?> Function(LandmarkLocation)? _elevationAt;
  MeasureState _state = const MeasureState();
  MeasureState get state => _state;
  int _revision = 0;
  bool _disposed = false;
  Future<String?>? _pendingSave;

  Future<void> start(MeasureMode mode, LandmarkLocation origin, {required String name}) async {
    if (_disposed || _state.saving || !_valid(origin)) return;
    _revision++;
    _state = MeasureState(mode: mode, name: name, panelVisible: true);
    await addPosition(origin);
  }

  /// Synchronous for clients supplying coordinates with known heights.
  void addPoint(LandmarkLocation location) {
    if (_state.busy || _state.saving || _state.points.length >= maxPoints || !_valid(location)) return;
    _set([..._state.points, location], visible: true);
  }

  Future<void> addPosition(LandmarkLocation location) async {
    if (_state.busy || _state.saving || _state.points.length >= maxPoints || !_valid(location)) return;
    if (_state.points.isNotEmpty && MeasureCalculator.totalDistance([_state.points.last, location]) < .001) return;
    if (_state.mode == MeasureMode.distance || elevationMeters(location) != null) {
      addPoint(location);
      return;
    }
    final revision = ++_revision;
    _copy(busy: true);
    final height = await _height(location);
    if (revision != _revision) return;
    _set([..._state.points, withElevation(location, height)], visible: true, busy: false);
  }

  Future<void> changeMode(MeasureMode mode, {required String name}) async {
    if (_state.saving) return;
    final revision = ++_revision;
    _copy(mode: mode, name: name, visible: true, busy: mode == MeasureMode.slope);
    if (mode == MeasureMode.distance) {
      _copy(busy: false);
      return;
    }
    final points = <LandmarkLocation>[];
    for (final point in _state.points) {
      final height = elevationMeters(point) ?? await _height(point);
      if (revision != _revision) return;
      points.add(withElevation(point, height));
    }
    _set(points, visible: true, busy: false);
  }

  Future<double?> _height(LandmarkLocation point) async {
    try {
      final h = await _elevationAt?.call(point);
      return h != null && h.isFinite ? h : null;
    } catch (_) {
      return null;
    }
  }

  void setElevation(int index, double? meters) {
    if (_state.busy ||
        _state.saving ||
        index < 0 ||
        index >= _state.points.length ||
        meters != null && (!meters.isFinite || meters < -12000 || meters > 100000)) {
      return;
    }
    final points = List.of(_state.points);
    points[index] = withElevation(points[index], meters);
    final manual = {..._state.manualHeights};
    if (meters == null) {
      manual.remove(index);
    } else {
      manual.add(index);
    }
    _set(points, visible: _state.panelVisible, manual: manual);
  }

  void removeLast() {
    if (_state.saving) return;
    _revision++;
    if (_state.busy) {
      _copy(busy: false);
      return;
    }
    if (_state.points.isEmpty) {
      _copy(busy: false);
      return;
    }
    final points = _state.points.sublist(0, _state.points.length - 1);
    _set(
      points,
      visible: _state.panelVisible,
      busy: false,
      manual: {..._state.manualHeights.where((i) => i < points.length)},
    );
  }

  void rename(String name) {
    if (!_state.saving && name.trim().isNotEmpty) _copy(name: name.trim());
  }

  void clear() {
    if (_disposed || _state.saving) return;
    _revision++;
    _state = const MeasureState();
    notifyListeners();
  }

  void close() {
    if (_state.saving || !_state.panelVisible) return;
    _revision++;
    _copy(visible: false, busy: false);
  }

  void reopen() {
    if (!_state.panelVisible) _copy(visible: true);
  }

  Future<String?> save(Future<String> Function(MeasureState snapshot) write) =>
      _pendingSave ??= _save(write).whenComplete(() => _pendingSave = null);
  Future<String?> _save(Future<String> Function(MeasureState) write) async {
    if (_state.busy || _state.saving || _state.points.length < 2) return null;
    final snapshot = _state;
    _copy(saving: true);
    try {
      final path = await write(snapshot);
      _copy(saving: false);
      clear();
      return path;
    } catch (_) {
      _copy(saving: false);
      rethrow;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    super.dispose();
  }

  static bool _valid(LandmarkLocation p) =>
      p.latitude.isFinite && p.longitude.isFinite && p.latitude.abs() <= 90 && p.longitude.abs() <= 180;
  void _copy({bool? visible, bool? busy, bool? saving, MeasureMode? mode, String? name}) =>
      _set(_state.points, visible: visible ?? _state.panelVisible, busy: busy, saving: saving, mode: mode, name: name);
  void _set(
    List<LandmarkLocation> points, {
    required bool visible,
    bool? busy,
    bool? saving,
    MeasureMode? mode,
    String? name,
    Set<int>? manual,
  }) {
    if (_disposed) return;
    final nextMode = mode ?? _state.mode;
    final segments = MeasureCalculator.buildSegments(points, ellipsoidal: nextMode == MeasureMode.distance);
    _state = MeasureState(
      points: List.unmodifiable(points),
      segments: List.unmodifiable(segments),
      totalDistanceMeters: segments.fold(0.0, (total, segment) => total + segment.distanceMeters),
      panelVisible: visible,
      mode: mode ?? _state.mode,
      name: name ?? _state.name,
      busy: busy ?? _state.busy,
      saving: saving ?? _state.saving,
      manualHeights: Set.unmodifiable(manual ?? _state.manualHeights),
    );
    notifyListeners();
  }
}
