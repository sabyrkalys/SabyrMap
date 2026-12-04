import 'package:app/landmarks/models/landmark_location.dart';

import 'measure_segment.dart';

enum MeasureMode { distance, slope }

/// Измерение на карте.
class MeasureState {
  const MeasureState({
    this.points = const [],
    this.segments = const [],
    this.totalDistanceMeters = 0,
    this.panelVisible = false,
    this.mode = MeasureMode.distance,
    this.name = '',
    this.busy = false,
    this.saving = false,
    this.manualHeights = const {},
  });

  final List<LandmarkLocation> points;
  final List<MeasureSegment> segments;
  final double totalDistanceMeters;
  final MeasureMode mode;
  final String name;
  final bool busy;
  final bool saving;
  final Set<int> manualHeights;

  /// Панель измерения открыта.
  final bool panelVisible;

  /// Панель открыта (закрытое измерение остаётся на карте).
  bool get isActive => panelVisible;

  /// Есть что показать на карте.
  bool get hasMeasurement => points.isNotEmpty;
}
