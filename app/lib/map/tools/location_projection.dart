import 'dart:math' as math;

import 'package:maplibre_gl/maplibre_gl.dart' show LatLng;

import '../../landmarks/drafts/marker_draft.dart';
import '../../landmarks/models/landmark_file.dart';
import '../../landmarks/services/landmark_services.dart';

enum ProjectionMode {
  distance,
  bearing,
  reverseBearing,
  distanceBearing,
  distanceReverseBearing;

  bool get hasDistance => this != bearing && this != reverseBearing;
  bool get hasBearing => this != distance;
  bool get reversed => this == reverseBearing || this == distanceReverseBearing;
}

enum ProjectionDistanceUnit {
  meters(1, 'м', 'm'),
  kilometers(1000, 'км', 'km'),
  feet(.3048, 'ft', 'ft'),
  miles(1609.344, 'mi', 'mi'),
  nauticalMiles(1852, 'NM', 'NM');

  const ProjectionDistanceUnit(this.factor, this.ru, this.en);
  final double factor;
  final String ru;
  final String en;
  String label(String language) => language == 'ru' ? ru : en;
}

/// Same spherical model as map distances. Back bearing is the opposite
/// direction at the starting point, clockwise from geographic north.
LatLng projectLocation(LatLng origin, double meters, double bearing) {
  final lat = origin.latitude * math.pi / 180;
  final lng = origin.longitude * math.pi / 180;
  final angle = bearing * math.pi / 180;
  final arc = meters / 6371000;
  final nextLat = math.asin(
    (math.sin(lat) * math.cos(arc) + math.cos(lat) * math.sin(arc) * math.cos(angle)).clamp(-1, 1),
  );
  final nextLng =
      lng +
      math.atan2(math.sin(angle) * math.sin(arc) * math.cos(lat), math.cos(arc) - math.sin(lat) * math.sin(nextLat));
  return LatLng(nextLat * 180 / math.pi, (nextLng * 180 / math.pi + 540) % 360 - 180);
}

class LocationProjection {
  const LocationProjection({required this.mode, this.distanceMeters = 100, this.bearingDegrees = 0});

  static const maxDistanceMeters = 20000000.0;

  /// Bearing alone has no endpoint; draw a guide with an explicit length.
  static const guideMeters = 100000.0;
  final ProjectionMode mode;
  final double distanceMeters;
  final double bearingDegrees;

  bool get valid =>
      (!mode.hasDistance || distanceMeters.isFinite && distanceMeters > 0 && distanceMeters <= maxDistanceMeters) &&
      (!mode.hasBearing || bearingDegrees.isFinite && bearingDegrees >= 0 && bearingDegrees <= 360);

  double get direction => (bearingDegrees + (mode.reversed ? 180 : 0)) % 360;
  double get length => mode.hasDistance ? distanceMeters : guideMeters;
  LatLng endpoint(LatLng origin) => projectLocation(origin, length, direction);

  /// Sampling keeps long guides geodesic rather than straight in Mercator.
  List<LandmarkLocation> path(LatLng origin) {
    final count = (length / 10000).ceil().clamp(1, 2000);
    return [
      for (var i = 0; i <= count; i++)
        (() {
          final p = projectLocation(origin, length * i / count, direction);
          return LandmarkLocation(latitude: p.latitude, longitude: p.longitude);
        })(),
    ];
  }

  List<TrackSegment> segments(LatLng origin) {
    final result = <TrackSegment>[];
    var current = <LandmarkLocation>[];
    for (final point in path(origin)) {
      if (current.isNotEmpty && (point.longitude - current.last.longitude).abs() > 180) {
        final previous = current.last;
        final boundary = previous.longitude > 0 ? 180.0 : -180.0;
        final adjusted = point.longitude + (boundary > 0 ? 360 : -360);
        final fraction = (boundary - previous.longitude) / (adjusted - previous.longitude);
        final latitude = previous.latitude + fraction * (point.latitude - previous.latitude);
        current.add(LandmarkLocation(latitude: latitude, longitude: boundary));
        result.add(TrackSegment(locations: current));
        current = [LandmarkLocation(latitude: latitude, longitude: -boundary)];
      }
      current.add(point);
    }
    result.add(TrackSegment(locations: current));
    return result;
  }
}

double? projectionNumber(String value) => double.tryParse(value.trim().replaceAll(',', '.'));

/// Accepts the same text that the dialog emits, with optional unit suffixes.
LocationProjection? parseProjectionText(String text, ProjectionMode mode, ProjectionDistanceUnit unit) {
  const number = r'([+-]?(?:\d+(?:[.,]\d*)?|[.,]\d+))';
  const distanceUnit = r'(м|m|км|km|ft|mi|nm)?';
  final pattern = mode == ProjectionMode.distance
      ? '^\\s*$number\\s*$distanceUnit\\s*\$'
      : mode.hasDistance
      ? '^\\s*$number\\s*$distanceUnit\\s*(?:/|;|\\s)\\s*$number\\s*°?\\s*\$'
      : '^\\s*$number\\s*°?\\s*\$';
  final match = RegExp(pattern, caseSensitive: false).firstMatch(text);
  if (match == null) return null;
  final suffix = mode.hasDistance ? match.group(2)?.toLowerCase() : null;
  final factor = switch (suffix) {
    'м' || 'm' => 1.0,
    'км' || 'km' => 1000.0,
    'ft' => .3048,
    'mi' => 1609.344,
    'nm' => 1852.0,
    _ => unit.factor,
  };
  final request = LocationProjection(
    mode: mode,
    distanceMeters: mode.hasDistance ? projectionNumber(match.group(1)!)! * factor : 100,
    bearingDegrees: mode.hasBearing ? projectionNumber(match.group(mode.hasDistance ? 3 : 1)!)! : 0,
  );
  return request.valid ? request : null;
}

Future<String> saveLocationProjection(
  LandmarkServices services,
  LocationProjection projection,
  LatLng origin, {
  required String folder,
  required String name,
}) async {
  if (!projection.valid ||
      !origin.latitude.isFinite ||
      origin.latitude.abs() > 90 ||
      !origin.longitude.isFinite ||
      origin.longitude.abs() > 180) {
    throw ArgumentError('Invalid projection');
  }
  final String path;
  if (projection.mode == ProjectionMode.distance) {
    path = await services.creation.create(
      MarkerDraft(
        type: LandmarkType.circle,
        latitude: origin.latitude,
        longitude: origin.longitude,
        radiusMeters: projection.distanceMeters,
        name: name,
        targetFolder: folder,
      ),
    );
  } else {
    path = await services.compositeCreation.createObject(
      TrackObject(
        segments: projection.segments(origin),
        userMetadata: LandmarkMetadata(entries: {LandmarkMetadata.nameKey: name}),
      ),
      targetFolder: folder,
    );
  }
  services.onScreen.show(path);
  return path;
}
