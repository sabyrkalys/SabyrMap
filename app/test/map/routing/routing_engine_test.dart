import 'dart:async';
import 'dart:convert';

import 'package:app/landmarks/models/landmark_location.dart';
import 'package:app/map/routing/routing_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const berlin = [
  LandmarkLocation(latitude: 52.517037, longitude: 13.388860),
  LandmarkLocation(latitude: 52.529407, longitude: 13.397634),
];

Map<String, dynamic> routeJson() => {
  'code': 'Ok',
  'routes': [
    {
      'legs': [
        {
          'distance': 1888,
          'duration': 260.4,
          'steps': [
            {
              'geometry': {
                'type': 'LineString',
                'coordinates': [
                  [13.38886, 52.517037],
                  [13.39, 52.52],
                ],
              },
            },
            {
              'geometry': {
                'type': 'LineString',
                'coordinates': [
                  [13.39, 52.52],
                  [13.397634, 52.529407],
                ],
              },
            },
          ],
        },
      ],
    },
  ],
};

Matcher failure(RoutingFailure value) => isA<RoutingException>().having((e) => e.failure, 'failure', value);

void main() {
  test('OSRM request sends longitude first, requests road geometry and limits snapping', () async {
    final engine = OsrmRoutingEngine(
      minimumInterval: Duration.zero,
      client: () => MockClient((request) async {
        expect(request.url.path, '/routed-car/route/v1/driving/13.3888600,52.5170370;13.3976340,52.5294070');
        expect(request.url.queryParameters['geometries'], 'geojson');
        expect(request.url.queryParameters['steps'], 'true');
        expect(request.url.queryParameters['radiuses'], '1000;1000');
        expect(request.headers['User-Agent'], contains('SabyrMap'));
        return http.Response(jsonEncode(routeJson()), 200);
      }),
    );
    final legs = await engine.route(berlin, RoutingProfile.car);
    expect(legs.single.locations, hasLength(3));
    expect(legs.single.locations.first, berlin.first);
    expect(legs.single.locations.last, berlin.last);
    expect(legs.single.distanceMeters, 1888);
    expect(legs.single.durationSeconds, 260.4);
  });

  test('car, bicycle and foot use their own graph endpoints', () async {
    final paths = <String>[];
    final engine = OsrmRoutingEngine(
      minimumInterval: Duration.zero,
      client: () => MockClient((request) async {
        paths.add(request.url.path);
        return http.Response(jsonEncode(routeJson()), 200);
      }),
    );
    for (final profile in [RoutingProfile.car, RoutingProfile.bicycle, RoutingProfile.foot]) {
      await engine.route(berlin, profile);
    }
    expect(paths[0], startsWith('/routed-car/'));
    expect(paths[1], startsWith('/routed-bike/'));
    expect(paths[2], startsWith('/routed-foot/'));
  });

  test('server failures are classified without returning a straight-line fallback', () async {
    for (final (body, status, expected) in [
      ('{"code":"NoRoute"}', 200, RoutingFailure.noRoute),
      ('{"code":"NoSegment"}', 400, RoutingFailure.noRoute),
      ('{}', 429, RoutingFailure.limit),
      ('unavailable', 503, RoutingFailure.unavailable),
      ('not json', 200, RoutingFailure.invalidResponse),
    ]) {
      final engine = OsrmRoutingEngine(
        minimumInterval: Duration.zero,
        client: () => MockClient((_) async => http.Response(body, status)),
      );
      await expectLater(engine.route(berlin, RoutingProfile.car), throwsA(failure(expected)));
    }
  });

  test('malformed, incomplete and oversized geometry is rejected', () {
    for (final coordinates in [
      <Object>[],
      [
        [181, 52],
        [13, 52],
      ],
      [
        [13, double.nan],
        [13, 52],
      ],
      [
        ['13', 52],
        [13, 52],
      ],
    ]) {
      final value = routeJson();
      value['routes'][0]['legs'][0]['steps'] = [
        {
          'geometry': {'type': 'LineString', 'coordinates': coordinates},
        },
      ];
      expect(() => parseOsrmRoute(value, 1), throwsA(failure(RoutingFailure.invalidResponse)));
    }
    expect(() => parseOsrmRoute(routeJson(), 2), throwsA(failure(RoutingFailure.invalidResponse)));
    final huge = routeJson();
    huge['routes'][0]['legs'][0]['steps'] = [
      {
        'geometry': {
          'type': 'LineString',
          'coordinates': List.filled(RoutingConfig.maxLocations + 1, [13, 52]),
        },
      },
    ];
    expect(() => parseOsrmRoute(huge, 1), throwsA(failure(RoutingFailure.limit)));
  });

  test('response body limit and timeout close the request', () async {
    final huge = OsrmRoutingEngine(
      minimumInterval: Duration.zero,
      client: () => MockClient((_) async => http.Response('x' * (RoutingConfig.maxResponseBytes + 1), 200)),
    );
    await expectLater(huge.route(berlin, RoutingProfile.car), throwsA(failure(RoutingFailure.limit)));
    final pending = Completer<http.Response>();
    final timed = OsrmRoutingEngine(
      minimumInterval: Duration.zero,
      timeout: const Duration(milliseconds: 20),
      client: () => MockClient((_) => pending.future),
    );
    await expectLater(timed.route(berlin, RoutingProfile.car), throwsA(failure(RoutingFailure.unavailable)));
    pending.complete(http.Response(jsonEncode(routeJson()), 200));
  });

  test('a cancelled late response cannot become a route', () async {
    final pending = Completer<http.Response>();
    final sent = Completer<void>();
    final engine = OsrmRoutingEngine(
      minimumInterval: Duration.zero,
      client: () => MockClient((_) {
        sent.complete();
        return pending.future;
      }),
    );
    final request = engine.route(berlin, RoutingProfile.car);
    await sent.future;
    engine.cancel();
    final check = expectLater(request, throwsA(failure(RoutingFailure.cancelled)));
    pending.complete(http.Response(jsonEncode(routeJson()), 200));
    await check;
  });

  test('invalid input never reaches the network', () async {
    final engine = OsrmRoutingEngine(client: () => throw StateError('Must not create a client'));
    for (final anchors in [
      <LandmarkLocation>[],
      [berlin.first],
      List.filled(26, berlin.first),
      [berlin.first, const LandmarkLocation(latitude: 91, longitude: 0)],
    ]) {
      await expectLater(engine.route(anchors, RoutingProfile.car), throwsA(failure(RoutingFailure.invalidResponse)));
    }
  });
}
