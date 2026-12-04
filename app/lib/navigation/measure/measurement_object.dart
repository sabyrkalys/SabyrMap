import 'dart:convert';

import '../../landmarks/models/landmark_file.dart';
import 'measure_state.dart';

extension MeasurementObject on MeasureState {
  TrackObject toTrackObject() => TrackObject(
    userMetadata: LandmarkMetadata(
      entries: {
        'name': name,
        'measurement_mode': mode.name,
        if (manualHeights.isNotEmpty) 'measurement_manual_heights': jsonEncode(manualHeights.toList()..sort()),
      },
    ),
    segments: segments.isEmpty
        ? [TrackSegment(locations: points)]
        : [
            for (final segment in segments)
              TrackSegment(
                locations: [segment.from, segment.to],
                userMetadata: LandmarkMetadata(
                  entries: {
                    'color': mode == MeasureMode.distance ? segment.segmentColor : slopeColor(segment.slopePercent),
                  },
                ),
              ),
          ],
  );
}

int slopeColor(double? percent) => percent == null || percent.abs() < .05
    ? 0xFF616161
    : percent > 0
    ? 0xFFD32F2F
    : 0xFF1565C0;
