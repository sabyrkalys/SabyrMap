import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:app/map/services/wind_field_service.dart';
import 'package:app/map/wind_field_overlay.dart';

void main() {
  group('WindVector', () {
    test('a wind from the north blows south', () {
      final vector = WindVector.fromMeteorological(speedMs: 10, fromDegrees: 0);
      expect(vector.northMs, closeTo(-10, 1e-9));
      expect(vector.eastMs, closeTo(0, 1e-9));
      expect(vector.towardDegrees, closeTo(180, 1e-9));
      expect(vector.speedMs, closeTo(10, 1e-9));
    });

    test('a wind from the west blows east', () {
      final vector = WindVector.fromMeteorological(speedMs: 4, fromDegrees: 270);
      expect(vector.eastMs, closeTo(4, 1e-9));
      expect(vector.northMs, closeTo(0, 1e-9));
      expect(vector.towardDegrees, closeTo(90, 1e-9));
    });

    test('calm is below 0.3 m/s', () {
      expect(const WindVector(eastMs: 0.1, northMs: 0.1).isCalm, isTrue);
      expect(const WindVector(eastMs: 1, northMs: 0).isCalm, isFalse);
    });
  });

  group('WindField', () {
    WindField field(List<WindVector> vectors, {int columns = 2, int rows = 2}) => WindField(
          west: 30,
          south: 50,
          east: 32,
          north: 52,
          columns: columns,
          rows: rows,
          vectors: vectors,
          fetchedAt: DateTime(2026, 1, 1, 12),
        );

    test('a uniform grid gives the same vector everywhere', () {
      const wind = WindVector(eastMs: 3, northMs: 4);
      final grid = field(const [wind, wind, wind, wind]);
      final sample = grid.vectorAt(51, 31);
      expect(sample!.eastMs, closeTo(3, 1e-9));
      expect(sample.northMs, closeTo(4, 1e-9));
    });

    test('between two cells it interpolates instead of snapping', () {
      final grid = field(const [
        WindVector(eastMs: 0, northMs: 0),
        WindVector(eastMs: 10, northMs: 0),
        WindVector(eastMs: 0, northMs: 0),
        WindVector(eastMs: 10, northMs: 0),
      ]);
      final middle = grid.vectorAt(51, 31)!;
      expect(middle.eastMs, closeTo(5, 1e-6));
    });

    test('a point outside the box is clamped to the nearest cell', () {
      final grid = field(const [
        WindVector(eastMs: 1, northMs: 0),
        WindVector(eastMs: 1, northMs: 0),
        WindVector(eastMs: 1, northMs: 0),
        WindVector(eastMs: 1, northMs: 0),
      ]);
      expect(grid.vectorAt(10, 10)!.eastMs, closeTo(1, 1e-9));
      expect(grid.vectorAt(80, 70)!.eastMs, closeTo(1, 1e-9));
    });

    test('staleness follows the fetch time', () {
      final grid = field(const [
        WindVector(eastMs: 0, northMs: 0),
        WindVector(eastMs: 0, northMs: 0),
        WindVector(eastMs: 0, northMs: 0),
        WindVector(eastMs: 0, northMs: 0),
      ]);
      expect(grid.isStale(DateTime(2026, 1, 1, 12, 10)), isFalse);
      expect(grid.isStale(DateTime(2026, 1, 1, 14)), isTrue);
    });
  });

  group('WindFieldService', () {
    test('samples the whole screen in one request', () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        final latitudes = request.url.queryParameters['latitude']!.split(',');
        final longitudes = request.url.queryParameters['longitude']!.split(',');
        return http.Response(
          jsonEncode([
            for (var i = 0; i < latitudes.length; i++)
              {
                'latitude': double.parse(latitudes[i]),
                'longitude': double.parse(longitudes[i]),
                'current': {'wind_speed_10m': 5.0, 'wind_direction_10m': 90.0},
              },
          ]),
          200,
        );
      });
      final service = WindFieldService(httpClient: client, columns: 4, rows: 3);

      final field = await service.fetch(west: 30, south: 50, east: 34, north: 53);

      expect(requests, 1);
      expect(field, isNotNull);
      expect(field!.columns, 4);
      expect(field.rows, 3);
      expect(field.vectors, hasLength(12));
      // Wind from 90° (east) travels west.
      expect(field.vectorAt(51.5, 32)!.eastMs, closeTo(-5, 1e-6));
    });

    test('the same screen reuses the cached grid', () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        return http.Response(
          jsonEncode([
            for (final _ in [0, 1, 2, 3, 4, 5])
              {
                'current': {'wind_speed_10m': 3.0, 'wind_direction_10m': 0.0},
              },
          ]),
          200,
        );
      });
      final service = WindFieldService(httpClient: client, columns: 3, rows: 2);
      await service.fetch(west: 30, south: 50, east: 34, north: 53);
      await service.fetch(west: 30, south: 50, east: 34, north: 53);
      expect(requests, 1);
    });

    test('an unreachable provider yields no field instead of throwing', () async {
      final client = MockClient((request) async => http.Response('nope', 500));
      final service = WindFieldService(httpClient: client);
      expect(await service.fetch(west: 30, south: 50, east: 34, north: 53), isNull);
    });

    test('a reply without wind is not turned into a calm field', () async {
      final client = MockClient((request) async => http.Response(jsonEncode([{'current': {}}]), 200));
      final service = WindFieldService(httpClient: client, columns: 1, rows: 1);
      expect(await service.fetch(west: 30, south: 50, east: 34, north: 53), isNull);
    });
  });

  group('WindFlowProjection', () {
    WindFlowProjection projection({double bearing = 0}) => WindFlowProjection(
          centerLatitude: 50,
          centerLongitude: 30,
          zoom: 10,
          bearing: bearing,
          size: const Size(400, 800),
        );

    test('the camera centre is the screen centre', () {
      expect(projection().project(50, 30), const Offset(200, 400));
    });

    test('north is up when the map faces north', () {
      final point = projection().project(50.1, 30);
      expect(point.dx, closeTo(200, 0.01));
      expect(point.dy, lessThan(400));
    });

    test('a map facing east puts north to the left', () {
      final point = projection(bearing: 90).project(50.1, 30);
      expect(point.dx, lessThan(200));
      expect(point.dy, closeTo(400, 0.01));
    });

    test('east is right when the map faces north', () {
      final point = projection().project(50, 30.1);
      expect(point.dx, greaterThan(200));
      expect(point.dy, closeTo(400, 0.01));
    });
  });

  group('WindParticleSystem', () {
    WindField uniform(WindVector wind) => WindField(
          west: 29,
          south: 49,
          east: 31,
          north: 51,
          columns: 2,
          rows: 2,
          vectors: [wind, wind, wind, wind],
          fetchedAt: DateTime(2026, 1, 1),
        );

    WindFlowProjection projection() => WindFlowProjection(
          centerLatitude: 50,
          centerLongitude: 30,
          zoom: 10,
          bearing: 0,
          size: const Size(400, 800),
        );

    test('an eastward wind carries particles east', () {
      final system = WindParticleSystem(field: uniform(const WindVector(eastMs: 5, northMs: 0)), count: 40);
      final trailBefore = system.streaks.length;
      for (var i = 0; i < 30; i++) {
        system.step(delta: const Duration(milliseconds: 16), projection: projection());
      }
      expect(system.length, 40);
      expect(trailBefore, 0);
      final streaks = system.streaks;
      expect(streaks, isNotEmpty);
      // A trail is drawn left→right for wind blowing east.
      final streak = streaks.firstWhere((s) => s.points.length >= 3);
      expect(streak.points.last.dx, greaterThan(streak.points.first.dx));
    });

    test('calm wind draws no motion', () {
      final system = WindParticleSystem(field: uniform(const WindVector(eastMs: 0, northMs: 0)), count: 10);
      for (var i = 0; i < 3; i++) {
        system.step(delta: const Duration(milliseconds: 16), projection: projection());
      }
      final streak = system.streaks.first;
      expect((streak.head - streak.points.first).distance, closeTo(0, 0.01));
    });
  });
}
