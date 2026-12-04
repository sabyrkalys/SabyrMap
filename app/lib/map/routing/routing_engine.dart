import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../landmarks/models/landmark_location.dart';

enum RoutingProfile { car, bicycle, foot, manual }

enum RoutingFailure { unavailable, noRoute, invalidResponse, limit, cancelled }

class RoutingException implements Exception {
  const RoutingException(this.failure);
  final RoutingFailure failure;
}

class RoutingLeg {
  const RoutingLeg({required this.locations, required this.distanceMeters, this.durationSeconds});
  final List<LandmarkLocation> locations;
  final double distanceMeters;
  final double? durationSeconds;
}

abstract class RoutingEngine {
  Future<List<RoutingLeg>> route(List<LandmarkLocation> anchors, RoutingProfile profile);
  void cancel();
}

/// Configurable OSRM endpoints; the default service offers separate graphs.
abstract final class RoutingConfig {
  static const car = String.fromEnvironment(
    'ROUTING_CAR_URL',
    defaultValue: 'https://routing.openstreetmap.de/routed-car',
  );
  static const bicycle = String.fromEnvironment(
    'ROUTING_BICYCLE_URL',
    defaultValue: 'https://routing.openstreetmap.de/routed-bike',
  );
  static const foot = String.fromEnvironment(
    'ROUTING_FOOT_URL',
    defaultValue: 'https://routing.openstreetmap.de/routed-foot',
  );
  static const maxAnchors = 25;
  static const snapRadiusMeters = 1000;
  static const maxLocations = 50000;
  static const maxResponseBytes = 4 * 1024 * 1024;
  static const timeout = Duration(seconds: 25);

  static Uri endpoint(RoutingProfile profile) => Uri.parse(switch (profile) {
    RoutingProfile.car => car,
    RoutingProfile.bicycle => bicycle,
    RoutingProfile.foot => foot,
    RoutingProfile.manual => throw ArgumentError('Manual drawing does not use a routing server'),
  });
}

bool validRoutingLocation(LandmarkLocation p) =>
    p.latitude.isFinite && p.longitude.isFinite && p.latitude.abs() <= 90 && p.longitude.abs() <= 180;

class OsrmRoutingEngine implements RoutingEngine {
  OsrmRoutingEngine({
    http.Client Function()? client,
    Uri Function(RoutingProfile)? endpoint,
    this.minimumInterval = const Duration(seconds: 1),
    this.timeout = RoutingConfig.timeout,
  }) : _client = client ?? http.Client.new,
       _endpoint = endpoint ?? RoutingConfig.endpoint;

  final http.Client Function() _client;
  final Uri Function(RoutingProfile) _endpoint;
  final Duration minimumInterval;
  final Duration timeout;
  static DateTime _nextRequest = DateTime.fromMillisecondsSinceEpoch(0);
  http.Client? _active;
  int _revision = 0;

  @override
  void cancel() {
    _revision++;
    _active?.close();
    _active = null;
  }

  @override
  Future<List<RoutingLeg>> route(List<LandmarkLocation> anchors, RoutingProfile profile) async {
    if (profile == RoutingProfile.manual ||
        anchors.length < 2 ||
        anchors.length > RoutingConfig.maxAnchors ||
        anchors.any((p) => !validRoutingLocation(p))) {
      throw const RoutingException(RoutingFailure.invalidResponse);
    }
    cancel();
    final revision = _revision;
    final client = _active = _client();
    try {
      final now = DateTime.now();
      final start = minimumInterval == Duration.zero || _nextRequest.isBefore(now) ? now : _nextRequest;
      _nextRequest = start.add(minimumInterval);
      final delay = start.difference(now);
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      if (revision != _revision) throw const RoutingException(RoutingFailure.cancelled);
      final base = _endpoint(profile);
      if (base.scheme != 'https' ||
          base.host.isEmpty ||
          base.hasQuery ||
          base.hasFragment ||
          base.userInfo.isNotEmpty) {
        throw const RoutingException(RoutingFailure.invalidResponse);
      }
      final coordinates = anchors
          .map((p) => '${p.longitude.toStringAsFixed(7)},${p.latitude.toStringAsFixed(7)}')
          .join(';');
      final path = '${base.path.replaceFirst(RegExp(r'/+$'), '')}/route/v1/driving/$coordinates';
      final uri = base.replace(
        path: path,
        queryParameters: {
          'overview': 'full',
          'geometries': 'geojson',
          'steps': 'true',
          'alternatives': 'false',
          'radiuses': List.filled(anchors.length, '${RoutingConfig.snapRadiusMeters}').join(';'),
        },
      );
      final bytes = await (() async {
        final response = await client.send(
          http.Request('GET', uri)
            ..followRedirects = false
            ..headers['User-Agent'] = 'SabyrMap/1.0 (Android route planner)',
        );
        if (response.statusCode == 429) throw const RoutingException(RoutingFailure.limit);
        if (response.statusCode != 200 && response.statusCode != 400) {
          throw const RoutingException(RoutingFailure.unavailable);
        }
        final data = <int>[];
        await for (final chunk in response.stream) {
          if (data.length + chunk.length > RoutingConfig.maxResponseBytes) {
            throw const RoutingException(RoutingFailure.limit);
          }
          data.addAll(chunk);
        }
        return data;
      })().timeout(timeout);
      if (revision != _revision) throw const RoutingException(RoutingFailure.cancelled);
      return parseOsrmRoute(jsonDecode(utf8.decode(bytes)), anchors.length - 1);
    } on RoutingException {
      rethrow;
    } on FormatException {
      throw const RoutingException(RoutingFailure.invalidResponse);
    } catch (_) {
      throw RoutingException(revision != _revision ? RoutingFailure.cancelled : RoutingFailure.unavailable);
    } finally {
      client.close();
      if (identical(_active, client)) _active = null;
    }
  }
}

List<RoutingLeg> parseOsrmRoute(Object? value, int expectedLegs) {
  Never invalid() => throw const RoutingException(RoutingFailure.invalidResponse);
  if (value is! Map) invalid();
  if (value['code'] == 'NoRoute' || value['code'] == 'NoSegment') throw const RoutingException(RoutingFailure.noRoute);
  if (value['code'] != 'Ok') invalid();
  final routes = value['routes'];
  if (routes is! List || routes.isEmpty || routes.first is! Map) invalid();
  final legs = (routes.first as Map)['legs'];
  if (legs is! List || legs.length != expectedLegs) invalid();
  var total = 0;
  double number(Object? v) => v is num && v.isFinite && v >= 0 ? v.toDouble() : invalid();
  return List.unmodifiable([
    for (final leg in legs)
      (() {
        if (leg is! Map || leg['steps'] is! List) invalid();
        final locations = <LandmarkLocation>[];
        for (final step in leg['steps'] as List) {
          if (step is! Map || step['geometry'] is! Map) invalid();
          final geometry = step['geometry'] as Map;
          if (geometry['type'] != 'LineString' || geometry['coordinates'] is! List) invalid();
          for (final coordinate in geometry['coordinates'] as List) {
            if (++total > RoutingConfig.maxLocations) throw const RoutingException(RoutingFailure.limit);
            if (coordinate is! List || coordinate.length < 2 || coordinate[0] is! num || coordinate[1] is! num) {
              invalid();
            }
            final p = LandmarkLocation(
              longitude: (coordinate[0] as num).toDouble(),
              latitude: (coordinate[1] as num).toDouble(),
            );
            if (!validRoutingLocation(p)) invalid();
            if (locations.isEmpty || locations.last != p) locations.add(p);
          }
        }
        if (locations.length < 2) invalid();
        return RoutingLeg(
          locations: List.unmodifiable(locations),
          distanceMeters: number(leg['distance']),
          durationSeconds: number(leg['duration']),
        );
      })(),
  ]);
}
