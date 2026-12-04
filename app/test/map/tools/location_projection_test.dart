import 'package:app/landmarks/models/landmark_file.dart';
import 'package:app/map/geo_utils.dart';
import 'package:app/map/tools/location_projection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../landmarks/services/fixture.dart';

void main() {
  test('projection preserves distance and bearing, wraps longitude and handles poles', () {
    for (final origin in [const LatLng(0, 0), const LatLng(51.5, 179.99), const LatLng(89.999, -179.9)]) {
      for (final bearing in [0.0, 90.0, 180.0, 270.0]) {
        final target = projectLocation(origin, 100000, bearing);
        expect(target.latitude, inInclusiveRange(-90, 90));
        expect(target.longitude, inInclusiveRange(-180, 180));
        expect(
          distanceMeters(origin.latitude, origin.longitude, target.latitude, target.longitude),
          closeTo(100000, .01),
        );
        final actual = bearingDegrees(origin.latitude, origin.longitude, target.latitude, target.longitude);
        expect(((actual - bearing + 180) % 360 - 180).abs(), lessThan(.0001));
      }
    }
  });

  test('back bearing reverses direction at origin; zero distance and nonfinite inputs rejected', () {
    const request = LocationProjection(
      mode: ProjectionMode.distanceReverseBearing,
      distanceMeters: 1000,
      bearingDegrees: 90,
    );
    expect(request.endpoint(const LatLng(0, 0)).longitude, lessThan(0));
    for (final value in [0.0, -1.0, double.nan, double.infinity, 20000001.0]) {
      expect(LocationProjection(mode: ProjectionMode.distanceBearing, distanceMeters: value).valid, isFalse);
    }
    for (final value in [-1.0, 361.0, double.nan, double.infinity]) {
      expect(LocationProjection(mode: ProjectionMode.bearing, bearingDegrees: value).valid, isFalse);
    }
  });

  test('single field accepts decimals and unit suffixes and rejects extra input', () {
    for (final text in ['1,5 км / 90°', '1.5km 90', '1500 м;90', '1500 90']) {
      final parsed = parseProjectionText(text, ProjectionMode.distanceBearing, ProjectionDistanceUnit.meters)!;
      expect(parsed.distanceMeters, 1500);
      expect(parsed.bearingDegrees, 90);
    }
    expect(
      parseProjectionText('2 mi', ProjectionMode.distance, ProjectionDistanceUnit.meters)!.distanceMeters,
      3218.688,
    );
    expect(parseProjectionText('90°', ProjectionMode.reverseBearing, ProjectionDistanceUnit.meters)!.direction, 270);
    for (final text in ['', 'NaN / 90', '1 / 361', '0 / 90', '2 km / 90 extra', '1,2,3 / 90']) {
      expect(parseProjectionText(text, ProjectionMode.distanceBearing, ProjectionDistanceUnit.meters), isNull);
    }
  });

  test('guides crossing the date line use separate valid segments', () {
    const request = LocationProjection(mode: ProjectionMode.bearing, bearingDegrees: 90);
    final segments = request.segments(const LatLng(20, 179.99));
    expect(segments, hasLength(2));
    expect(segments.first.locations.last.longitude, 180);
    expect(segments.last.locations.first.longitude, -180);
    for (final segment in segments) {
      for (var i = 1; i < segment.locations.length; i++) {
        expect((segment.locations[i].longitude - segment.locations[i - 1].longitude).abs(), lessThan(180));
      }
    }
  });

  test('all five modes save indexed visible objects and survive decoding without overwriting', () async {
    final fixture = await ServicesFixture.create();
    addTearDown(fixture.dispose);
    final paths = <String>[];
    for (final mode in ProjectionMode.values) {
      final request = LocationProjection(mode: mode, distanceMeters: 1500, bearingDegrees: 90);
      final path = await saveLocationProjection(
        fixture.services,
        request,
        const LatLng(51.5, 0),
        folder: fixture.paths.landmarks,
        name: 'Projection',
      );
      paths.add(path);
      final object = (await fixture.services.repository.load(path)).content;
      expect(fixture.services.index.byPath(path), isNotNull);
      expect(fixture.services.onScreen.isVisible(path), isTrue);
      if (mode == ProjectionMode.distance) {
        expect((object as CircleObject).radiusMeters, 1500);
      } else {
        final track = object as TrackObject;
        final end = track.segments.last.locations.last;
        expect(distanceMeters(51.5, 0, end.latitude, end.longitude), closeTo(request.length, .01));
        expect((end.longitude > 0), !mode.reversed);
      }
    }
    expect(paths.toSet(), hasLength(5));
  });
}
