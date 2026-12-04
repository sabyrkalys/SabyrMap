import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/landmark_services_provider.dart';
import '../../landmarks/composite/distance/haversine.dart';
import '../../landmarks/composite/edit_mode/edit_commands.dart';
import '../../landmarks/composite/edit_mode/edit_mode_controller.dart';
import '../../landmarks/models/landmark_file.dart';
import 'routing_engine.dart';

abstract final class RoutingDefaultsStore {
  static Future<RoutingProfile> load() async {
    try {
      final name = (await SharedPreferences.getInstance()).getString('routing.profile');
      return RoutingProfile.values.where((p) => p.name == name).firstOrNull ?? RoutingProfile.car;
    } catch (_) {
      return RoutingProfile.car;
    }
  }

  static Future<void> save(RoutingProfile profile) async {
    try {
      await (await SharedPreferences.getInstance()).setString('routing.profile', profile.name);
    } catch (_) {}
  }
}

// Deferred at the user's request; keep the prototype available for future work/tests.
final autoRoutingEnabledProvider = Provider<bool>((ref) => false);

final routingEngineProvider = Provider<RoutingEngine>((ref) {
  final engine = OsrmRoutingEngine();
  ref.onDispose(engine.cancel);
  return engine;
});

final autoRoutingProvider = Provider<AutoRoutingController>((ref) {
  final controller = AutoRoutingController(
    ref.read(landmarkServicesProvider).editMode,
    ref.read(routingEngineProvider),
  );
  ref.onDispose(controller.dispose);
  return controller;
});

class AutoRoutingController extends ChangeNotifier {
  AutoRoutingController(this.editMode, this.engine, {Future<void> Function(RoutingProfile)? remember})
    : _remember = remember ?? RoutingDefaultsStore.save {
    editMode.addListener(_editChanged);
  }

  final EditModeController editMode;
  final RoutingEngine engine;
  final Future<void> Function(RoutingProfile) _remember;
  LandmarkMetadata? _metadata;
  List<LandmarkLocation> _anchors = [];
  List<RoutingLeg> _legs = [];
  RoutingProfile profile = RoutingProfile.car;
  RoutingFailure? error;
  bool busy = false;
  bool _applying = false;
  int _revision = 0;
  List<LandmarkLocation>? _retryAnchors;
  RoutingProfile? _retryProfile;

  bool get active => _metadata != null && identical(editMode.state.target?.object.userMetadata, _metadata);
  List<LandmarkLocation> get anchors => List.unmodifiable(_anchors);
  double get distanceMeters => _legs.fold(0, (sum, leg) => sum + leg.distanceMeters);
  double? get durationSeconds =>
      profile == RoutingProfile.manual ? null : _legs.fold(0.0, (sum, leg) => sum! + (leg.durationSeconds ?? 0));
  bool get canSave => active && !busy && _retryAnchors == null && _legs.isNotEmpty && !editMode.isSaving;
  bool get canRetry => _retryAnchors != null;
  bool get canDelete => active && !editMode.isSaving && (_anchors.length > 1 || _retryAnchors != null);

  void start({
    required LandmarkLocation origin,
    required LandmarkMetadata metadata,
    required String folder,
    required RoutingProfile profile,
  }) {
    if (!validRoutingLocation(origin) || editMode.isSaving) throw StateError('Cannot start routing');
    _cancelRequest();
    _metadata = metadata;
    _anchors = [origin];
    _legs = [];
    this.profile = profile;
    error = null;
    _applying = true;
    try {
      editMode.startNew(LandmarkType.track, folder: folder, metadata: metadata);
      _publish();
    } finally {
      _applying = false;
    }
    unawaited(_remember(profile));
    notifyListeners();
  }

  Future<void> add(LandmarkLocation point) async {
    if (!active || busy || editMode.isSaving) return;
    if (!validRoutingLocation(point) || Haversine.distance(_anchors.last, point) < 1) return;
    if (_anchors.length >= RoutingConfig.maxAnchors) {
      error = RoutingFailure.limit;
      notifyListeners();
      return;
    }
    await _calculate([..._anchors, point], profile, append: true);
  }

  Future<void> changeProfile(RoutingProfile next) async {
    if (!active || busy || editMode.isSaving || next == profile) return;
    if (_anchors.length < 2) {
      profile = next;
      error = null;
      _clearRetry();
      _publish();
      unawaited(_remember(next));
      notifyListeners();
      return;
    }
    await _calculate(List.of(_anchors), next, append: false);
  }

  Future<void> retry() async {
    final anchors = _retryAnchors, next = _retryProfile;
    if (!active || busy || editMode.isSaving || anchors == null || next == null) return;
    await _calculate(anchors, next, append: anchors.length == _anchors.length + 1 && next == profile);
  }

  /// Stops a pending calculation before asking whether to discard the draft.
  void pause() {
    if (!active || !busy) return;
    _revision++;
    engine.cancel();
    busy = false;
    error = RoutingFailure.cancelled;
    notifyListeners();
  }

  Future<void> _calculate(List<LandmarkLocation> candidates, RoutingProfile next, {required bool append}) async {
    final revision = ++_revision;
    _retryAnchors = candidates;
    _retryProfile = next;
    error = null;
    busy = true;
    notifyListeners();
    try {
      final List<RoutingLeg> legs;
      if (next == RoutingProfile.manual) {
        legs = [
          for (var i = 1; i < candidates.length; i++)
            RoutingLeg(
              locations: List.unmodifiable([candidates[i - 1], candidates[i]]),
              distanceMeters: Haversine.distance(candidates[i - 1], candidates[i]),
            ),
        ];
      } else {
        final calculated = await engine.route(append ? candidates.sublist(candidates.length - 2) : candidates, next);
        legs = append ? [..._legs, ...calculated] : calculated;
      }
      if (revision != _revision || !active) return;
      if (legs.length != candidates.length - 1 ||
          legs.any(
            (leg) =>
                leg.locations.length < 2 ||
                !leg.distanceMeters.isFinite ||
                leg.distanceMeters < 0 ||
                (leg.durationSeconds != null && (!leg.durationSeconds!.isFinite || leg.durationSeconds! < 0)) ||
                leg.locations.any((p) => !validRoutingLocation(p)),
          ) ||
          legs.fold(0, (n, leg) => n + leg.locations.length) > RoutingConfig.maxLocations) {
        throw const RoutingException(RoutingFailure.invalidResponse);
      }
      final oldAnchors = _anchors, oldLegs = _legs, oldProfile = profile;
      _anchors = List.of(candidates);
      _legs = List.of(legs);
      profile = next;
      if (!_publish()) {
        _anchors = oldAnchors;
        _legs = oldLegs;
        profile = oldProfile;
        throw const RoutingException(RoutingFailure.invalidResponse);
      }
      _clearRetry();
      unawaited(_remember(next));
    } on RoutingException catch (e) {
      if (revision == _revision && active) error = e.failure;
    } catch (_) {
      if (revision == _revision && active) error = RoutingFailure.unavailable;
    } finally {
      if (revision == _revision && active) {
        busy = false;
        notifyListeners();
      }
    }
  }

  /// Removing a leg never needs a connection, including after a failed request.
  void removeLast() {
    if (!canDelete) return;
    final pending = _retryAnchors != null;
    _cancelRequest();
    error = null;
    if (!pending && _anchors.length > 1) {
      _anchors = _anchors.sublist(0, _anchors.length - 1);
      _legs = _legs.sublist(0, _legs.length - 1);
      _publish();
    }
    notifyListeners();
  }

  bool _publish() {
    if (!active) return false;
    final previous = _metadata!;
    final metadata = LandmarkMetadata(
      version: previous.version,
      entries: {
        for (final entry in previous.entries.entries)
          if (entry.key != 'routing_duration_s') entry.key: entry.value,
        'routing_profile': profile.name,
        'routing_source': profile == RoutingProfile.manual ? 'manual' : 'OSRM',
        if (durationSeconds case final seconds?) 'routing_duration_s': seconds,
      },
    );
    final segments = _legs.isEmpty
        ? [TrackSegment(locations: List.unmodifiable(_anchors))]
        : [for (final leg in _legs) TrackSegment(locations: leg.locations)];
    _metadata = metadata;
    _applying = true;
    try {
      if (editMode.execute(ReplaceTrackGeometryCommand(segments: segments, metadata: metadata))) return true;
      _metadata = previous;
      return false;
    } finally {
      _applying = false;
    }
  }

  void _editChanged() {
    if (_applying || _metadata == null || active) return;
    _cancelRequest();
    _metadata = null;
    _anchors = [];
    _legs = [];
    error = null;
    notifyListeners();
  }

  void _clearRetry() {
    _retryAnchors = null;
    _retryProfile = null;
  }

  void _cancelRequest() {
    _revision++;
    engine.cancel();
    busy = false;
    _clearRetry();
  }

  @override
  void dispose() {
    editMode.removeListener(_editChanged);
    _cancelRequest();
    super.dispose();
  }
}
